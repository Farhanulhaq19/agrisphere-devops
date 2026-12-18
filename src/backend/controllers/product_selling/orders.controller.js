// Orders controller — BUSINESS LOGIC LAYER (module: product_selling).
// Each function handles one API endpoint declared in routes/product_selling/orders.routes.js
// and reads / writes data only through the models (data access layer).
const express = require('express');
const { Listing } = require('../../models/product_selling/listing.model'); const { CartItem } = require('../../models/product_selling/cart.model'); const { Order } = require('../../models/product_selling/order.model'); const { Profile } = require('../../models/auth/profile.model'); const { rememberContact } = require('../../services/contact.service');
const { h, bad, out } = require('../../utils/http');
const { notify } = require('../../services/notification.service');
const { readProof, payAccount } = require('../../utils/uploads');
const { nextNumber } = require('../../utils/counter');
const { CART_HOLD_MIN } = require('../../config/holds');
const { sweepCarts } = require('../../services/holds.service');

// take stock off a listing only if enough is left (atomic, so two buyers can never get the same kg)
async function takeStock(listingId, kg) {
  if (kg <= 0) return true;
  const r = await Listing.updateOne({ _id: listingId, quantityKg: { $gte: kg } }, { $inc: { quantityKg: -kg } });
  return r.modifiedCount === 1;
}
const giveStock = (listingId, kg) => (kg > 0 ? Listing.updateOne({ _id: listingId }, { $inc: { quantityKg: kg } }) : null);
const holdEnd = () => new Date(Date.now() + CART_HOLD_MIN * 60 * 1000);


const STEPS = ['placed', 'confirmed', 'picked_up', 'out_for_delivery', 'delivered'];
const LABELS = ['Order placed', 'Confirmed by seller', 'Picked up', 'Out for delivery', 'Delivered'];
const DELIVERY_PER_SELLER = 500;

// ---------------- cart ----------------
async function cartOut(owner) {
  await sweepCarts({ owner }); // anything past its 30 minutes goes back on sale first
  const rows = await CartItem.find({ owner }).populate('listing');
  const now = Date.now();
  const items = rows.filter(r => r.listing).map(r => ({
    id: String(r._id), listingId: String(r.listing._id), title: r.listing.title, category: r.listing.category,
    sellerId: r.listing.seller, sellerName: r.listing.sellerName, pricePerKg: r.listing.pricePerKg, qtyKg: r.qtyKg,
    // what this buyer could have: the free stock plus what is already held for them
    maxKg: r.listing.quantityKg + (r.heldKg || 0), amount: r.qtyKg * r.listing.pricePerKg,
    holdUntil: r.holdUntil, secondsLeft: r.holdUntil ? Math.max(0, Math.round((r.holdUntil.getTime() - now) / 1000)) : 0
  }));
  const subtotal = items.reduce((a, i) => a + i.amount, 0);
  const sellers = new Set(items.map(i => i.sellerId)).size;
  const delivery = DELIVERY_PER_SELLER * sellers;
  return { items, subtotal, delivery, total: subtotal + delivery, farmers: sellers, holdMinutes: CART_HOLD_MIN };
}

const getCart = h(async (req, res) => { res.json(await cartOut(req.me.id)); });
const getCartCount = h(async (req, res) => { res.json({ count: await CartItem.countDocuments({ owner: req.me.id }) }); });

