// Warehouse controller — BUSINESS LOGIC LAYER (module: warehouse).
// Each function handles one API endpoint declared in routes/warehouse/warehouse.routes.js
// and reads / writes data only through the models (data access layer).

const { Warehouse, Labour, StorageBooking, STORAGE_TYPES, FACILITIES } = require('../../models/warehouse/warehouse.model');
const { h, bad, esc, out } = require('../../utils/http');
const { requireRole, loggedIn } = require('../../middleware/auth.middleware'); const { notify } = require('../../services/notification.service');
const { cleanPhotos, readProof } = require('../../utils/uploads');
const { applyDistance } = require('../../utils/geo');
const { requirePhone } = require('../../utils/phone');
const { rememberContact } = require('../../services/contact.service');
const { Profile } = require('../../models/auth/profile.model');


const owner = requireRole('warehouse_owner');
// statuses that use up space: a waiting request also holds its space (released after 30 minutes
// if the owner does not answer, see config/holds.js), so many farmers can share one warehouse safely
const HOLDING = ['requested', 'approved', 'stored'];
const { withLock } = require('../../utils/lock');
const { safeRange, checkReading } = require('../../utils/storageRanges');
const { Listing } = require('../../models/product_selling/listing.model');
const { createListing } = require('../../utils/listings');
const { STORAGE_REQUEST_HOLD_MIN } = require('../../config/holds');
const num = (v, d = 0) => (v === undefined || v === null || v === '' ? d : Number(v));
const money = (n) => Math.round(Number(n) || 0);
const text = (v, max = 300) => String(v === undefined || v === null ? '' : v).trim().slice(0, max);
const push = (b, status, note) => b.history.push({ status, at: new Date(), note: note || '' });
const DAY = 24 * 3600 * 1000;

const { nextNumber: seq } = require('../../utils/counter');
const nextNumber = () => seq('storage-booking', StorageBooking, 2000);

// ---------------------------------------------------------------- space
// capacity of one storage type (or the shared capacity when the warehouse has no per-type spaces)
function capFor(w, type) {
  if (w.spaces && w.spaces.length) { const s = w.spaces.find(x => x.storageType === type); return s ? s.tons : 0; }
  return w.capacityTons;
}

// tons taken in a warehouse (of one type) for the dates [from, to): a crop that leaves in March
// does not block space in June. Stored stock counts until its planned end date.
async function usedFor(w, type, from, to, exceptId) {
  const match = {
    warehouse: w._id, status: { $in: HOLDING },
    startDate: { $lt: to }, endDate: { $gt: from }
  };
  if (w.spaces && w.spaces.length) match.storageType = type;
  if (exceptId) match._id = { $ne: exceptId };
  const r = await StorageBooking.aggregate([
    { $match: match },
    { $group: { _id: null, tons: { $sum: { $cond: [{ $eq: ['$status', 'stored'] }, '$currentTons', '$quantityTons'] } } } }
  ]);
  return r.length ? r[0].tons : 0;
}

// free space of each storage type for the given dates (shown on the warehouse page)
async function spaceFor(w, from, to) {
  const round = (n) => Math.round(n * 100) / 100;
  const types = w.spaces && w.spaces.length ? w.spaces.map(s => s.storageType) : w.storageTypes;
  const out = [];
  for (const t of types) {
    const cap = capFor(w, t);
    const used = await usedFor(w, t, from, to);
    out.push({ storageType: t, capacityTons: round(cap), usedTons: round(used), freeTons: round(Math.max(0, cap - used)), shared: !(w.spaces && w.spaces.length) });
  }
  return out;
}

async function usedMap(ids) {
  // space in use today: stock in the warehouse plus bookings whose dates cover today
  const now = new Date();
  const rows = await StorageBooking.aggregate([
    { $match: { warehouse: { $in: ids }, status: { $in: HOLDING }, $or: [{ status: 'stored' }, { startDate: { $lt: new Date(now.getTime() + DAY) }, endDate: { $gt: now } }] } },
    { $group: { _id: '$warehouse', tons: { $sum: { $cond: [{ $eq: ['$status', 'stored'] }, '$currentTons', '$quantityTons'] } } } }
  ]);
  const m = {};
  rows.forEach(r => { m[String(r._id)] = r.tons; });
  return m;
}

function whOut(w, used) {
  const x = out(w);
  x.usedTons = Math.round((used[x.id] || 0) * 100) / 100;
  x.availableTons = Math.max(0, Math.round((x.capacityTons - x.usedTons) * 100) / 100);
  x.occupancy = x.capacityTons ? Math.min(100, Math.round((x.usedTons / x.capacityTons) * 100)) : 0;
  return x;
}

