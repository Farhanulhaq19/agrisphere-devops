// Profile model — DATA ACCESS LAYER (module: auth). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

// One profile per user, for every role (farmer, buyer, expert, supplier, admin)
const Profile = model('AgriProfile', new S({
  user: { type: String, unique: true, required: true },
  role: String,
  name: String,
  email: String,
  phone: String,
  businessName: String,
  city: String,
  address: String,
  licenseNo: String,
  categories: [String],
  specialization: [String],
  experienceYears: Number,
  bio: String,
  farmLocation: String,
  verified: { type: Boolean, default: false },
  rating: { type: Number, default: 4.5 },
  completed: { type: Number, default: 0 }
}, { timestamps: true }));

module.exports = { Profile };