const createCart = h(async (req, res) => {
  const body = req.body || {};
  const qty = Math.max(1, Number(body.qtyKg) || 10);
  const l = await Listing.findById(body.listingId);
  if (!l) throw bad('Listing not found', 404);
  if (l.seller === req.me.id && !req.me.demo) throw bad('You cannot buy your own listing');
  if (l.expiryDate && l.expiryDate.getTime() < Date.now()) throw bad('This product has expired and cannot be sold');
  // hold the stock for this buyer for 30 minutes (config/holds.js), so nobody else can order it
  if (!(await takeStock(l._id, qty))) {
    const now = await Listing.findById(l._id);
    throw bad('Only ' + Math.max(0, (now && now.quantityKg) || 0) + ' ' + (l.unit || 'kg') + ' left of ' + l.title, 409);
  }
  try {
    await CartItem.findOneAndUpdate(
      { owner: req.me.id, listing: l._id },
      { $inc: { qtyKg: qty, heldKg: qty }, $set: { holdUntil: holdEnd() }, $setOnInsert: { owner: req.me.id, listing: l._id } },
      { upsert: true, returnDocument: 'after' }
    );
  } catch (e) {
    await giveStock(l._id, qty);
    throw e;
  }
  res.status(201).json(await cartOut(req.me.id));
});

const updateCartById = h(async (req, res) => {
  const row = await CartItem.findOne({ _id: req.params.id, owner: req.me.id }).populate('listing');
  if (!row) throw bad('Cart item not found', 404);
  const q = Number((req.body || {}).qtyKg);
  if (!q || q < 10) throw bad('Minimum quantity is 10');
  if (!row.listing) throw bad('This product is no longer available');
  const diff = q - (row.heldKg || 0);
  if (diff > 0 && !(await takeStock(row.listing._id, diff))) {
    throw bad('Only ' + (row.listing.quantityKg + (row.heldKg || 0)) + ' ' + (row.listing.unit || 'kg') + ' available', 409);
  }
  if (diff < 0) await giveStock(row.listing._id, -diff);
  await CartItem.updateOne({ _id: row._id }, { $set: { qtyKg: q, heldKg: q, holdUntil: holdEnd() } });
  res.json(await cartOut(req.me.id));
});

const removeCartById = h(async (req, res) => {
  // removing an item puts its held stock straight back on sale
  const row = await CartItem.findOneAndDelete({ _id: req.params.id, owner: req.me.id });
  if (row) await giveStock(row.listing, row.heldKg || 0);
  res.json(await cartOut(req.me.id));
});

// ---------------- orders ----------------
function orderOut(o) {
  const x = out(o);
  const cancelled = x.status === 'cancelled';
  const idx = cancelled ? 0 : Math.max(0, STEPS.indexOf(x.status));
  x.statusIndex = idx;
  x.steps = STEPS.map((s, i) => {
    const hi = (x.history || []).find(z => z.status === s);
    return { key: s, label: LABELS[i], done: i <= idx, at: hi ? hi.at : null };
  });
  x.summary = (x.items || []).map(i => i.title + ' ' + i.qtyKg + ' kg').join(', ');
  return x;
}

const isSeller = (o, id) => o.seller === id || o.items.some(i => i.sellerId === id);
function isAdmin(me) { return me.role === 'admin' || (me.roles || []).includes('admin'); }
const canSee = (o, id) => o.owner === id || isSeller(o, id);

async function cancelOrder(o) {
  if (['delivered', 'cancelled', 'rejected'].includes(o.status)) throw bad('This order can no longer be cancelled');
  for (const it of o.items) {
    if (it.listing) await Listing.updateOne({ _id: it.listing }, { $inc: { quantityKg: it.qtyKg } });
  }
  o.status = 'cancelled';
  o.eta = 'Cancelled';
  o.history.push({ status: 'cancelled', at: new Date() });
  await o.save();
}

// my purchases
const getOrders = h(async (req, res) => {
  const list = await Order.find({ owner: req.me.id }).sort({ createdAt: -1 });
  res.json({ items: list.map(orderOut) });
});

// my sales (farmers and suppliers)
const getOrdersSales = h(async (req, res) => {
  const list = await Order.find({ 'items.sellerId': req.me.id }).sort({ createdAt: -1 });
  res.json({ items: list.map(orderOut) });
});

