// Database connection — DATA LAYER (AgriSphere database on MongoDB).
// Keeps trying to reach MongoDB instead of exiting (e.g. if the MongoDB service starts after the API),
// then calls onReady() once, when the database is up (server.js starts its background jobs there).
const mongoose = require('mongoose');

function connectDatabase(onReady) {
  let ready = false;
  async function connect(attempt = 1) {
    try {
      await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 8000 });
      console.log('MongoDB connected');
      require('../utils/indexes').ensureIndexes().catch((e) => console.warn('Index setup failed:', e.message));
      if (!ready) {
        ready = true;
        onReady();
      }
    } catch (e) {
      const wait = Math.min(30, attempt * 5);
      console.error(`MongoDB connection failed (${e.message}). Retrying in ${wait}s...`);
      setTimeout(() => { connect(attempt + 1).catch((err) => console.error(err.message)); }, wait * 1000);
    }
  }
  mongoose.connection.on('disconnected', () => console.warn('MongoDB disconnected - mongoose will reconnect automatically'));
  connect().catch((e) => console.error('Start-up failed:', e.message));
}

module.exports = { connectDatabase };
