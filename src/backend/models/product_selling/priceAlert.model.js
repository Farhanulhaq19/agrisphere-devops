// Price alert model — DATA ACCESS LAYER (module: product_selling).
// "Tell me when potato is above Rs 60/kg", optionally linked to crop the farmer has in storage.
const mongoose = require('mongoose');
const S = mongoose.Schema;

const PriceAlert = mongoose.models.AgriPriceAlert || mongoose.model('AgriPriceAlert', new S({
  owner: { type: String, index: true },
  crop: { type: String, required: true },
  targetPrice: { type: Number, required: true }, // Rs per kg
  storageBooking: { type: String, default: '' },
  active: { type: Boolean, default: true, index: true },
  lastPrice: { type: Number, default: 0 },
  triggeredAt: Date
}, { timestamps: true }));

module.exports = { PriceAlert };