function bkOut(b) {
  const x = out(b);
  x.safeRange = safeRange(x.crop, x.storageType);
  x.balance = Math.max(0, x.total - (x.paidAmount || 0));
  x.pendingAmount = (x.payments || []).filter(p => p.status === 'under_review').reduce((a, p) => a + p.amount, 0);
  x.canCancel = ['requested', 'approved'].includes(x.status);
  if (x.status === 'requested' && b.createdAt) {
    x.holdUntil = new Date(new Date(b.createdAt).getTime() + STORAGE_REQUEST_HOLD_MIN * 60 * 1000);
    x.secondsLeft = Math.max(0, Math.round((x.holdUntil.getTime() - Date.now()) / 1000));
  }
  return x;
}

function recalc(b) {
  b.handlingCost = (b.tasks || []).reduce((a, t) => a + (t.charge || 0), 0);
  b.total = money(b.storageCost + b.handlingCost);
}

function whBody(b, partial) {
  const o = {};
  const set = (k, v) => { if (!partial || b[k] !== undefined) o[k] = v; };
  set('name', text(b.name, 80));
  set('city', text(b.city, 60));
  set('address', text(b.address, 160));
  set('capacityTons', num(b.capacityTons));
  // per-type space; when given, the total capacity is their sum
  if (b.spaces !== undefined) {
    const types = Array.isArray(b.storageTypes) ? b.storageTypes : null;
    o.spaces = (Array.isArray(b.spaces) ? b.spaces : [])
      .map(x => ({ storageType: String(x && x.storageType || ''), tons: Math.round(num(x && x.tons) * 100) / 100 }))
      .filter(x => STORAGE_TYPES.includes(x.storageType) && x.tons > 0 && (!types || types.includes(x.storageType)));
    if (o.spaces.length) o.capacityTons = o.spaces.reduce((a, x) => a + x.tons, 0);
  }
  set('ratePerTonDay', money(b.ratePerTonDay));
  set('minTons', Math.max(0.1, num(b.minTons, 1)));
  set('description', text(b.description, 600));
  if (!partial || b.storageTypes !== undefined) o.storageTypes = (Array.isArray(b.storageTypes) ? b.storageTypes : []).filter(x => STORAGE_TYPES.includes(x));
  if (!partial || b.facilities !== undefined) o.facilities = (Array.isArray(b.facilities) ? b.facilities : []).map(x => text(x, 40)).filter(Boolean).slice(0, 12);
  if (!partial || b.lat !== undefined) o.lat = b.lat === '' || b.lat == null ? undefined : num(b.lat);
  if (!partial || b.lng !== undefined) o.lng = b.lng === '' || b.lng == null ? undefined : num(b.lng);
  if (!partial || b.photos !== undefined) o.photos = cleanPhotos(b.photos);
  if (b.status === 'active' || b.status === 'paused') o.status = b.status;
  return o;
}

function validateWh(w) {
  if (!w.name || w.name.length < 2) throw bad('Enter the warehouse name');
  if (!w.city) throw bad('Enter the city');
  if (!w.capacityTons || w.capacityTons <= 0) throw bad('Enter the capacity in tons');
  if (!w.ratePerTonDay || w.ratePerTonDay <= 0) throw bad('Enter the rate per ton per day');
  if (!w.storageTypes || !w.storageTypes.length) throw bad('Select at least one storage type');
}

// ================================================================ BROWSE
const getWarehousesOptions = h(async (req, res) => { res.json({ storageTypes: STORAGE_TYPES, facilities: FACILITIES }); });

const getWarehouses = h(async (req, res) => {
  const f = { status: 'active' };
  if (req.query.city) f.city = new RegExp(esc(req.query.city), 'i');
  if (req.query.type && req.query.type !== 'All') f.storageTypes = req.query.type;
  if (req.query.q) {
    const r = new RegExp(esc(req.query.q), 'i');
    f.$or = [{ name: r }, { city: r }, { address: r }];
  }
  if (!req.me.demo) f.owner = { $ne: req.me.id };
  let sort = { createdAt: -1 };
  if (req.query.sort === 'price') sort = { ratePerTonDay: 1 };
  if (req.query.sort === 'rating') sort = { rating: -1 };
  const list = await Warehouse.find(f).sort(sort).limit(60);
  const used = await usedMap(list.map(w => w._id));
  let items = list.map(w => whOut(w, used));
  if (req.query.minTons) items = items.filter(i => i.availableTons >= num(req.query.minTons));
  res.json({ items: applyDistance(items, req.query) });
});

const getWarehousesById = h(async (req, res) => {
  const w = await Warehouse.findById(req.params.id);
  if (!w) throw bad('Warehouse not found', 404);
  const used = await usedMap([w._id]);
  const x = whOut(w, used);
  x.isMine = !req.me.demo && w.owner === req.me.id;
  // free space of each storage type, for today or for ?from=YYYY-MM-DD&days=N
  const from = req.query.from ? new Date(req.query.from) : new Date();
  const days = Math.min(365, Math.max(1, Math.round(num(req.query.days, 1))));
  if (!isNaN(from.getTime())) x.space = await spaceFor(w, from, new Date(from.getTime() + days * DAY));
  x.requestHoldMinutes = STORAGE_REQUEST_HOLD_MIN;
  res.json(x);
});

