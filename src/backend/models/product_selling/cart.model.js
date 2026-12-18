// CartItem model — DATA ACCESS LAYER (module: product_selling). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

const CartItem = model('AgriCartItem', new S({
  owner: { type: String, index: true },
  listing: { type: S.Types.ObjectId, ref: 'AgriListing' },
  qtyKg: { type: Number, default: 10 },
  // stock taken off the listing for this buyer, released when holdUntil passes (config/holds.js)
  heldKg: { type: Number, default: 0 },
  holdUntil: { type: Date, index: true }
}, { timestamps: true }));

module.exports = { CartItem };
