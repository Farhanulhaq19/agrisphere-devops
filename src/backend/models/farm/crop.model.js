// Crop model — DATA ACCESS LAYER (module: farm). Maps to a MongoDB collection.
const mongoose = require('mongoose');
const S = mongoose.Schema;

function model(name, schema) {
  return mongoose.models[name] || mongoose.model(name, schema);
}

const Crop = model('AgriCrop', new S({
  owner: { type: String, default: 'demo', index: true },
  name: { type: String, required: true },
  variety: String,
  field: String,
  areaAcres: Number,
  sowingDate: Date,
  expectedHarvest: String,
  durationDays: { type: Number, default: 110 },
  status: { type: String, default: 'Growing' },
  progress: { type: Number, default: 0 },
  health: { type: Number, default: 90 },
  estYieldKg: { type: Number, default: 0 },
  location: { type: String, default: 'Harpur' },
  photos: [String],
  lat: Number,
  lng: Number,
  tasks: [{
    title: String,
    when: String,
    field: String,
    type: { type: String },
    due: Date,
    stage: String,
    done: { type: Boolean, default: false }
  }]
}, { timestamps: true }));

module.exports = { Crop };