// free tons of each storage type for every day of the next N days (availability calendar)
const getWarehouseCalendar = h(async (req, res) => {
  const w = await Warehouse.findById(req.params.id);
  if (!w) throw bad('Warehouse not found', 404);
  const days = Math.min(90, Math.max(7, Math.round(num(req.query.days, 42))));
  const start = new Date(); start.setHours(0, 0, 0, 0);
  const end = new Date(start.getTime() + days * DAY);
  const rows = await StorageBooking.find({ warehouse: w._id, status: { $in: HOLDING }, startDate: { $lt: end }, endDate: { $gt: start } },
    { storageType: 1, status: 1, quantityTons: 1, currentTons: 1, startDate: 1, endDate: 1 });
  const types = w.spaces && w.spaces.length ? w.spaces.map(s => s.storageType) : w.storageTypes;
  const perType = {};
  for (const t of types) {
    const cap = capFor(w, t);
    const list = w.spaces && w.spaces.length ? rows.filter(r => r.storageType === t) : rows;
    const free = [];
    for (let i = 0; i < days; i++) {
      const d0 = new Date(start.getTime() + i * DAY), d1 = new Date(d0.getTime() + DAY);
      const used = list.filter(r => r.startDate < d1 && r.endDate > d0)
        .reduce((a, r) => a + (r.status === 'stored' ? r.currentTons : r.quantityTons), 0);
      free.push(Math.round(Math.max(0, cap - used) * 100) / 100);
    }
    perType[t] = { capacityTons: cap, free };
  }
  res.json({ from: start, days, types: perType });
});

// ================================================================ REQUEST SPACE (any logged-in user)
const postWarehousesRequest = h(async (req, res) => {
  const w = await Warehouse.findById(req.params.id);
  if (!w) throw bad('Warehouse not found', 404);
  if (w.owner === req.me.id) throw bad('This is your own warehouse');
  if (w.status !== 'active') throw bad('This warehouse is not taking bookings right now');
  const b = req.body || {};
  const crop = text(b.crop, 60);
  const tons = num(b.quantityTons);
  const days = Math.round(num(b.days));
  const start = new Date(b.startDate);
  if (!crop) throw bad('Enter the crop you want to store');
  if (!tons || tons < w.minTons) throw bad('Minimum quantity is ' + w.minTons + ' ton(s)');
  if (days < 1 || days > 365) throw bad('Storage period must be 1 to 365 days');
  if (isNaN(start.getTime())) throw bad('Pick the date you will bring the crop');
  if (start.getTime() < Date.now() - DAY) throw bad('Start date is in the past');
  const storageType = w.storageTypes.includes(b.storageType) ? b.storageType : w.storageTypes[0];
  const bk = new StorageBooking({
    number: await nextNumber(), warehouse: w._id, warehouseName: w.name, city: w.city, owner: w.owner, ownerName: w.ownerName,
    farmer: req.me.id, farmerName: req.me.name, farmerPhone: text(b.phone, 20) || req.me.phone || '',
    crop, quantityTons: tons, storageType, startDate: start, days, endDate: new Date(start.getTime() + days * DAY),
    rate: w.ratePerTonDay, storageCost: money(tons * days * w.ratePerTonDay), needLoading: !!b.needLoading,
    notes: text(b.notes, 300), status: 'requested', history: []
  });
  recalc(bk);
  push(bk, 'requested');
  // check-and-save one request at a time per warehouse, so two farmers can never take the same tons
  await withLock('warehouse:' + String(w._id), async () => {
    const free = capFor(w, storageType) - await usedFor(w, storageType, bk.startDate, bk.endDate);
    if (tons > free + 1e-9) {
      throw bad('Only ' + Math.max(0, Math.round(free * 100) / 100) + ' t of ' + storageType + ' is free for those dates', 409);
    }
    await bk.save();
  });
  await rememberContact(req.me, { phone: (req.body || {}).phone }); // first request: keep the number on the profile
  await notify(w.owner, 'New storage request', `${req.me.name} wants to store ${tons} t of ${crop} in ${w.name}`, 'warehouse', String(bk._id));
  res.status(201).json(bkOut(bk));
});

// ================================================================ MY STORAGE (farmer side: monitor stock)
const getStorageBookingsMine = h(async (req, res) => {
  const f = { farmer: req.me.id };
  if (req.query.status === 'active') f.status = { $in: ['requested', 'approved', 'stored'] };
  if (req.query.status === 'past') f.status = { $in: ['released', 'rejected', 'cancelled'] };
  const list = await StorageBooking.find(f).sort({ createdAt: -1 }).limit(80);
  res.json({ items: list.map(bkOut) });
});

