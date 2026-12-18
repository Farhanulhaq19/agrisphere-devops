// Expert service routes — SERVICE LAYER (REST API), module: agri_inputs.
// Only maps URLs to controller functions; all logic lives in controllers/agri_inputs/expertService.controller.js.
const express = require('express');
const c = require('../../controllers/agri_inputs/expertService.controller');
const { only, loggedIn } = c; // middleware (who may call)

const router = express.Router();

// supplier (FR-42)
router.get('/supplier/services', only, c.getSupplierServices);
router.post('/supplier/services', only, c.createSupplierServices);
router.delete('/supplier/services/:id', only, c.removeSupplierServicesById);
router.get('/supplier/service-requests', only, c.getSupplierServiceRequests);
router.patch('/expert-requests/:id/respond', only, c.updateExpertRequestsRespond);

// farmer and other users (FR-45, FR-47)
router.get('/expert-services', loggedIn, c.getExpertServices);
router.post('/expert-services/:id/request', loggedIn, c.postExpertServicesRequest);
router.get('/expert-requests/mine', loggedIn, c.getExpertRequestsMine);
router.patch('/expert-requests/:id', loggedIn, c.updateExpertRequestsById);
router.patch('/expert-requests/:id/cancel', loggedIn, c.updateExpertRequestsCancel);

module.exports = router;
