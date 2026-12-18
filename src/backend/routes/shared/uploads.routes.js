// Uploads routes — SERVICE LAYER (REST API), module: shared.
// Only maps URLs to controller functions; all logic lives in controllers/shared/uploads.controller.js.
const express = require('express');
const c = require('../../controllers/shared/uploads.controller');

const router = express.Router();

router.post('/uploads', c.createUploads);
router.get('/receipt', c.getReceipt);
router.get('/payment-account', c.getPaymentAccount);

module.exports = router;