const getStorageBookingsById = h(async (req, res) => {
  const b = await StorageBooking.findById(req.params.id);
  if (!b || (b.farmer !== req.me.id && b.owner !== req.me.id)) throw bad('Booking not found', 404);
  res.json(bkOut(b));
});

const updateStorageBookingsCancel = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, farmer: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (!['requested', 'approved'].includes(b.status)) throw bad('This booking can no longer be cancelled');
  if (b.paidAmount > 0) throw bad('You have already paid. Contact the warehouse owner.');
  b.status = 'cancelled';
  push(b, 'cancelled', 'Cancelled by farmer');
  await b.save();
  await notify(b.owner, 'Storage request cancelled', `${b.farmerName} cancelled the request for ${b.warehouseName}`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

const postStorageBookingsPay = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, farmer: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (!['approved', 'stored', 'released'].includes(b.status)) throw bad('You can pay once the warehouse approves');
  const pending = b.payments.filter(p => p.status === 'under_review').reduce((a, p) => a + p.amount, 0);
  const balance = b.total - b.paidAmount - pending;
  if (balance <= 0) throw bad(pending ? 'Your payment is being verified by the owner' : 'Nothing left to pay');
  const amount = Math.min(balance, money((req.body || {}).amount) || balance);
  if (amount <= 0) throw bad('Enter a valid amount');
  const method = ['Cash', 'Easypaisa'].includes((req.body || {}).method) ? req.body.method : 'Cash';
  if (method === 'Cash') {
    await notify(b.owner, 'Cash payment', `${b.farmerName} will pay Rs ${amount} in cash for ${b.warehouseName}`, 'warehouse', String(b._id));
    return res.json(bkOut(b));
  }
  const p = readProof(req.body);
  b.payments.push({ amount, method, at: new Date(), note: '', status: 'under_review', proof: p.url, ref: p.ref });
  await b.save();
  await notify(b.owner, 'Payment proof received', `${b.farmerName} sent Rs ${amount} via ${method} for ${b.warehouseName}. Please verify.`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

// owner approves / rejects one online payment
const updateStorageBookingsPaymentsById = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  const p = b.payments.id(req.params.pid);
  if (!p || p.status !== 'under_review') throw bad('There is no payment waiting for review');
  const ok = (req.body || {}).action === 'approve';
  p.status = ok ? 'approved' : 'rejected';
  p.note = ok ? 'Verified by owner' : text((req.body || {}).reason, 200) || 'Payment could not be verified';
  if (ok) b.paidAmount += p.amount;
  await b.save();
  await notify(b.farmer, ok ? 'Payment verified' : 'Payment rejected',
    ok ? `Rs ${p.amount} for ${b.warehouseName} was verified` : `${p.note}. Please upload a correct screenshot.`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

const postStorageBookingsRate = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, farmer: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (b.status !== 'released') throw bad('You can rate after your crop is released');
  if (b.rating) throw bad('You already rated this booking');
  const r = Math.round(num((req.body || {}).rating));
  if (r < 1 || r > 5) throw bad('Rating must be 1 to 5');
  b.rating = r;
  b.review = text((req.body || {}).review, 300);
  await b.save();
  const w = await Warehouse.findById(b.warehouse);
  if (w) {
    w.rating = Math.round(((w.rating * w.ratingCount + r) / (w.ratingCount + 1)) * 10) / 10;
    w.ratingCount += 1;
    await w.save();
  }
  res.json(bkOut(b));
});

// ================================================================ OWNER: dashboard & warehouses
const getWarehouseOwnerDashboard = h(async (req, res) => {
  const id = req.me.id;
  const [whs, labour, bookings] = await Promise.all([
    Warehouse.find({ owner: id }), Labour.countDocuments({ owner: id }), StorageBooking.find({ owner: id }).sort({ createdAt: -1 })
  ]);
  const used = await usedMap(whs.map(w => w._id));
  const cap = whs.reduce((a, w) => a + w.capacityTons, 0);
  const usedT = whs.reduce((a, w) => a + (used[String(w._id)] || 0), 0);
  const earned = bookings.reduce((a, b) => a + (b.paidAmount || 0), 0);
  const due = bookings.filter(b => ['approved', 'stored', 'released'].includes(b.status)).reduce((a, b) => a + Math.max(0, b.total - b.paidAmount), 0);
  res.json({
    name: req.me.name,
    warehouses: whs.length,
    capacityTons: cap,
    usedTons: Math.round(usedT * 100) / 100,
    occupancy: cap ? Math.min(100, Math.round((usedT / cap) * 100)) : 0,
    labour,
    pendingRequests: bookings.filter(b => b.status === 'requested').length,
    storedLots: bookings.filter(b => b.status === 'stored').length,
    pendingTasks: bookings.reduce((a, b) => a + (b.tasks || []).filter(t => t.status === 'scheduled').length, 0),
    earnings: earned, outstanding: due,
    recent: bookings.slice(0, 4).map(bkOut)
  });
});

const getWarehouseOwnerWarehouses = h(async (req, res) => {
  const list = await Warehouse.find({ owner: req.me.id }).sort({ createdAt: -1 });
  const used = await usedMap(list.map(w => w._id));
  res.json({ items: list.map(w => whOut(w, used)) });
});

const createWarehouseOwnerWarehouses = h(async (req, res) => {
  const data = whBody(req.body || {}, false);
  validateWh(data);
  const ownerPhone = await requirePhone(req.me, req.body.phone || req.body.ownerPhone, await Profile.findOne({ user: req.me.id }));
  const w = await Warehouse.create({ ...data, owner: req.me.id, ownerName: req.me.name, ownerPhone });
  res.status(201).json(whOut(w, {}));
});

const updateWarehouseOwnerWarehousesById = h(async (req, res) => {
  const w = await Warehouse.findOne({ _id: req.params.id, owner: req.me.id });
  if (!w) throw bad('Warehouse not found', 404);
  Object.assign(w, whBody(req.body || {}, true));
  if (req.body && (req.body.phone || req.body.ownerPhone)) w.ownerPhone = await requirePhone(req.me, req.body.phone || req.body.ownerPhone);
  validateWh(w);
  const used = await usedMap([w._id]);
  if (w.capacityTons < (used[String(w._id)] || 0)) throw bad('Capacity cannot be less than the stock stored now');
  await w.save();
  res.json(whOut(w, used));
});

const removeWarehouseOwnerWarehousesById = h(async (req, res) => {
  const w = await Warehouse.findOne({ _id: req.params.id, owner: req.me.id });
  if (!w) throw bad('Warehouse not found', 404);
  const open = await StorageBooking.countDocuments({ warehouse: w._id, status: { $in: ['requested', ...HOLDING] } });
  if (open) throw bad('This warehouse has open bookings or stored stock');
  await Warehouse.deleteOne({ _id: w._id });
  res.json({ ok: true });
});

// ================================================================ OWNER: labour
const getWarehouseOwnerLabour = h(async (req, res) => {
  const list = await Labour.find({ owner: req.me.id }).sort({ createdAt: -1 });
  res.json({ items: list.map(out) });
});

function labourBody(b) {
  const name = text(b.name, 60);
  if (name.length < 2) throw bad('Enter the worker name');
  const phone = text(b.phone, 20).replace(/[\s-]/g, '');
  if (phone && !/^\+?[0-9]{10,14}$/.test(phone)) throw bad('Enter a valid phone number');
  return {
    name, phone, role: ['Loader', 'Unloader', 'Supervisor', 'Driver', 'Guard'].includes(b.role) ? b.role : 'Loader',
    dailyWage: money(b.dailyWage), ...(['available', 'busy', 'off'].includes(b.status) ? { status: b.status } : {})
  };
}

const createWarehouseOwnerLabour = h(async (req, res) => {
  const l = await Labour.create({ ...labourBody(req.body || {}), owner: req.me.id });
  res.status(201).json(out(l));
});

const updateWarehouseOwnerLabourById = h(async (req, res) => {
  const l = await Labour.findOne({ _id: req.params.id, owner: req.me.id });
  if (!l) throw bad('Worker not found', 404);
  Object.assign(l, labourBody({ ...l.toObject(), ...(req.body || {}) }));
  await l.save();
  res.json(out(l));
});

const removeWarehouseOwnerLabourById = h(async (req, res) => {
  await Labour.deleteOne({ _id: req.params.id, owner: req.me.id });
  res.json({ ok: true });
});

// ================================================================ OWNER: requests & stock
const getWarehouseOwnerBookings = h(async (req, res) => {
  const f = { owner: req.me.id };
  const s = req.query.status;
  if (s === 'requests') f.status = 'requested';
  else if (s === 'stored') f.status = { $in: ['approved', 'stored'] };
  else if (s === 'history') f.status = { $in: ['released', 'rejected', 'cancelled'] };
  const list = await StorageBooking.find(f).sort({ createdAt: -1 }).limit(100);
  res.json({ items: list.map(bkOut) });
});

const updateStorageBookingsRespond = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (b.status !== 'requested') throw bad('This request was already answered');
  const body = req.body || {};
  if (body.action === 'reject') {
    b.status = 'rejected';
    b.ownerNote = text(body.note, 200);
    push(b, 'rejected', b.ownerNote);
    await b.save();
    await notify(b.farmer, 'Storage request declined', `${b.warehouseName} declined your request`, 'warehouse', String(b._id));
    return res.json(bkOut(b));
  }
  if (body.action !== 'approve') throw bad('Choose approve or reject');
  const w = await Warehouse.findById(b.warehouse);
  if (!w) throw bad('Warehouse not found', 404);
  const free = capFor(w, b.storageType) - await usedFor(w, b.storageType, b.startDate, b.endDate, b._id);
  if (b.quantityTons > free + 1e-9) throw bad('Not enough free ' + b.storageType + ' for those dates (' + Math.max(0, Math.round(free * 100) / 100) + ' t free)');
  b.status = 'approved';
  b.ownerNote = text(body.note, 200);
  push(b, 'approved', b.ownerNote);
  await b.save();
  await notify(b.farmer, 'Storage approved', `${b.warehouseName} approved ${b.quantityTons} t. Total Rs ${b.total}`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

// crop arrived and was weighed in
const updateStorageBookingsStored = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (b.status !== 'approved') throw bad('Only an approved booking can be marked as stored');
  const tons = num((req.body || {}).tons, b.quantityTons);
  if (tons <= 0 || tons > b.quantityTons * 1.1) throw bad('Enter the weighed quantity in tons');
  b.currentTons = tons;
  b.status = 'stored';
  b.startDate = new Date();
  b.endDate = new Date(Date.now() + b.days * DAY);
  push(b, 'stored', tons + ' t received');
  await b.save();
  await notify(b.farmer, 'Crop received', `${tons} t of ${b.crop} is now stored in ${b.warehouseName}`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

// partial or full release
const updateStorageBookingsRelease = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (b.status !== 'stored') throw bad('Nothing is stored for this booking');
  const tons = num((req.body || {}).tons, b.currentTons);
  if (tons <= 0 || tons > b.currentTons + 0.0001) throw bad('Enter a quantity up to ' + b.currentTons + ' t');
  b.currentTons = Math.round((b.currentTons - tons) * 1000) / 1000;
  if (b.currentTons <= 0.0001) {
    b.currentTons = 0;
    b.status = 'released';
    push(b, 'released', 'All stock released');
  } else push(b, 'stored', tons + ' t released, ' + b.currentTons + ' t left');
  await b.save();
  await notify(b.farmer, 'Stock released', `${tons} t of ${b.crop} released from ${b.warehouseName}`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

// temperature / humidity readings the farmer can monitor
const postStorageBookingsReadings = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (b.status !== 'stored') throw bad('Readings can be added while stock is stored');
  const x = req.body || {};
  const row = { at: new Date(), temperature: x.temperature === undefined || x.temperature === '' ? undefined : num(x.temperature), humidity: x.humidity === undefined || x.humidity === '' ? undefined : num(x.humidity), note: text(x.note, 160) };
  if (row.temperature === undefined && row.humidity === undefined && !row.note) throw bad('Enter a temperature, humidity or note');
  // out of the safe range for this crop? warn the farmer and the owner straight away
  row.alert = checkReading(row, safeRange(b.crop, b.storageType));
  b.readings.push(row);
  if (b.readings.length > 60) b.readings = b.readings.slice(-60);
  await b.save();
  if (row.alert) {
    notify(b.farmer, `Check your ${b.crop} in ${b.warehouseName}`, row.alert + '. The warehouse has been told.', 'storage', String(b._id));
    notify(b.owner, `Reading out of range: ${b.crop} #${b.number}`, row.alert + '. Please fix it and add a new reading.', 'storage', String(b._id));
  }
  res.status(201).json(bkOut(b));
});

// loading / unloading jobs with labour
const postStorageBookingsTasks = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  if (!['approved', 'stored'].includes(b.status)) throw bad('Approve the booking first');
  const x = req.body || {};
  const kind = x.kind === 'unloading' ? 'unloading' : 'loading';
  const ids = Array.isArray(x.labourIds) ? x.labourIds : [];
  const workers = ids.length ? await Labour.find({ _id: { $in: ids }, owner: req.me.id }) : [];
  if (!workers.length) throw bad('Choose at least one worker');
  const when = new Date(x.scheduledAt);
  if (isNaN(when.getTime())) throw bad('Pick the date and time');
  const charge = x.charge !== undefined && x.charge !== '' ? money(x.charge) : workers.reduce((a, w) => a + w.dailyWage, 0);
  b.tasks.push({ kind, labour: workers.map(w => String(w._id)), labourNames: workers.map(w => w.name), scheduledAt: when, charge, status: 'scheduled' });
  recalc(b);
  await b.save();
  await notify(b.farmer, 'Handling scheduled', `${kind} of ${b.crop} is scheduled. Handling charge Rs ${charge}`, 'warehouse', String(b._id));
  res.status(201).json(bkOut(b));
});

