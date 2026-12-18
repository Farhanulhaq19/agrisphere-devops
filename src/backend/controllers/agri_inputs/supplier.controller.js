// Supplier controller — BUSINESS LOGIC LAYER (module: agri_inputs).
// Each function handles one API endpoint declared in routes/agri_inputs/supplier.routes.js
// and reads / writes data only through the models (data access layer).

const { Listing } = require('../../models/product_selling/listing.model'); const { Order } = require('../../models/product_selling/order.model');
const { h, bad, out } = require('../../utils/http');
const { requireRole, ensureProfile } = require('../../middleware/auth.middleware');
const { createListing, applyListingEdit } = require('../../utils/listings');


const only = requireRole('supplier');

function orderSummary(o, id) {
  const mine = o.items.filter(i => i.sellerId === id);
  return {
    id: String(o._id), number: o.number, buyer: o.buyerName,
    summary: mine.map(i => i.title + ' ' + i.qtyKg + ' kg').join(', '),
    total: mine.reduce((a, i) => a + i.qtyKg * i.pricePerKg, 0),
    status: o.status, address: o.address, payment: o.payment, createdAt: o.createdAt
  };
}

const getSupplierDashboard = h(async (req, res) => {
  const me = req.me;
  const profile = await ensureProfile(me);
  const products = await Listing.find({ seller: me.id });
  const orders = await Order.find({ 'items.sellerId': me.id }).sort({ createdAt: -1 });
  const c = { placed: 0, confirmed: 0, picked_up: 0, out_for_delivery: 0, delivered: 0, cancelled: 0 };
  let earnings = 0;
  orders.forEach(o => {
    c[o.status] = (c[o.status] || 0) + 1;
    if (o.status !== 'cancelled') o.items.forEach(i => { if (i.sellerId === me.id) earnings += i.qtyKg * i.pricePerKg; });
  });
  res.json({
    name: me.name,
    businessName: profile.businessName || me.name,
    verified: !!profile.verified,
    earnings,
    products: products.length,
    activeProducts: products.filter(p => p.status !== 'paused').length,
    pending: c.placed,
    inProgress: c.confirmed + c.picked_up + c.out_for_delivery,
    delivered: c.delivered,
    lowStock: products.filter(p => p.quantityKg <= 20).map(p => ({ id: String(p._id), title: p.title, quantityKg: p.quantityKg, unit: p.unit })),
    recentOrders: orders.slice(0, 5).map(o => orderSummary(o, me.id))
  });
});

const getSupplierProducts = h(async (req, res) => {
  const list = await Listing.find({ seller: req.me.id }).sort({ createdAt: -1 });
  res.json({ items: list.map(out) });
});

const createSupplierProducts = h(async (req, res) => {
  const l = await createListing(req.me, req.body || {});
  res.status(201).json(out(l));
});

const updateSupplierProductsById = h(async (req, res) => {
  const l = await Listing.findOne({ _id: req.params.id, seller: req.me.id });
  if (!l) throw bad('Product not found', 404);
  applyListingEdit(l, req.body || {});
  await l.save();
  res.json(out(l));
});

const removeSupplierProductsById = h(async (req, res) => {
  await Listing.deleteOne({ _id: req.params.id, seller: req.me.id });
  res.json({ ok: true });
});

const getSupplierOrders = h(async (req, res) => {
  const list = await Order.find({ 'items.sellerId': req.me.id }).sort({ createdAt: -1 }).limit(100);
  res.json({ items: list.map(o => orderSummary(o, req.me.id)) });
});

module.exports = {
  getSupplierDashboard,
  getSupplierProducts,
  createSupplierProducts,
  updateSupplierProductsById,
  removeSupplierProductsById,
  getSupplierOrders,
  only
};
