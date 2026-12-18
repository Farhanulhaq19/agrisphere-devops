// Orders routes — SERVICE LAYER (REST API), module: product_selling.
// Only maps URLs to controller functions; all logic lives in controllers/product_selling/orders.controller.js.
const express = require('express');
const c = require('../../controllers/product_selling/orders.controller');

const router = express.Router();

router.get('/cart', c.getCart);
router.get('/cart/count', c.getCartCount);
router.post('/cart', c.createCart);
router.patch('/cart/:id', c.updateCartById);
router.delete('/cart/:id', c.removeCartById);
router.get('/orders', c.getOrders);
router.get('/orders/sales', c.getOrdersSales);
router.get('/orders/:id', c.getOrdersById);
router.get('/payment-info', c.getPaymentInfo);
router.post('/orders/:id/payment-proof', c.postOrdersPaymentProof);
router.patch('/orders/:id/payment', c.updateOrdersPayment);
router.post('/orders', c.createOrders);
router.patch('/orders/:id/status', c.updateOrdersStatus);
router.post('/orders/:id/review', c.postOrdersReview);
router.post('/orders/:id/cancel', c.postOrdersCancel);

module.exports = router;
