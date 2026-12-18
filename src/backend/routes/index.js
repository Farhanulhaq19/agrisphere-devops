// API entry point — SERVICE LAYER. Checks who is calling, then hands each request
// to the routes of its module (routes/<module>/*.routes.js -> controllers -> models).
const express = require('express');
const { identify } = require('../middleware/auth.middleware');
const { seed } = require('../utils/seed');
const { seedFleet } = require('../utils/seedFleet');
const { withLock } = require('../utils/lock');

const router = express.Router();
router.use(express.json());

router.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', process.env.CORS_ORIGIN || '*');
  res.header('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  res.header('Access-Control-Allow-Methods', 'GET,POST,PUT,PATCH,DELETE,OPTIONS');
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});

// Who is calling? (token -> user from your users collection)
router.use(async (req, res, next) => {
  try { req.me = await identify(req); } catch (e) { req.me = { invalid: true }; }
  if (req.me.invalid) return res.status(401).json({ message: 'Session expired. Please log in again.' });
  next();
});

// demo data on first request (set SEED_DEMO_DATA=false in production)
let seeded = false;
router.use(async (req, res, next) => {
  if (!seeded && process.env.SEED_DEMO_DATA !== 'false') {
    seeded = true;
    // the lock stops two API pods from inserting the demo data at the same moment
    try { await withLock('demo-seed', async () => { await seed(); await seedFleet(); }); console.log('AgriSphere demo data ready'); }
    catch (e) { seeded = false; console.error('Seed failed:', e.message); }
  }
  next();
});

// Role modules (same order as before: some paths overlap, the first match wins)
// NFR-02: after any successful change to machines, warehouses, products, stock or bookings,
// tell every open app so browse / detail screens refresh within about a second.
const LIVE = [
  [/^\/(machinery-owner\/machines|machinery\/|machinery-bookings\/)/, 'machinery'],
  [/^\/(warehouse-owner\/warehouses|warehouses\/|storage-bookings\/)/, 'warehouse'],
  [/^\/(listings|supplier\/products|orders|cart)/, 'listing']
];
router.use((req, res, next) => {
  if (req.method === 'GET') return next();
  res.on('finish', () => {
    if (res.statusCode >= 400) return;
    const hit = LIVE.find(([re]) => re.test(req.path));
    if (hit) require('../services/realtime.service').broadcast('catalog:changed', { kind: hit[1], at: Date.now() });
  });
  next();
});

router.use(require('./auth/profile.routes'));
router.use(require('./farm/farmer.routes'));
router.use(require('./product_selling/marketplace.routes'));
router.use(require('./product_selling/offers.routes'));
router.use(require('./product_selling/orders.routes'));
router.use(require('./product_selling/priceAlert.routes'));
router.use(require('./agri_inputs/expert.routes'));
router.use(require('./agri_inputs/supplier.routes'));
router.use(require('./agri_inputs/expertService.routes'));
router.use(require('./admin/admin.routes'));
router.use(require('./machinery/machinery.routes'));
router.use(require('./warehouse/warehouse.routes'));
router.use(require('./shared/uploads.routes'));
router.use(require('./notifications/social.routes'));
router.use(require('./ai/ai.routes'));

module.exports = router;
