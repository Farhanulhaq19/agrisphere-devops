// Price alert routes — SERVICE LAYER (REST API), module: product_selling.
const express = require('express');
const c = require('../../controllers/product_selling/priceAlert.controller');

const router = express.Router();

router.get('/price-alerts', c.getPriceAlerts);
router.get('/market-price', c.getMarketPrice);
router.post('/price-alerts', c.createPriceAlert);
router.delete('/price-alerts/:id', c.removePriceAlert);

module.exports = router;