const updateStorageBookingsTasksById = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  const t = b.tasks.id(req.params.taskId);
  if (!t) throw bad('Task not found', 404);
  t.status = 'done';
  t.doneAt = new Date();
  await b.save();
  res.json(bkOut(b));
});

const getWarehouseOwnerPayments = h(async (req, res) => {
  const list = await StorageBooking.find({ owner: req.me.id, status: { $in: ['approved', 'stored', 'released'] } }).sort({ updatedAt: -1 });
  const received = list.reduce((a, b) => a + b.paidAmount, 0);
  const due = list.reduce((a, b) => a + Math.max(0, b.total - b.paidAmount), 0);
  res.json({ received, due, items: list.map(bkOut) });
});

const postStorageBookingsMarkPaid = h(async (req, res) => {
  const b = await StorageBooking.findOne({ _id: req.params.id, owner: req.me.id });
  if (!b) throw bad('Booking not found', 404);
  const balance = b.total - b.paidAmount;
  if (balance <= 0) throw bad('Nothing left to collect');
  const amount = Math.min(balance, money((req.body || {}).amount) || balance);
  b.payments.push({ amount, method: 'Cash', at: new Date(), note: 'Received by owner' });
  b.paidAmount += amount;
  await b.save();
  await notify(b.farmer, 'Payment confirmed', `Rs ${amount} received by ${b.warehouseName}`, 'warehouse', String(b._id));
  res.json(bkOut(b));
});

