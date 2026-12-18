// Listing model — DATA ACCESS LAYER (module: product_selling). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

// Produce from farmers (kind: produce) and farm inputs from suppliers (kind: input)
const Listing = model('AgriListing', new S({
  seller: { type: String, default: 'demo', index: true },
  sellerName: String,
  sellerRole: { type: String, default: 'farmer' },
  kind: { type: String, default: 'produce' },
  location: String,
  sellerPhone: String,
  lat: Number,
  lng: Number,
  address: String,
  photos: [String],
  title: { type: String, required: true },
  category: { type: String, default: 'Grains' },
  crops: { type: [String], default: [] }, // FR-43: crops this input is suitable for
  brand: String,
  unit: { type: String, default: 'kg' },
  grade: { type: String, default: 'Grade A' },
  pricePerKg: { type: Number, required: true },
  quantityKg: { type: Number, required: true },
  availableUntil: Date,
  description: String,
  status: { type: String, default: 'active' },
  rating: { type: Number, default: 4.5 },
  reviews: { type: Number, default: 0 },
  sales: { type: Number, default: 0 },
  verified: { type: Boolean, default: false },
  // sold straight from a warehouse: the buyer collects it there
  fromStorage: { bookingId: String, warehouseName: String },
  // inputs: batch number and expiry date printed on the pack
  batchNo: String,
  expiryDate: Date
}, { timestamps: true }));

module.exports = { Listing };
