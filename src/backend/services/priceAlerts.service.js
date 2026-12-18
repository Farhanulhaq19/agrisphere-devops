// Price alerts (module: product_selling): every few minutes, compare the market price of each
// watched crop with the farmer's target and notify once when it is reached.
const { Listing } = require('../models/product_selling/listing.model');
const { PriceAlert } = require('../models/product_selling/priceAlert.model');
const { notify } = require('./notification.service');
const { cropFor: cropOf } = require('../utils/crops');

// market price (Rs/kg): average asking price of produce listed in the last 30 days, else the usual rate
async function marketPrice(crop) {
  const c = cropOf(crop);
  const words = c ? c.words : [String(crop).toLowerCase()];
  const since = new Date(Date.now() - 30 * 864e5);
  const list = await Listing.find({ kind: 'produce', createdAt: { $gte: since } }, { title: 1, pricePerKg: 1 });
  const mine = list.filter(l => words.some(w => l.title.toLowerCase().includes(w)));
  if (mine.length) return Math.round(mine.reduce((a, l) => a + l.pricePerKg, 0) / mine.length);
  return c ? c.price : 0;
}

async function checkPriceAlerts() {
  const alerts = await PriceAlert.find({ active: true }).limit(500);
  const cache = {};
  for (const a of alerts) {
    const key = a.crop.toLowerCase();
    if (cache[key] === undefined) cache[key] = await marketPrice(a.crop);
    const p = cache[key];
    a.lastPrice = p;
    if (p >= a.targetPrice) {
      a.active = false;
      a.triggeredAt = new Date();
      notify(a.owner, `${a.crop} is now Rs ${p}/kg`,
        `Your target was Rs ${a.targetPrice}/kg.${a.storageBooking ? ' You can sell your stored crop from My storage in one tap.' : ' A good time to sell.'}`,
        'price_alert', a.storageBooking || '');
    }
    await a.save();
  }
}

let timer = null;
function startPriceAlerts(everySec = Number(process.env.PRICE_ALERT_EVERY_SEC) || 300) {
  if (timer) return;
  timer = setInterval(() => checkPriceAlerts().catch(() => {}), everySec * 1000);
  timer.unref();
}

module.exports = { marketPrice, checkPriceAlerts, startPriceAlerts };
