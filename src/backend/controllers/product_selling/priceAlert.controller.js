// Price alert controller — BUSINESS LOGIC LAYER (module: product_selling).
// Endpoints declared in routes/product_selling/priceAlert.routes.js.
const { PriceAlert } = require('../../models/product_selling/priceAlert.model');
const { StorageBooking } = require('../../models/warehouse/warehouse.model');
const { h, bad, out } = require('../../utils/http');
const { marketPrice } = require('../../services/priceAlerts.service');

const getPriceAlerts = h(async (req, res) => {
  const list = await PriceAlert.find({ owner: req.me.id }).sort({ createdAt: -1 }).limit(50);
  const items = [];
  for (const a of list) {
    const x = out(a);
    x.currentPrice = await marketPrice(a.crop);
    items.push(x);
  }
  res.json({ items });
});

// GET /market-price?crop=Potato -> current market price, to suggest a target
const getMarketPrice = h(async (req, res) => {
  const crop = String(req.query.crop || '').trim();
  if (crop.length < 3) throw bad('Enter the crop');
  res.json({ crop, price: await marketPrice(crop) });
});

const createPriceAlert = h(async (req, res) => {
  if (req.me.demo) throw bad('Log in to set a price alert', 401);
  const b = req.body || {};
  const crop = String(b.crop || '').trim().slice(0, 40);
  const target = Number(b.targetPrice);
  if (crop.length < 3) throw bad('Enter the crop');
  if (!Number.isFinite(target) || target <= 0 || target > 100000) throw bad('Enter the price you want (Rs per kg)');
  let storageBooking = '';
  if (b.storageBookingId) {
    const sb = await StorageBooking.findById(b.storageBookingId);
    if (!sb || sb.farmer !== req.me.id) throw bad('Storage booking not found', 404);
    storageBooking = String(sb._id);
  }
  if (await PriceAlert.countDocuments({ owner: req.me.id, active: true }) >= 20) throw bad('You can keep up to 20 alerts');
  const a = await PriceAlert.create({ owner: req.me.id, crop, targetPrice: target, storageBooking, lastPrice: await marketPrice(crop) });
  res.status(201).json(out(a));
});

const removePriceAlert = h(async (req, res) => {
  const a = await PriceAlert.findOneAndDelete({ _id: req.params.id, owner: req.me.id });
  if (!a) throw bad('Alert not found', 404);
  res.json({ ok: true });
});

module.exports = { getPriceAlerts, getMarketPrice, createPriceAlert, removePriceAlert };