const getOrdersById = h(async (req, res) => {
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  if (!canSee(o, req.me.id) && !isAdmin(req.me)) throw bad('Not allowed', 403);
  const x = orderOut(o);
  x.isBuyer = o.owner === req.me.id;
  x.isSeller = isSeller(o, req.me.id);
  x.canVerify = x.isSeller || isAdmin(req.me);
  // older orders: look up the seller's number from the listing / profile
  if (!x.sellerPhone) {
    const l = o.items[0] && o.items[0].listing ? await Listing.findById(o.items[0].listing, { sellerPhone: 1 }) : null;
    const p = l && l.sellerPhone ? null : await Profile.findOne({ user: o.seller }, { phone: 1 });
    x.sellerPhone = (l && l.sellerPhone) || (p && p.phone) || '';
  }
  // what the seller can do next
  const i = STEPS.indexOf(o.status);
  const waitingPay = ['awaiting_proof', 'under_review', 'rejected'].includes(o.paymentStatus);
  x.nextStep = x.isSeller && i >= 0 && i < STEPS.length - 1 ? { status: STEPS[i + 1], label: LABELS[i + 1], blocked: STEPS[i + 1] === 'confirmed' && waitingPay } : null;
  x.canCancelAsSeller = x.isSeller && !['delivered', 'cancelled', 'rejected'].includes(o.status);
  x.canCancelAsBuyer = x.isBuyer && o.status === 'placed' && !['under_review', 'paid'].includes(o.paymentStatus);
  res.json(x);
});

// ---------------- payment ----------------
// Online payments (Easypaisa / card through Easypaisa) are sent manually to this account,
// then the buyer uploads a screenshot and the seller or an admin verifies it.
const DELIVERY = { standard: { fee: DELIVERY_PER_SELLER, eta: '2 - 3 days' }, express: { fee: 900, eta: 'Tomorrow 4:00 - 6:00 PM' } };

const getPaymentInfo = h(async (req, res) => {
  res.json({ account: payAccount(), delivery: DELIVERY, methods: ['Cash', 'Easypaisa'] });
});

// buyer uploads the payment screenshot (applies to every order from the same checkout)
const postOrdersPaymentProof = h(async (req, res) => {
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  if (o.owner !== req.me.id) throw bad('Not your order', 403);
  if (o.payment === 'Cash') throw bad('This order is Cash on Delivery');
  if (!['awaiting_proof', 'rejected'].includes(o.paymentStatus)) throw bad('Payment is already ' + o.paymentStatus.replace('_', ' '));
  const { ref, url } = readProof(req.body);
  const group = o.checkoutId ? await Order.find({ checkoutId: o.checkoutId, owner: o.owner }) : [o];
  for (const g of group) {
    g.paymentProof = url;
    g.paymentRef = ref;
    g.paymentStatus = 'under_review';
    g.paymentNote = '';
    await g.save();
    await notify(g.seller, 'Payment proof for order #' + g.number, g.buyerName + ' uploaded a payment screenshot. Please verify it.', 'order', String(g._id));
  }
  res.json(orderOut(group.find(g => String(g._id) === String(o._id)) || o));
});

// seller (or admin) approves / rejects the payment
const updateOrdersPayment = h(async (req, res) => {
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  if (!isSeller(o, req.me.id) && !isAdmin(req.me)) throw bad('Only the seller or an admin can verify payments', 403);
  if (o.paymentStatus !== 'under_review') throw bad('There is no payment waiting for review');
  const b = req.body || {};
  const ok = b.action === 'approve';
  o.paymentStatus = ok ? 'paid' : 'rejected';
  o.paymentNote = ok ? '' : String(b.reason || 'Payment could not be verified').slice(0, 200);
  await o.save();
  if (isAdmin(req.me) && !isSeller(o, req.me.id)) {
    await require('../../models/admin/adminLog.model').logAdmin(req.me, ok ? 'payment.approve' : 'payment.reject', o._id, 'Order #' + o.number + ' Rs ' + o.total + (ok ? '' : ' - ' + o.paymentNote));
  }
  await notify(o.owner,
    ok ? 'Payment verified for order #' + o.number : 'Payment rejected for order #' + o.number,
    ok ? 'Thank you! Your payment was received.' : o.paymentNote + '. Please upload a correct screenshot.',
    'order', String(o._id));
  res.json(orderOut(o));
});

