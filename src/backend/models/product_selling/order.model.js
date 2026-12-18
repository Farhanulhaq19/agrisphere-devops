// Order model — DATA ACCESS LAYER (module: product_selling). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

// One order per seller
const Order = model('AgriOrder', new S({
  number: Number,
  owner: { type: String, index: true },
  buyerName: String,
  seller: { type: String, index: true },
  sellerName: String,
  sellerRole: String,
  items: [{
    listing: S.Types.ObjectId,
    title: String,
    sellerId: String,
    sellerName: String,
    qtyKg: Number,
    pricePerKg: Number
  }],
  subtotal: Number,
  delivery: Number,
  total: Number,
  payment: { type: String, default: 'Cash' },
  // cod_pending | awaiting_proof | under_review | paid | rejected
  paymentStatus: { type: String, default: 'cod_pending' },
  paymentProof: String,
  paymentRef: String,
  paymentNote: String,
  checkoutId: { type: String, index: true },
  receiverName: String,
  phone: String,
  sellerPhone: String,
  city: String,
  deliveryType: { type: String, default: 'standard' },
  note: String,
  reviewed: { type: Boolean, default: false },
  myRating: Number,
  address: String,
  status: { type: String, default: 'placed' },
  history: [{ status: String, at: Date }],
  courier: { name: String, vehicle: String },
  eta: String
}, { timestamps: true }));

module.exports = { Order };
