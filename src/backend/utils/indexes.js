// Indexes for the queries the app runs most. createIndex is a no-op if the index already exists.
async function ensureIndexes() {
  const { Listing } = require('../models/product_selling/listing.model'); const { Order } = require('../models/product_selling/order.model'); const { CartItem } = require('../models/product_selling/cart.model'); const { Notification } = require('../models/notifications/notification.model'); const { Crop } = require('../models/farm/crop.model');
  const { Machine, MachineBooking } = require('../models/machinery/machinery.model');
  const { Warehouse, StorageBooking } = require('../models/warehouse/warehouse.model');
  const jobs = [
    [Listing, { status: 1, quantityKg: 1, createdAt: -1 }],
    [Listing, { category: 1, createdAt: -1 }],
    [Listing, { seller: 1 }],
    [Listing, { kind: 1, rating: -1 }],
    [Order, { owner: 1, createdAt: -1 }],
    [Order, { 'items.sellerId': 1, createdAt: -1 }],
    [Order, { checkoutId: 1 }],
    [Order, { paymentStatus: 1 }],
    [CartItem, { owner: 1 }],
    [Notification, { user: 1, read: 1, createdAt: -1 }],
    [Crop, { owner: 1 }],
    [Machine, { status: 1, category: 1 }],
    [MachineBooking, { machine: 1, status: 1, startAt: 1 }],
    [MachineBooking, { farmer: 1, createdAt: -1 }],
    [Warehouse, { status: 1, city: 1 }],
    [StorageBooking, { farmer: 1, createdAt: -1 }]
  ];
  for (const [M, keys] of jobs) {
    try { await M.collection.createIndex(keys); } catch (e) { console.warn('Index skipped:', e.message); }
  }
  await phoneNotUnique();
}

// Sign-up is by email now; the mobile number is asked later (first order or booking) and
// may be shared (one family phone, the demo accounts). Older databases still have a UNIQUE
// index on users.phone from when people signed up with their number: replace it.
async function phoneNotUnique() {
  try {
    const users = require('../models/auth/user.model').collection;
    const old = (await users.indexes()).find(i => i.name === 'phone_1');
    if (old && old.unique) await users.dropIndex('phone_1');
    await users.createIndex({ phone: 1 });
  } catch (e) { console.warn('Phone index skipped:', e.message); }
}
module.exports = { ensureIndexes, phoneNotUnique };