// checkout: one order per seller, so each farmer / supplier manages their own order
const createOrders = h(async (req, res) => {
  const me = req.me;
  const b = req.body || {};
  if (b.payment === 'Card') throw bad('Card payments are not accepted. Use Easypaisa or Cash on Delivery.');
  const payment = b.payment === 'Easypaisa' ? 'Easypaisa' : 'Cash';
  const deliveryType = DELIVERY[b.deliveryType] ? b.deliveryType : 'standard';
  const fee = DELIVERY[deliveryType].fee;
  const receiverName = String(b.name || me.name || '').trim();
  const phone = String(b.phone || '').replace(/[\s-]/g, '');
  const city = String(b.city || '').trim();
  const address = String(b.address || '').trim();
  if (receiverName.length < 3) throw bad('Enter the receiver name');
  if (!/^(\+92|0)3\d{9}$/.test(phone)) throw bad('Enter a valid mobile number, e.g. 03001234567');
  if (!city) throw bad('Select your city');
  if (address.length < 10) throw bad('Enter the full delivery address');
  // Easypaisa: no order without the payment screenshot and transaction ID
  let proof = null;
  if (payment === 'Easypaisa') {
    if (!b.image) throw bad('Attach the Easypaisa payment screenshot');
    proof = readProof(b);
  }
  const checkoutId = 'CO' + Date.now().toString(36).toUpperCase() + Math.random().toString(36).slice(2, 6).toUpperCase();
  await sweepCarts({ owner: me.id }); // a hold that ran out is released before checkout
  const found = (await CartItem.find({ owner: me.id }).populate('listing')).filter(r => r.listing);
  if (!found.length) throw bad('Your cart has no items. Items are kept for ' + CART_HOLD_MIN + ' minutes; add them again.');
  for (const r of found) {
    if (r.listing.seller === me.id && !me.demo) throw bad('You cannot buy your own listing: ' + r.listing.title);
  }
  // Claim each cart line (so the 30-minute sweeper cannot release it while we check out).
  // Its held stock becomes the order's stock; anything not held yet is taken now, atomically.
  const rows = [];
  const extra = []; // stock taken during checkout (given back if checkout fails)
  let counted = false; // sales counters already raised
  const release = async () => {
    for (const x of extra) await giveStock(x.listing, x.kg);
    if (counted) for (const r of rows) await Listing.updateOne({ _id: r.listing._id, sales: { $gt: 0 } }, { $inc: { sales: -1 } });
    // put the claimed lines back in the cart with their hold
    for (const r of rows) {
      await CartItem.create({ owner: me.id, listing: r.listing._id, qtyKg: r.qtyKg, heldKg: r.heldKg || 0, holdUntil: r.holdUntil || holdEnd() });
    }
  };
  for (const f of found) {
    const r = await CartItem.findOneAndDelete({ _id: f._id, owner: me.id });
    if (!r) continue; // released a moment ago
    r.listing = f.listing;
    rows.push(r);
    const need = r.qtyKg - (r.heldKg || 0);
    if (need > 0) {
      if (!(await takeStock(r.listing._id, need))) {
        await release();
        throw bad('Sorry, ' + r.listing.title + ' just sold out or has less stock now. Please update your cart.', 409);
      }
      extra.push({ listing: r.listing._id, kg: need });
    }
  }
  if (!rows.length) throw bad('Your cart has no items. Items are kept for ' + CART_HOLD_MIN + ' minutes; add them again.');
  for (const r of rows) await Listing.updateOne({ _id: r.listing._id }, { $inc: { sales: 1 } });
  counted = true;
  const groups = {};
  rows.forEach(r => { (groups[r.listing.seller] = groups[r.listing.seller] || []).push(r); });
  const created = [];
  try {
  for (const sellerId of Object.keys(groups)) {
    const g = groups[sellerId];
    const items = g.map(r => ({
      listing: r.listing._id, title: r.listing.title, sellerId: r.listing.seller,
      sellerName: r.listing.sellerName, qtyKg: r.qtyKg, pricePerKg: r.listing.pricePerKg
    }));
    const subtotal = items.reduce((a, i) => a + i.qtyKg * i.pricePerKg, 0);
    const order = await Order.create({
      sellerPhone: g[0].listing.sellerPhone || '',
      number: await nextNumber('order', Order, 1040), owner: me.id, buyerName: me.name,
      seller: sellerId, sellerName: g[0].listing.sellerName, sellerRole: g[0].listing.sellerRole,
      items, subtotal, delivery: fee, total: subtotal + fee, payment,
      paymentStatus: payment === 'Cash' ? 'cod_pending' : 'under_review', checkoutId,
      paymentProof: proof ? proof.url : undefined, paymentRef: proof ? proof.ref : undefined,
      receiverName, phone, city, deliveryType, note: String(b.note || '').slice(0, 300),
      address: address + ', ' + city, status: 'placed', history: [{ status: 'placed', at: new Date() }],
      courier: { name: 'Usman', vehicle: 'Suzuki Bolan - ICT-2481' }, eta: DELIVERY[deliveryType].eta
    });
    created.push(order);
    await notify(sellerId, 'New order #' + order.number, me.name + ' ordered ' + items.map(i => i.title + ' ' + i.qtyKg).join(', '), 'order', String(order._id));
  }
  } catch (e) {
    // something failed half way: undo the orders and give the stock back
    await Order.deleteMany({ _id: { $in: created.map(o => o._id) } });
    await release();
    throw e;
  }
  // the first order is where we learn the buyer's phone and address: keep them on the profile
  await rememberContact(me, { phone, address, city });
  const first = orderOut(created[0]);
  first.orders = created.map(orderOut);
  first.orderCount = created.length;
  first.grandTotal = created.reduce((a, o) => a + o.total, 0);
  first.account = payAccount();
  res.status(201).json(first);
});

