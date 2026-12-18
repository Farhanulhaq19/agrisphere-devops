// Query model — DATA ACCESS LAYER (module: agri_inputs). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

const Query = model('AgriQuery', new S({
  owner: { type: String, index: true },
  ownerName: String,
  category: String,
  subject: String,
  details: String,
  status: { type: String, default: 'open' },
  answer: String,
  expert: String,
  expertName: String,
  answeredAt: Date
}, { timestamps: true }));

module.exports = { Query };