// ================================================================ STORAGE RECEIPT (farmer / owner)
// A warehouse receipt with a QR code; anyone can scan it to check it is genuine.
function receiptCode(sb) {
  const crypto = require('crypto');
  return crypto.createHmac('sha256', process.env.JWT_SECRET || 'agrisphere')
    .update(`${sb._id}|${sb.number}|${sb.farmer}`).digest('hex').slice(0, 12).toUpperCase();
}

const getStorageReceipt = h(async (req, res) => {
  const sb = await StorageBooking.findById(req.params.id);
  if (!sb || (sb.farmer !== req.me.id && sb.owner !== req.me.id)) throw bad('Storage booking not found', 404);
  if (!['stored', 'released'].includes(sb.status)) throw bad('The receipt is ready once the crop is stored');
  const code = receiptCode(sb);
  const w = await Warehouse.findById(sb.warehouse);
  const base = `${req.protocol}://${req.get('host')}`;
  res.json({
    receiptNo: `WR-${String(sb.number).padStart(5, '0')}`,
    code,
    verifyUrl: `${base}/api/agri/receipts/storage/${sb._id}/${code}`,
    warehouseAddress: w ? `${w.address || ''} ${w.city || ''}`.trim() : sb.city,
    ownerPhone: w ? w.ownerPhone : ''
  });
});