// seller accepts / rejects / moves the order forward (FR-41);
// the buyer (Market Person) confirms delivery when the goods arrive (FR-52)
const updateOrdersStatus = h(async (req, res) => {
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  const to = String((req.body || {}).status || '');
  if (!isSeller(o, req.me.id)) {
    if (o.owner !== req.me.id) throw bad('Order not found', 404);
    if (to !== 'delivered' || !['picked_up', 'out_for_delivery'].includes(o.status)) {
      throw bad('You can mark the order as received once it is on the way');
    }
    o.status = 'delivered';
    o.eta = 'Delivered';
    o.history.push({ status: 'delivered', at: new Date() });
    if (o.paymentStatus === 'cod_pending') o.paymentStatus = 'paid';
    await o.save();
    await Profile.updateOne({ user: o.seller }, { $inc: { completed: 1 } });
    await notify(o.seller, 'Order #' + o.number + ' received', 'The buyer confirmed the order was received.', 'order', String(o._id));
    return res.json(orderOut(o));
  }
  if (to === 'rejected') {
    if (o.status !== 'placed') throw bad('Only a new order can be rejected');
    await cancelOrder(o);
    o.status = 'rejected';
    o.eta = 'Rejected';
    o.history.push({ status: 'rejected', at: new Date() });
    await o.save();
    await notify(o.owner, 'Order #' + o.number + ' was rejected', 'The seller could not accept your order.', 'order', String(o._id));
    return res.json(orderOut(o));
  }
  if (to === 'cancelled') {
    await cancelOrder(o);
    await notify(o.owner, 'Order #' + o.number + ' was cancelled', 'The seller cancelled your order.', 'order', String(o._id));
    return res.json(orderOut(o));
  }
  const i = STEPS.indexOf(o.status);
  if (i < 0 || i >= STEPS.length - 1) throw bad('This order cannot be updated any more');
  if (STEPS.indexOf(to) !== i + 1) throw bad('Next status must be ' + STEPS[i + 1]);
  o.status = to;
  o.history.push({ status: to, at: new Date() });
  if (to === 'confirmed' && ['awaiting_proof', 'under_review', 'rejected'].includes(o.paymentStatus)) {
    throw bad('Verify the payment before confirming this order');
  }
  if (to === 'delivered') {
    o.eta = 'Delivered';
    if (o.paymentStatus === 'cod_pending') o.paymentStatus = 'paid'; // cash collected on delivery
    await Profile.updateOne({ user: o.seller }, { $inc: { completed: 1 } });
  }
  await o.save();
  await notify(o.owner, 'Order #' + o.number + ': ' + LABELS[STEPS.indexOf(to)], 'Your order status changed.', 'order', String(o._id));
  res.json(orderOut(o));
});

