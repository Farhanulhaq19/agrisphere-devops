// Supplier routes — SERVICE LAYER (REST API), module: agri_inputs.
// Only maps URLs to controller functions; all logic lives in controllers/agri_inputs/supplier.controller.js.
const express = require('express');
const c = require('../../controllers/agri_inputs/supplier.controller');
const { only } = c; // middleware (who may call)

const router = express.Router();

router.get('/supplier/dashboard', only, c.getSupplierDashboard);
router.get('/supplier/products', only, c.getSupplierProducts);
router.post('/supplier/products', only, c.createSupplierProducts);
router.patch('/supplier/products/:id', only, c.updateSupplierProductsById);
router.delete('/supplier/products/:id', only, c.removeSupplierProductsById);
router.get('/supplier/orders', only, c.getSupplierOrders);

module.exports = router;
