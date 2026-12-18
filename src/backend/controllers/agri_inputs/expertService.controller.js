// Expert service controller — BUSINESS LOGIC LAYER (module: agri_inputs).
// Each function handles one API endpoint declared in routes/agri_inputs/expertService.routes.js.
// FR-42: supplier adds expert services and accepts / rejects requests.
// FR-45: farmer requests an expert.  FR-47: farmer views, edits and cancels the request.
const { ExpertService, ExpertRequest } = require('../../models/agri_inputs/expertService.model');
const { h, bad, out } = require('../../utils/http');
const { requireRole, loggedIn, notify } = require('../../middleware/auth.middleware');
const { PK_MOBILE, cleanPhone } = require('../../utils/phone');

const only = requireRole('supplier');
const text = (v, n) => String(v || '').trim().slice(0, n);
const crops = (v) => [...new Set((Array.isArray(v) ? v : String(v || '').split(',')).map(x => text(x, 30)).filter(Boolean))].slice(0, 12);

// ---------------------------------------------------------------- supplier: services
const getSupplierServices = h(async (req, res) => {
  const list = await ExpertService.find({ supplier: req.me.id, active: true }).sort({ createdAt: -1 });
  res.json({ items: list.map(out) });
});

const createSupplierServices = h(async (req, res) => {
  const b = req.body || {};
  const title = text(b.title, 80);
  if (title.length < 3) throw bad('Enter the service name, e.g. Soil testing');
  const fee = Number(b.fee);
  if (!(fee >= 0) || fee > 1000000) throw bad('Enter the fee in rupees (0 if free)');
  const row = await ExpertService.create({
    supplier: req.me.id, supplierName: req.me.name, supplierPhone: req.me.phone || '',
    title, description: text(b.description, 400), fee: Math.round(fee), crops: crops(b.crops), city: text(b.city, 40)
  });
  res.status(201).json(out(row));
});

const removeSupplierServicesById = h(async (req, res) => {
  const row = await ExpertService.findOne({ _id: req.params.id, supplier: req.me.id });
  if (!row) throw bad('Service not found', 404);
  row.active = false;
  await row.save();
  res.json({ ok: true });
});

// ---------------------------------------------------------------- supplier: requests
const getSupplierServiceRequests = h(async (req, res) => {
  const list = await ExpertRequest.find({ supplier: req.me.id }).sort({ createdAt: -1 }).limit(100);
  res.json({ items: list.map(out) });
});

const updateExpertRequestsRespond = h(async (req, res) => {
  const r = await ExpertRequest.findOne({ _id: req.params.id, supplier: req.me.id });
  if (!r) throw bad('Request not found', 404);
  const action = String((req.body || {}).action || '');
  if (action === 'complete') {
    if (r.status !== 'accepted') throw bad('Only an accepted request can be completed');
    r.status = 'completed';
  } else {
    if (r.status !== 'requested') throw bad('This request was already answered');
    if (!['accept', 'reject'].includes(action)) throw bad('Choose accept or reject');
    r.status = action === 'accept' ? 'accepted' : 'rejected';
  }
  r.note = text((req.body || {}).note, 200) || r.note;
  await r.save();
  const word = { accepted: 'accepted', rejected: 'rejected', completed: 'completed' }[r.status];
  await notify(r.farmer, 'Expert request ' + word, r.supplierName + ' ' + word + ' your request for ' + r.serviceTitle, 'expert', String(r._id));
  res.json(out(r));
});

// ---------------------------------------------------------------- farmer
const getExpertServices = h(async (req, res) => {
  const f = { active: true };
  if (req.query.crop && req.query.crop !== 'All crops') f.crops = new RegExp('^' + String(req.query.crop).replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '$', 'i');
  const list = await ExpertService.find(f).sort({ createdAt: -1 }).limit(100);
  res.json({ items: list.map(out) });
});

const postExpertServicesRequest = h(async (req, res) => {
  const s = await ExpertService.findOne({ _id: req.params.id, active: true });
  if (!s) throw bad('Service not found', 404);
  if (s.supplier === req.me.id) throw bad('This is your own service');
  const b = req.body || {};
  const crop = text(b.crop, 40);
  if (!crop) throw bad('Enter your crop');
  const message = text(b.message, 400);
  if (message.length < 10) throw bad('Describe what you need (at least 10 characters)');
  const phone = cleanPhone(b.phone || req.me.phone);
  if (!PK_MOBILE.test(phone)) throw bad('Enter a valid mobile number, e.g. 03001234567');
  const date = b.preferredDate ? new Date(b.preferredDate) : null;
  if (date && (isNaN(date.getTime()) || date < new Date(Date.now() - 864e5))) throw bad('Pick a date from today onwards');
  const r = await ExpertRequest.create({
    service: s._id, serviceTitle: s.title, supplier: s.supplier, supplierName: s.supplierName,
    farmer: req.me.id, farmerName: req.me.name, farmerPhone: phone, crop, message, preferredDate: date || undefined
  });
  await notify(s.supplier, 'New expert request', req.me.name + ' requested ' + s.title + ' for ' + crop, 'expert', String(r._id));
  res.status(201).json(out(r));
});

const getExpertRequestsMine = h(async (req, res) => {
  const list = await ExpertRequest.find({ farmer: req.me.id }).sort({ createdAt: -1 }).limit(100);
  res.json({ items: list.map(out) });
});

// FR-47: the farmer edits a request while it is still waiting
const updateExpertRequestsById = h(async (req, res) => {
  const r = await ExpertRequest.findOne({ _id: req.params.id, farmer: req.me.id });
  if (!r) throw bad('Request not found', 404);
  if (r.status !== 'requested') throw bad('You can only edit a request that is still waiting');
  const b = req.body || {};
  if (b.crop !== undefined) { const c = text(b.crop, 40); if (!c) throw bad('Enter your crop'); r.crop = c; }
  if (b.message !== undefined) { const m = text(b.message, 400); if (m.length < 10) throw bad('Describe what you need (at least 10 characters)'); r.message = m; }
  await r.save();
  res.json(out(r));
});

const updateExpertRequestsCancel = h(async (req, res) => {
  const r = await ExpertRequest.findOne({ _id: req.params.id, farmer: req.me.id });
  if (!r) throw bad('Request not found', 404);
  if (!['requested', 'accepted'].includes(r.status)) throw bad('This request can no longer be cancelled');
  r.status = 'cancelled';
  await r.save();
  await notify(r.supplier, 'Expert request cancelled', r.farmerName + ' cancelled the request for ' + r.serviceTitle, 'expert', String(r._id));
  res.json(out(r));
});

module.exports = {
  only, loggedIn,
  getSupplierServices, createSupplierServices, removeSupplierServicesById,
  getSupplierServiceRequests, updateExpertRequestsRespond,
  getExpertServices, postExpertServicesRequest, getExpertRequestsMine, updateExpertRequestsById, updateExpertRequestsCancel
};
