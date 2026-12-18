// Offers routes — SERVICE LAYER (REST API), module: product_selling.
// Only maps URLs to controller functions; all logic lives in controllers/product_selling/offers.controller.js.
const express = require('express');
const c = require('../../controllers/product_selling/offers.controller');
const { loggedIn } = c; // middleware (who may call)

const router = express.Router();

router.post('/listings/:id/offers', loggedIn, c.createListingsOffers);
router.get('/offers', loggedIn, c.getOffers);
router.get('/offers/:id', loggedIn, c.getOffersById);
router.patch('/offers/:id/respond', loggedIn, c.updateOffersRespond);
router.patch('/offers/:id/cancel', loggedIn, c.updateOffersCancel);

module.exports = router;