// public page opened by scanning the QR code
const getStorageReceiptCheck = h(async (req, res) => {
  const esc2 = (t) => String(t == null ? '' : t).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
  let sb;
  try { sb = await StorageBooking.findById(req.params.id); } catch (_) { sb = null; }
  const ok = !!sb && receiptCode(sb) === String(req.params.code || '').toUpperCase();
  const state = !ok ? ['#DC2626', 'Not a genuine AgriSphere receipt']
    : sb.status === 'stored' ? ['#16A34A', 'Genuine — crop is in the warehouse']
      : sb.status === 'released' ? ['#D97706', 'Genuine — crop has been released']
        : ['#DC2626', 'Receipt is no longer valid'];
  const rows = ok ? [
    ['Receipt', `WR-${String(sb.number).padStart(5, '0')}`], ['Farmer', sb.farmerName], ['Warehouse', `${sb.warehouseName}, ${sb.city || ''}`],
    ['Crop', sb.crop], ['Storage type', sb.storageType], ['In store now', `${sb.currentTons} t`],
    ['From', new Date(sb.startDate).toDateString()], ['Until', new Date(sb.endDate).toDateString()]
  ] : [];
  res.set('Content-Type', 'text/html; charset=utf-8').send(`<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>AgriSphere receipt check</title></head>
<body style="font-family:system-ui,sans-serif;max-width:480px;margin:24px auto;padding:0 16px">
<h2 style="color:#16803C;margin:0">AgriSphere</h2><p style="color:#666;margin:4px 0 16px">Warehouse receipt check</p>
<div style="background:${state[0]};color:#fff;padding:14px;border-radius:12px;font-weight:700">${esc2(state[1])}</div>
<table style="width:100%;margin-top:14px;border-collapse:collapse">${rows.map(([k, v]) => `<tr><td style="color:#666;padding:6px 0">${esc2(k)}</td><td style="text-align:right;font-weight:600">${esc2(v)}</td></tr>`).join('')}</table>
</body></html>`);
});