// buyer rates the order after delivery: one review for every product in it
const postOrdersReview = h(async (req, res) => {
  const { Review } = require('../../models/notifications/social.model');
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  if (o.owner !== req.me.id) throw bad('Not your order', 403);
  if (o.status !== 'delivered') throw bad('You can rate after the order is delivered');
  if (o.reviewed) throw bad('You already rated this order');
  const b = req.body || {};
  const rating = Math.round(Number(b.rating));
  if (!(rating >= 1 && rating <= 5)) throw bad('Choose 1 to 5 stars');
  const text = String(b.text || '').trim().slice(0, 500);
  for (const it of o.items) {
    if (!it.listing) continue;
    try {
      await Review.create({ listing: it.listing, order: o._id, user: req.me.id, name: req.me.name, rating, text });
    } catch (e) {
      if (e.code === 11000) continue; // already reviewed
      throw e;
    }
    // running average, so older ratings keep their weight
    const l = await Listing.findById(it.listing);
    if (l) {
      const n = l.reviews || 0;
      l.rating = Math.round((((l.rating || 0) * n + rating) / (n + 1)) * 10) / 10;
      l.reviews = n + 1;
      await l.save();
    }
  }
  o.reviewed = true;
  o.myRating = rating;
  await o.save();
  await notify(o.seller, 'New ' + rating + '-star review', req.me.name + ' rated order #' + o.number + (text ? ': ' + text.slice(0, 60) : ''), 'order', String(o._id));
  res.json(orderOut(o));
});

// buyer cancels a pending order
const postOrdersCancel = h(async (req, res) => {
  const o = await Order.findById(req.params.id);
  if (!o) throw bad('Order not found', 404);
  if (o.owner !== req.me.id) throw bad('Not your order', 403);
  if (o.status !== 'placed') throw bad('Only pending orders can be cancelled');
  if (['under_review', 'paid'].includes(o.paymentStatus)) throw bad('You have already paid. Please chat with the seller to cancel and get a refund.');
  await cancelOrder(o);
  await notify(o.seller, 'Order #' + o.number + ' cancelled', o.buyerName + ' cancelled the order.', 'order', String(o._id));
  res.json(orderOut(o));
});

// (the old 'advance' demo shortcut was removed: only the seller moves an order forward, via /orders/:id/status)

module.exports = {
  getCart,
  getCartCount,
  createCart,
  updateCartById,
  removeCartById,
  getOrders,
  getOrdersSales,
  getOrdersById,
  getPaymentInfo,
  postOrdersPaymentProof,
  updateOrdersPayment,
  createOrders,
  updateOrdersStatus,
  postOrdersReview,
  postOrdersCancel
};
