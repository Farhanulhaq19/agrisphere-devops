// Admin routes — SERVICE LAYER (REST API), module: admin.
// Only maps URLs to controller functions; all logic lives in controllers/admin/admin.controller.js.
const express = require('express');
const c = require('../../controllers/admin/admin.controller');
const { only } = c; // middleware (who may call)

const router = express.Router();

router.get('/admin/overview', only, c.getAdminOverview);
router.get('/admin/stats', only, c.getAdminStats);
router.get('/admin/payments', only, c.getAdminPayments);
router.get('/admin/users', only, c.getAdminUsers);
router.patch('/admin/verify/:userId', only, c.updateAdminVerifyById);
router.get('/admin/listings', only, c.getAdminListings);
router.patch('/admin/listings/:id', only, c.updateAdminListingsById);
router.get('/admin/logs', only, c.getAdminLogs);

module.exports = router;
