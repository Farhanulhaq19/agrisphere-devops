// holds.service — SERVICE LAYER.
// Releases holds that ran out (times in config/holds.js):
//  - cart lines: the held stock goes back on sale
//  - machinery booking requests the owner did not answer: the slot is freed
//  - storage requests the owner did not answer: the space is freed
const { CartItem } = require('../models/product_selling/cart.model');
const { Listing } = require('../models/product_selling/listing.model');
const H = require('../config/holds');

const notifyLater = (...a) => require('./notification.service').notify(...a).catch(() => {});

async function sweepCarts(filter = {}) {
  const now = new Date();
  const old = new Date(Date.now() - H.CART_HOLD_MIN * 60 * 1000);
  const due = await CartItem.find({ ...filter, $or: [{ holdUntil: { $lte: now } }, { holdUntil: null, updatedAt: { $lte: old } }] }).limit(500);
  let n = 0;
  for (const d of due) {
    // delete first: only one sweeper (or checkout) can win this line, so stock is returned once
    const row = await CartItem.findOneAndDelete({ _id: d._id });
    if (!row) continue;
    n++;
    if (row.heldKg > 0) await Listing.updateOne({ _id: row.listing }, { $inc: { quantityKg: row.heldKg } });
    if (!filter.owner) notifyLater(row.owner, 'Cart item released', 'An item stayed in your cart for ' + H.CART_HOLD_MIN + ' minutes and went back on sale.', 'order', String(row.listing));
  }
  return n;
}

async function sweepMachineRequests() {
  const { MachineBooking } = require('../models/machinery/machinery.model');
  const old = new Date(Date.now() - H.MACHINE_REQUEST_HOLD_MIN * 60 * 1000);
  const due = await MachineBooking.find({ status: 'requested', type: 'rent', createdAt: { $lte: old } }).limit(500);
  for (const d of due) {
    const b = await MachineBooking.findOneAndUpdate(
      { _id: d._id, status: 'requested' },
      { $set: { status: 'expired', ownerNote: 'Not answered within ' + H.MACHINE_REQUEST_HOLD_MIN + ' minutes' }, $push: { history: { status: 'expired', at: new Date(), note: 'Slot released' } } },
      { returnDocument: 'after' }
    );
    if (!b) continue;
    notifyLater(b.farmer, 'Booking request expired', `${b.machineName}: the owner did not answer in ${H.MACHINE_REQUEST_HOLD_MIN} minutes, so the slot was released. You can book again.`, 'machinery', String(b._id));
    notifyLater(b.owner, 'Booking request expired', `${b.farmerName}'s request for ${b.machineName} expired`, 'machinery', String(b._id));
  }
  return due.length;
}

async function sweepStorageRequests() {
  const { StorageBooking } = require('../models/warehouse/warehouse.model');
  const old = new Date(Date.now() - H.STORAGE_REQUEST_HOLD_MIN * 60 * 1000);
  const due = await StorageBooking.find({ status: 'requested', createdAt: { $lte: old } }).limit(500);
  for (const d of due) {
    const b = await StorageBooking.findOneAndUpdate(
      { _id: d._id, status: 'requested' },
      { $set: { status: 'expired', ownerNote: 'Not answered within ' + H.STORAGE_REQUEST_HOLD_MIN + ' minutes' }, $push: { history: { status: 'expired', at: new Date(), note: 'Space released' } } },
      { returnDocument: 'after' }
    );
    if (!b) continue;
    notifyLater(b.farmer, 'Storage request expired', `${b.warehouseName}: the owner did not answer in ${H.STORAGE_REQUEST_HOLD_MIN} minutes, so the space was released. You can request again.`, 'warehouse', String(b._id));
    notifyLater(b.owner, 'Storage request expired', `${b.farmerName}'s request for ${b.quantityTons} t expired`, 'warehouse', String(b._id));
  }
  return due.length;
}

async function sweepAll() {
  const r = { cart: 0, machinery: 0, storage: 0 };
  try { r.cart = await sweepCarts(); } catch (e) { console.error('cart sweep:', e.message); }
  try { r.machinery = await sweepMachineRequests(); } catch (e) { console.error('machinery sweep:', e.message); }
  try { r.storage = await sweepStorageRequests(); } catch (e) { console.error('storage sweep:', e.message); }
  if (r.cart || r.machinery || r.storage) {
    require('./realtime.service').broadcast('catalog:changed', { kind: 'listing', at: Date.now() });
    if (r.machinery) require('./realtime.service').broadcast('catalog:changed', { kind: 'machinery', at: Date.now() });
    if (r.storage) require('./realtime.service').broadcast('catalog:changed', { kind: 'warehouse', at: Date.now() });
  }
  return r;
}

let timer = null;
function startHoldSweeper() {
  if (timer) return;
  timer = setInterval(sweepAll, H.SWEEP_EVERY_SEC * 1000);
  timer.unref();
  sweepAll();
}

module.exports = { sweepCarts, sweepMachineRequests, sweepStorageRequests, sweepAll, startHoldSweeper };
