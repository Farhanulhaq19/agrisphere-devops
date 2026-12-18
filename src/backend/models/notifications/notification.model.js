// Notification model — DATA ACCESS LAYER (module: notifications). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

const Notification = model('AgriNotification', new S({
  user: { type: String, index: true },
  title: String,
  body: String,
  type: String,
  ref: String,
  read: { type: Boolean, default: false }
}, { timestamps: true }));

module.exports = { Notification };