// ================================================================ SELL FROM STORAGE (farmer)
// List stored crop on the marketplace; the pickup point is the warehouse.
const postStorageSell = h(async (req, res) => {
  const sb = await StorageBooking.findById(req.params.id);
  if (!sb || sb.farmer !== req.me.id) throw bad('Storage booking not found', 404);
  if (sb.status !== 'stored') throw bad('Only crop that is in the warehouse can be sold from storage');
  const w = await Warehouse.findById(sb.warehouse);
  const b = req.body || {};
  const kg = num(b.quantityKg);
  const listed = await Listing.aggregate([
    { $match: { 'fromStorage.bookingId': String(sb._id), status: 'active' } },
    { $group: { _id: null, kg: { $sum: '$quantityKg' } } }
  ]);
  const left = Math.round(sb.currentTons * 1000 - (listed.length ? listed[0].kg : 0));
  if (kg <= 0) throw bad('Enter how many kg to sell');
  if (kg > left) throw bad(`Only ${left} kg of your stored crop is not listed yet`);
  const l = await createListing({ ...req.me, role: 'farmer' }, {
    title: b.title || sb.crop,
    category: b.category || 'Grains',
    grade: b.grade,
    pricePerKg: b.pricePerKg,
    quantityKg: kg,
    phone: b.phone || sb.farmerPhone,
    location: (w && w.city) || sb.city,
    address: w ? `${w.name}, ${w.address || w.city}` : sb.warehouseName,
    lat: w && w.lat, lng: w && w.lng,
    photos: b.photos,
    description: (b.description ? b.description + '\n' : '') + `Stored at ${sb.warehouseName} (${sb.storageType}). Collect from the warehouse.`
  });
  l.fromStorage = { bookingId: String(sb._id), warehouseName: sb.warehouseName };
  await l.save();
  if (sb.owner) notify(sb.owner, 'Stored crop listed for sale', `${req.me.name} listed ${kg} kg of ${sb.crop} from storage #${sb.number}. Buyers may come to collect it.`, 'storage', String(sb._id));
  res.status(201).json(out(l));
});

// last 30 days: how full the owner's warehouses were each day (percent of total capacity)
const getWarehouseOwnerUsage = h(async (req, res) => {
  const DAYMS = 864e5;
  const end = new Date(); end.setHours(0, 0, 0, 0); end.setTime(end.getTime() + DAYMS);
  const start = new Date(end.getTime() - 30 * DAYMS);
  const dayList = [...Array(30)].map((_, i) => new Date(start.getTime() + i * DAYMS));
  const whs = await Warehouse.find({ owner: req.me.id }, { name: 1, capacityTons: 1 });
  const cap = whs.reduce((a, w) => a + (w.capacityTons || 0), 0);
  const rows = await StorageBooking.find({ owner: req.me.id, status: { $in: ['approved', 'stored', 'released'] }, startDate: { $lt: end }, endDate: { $gt: start } },
    { warehouse: 1, status: 1, quantityTons: 1, currentTons: 1, startDate: 1, endDate: 1 });
  const tonsOn = (list, d) => list.filter(r => r.startDate < new Date(d.getTime() + DAYMS) && r.endDate > d)
    .reduce((a, r) => a + (r.status === 'stored' ? r.currentTons : r.quantityTons), 0);
  const perDay = dayList.map(d => ({ date: d.toISOString().slice(0, 10), percent: cap ? Math.min(100, Math.round((tonsOn(rows, d) / cap) * 100)) : 0 }));
  const items = whs.map(w => {
    const mine = rows.filter(r => String(r.warehouse) === String(w._id));
    const avg = dayList.reduce((a, d) => a + (w.capacityTons ? tonsOn(mine, d) / w.capacityTons : 0), 0) / 30;
    return { id: String(w._id), name: w.name, averagePercent: Math.min(100, Math.round(avg * 100)) };
  });
  const avg = Math.round(perDay.reduce((a, x) => a + x.percent, 0) / 30);
  res.json({ days: 30, warehouses: items, perDay, averagePercent: avg });
});

module.exports = {
  getWarehouseOwnerUsage,
  getStorageReceipt,
  getStorageReceiptCheck,
  postStorageSell,
  getWarehouseCalendar,
  getWarehousesOptions,
  getWarehouses,
  getWarehousesById,
  postWarehousesRequest,
  getStorageBookingsMine,
  getStorageBookingsById,
  updateStorageBookingsCancel,
  postStorageBookingsPay,
  updateStorageBookingsPaymentsById,
  postStorageBookingsRate,
  getWarehouseOwnerDashboard,
  getWarehouseOwnerWarehouses,
  createWarehouseOwnerWarehouses,
  updateWarehouseOwnerWarehousesById,
  removeWarehouseOwnerWarehousesById,
  getWarehouseOwnerLabour,
  createWarehouseOwnerLabour,
  updateWarehouseOwnerLabourById,
  removeWarehouseOwnerLabourById,
  getWarehouseOwnerBookings,
  updateStorageBookingsRespond,
  updateStorageBookingsStored,
  updateStorageBookingsRelease,
  postStorageBookingsReadings,
  postStorageBookingsTasks,
  updateStorageBookingsTasksById,
  getWarehouseOwnerPayments,
  postStorageBookingsMarkPaid,
  loggedIn,
  owner
};
