// Marketplace routes — SERVICE LAYER (REST API), module: product_selling.
// Only maps URLs to controller functions; all logic lives in controllers/product_selling/marketplace.controller.js.
const express = require('express');
const c = require('../../controllers/product_selling/marketplace.controller');
const { roleIn } = c; // middleware (who may call)

const router = express.Router();

router.get('/listings', c.getListings);
router.get('/market-home', c.getMarketHome);
router.get('/sellers/:id', c.getSellersById);
router.get('/listings/:id', c.getListingsById);
router.post('/listings', roleIn('farmer', 'buyer', 'supplier'), c.createListings);
router.patch('/listings/:id', roleIn('farmer', 'buyer', 'supplier'), c.updateListingsById);
router.delete('/listings/:id', c.removeListingsById);
router.get('/market-insight', c.getMarketInsight);
router.get('/market-average', c.getMarketAverage);
router.get('/mandi-rates', c.getMandiRates);
router.get('/fertilizer-plan', c.getFertilizerPlan);

module.exports = router;
