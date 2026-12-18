// Expert service model — DATA ACCESS LAYER (module: agri_inputs). Maps to MongoDB collections.
// FR-42: a Fertilizer Supplier adds expert services (e.g. soil testing, crop visit)
// and accepts or rejects a farmer's request for one (FR-45).
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

const ExpertService = model('AgriExpertService', new S({
  supplier: { type: String, index: true },
  supplierName: String,
  supplierPhone: String,
  title: String,
  description: String,
  fee: { type: Number, default: 0 },
  crops: { type: [String], default: [] },
  city: String,
  active: { type: Boolean, default: true }
}, { timestamps: true }));

const ExpertRequest = model('AgriExpertRequest', new S({
  service: { type: S.Types.ObjectId, ref: 'AgriExpertService' },
  serviceTitle: String,
  supplier: { type: String, index: true },
  supplierName: String,
  farmer: { type: String, index: true },
  farmerName: String,
  farmerPhone: String,
  crop: String,
  message: String,
  preferredDate: Date,
  status: { type: String, enum: ['requested', 'accepted', 'rejected', 'completed', 'cancelled'], default: 'requested' },
  note: String
}, { timestamps: true }));

module.exports = { ExpertService, ExpertRequest };
