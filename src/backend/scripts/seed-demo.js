// Creates ready-to-use demo accounts with realistic data for the FYP demo.
// Run from the backend folder:   npm run seed:demo
// Safe to run again: it updates the demo users and rebuilds only THEIR data.
// Logins and the password are listed in docs/DEMO.md.
require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');

const User = require('../models/auth/user.model');
const { Profile } = require('../models/auth/profile.model'); const { Listing } = require('../models/product_selling/listing.model'); const { Order } = require('../models/product_selling/order.model'); const { Crop } = require('../models/farm/crop.model'); const { Query } = require('../models/agri_inputs/query.model'); const { Notification } = require('../models/notifications/notification.model'); const { CartItem } = require('../models/product_selling/cart.model');
const { Machine, MachineBooking, Technician } = require('../models/machinery/machinery.model');
const { Warehouse, StorageBooking, Labour } = require('../models/warehouse/warehouse.model');
const { Conversation, Message, Review, Favorite } = require('../models/notifications/social.model');
const { ExpertService, ExpertRequest } = require('../models/agri_inputs/expertService.model');
const { nextNumber } = require('../utils/counter');

const PASSWORD = process.env.DEMO_PASSWORD || 'Demo@12345';
const DAY = 864e5;
const ago = (d) => new Date(Date.now() - d * DAY);
const ahead = (d) => new Date(Date.now() + d * DAY);

// Every demo person can be called or WhatsApp'd for real during the presentation.
const DEMO_PHONE = '03195082175';
const PEOPLE = [
  { key: 'farmer', name: 'Ali Raza', email: 'farmer.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['Farmer'], address: 'Chak 208 RB, Jhang Road, Faisalabad', city: 'Faisalabad', lat: 31.4504, lng: 73.1350 },
  { key: 'farmer2', name: 'Sana Bibi', email: 'farmer2.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['Farmer'], address: 'Chak 5/11-L, Pakpattan Road, Sahiwal', city: 'Sahiwal', lat: 30.6682, lng: 73.1114 },
  { key: 'buyer', name: 'Bilal Traders', email: 'buyer.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['Buyer'], address: 'Shop 4, Akbari Mandi, Lahore', city: 'Lahore', lat: 31.5204, lng: 74.3587 },
  { key: 'supplier', name: 'Green Agro Supplies', email: 'supplier.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['Supplier'], address: 'Vehari Road, near Grain Market, Multan', city: 'Multan', lat: 30.1575, lng: 71.5249 },
  { key: 'expert', name: 'Dr. Ayesha Khan', email: 'expert.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['Expert'], address: 'Street 12, Sector G-9, Islamabad', city: 'Islamabad', lat: 33.6844, lng: 73.0479 },
  { key: 'machinery', name: 'Kamran Tractors', email: 'machinery.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['MachineryOwner'], address: 'Jhang Road, near Sargodha Chowk, Faisalabad', city: 'Faisalabad', lat: 31.4180, lng: 73.0790 },
  { key: 'warehouse', name: 'Punjab Cold Storage', email: 'warehouse.demo@agrisphere.test', phone: DEMO_PHONE, roles: ['WarehouseOwner'], address: 'GT Road, near Okara Bypass, Okara', city: 'Okara', lat: 30.8138, lng: 73.4534 },
  { key: 'farhan', name: 'Farhan Agri Business', email: 'farhan@gmail.com', phone: DEMO_PHONE, roles: ['Farmer', 'Buyer', 'Supplier', 'MachineryOwner', 'WarehouseOwner'], address: 'Satiana Road, Faisalabad', city: 'Faisalabad', lat: 31.4300, lng: 73.0900, since: 540 },
  { key: 'admin', name: 'AgriSphere Admin', email: 'admin.demo@agrisphere.test', phone: '03000000001', roles: ['Admin'], city: 'Islamabad', lat: 33.7, lng: 73.05 }
];
const roleKey = { Farmer: 'farmer', Buyer: 'buyer', Supplier: 'supplier', Expert: 'expert', MachineryOwner: 'machinery_owner', WarehouseOwner: 'warehouse_owner', Admin: 'admin' };

// tiny placeholder receipt so the payment-review screen has something to show
function demoReceipt() {
  const dir = path.join(__dirname, '..', 'uploads', 'payments');
  fs.mkdirSync(dir, { recursive: true });
  const file = path.join(dir, 'demo-receipt.png');
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';
  if (!fs.existsSync(file)) fs.writeFileSync(file, Buffer.from(png, 'base64'));
  return '/uploads/payments/demo-receipt.png';
}

// demo photos come from the app's assets/photos
const PHOTO_SRC = path.join(__dirname, '..', '..', 'assets', 'photos');
// served by the API at /stock/<name>.jpg straight from assets/photos, so they survive server restarts
function photos(...names) {
  return names.filter(n => fs.existsSync(path.join(PHOTO_SRC, n + '.jpg'))).map(n => '/stock/' + n + '.jpg');
}

async function main() {
  await mongoose.connect(process.env.MONGO_URI);
  await require('../utils/indexes').phoneNotUnique(); // demo accounts share one contact number
  console.log('Connected. Creating demo accounts...');
  const hash = await bcrypt.hash(PASSWORD, 10);
  const u = {};
  for (const p of PEOPLE) {
    let doc = await User.findOne({ email: p.email });
    if (!doc) doc = new User({ email: p.email });
    Object.assign(doc, { name: p.name, phone: p.phone, passwordHash: hash, roles: p.roles, role: p.roles[0], emailVerified: true, location: p.city });
    await doc.save();
    // member since (shown as "on AgriSphere for N days")
    await User.collection.updateOne({ _id: doc._id }, { $set: { createdAt: ago(p.since || 200) } });
    u[p.key] = { ...p, id: String(doc._id) };
    await Profile.updateOne(
      { user: String(doc._id) },
      { $set: { role: roleKey[p.roles[0]], name: p.name, email: p.email, phone: p.phone, address: p.address || '', city: p.city, verified: true,
        businessName: ['supplier', 'machinery', 'warehouse', 'farhan'].includes(p.key) ? p.name : '',
        specialization: p.key === 'expert' ? ['Plant diseases', 'Soil health', 'Wheat', 'Cotton'] : [],
        experienceYears: p.key === 'expert' ? 12 : 5, bio: p.key === 'expert' ? 'Agronomist, PhD Plant Pathology (UAF).' : '' } },
      { upsert: true }
    );
  }
  const ids = Object.values(u).map(x => x.id);

  // ---------------------------------------------------------------- wipe old demo data (only the demo users')
  const oldListings = await Listing.find({ seller: { $in: ids } }, { _id: 1 });
  await Promise.all([
    Listing.deleteMany({ seller: { $in: ids } }),
    Order.deleteMany({ $or: [{ owner: { $in: ids } }, { seller: { $in: ids } }] }),
    Review.deleteMany({ listing: { $in: oldListings.map(l => l._id) } }),
    Crop.deleteMany({ owner: { $in: ids } }),
    Query.deleteMany({ owner: { $in: ids } }),
    Notification.deleteMany({ user: { $in: ids } }),
    CartItem.deleteMany({ owner: { $in: ids } }),
    Machine.deleteMany({ owner: { $in: ids } }),
    MachineBooking.deleteMany({ $or: [{ owner: { $in: ids } }, { farmer: { $in: ids } }] }),
    Technician.deleteMany({ owner: { $in: ids } }),
    Warehouse.deleteMany({ owner: { $in: ids } }),
    StorageBooking.deleteMany({ $or: [{ owner: { $in: ids } }, { farmer: { $in: ids } }] }),
    Labour.deleteMany({ owner: { $in: ids } }),
    Favorite.deleteMany({ user: { $in: ids } }),
    ExpertService.deleteMany({ supplier: { $in: ids } }),
    ExpertRequest.deleteMany({ $or: [{ supplier: { $in: ids } }, { farmer: { $in: ids } }] })
  ]);
  const convs = await Conversation.find({ members: { $in: ids } }, { _id: 1 });
  await Message.deleteMany({ conv: { $in: convs.map(c => c._id) } });
  await Conversation.deleteMany({ _id: { $in: convs.map(c => c._id) } });

  // ---------------------------------------------------------------- listings
  let spread = 0; // fixed, repeatable offsets so demo pins don't all sit on one point
  const jitter = () => (((spread++ * 37) % 9) - 4) * 0.005;
  const L = (who, kind, title, category, price, qty, extra) => ({
    seller: u[who].id, sellerName: u[who].name, sellerRole: kind === 'input' ? 'supplier' : 'farmer', kind,
    location: u[who].city, sellerPhone: u[who].phone, lat: u[who].lat + jitter(), lng: u[who].lng + jitter(),
    title, category, pricePerKg: price, quantityKg: qty, grade: 'Grade A', verified: true, rating: 0, reviews: 0, sales: 0,
    availableUntil: ahead(20), status: 'active', ...extra
  });
  const listings = await Listing.insertMany([
    L('farmer', 'produce', 'Sehar Wheat (new crop)', 'Grains', 118, 3000, { photos: photos('wheat'), description: 'Freshly harvested, sun-dried, 10% moisture. Cleaned and bagged in 50 kg bags.', createdAt: ago(2) }),
    L('farmer', 'produce', 'Super Basmati Rice', 'Grains', 245, 1500, { photos: photos('rice'), description: 'Aged 1 year, long grain, aromatic. Ideal for export quality buyers.', createdAt: ago(9) }),
    L('farmer', 'produce', 'Fresh Potatoes', 'Veggies', 55, 2500, { photos: photos('potato'), grade: 'Grade B', description: 'Washed table potatoes, medium size, from our Faisalabad farm.', createdAt: ago(1) }),
    L('farmer2', 'produce', 'Kinnow Oranges', 'Fruits', 140, 1200, { photos: photos('kinnow'), description: 'Sweet and juicy Sargodha-variety kinnow. Packed in crates.', createdAt: ago(3) }),
    L('farmer2', 'produce', 'Red Onions', 'Veggies', 72, 1800, { photos: photos('onion'), description: 'Dry red onions, good shelf life.', createdAt: ago(12) }),
    L('farmer2', 'produce', 'Organic Tomatoes', 'Veggies', 95, 600, { photos: photos('tomato'), description: 'Pesticide-free tomatoes picked daily.', createdAt: ago(0) }),
    L('supplier', 'input', 'DAP Fertilizer (50 kg bag)', 'Fertilizer', 12500, 200, { crops: ['Wheat', 'Maize', 'Rice', 'Cotton', 'Potato'], photos: photos('dap'), unit: 'bag', brand: 'Engro', description: 'Di-ammonium phosphate for sowing. Original, sealed bags.' }),
    L('supplier', 'input', 'Hybrid Maize Seed (10 kg)', 'Seeds', 6500, 120, { crops: ['Maize'], photos: photos('maize_seed'), unit: 'bag', brand: 'Pioneer', description: 'High-yield hybrid maize for spring sowing.' }),
    L('farmer', 'produce', 'Yellow Maize', 'Grains', 68, 4000, { photos: photos('maize'), description: 'Dry yellow maize for feed mills. Moisture 12%.', createdAt: ago(5) }),
    L('farmer2', 'produce', 'Red Chilli (dried)', 'Veggies', 420, 300, { photos: photos('chilli'), description: 'Sun-dried Kunri red chilli, strong colour.', createdAt: ago(4) }),
    L('farmer2', 'produce', 'Chaunsa Mango', 'Fruits', 180, 900, { photos: photos('mango'), description: 'Sweet Multan Chaunsa, packed in 10 kg boxes.', createdAt: ago(7) }),
    L('farmer', 'produce', 'Cotton (Phutti)', 'Grains', 210, 2000, { photos: photos('cotton'), description: 'Clean phutti, long staple, ready for ginning.', createdAt: ago(10) }),
    L('supplier', 'input', 'Urea Fertilizer (50 kg bag)', 'Fertilizer', 4400, 300, { crops: ['Wheat', 'Rice', 'Maize', 'Cotton', 'Sugarcane'], photos: photos('urea'), unit: 'bag', brand: 'Sona', description: 'Nitrogen fertilizer for top dressing.' }),
    L('supplier', 'input', 'SOP Potash Fertilizer (50 kg bag)', 'Fertilizer', 9800, 120, { crops: ['Potato', 'Sugarcane', 'Maize', 'Vegetables', 'Rice', 'Cotton'], photos: photos('dap'), unit: 'bag', brand: 'FFC', description: 'Sulphate of potash for size and quality of tubers and grain.' }),
    L('supplier', 'input', 'Knapsack Sprayer 16L', 'Tools', 4200, 60, { crops: ['Cotton', 'Vegetables', 'Fruits'], photos: photos('sprayer'), unit: 'piece', brand: 'Agro', description: 'Manual sprayer with adjustable nozzle.' }),
    L('supplier', 'input', 'Emamectin Insecticide (200 ml)', 'Pesticide', 1350, 150, { crops: ['Cotton', 'Vegetables', 'Maize'], photos: photos('sprayer'), unit: 'bottle', brand: 'Syngenta', batchNo: 'SY-24-0917', expiryDate: ahead(400), description: 'Controls armyworm and bollworm. Mix 200 ml per acre.' })
  ]);
  const byTitle = (t) => listings.find(l => l.title.startsWith(t));

  // ---------------------------------------------------------------- orders + reviews
  const receipt = demoReceipt();
  const mkOrder = async (listing, qty, payment, paymentStatus, status, daysAgo, extra = {}) => {
    const steps = ['placed', 'confirmed', 'picked_up', 'out_for_delivery', 'delivered'];
    const upto = steps.indexOf(status);
    const o = await Order.create({
      number: await nextNumber('order', Order, 1040), owner: u.buyer.id, buyerName: u.buyer.name,
      seller: listing.seller, sellerName: listing.sellerName, sellerRole: listing.sellerRole, sellerPhone: listing.sellerPhone,
      items: [{ listing: listing._id, title: listing.title, sellerId: listing.seller, sellerName: listing.sellerName, qtyKg: qty, pricePerKg: listing.pricePerKg }],
      subtotal: qty * listing.pricePerKg, delivery: 500, total: qty * listing.pricePerKg + 500, payment, paymentStatus,
      receiverName: u.buyer.name, phone: u.buyer.phone, city: 'Lahore', deliveryType: 'standard',
      address: 'Shop 14, Akbari Mandi, Lahore', status,
      history: steps.slice(0, upto + 1).map((s, i) => ({ status: s, at: ago(daysAgo - i * 0.5) })),
      courier: { name: 'Usman', vehicle: 'Suzuki Bolan - LEA-2481' }, eta: status === 'delivered' ? 'Delivered' : '2 - 3 days',
      createdAt: ago(daysAgo), ...extra
    });
    await Listing.updateOne({ _id: listing._id }, { $inc: { sales: 1 } });
    return o;
  };
  const o1 = await mkOrder(byTitle('Super Basmati'), 200, 'Cash', 'paid', 'delivered', 8);
  const o2 = await mkOrder(byTitle('Kinnow'), 150, 'Easypaisa', 'paid', 'delivered', 6, { paymentRef: '24851937562', paymentProof: receipt });
  await mkOrder(byTitle('Sehar Wheat'), 500, 'Easypaisa', 'under_review', 'placed', 0.2, { paymentRef: '30918274651', paymentProof: receipt });
  await mkOrder(byTitle('Fresh Potatoes'), 300, 'Cash', 'cod_pending', 'out_for_delivery', 1);
  const review = async (o, rating, text) => {
    await Review.create({ listing: o.items[0].listing, order: o._id, user: u.buyer.id, name: u.buyer.name, rating, text });
    await Listing.updateOne({ _id: o.items[0].listing }, { $set: { rating, reviews: 1 } });
    await Order.updateOne({ _id: o._id }, { reviewed: true, myRating: rating });
  };
  await review(o1, 5, 'Excellent quality rice, exactly as described. Fast delivery.');
  await review(o2, 4, 'Very sweet kinnow, a few were small but overall great.');

  // ---------------------------------------------------------------- crops with tasks
  const sow = ago(40);
  await Crop.create([
    { owner: u.farmer.id, photos: photos('tile_crops'), name: 'Wheat', variety: 'Sehar 2006', field: 'Field A', areaAcres: 12, sowingDate: sow, durationDays: 150, status: 'Growing', progress: 30, health: 88, estYieldKg: 12 * 1300, location: 'Faisalabad', lat: u.farmer.lat, lng: u.farmer.lng,
      tasks: [
        { title: 'Second irrigation', when: 'Tomorrow', field: 'Field A', type: 'irrigation', due: ahead(1) },
        { title: 'Urea top dressing (1 bag/acre)', when: 'In 4 days', field: 'Field A', type: 'fertilizer', due: ahead(4) },
        { title: 'Weed spray (broadleaf)', when: 'Done', field: 'Field A', type: 'spray', done: true, due: ago(5) }
      ] },
    { owner: u.farmer.id, photos: photos('potato'), name: 'Potato', variety: 'Cardinal', field: 'Field B', areaAcres: 4, sowingDate: ago(70), durationDays: 100, status: 'Growing', progress: 70, health: 76, estYieldKg: 4 * 9000, location: 'Faisalabad',
      tasks: [{ title: 'Check for late blight', when: 'Today', field: 'Field B', type: 'spray', due: ahead(0) }] }
  ]);

  // ---------------------------------------------------------------- expert questions
  await Query.create([
    { owner: u.farmer.id, ownerName: u.farmer.name, category: 'Disease', subject: 'Yellow stripes on wheat leaves', details: 'Yellow powder-like stripes appeared on leaves of Field A after fog.', status: 'answered',
      answer: 'This looks like yellow (stripe) rust. Spray a triazole fungicide (e.g. tebuconazole) at the label dose and avoid excess nitrogen. Re-check after 10 days.', expert: u.expert.id, expertName: u.expert.name, answeredAt: ago(1) },
    { owner: u.farmer2.id, ownerName: u.farmer2.name, category: 'Soil', subject: 'Best fertilizer for kinnow orchard?', details: 'Trees are 6 years old, soil is sandy loam.', status: 'open' }
  ]);

  // ---------------------------------------------------------------- machinery
  const fleet = await Machine.insertMany([
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('tractor_1', 'tractor_3'), name: 'Massey Ferguson 385', category: 'Tractor', brand: 'Massey Ferguson', modelName: '385', year: 2021, horsepower: 85, forRent: true, rentPerHour: 1800, rentPerDay: 12000, rentPerAcre: 2500, acresPerHour: 1.5, fuelLitresPerAcre: 4, transportCharge: 1500, minHours: 2, operatorAvailable: true, operatorRatePerHour: 400, city: 'Faisalabad', address: 'Jhang Road', lat: u.machinery.lat, lng: u.machinery.lng, description: 'Well-maintained tractor with rotavator and cultivator.', features: ['Rotavator', 'Cultivator', 'Trolley hitch'], rating: 4.7, ratingCount: 18, totalBookings: 22 },
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('harvester'), name: 'Kubota Combine Harvester', category: 'Harvester', brand: 'Kubota', year: 2019, horsepower: 70, forRent: true, rentPerHour: 6500, rentPerDay: 45000, rentPerAcre: 4500, acresPerHour: 2, fuelLitresPerAcre: 6, transportCharge: 3000, minHours: 3, operatorAvailable: true, operatorRatePerHour: 600, city: 'Faisalabad', lat: u.machinery.lat + 0.02, lng: u.machinery.lng + 0.03, description: 'Wheat and rice harvesting with grain tank.', rating: 4.5, ratingCount: 9, totalBookings: 11 },
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('boom_sprayer'), name: 'Boom Sprayer 600L', category: 'Sprayer', forRent: true, rentPerHour: 900, rentPerDay: 6000, rentPerAcre: 600, acresPerHour: 4, fuelLitresPerAcre: 1, transportCharge: 800, city: 'Faisalabad', lat: u.machinery.lat - 0.02, lng: u.machinery.lng, forSale: true, salePrice: 350000, condition: 'used' },
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('tractor_2'), name: 'Millat MF 260 Tractor', category: 'Tractor', brand: 'Millat', modelName: 'MF 260', year: 2020, horsepower: 60, forRent: true, rentPerHour: 1500, rentPerDay: 10000, minHours: 2, operatorAvailable: true, operatorRatePerHour: 350, city: 'Faisalabad', lat: u.machinery.lat + 0.01, lng: u.machinery.lng - 0.02, description: 'Light tractor, good for small fields and haulage.', features: ['Trolley', 'Cultivator'], rating: 4.4, ratingCount: 12, totalBookings: 15 },
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('thresher'), name: 'Wheat Thresher', category: 'Thresher', forRent: true, rentPerHour: 2500, rentPerDay: 18000, city: 'Jhang', lat: 31.27, lng: 72.31, description: 'Separates grain cleanly, 40 maund per hour.', rating: 4.3, ratingCount: 7, totalBookings: 9 },
    { owner: u.machinery.id, ownerName: u.machinery.name, ownerPhone: u.machinery.phone, photos: photos('rotavator'), name: 'Rotavator 7 ft', category: 'Plough', forRent: true, rentPerHour: 1200, rentPerDay: 8000, rentPerAcre: 1800, acresPerHour: 1.2, fuelLitresPerAcre: 3.5, transportCharge: 1200, city: 'Faisalabad', lat: u.machinery.lat - 0.03, lng: u.machinery.lng + 0.01, description: 'Prepares a fine seed bed in one pass.', rating: 4.6, ratingCount: 10, totalBookings: 14 }
  ]);
  const [tractor] = fleet;
  const { nextNumber: seq } = require('../utils/counter');
  // past jobs in the last 30 days, so the owner's usage chart and earnings have real history
  for (const [mi, daysAgo, acres] of [[0, 27, 12], [0, 24, 8], [0, 21, 15], [0, 17, 10], [0, 13, 9], [0, 9, 14], [0, 6, 11], [0, 3, 7], [1, 22, 30], [1, 20, 25], [1, 15, 28], [1, 8, 20], [2, 18, 40], [2, 11, 35], [5, 26, 6], [5, 12, 8]]) {
    const mc = fleet[mi];
    const st = ago(daysAgo);
    const rate = mc.rentPerAcre || 2000;
    await MachineBooking.create({
      number: await seq('machine-booking', MachineBooking, 1000), machine: mc._id, machineName: mc.name, category: mc.category,
      owner: u.machinery.id, ownerName: u.machinery.name, farmer: u.farmer.id, farmerName: u.farmer.name, farmerPhone: u.farmer.phone,
      type: 'rent', startAt: st, endAt: new Date(st.getTime() + Math.ceil(acres / (mc.acresPerHour || 1)) * 3600e3), rateUnit: 'acre', quantity: acres,
      rentCost: acres * rate, transportCost: mc.transportCharge || 0, total: acres * rate + (mc.transportCharge || 0), fieldLocation: 'Chak 45',
      status: 'completed', paymentStatus: 'paid', paidAmount: acres * rate + (mc.transportCharge || 0), paidAt: new Date(st.getTime() + 8 * 3600e3), rating: 5,
      history: [{ status: 'requested', at: new Date(st.getTime() - DAY) }, { status: 'accepted', at: new Date(st.getTime() - DAY / 2) }, { status: 'completed', at: new Date(st.getTime() + 8 * 3600e3) }]
    });
  }
  await MachineBooking.create({
    number: await seq('machine-booking', MachineBooking, 1000), machine: tractor._id, machineName: tractor.name, category: 'Tractor',
    owner: u.machinery.id, ownerName: u.machinery.name, farmer: u.farmer.id, farmerName: u.farmer.name, farmerPhone: u.farmer.phone,
    type: 'rent', startAt: ahead(2), endAt: new Date(ahead(2).getTime() + 6 * 3600e3), rateUnit: 'hour', quantity: 6,
    withTechnician: true, techHours: 6, rentCost: 10800, techCost: 2400, total: 13200, fieldLocation: 'Chak 45, Field A',
    fieldLat: u.farmer.lat, fieldLng: u.farmer.lng, status: 'accepted', paymentStatus: 'unpaid', history: [{ status: 'requested', at: ago(1) }, { status: 'accepted', at: ago(0.5) }]
  });
  // FR-42 / FR-45: expert services offered by the demo supplier
  await ExpertService.create([
    { supplier: u.supplier.id, supplierName: u.supplier.name, supplierPhone: u.supplier.phone, title: 'Soil testing', fee: 1500, crops: ['Wheat', 'Rice', 'Maize', 'Cotton'], description: 'Lab test of your soil with a fertilizer plan for the next crop.' },
    { supplier: u.supplier.id, supplierName: u.supplier.name, supplierPhone: u.supplier.phone, title: 'Field visit for pests', fee: 0, crops: ['Cotton', 'Vegetables', 'Maize'], description: 'Our agronomist visits your field and advises the right spray.' }
  ]);
  await Technician.create({ owner: u.machinery.id, name: 'Usman Ali', phone: DEMO_PHONE, skill: 'Tractor Operator', experienceYears: 7, hourlyRate: 400 });

  // ---------------------------------------------------------------- warehouse
  const whList = await Warehouse.insertMany([
    { owner: u.warehouse.id, ownerName: u.warehouse.name, ownerPhone: u.warehouse.phone, photos: photos('cold_storage', 'warehouse_1'), name: 'Punjab Cold Storage - Okara', city: 'Okara', address: 'GT Road', lat: u.warehouse.lat, lng: u.warehouse.lng, capacityTons: 800, storageTypes: ['Cold Storage', 'Dry Store'], spaces: [{ storageType: 'Cold Storage', tons: 300 }, { storageType: 'Dry Store', tons: 500 }], facilities: ['CCTV', 'Power backup', 'Loading dock', 'Security guard'], ratePerTonDay: 35, minTons: 1, description: 'Temperature-controlled storage for potatoes, fruit and vegetables.', rating: 4.6, ratingCount: 14 },
    { owner: u.warehouse.id, ownerName: u.warehouse.name, ownerPhone: u.warehouse.phone, photos: photos('grain_silo'), name: 'Grain Silo - Sahiwal', city: 'Sahiwal', lat: 30.67, lng: 73.12, capacityTons: 1500, storageTypes: ['Grain Silo'], facilities: ['Fumigation', 'Weighbridge'], ratePerTonDay: 18, minTons: 5 }
  ]);
  const [wh] = whList;
  await StorageBooking.create({
    number: await seq('storage-booking', StorageBooking, 2000), warehouse: wh._id, warehouseName: wh.name, city: wh.city, owner: u.warehouse.id, ownerName: u.warehouse.name,
    farmer: u.farmer.id, farmerName: u.farmer.name, farmerPhone: u.farmer.phone, crop: 'Potato', quantityTons: 20, currentTons: 20, storageType: 'Cold Storage',
    startDate: ago(10), days: 60, endDate: ahead(50), rate: 35, storageCost: 42000, handlingCost: 3000, total: 45000, paidAmount: 20000,
    payments: [{ amount: 20000, method: 'Cash', at: ago(9), note: 'Received by owner', status: 'approved' }], status: 'stored',
    readings: [{ at: ago(2), temperature: 4, humidity: 88, note: 'Stable' }, { at: ago(0.2), temperature: 4.5, humidity: 86, note: 'Stable' }],
    history: [{ status: 'requested', at: ago(12) }, { status: 'approved', at: ago(11) }, { status: 'stored', at: ago(10) }]
  });
  // more stock over the last month, so the owner's usage chart shows real use
  for (const [wi, crop, type, tons, from, days, status] of [
    [1, 'Wheat', 'Grain Silo', 900, 28, 120, 'stored'],
    [1, 'Maize', 'Grain Silo', 250, 30, 18, 'released'],
    [0, 'Onion', 'Dry Store', 180, 20, 60, 'stored'],
    [0, 'Kinnow', 'Cold Storage', 120, 25, 14, 'released']
  ]) {
    const x = whList[wi];
    await StorageBooking.create({
      number: await seq('storage-booking', StorageBooking, 2000), warehouse: x._id, warehouseName: x.name, city: x.city, owner: u.warehouse.id, ownerName: u.warehouse.name,
      farmer: u.farmer.id, farmerName: u.farmer.name, farmerPhone: u.farmer.phone, crop, quantityTons: tons, currentTons: status === 'stored' ? tons : 0, storageType: type,
      startDate: ago(from), days, endDate: new Date(ago(from).getTime() + days * DAY), rate: 30, storageCost: tons * days * 30, total: tons * days * 30, paidAmount: tons * days * 30, status,
      history: [{ status: 'approved', at: ago(from + 1) }, { status: 'stored', at: ago(from) }, ...(status === 'released' ? [{ status: 'released', at: ago(from - days) }] : [])]
    });
  }
  await Labour.create({ owner: u.warehouse.id, name: 'Rashid', phone: DEMO_PHONE, role: 'Loader', dailyWage: 1500 });

  // ---------------------------------------------------------------- Farhan Agri Business (all roles in one account)
  const F = u.farhan;
  const fList = await Listing.insertMany([
    L('farhan', 'produce', 'Farhan Farms Wheat', 'Grains', 120, 6000, { photos: photos('wheat'), description: 'Our own wheat, cleaned and bagged.', createdAt: ago(3) }),
    L('farhan', 'produce', 'Farhan Farms Potatoes', 'Veggies', 58, 5000, { photos: photos('potato'), description: 'Cold-stored potatoes, all sizes.', createdAt: ago(6) }),
    L('farhan', 'produce', 'Farhan Farms Basmati', 'Grains', 250, 2500, { photos: photos('rice'), description: 'Super Kernel basmati, aged.', createdAt: ago(15) }),
    L('farhan', 'input', 'DAP Fertilizer - Farhan Agro', 'Fertilizer', 12300, 150, { crops: ['Wheat', 'Maize', 'Rice'], sellerRole: 'supplier', photos: photos('dap'), unit: 'bag', brand: 'Fauji', description: 'Original DAP, home delivery in Faisalabad.' }),
    L('farhan', 'input', 'Wheat Seed Sehar (40 kg)', 'Seeds', 5200, 200, { crops: ['Wheat'], sellerRole: 'supplier', photos: photos('tile_seeds'), unit: 'bag', brand: 'Farhan Agro', description: 'Certified seed, 90% germination.' })
  ]);
  // 26 sales over the last 4 months, from different buyers -> real earnings chart and order history
  const buyers = [u.buyer, u.farmer2, u.farmer];
  const steps = ['placed', 'confirmed', 'picked_up', 'out_for_delivery', 'delivered'];
  for (let i = 0; i < 26; i++) {
    const l = fList[i % fList.length];
    const b = buyers[i % buyers.length];
    const d = i < 3 ? i * 0.4 : 2 + i * 4.5; // a few fresh ones, the rest spread back ~120 days
    const status = i === 0 ? 'placed' : i === 1 ? 'confirmed' : i === 2 ? 'out_for_delivery' : 'delivered';
    const qty = l.kind === 'input' ? 4 + (i % 6) : 150 + (i * 37) % 600;
    const sub = qty * l.pricePerKg;
    await Order.create({
      number: await nextNumber('order', Order, 1040), owner: b.id, buyerName: b.name,
      seller: F.id, sellerName: F.name, sellerRole: l.sellerRole, sellerPhone: F.phone,
      items: [{ listing: l._id, title: l.title, sellerId: F.id, sellerName: F.name, qtyKg: qty, pricePerKg: l.pricePerKg }],
      subtotal: sub, delivery: 500, total: sub + 500, payment: i % 3 ? 'Cash' : 'Easypaisa', paymentStatus: status === 'delivered' ? 'paid' : 'cod_pending',
      receiverName: b.name, phone: b.phone, city: b.city, deliveryType: 'standard', address: b.city + ' Mandi', status,
      history: steps.slice(0, steps.indexOf(status) + 1).map((st, k) => ({ status: st, at: ago(d - k * 0.3) })),
      eta: status === 'delivered' ? 'Delivered' : '2 - 3 days', createdAt: ago(d)
    });
    await Listing.updateOne({ _id: l._id }, { $inc: { sales: 1 } });
  }
  await Listing.updateMany({ _id: { $in: fList.map(l => l._id) } }, { $set: { rating: 4.7, reviews: 9 } });
  // Farhan also buys (Buyer role)
  for (const [l, qty, st, d] of [[byTitle('Kinnow'), 120, 'delivered', 20], [byTitle('Red Onions'), 300, 'out_for_delivery', 1], [byTitle('Urea'), 10, 'confirmed', 0.5]]) {
    await Order.create({
      number: await nextNumber('order', Order, 1040), owner: F.id, buyerName: F.name,
      seller: l.seller, sellerName: l.sellerName, sellerRole: l.sellerRole, sellerPhone: l.sellerPhone,
      items: [{ listing: l._id, title: l.title, sellerId: l.seller, sellerName: l.sellerName, qtyKg: qty, pricePerKg: l.pricePerKg }],
      subtotal: qty * l.pricePerKg, delivery: 500, total: qty * l.pricePerKg + 500, payment: 'Cash', paymentStatus: st === 'delivered' ? 'paid' : 'cod_pending',
      receiverName: F.name, phone: F.phone, city: F.city, deliveryType: 'standard', address: 'Farhan Farms, Jhang Road', status: st,
      history: steps.slice(0, steps.indexOf(st) + 1).map((x, k) => ({ status: x, at: ago(d - k * 0.2) })), eta: st === 'delivered' ? 'Delivered' : '1 - 2 days', createdAt: ago(d)
    });
  }
  // crops at every stage (progress follows the sowing date)
  await Crop.create([
    ['Wheat', 'Akbar 2019', 'Block 1', 25, 120, 150, 'wheat'], ['Potato', 'Cardinal', 'Block 2', 10, 60, 100, 'potato'], ['Maize', 'Pioneer 30Y87', 'Block 3', 8, 30, 110, 'maize'],
    ['Cotton', 'FH-142', 'Block 4', 15, 90, 160, 'cotton'], ['Onion', 'Phulkara', 'Block 5', 4, 10, 120, 'onion']
  ].map(([name, variety, field, acres, sown, dur, ph]) => ({
    owner: F.id, name, variety, field, areaAcres: acres, sowingDate: ago(sown), durationDays: dur, status: 'Growing', progress: 0, health: 80 + (acres % 15),
    estYieldKg: acres * 1200, location: 'Faisalabad', lat: F.lat, lng: F.lng, photos: photos(ph),
    tasks: [{ title: 'Irrigation', when: 'Tomorrow', field, type: 'irrigation', due: ahead(1) }, { title: 'Fertilizer', when: 'In 5 days', field, type: 'fertilizer', due: ahead(5) }]
  })));
  // machinery business
  const fMachines = await Machine.insertMany([
    ['Massey Ferguson 375', 'Tractor', 'tractor_1', 1700, 11000, 4.8, 31], ['Fiat 640 Tractor', 'Tractor', 'tractor_2', 1600, 10500, 4.5, 19],
    ['New Holland Combine', 'Harvester', 'harvester', 6800, 47000, 4.7, 24], ['Seed Drill 13 row', 'Seeder', 'seed_drill', 1000, 7000, 4.4, 12],
    ['Tube Well Pump 25 hp', 'Water Pump', 'water_pump', 800, 5500, 4.2, 8]
  ].map(([name, category, ph, hr, day, rating, n], k) => ({
    owner: F.id, ownerName: F.name, ownerPhone: F.phone, photos: photos(ph), name, category, forRent: true, rentPerHour: hr, rentPerDay: day, minHours: 2,
    operatorAvailable: true, operatorRatePerHour: 400, city: 'Faisalabad', lat: F.lat + k * 0.01, lng: F.lng - k * 0.01,
    description: 'Farhan Agri Business - well maintained, operator available.', rating, ratingCount: n, totalBookings: n + 5
  })));
  const bookingStates = ['requested', 'accepted', 'in_progress', 'completed', 'completed', 'completed', 'completed', 'completed'];
  for (let i = 0; i < bookingStates.length; i++) {
    const m = fMachines[i % fMachines.length];
    const who = [u.farmer, u.farmer2][i % 2];
    const st = bookingStates[i];
    const start = st === 'completed' ? ago(1 + (i - 3) * 6) : ahead(i);
    const hours = 4 + (i % 4);
    await MachineBooking.create({
      number: await seq('machine-booking', MachineBooking, 1000), machine: m._id, machineName: m.name, category: m.category,
      owner: F.id, ownerName: F.name, farmer: who.id, farmerName: who.name, farmerPhone: who.phone,
      type: 'rent', startAt: start, endAt: new Date(start.getTime() + hours * 3600e3), rateUnit: 'hour', quantity: hours,
      withTechnician: true, techHours: hours, rentCost: hours * m.rentPerHour, techCost: hours * 400, total: hours * (m.rentPerHour + 400),
      fieldLocation: who.city + ' farm', fieldLat: who.lat, fieldLng: who.lng, status: st, paymentStatus: st === 'completed' ? 'paid' : 'unpaid', paidAt: st === 'completed' ? new Date(start.getTime() + hours * 3600e3) : undefined,
      history: [{ status: 'requested', at: new Date(start.getTime() - 2 * DAY) }, ...(st === 'completed' ? [{ status: 'completed', at: new Date(start.getTime() + hours * 3600e3) }] : [])]
    });
  }
  await Technician.create([{ owner: F.id, name: 'Imran', phone: DEMO_PHONE, skill: 'Tractor Operator', experienceYears: 9, hourlyRate: 400 },
    { owner: F.id, name: 'Shahid', phone: DEMO_PHONE, skill: 'Harvester Operator', experienceYears: 6, hourlyRate: 600 }]);
  // warehouse business
  const fWh = await Warehouse.insertMany([
    { owner: F.id, ownerName: F.name, ownerPhone: F.phone, photos: photos('warehouse_1'), name: 'Farhan Godown - Faisalabad', city: 'Faisalabad', address: 'Sargodha Road', lat: F.lat + 0.02, lng: F.lng, capacityTons: 600, storageTypes: ['Dry Store'], facilities: ['CCTV', 'Fumigation', 'Security guard'], ratePerTonDay: 20, minTons: 2, description: 'Dry storage for wheat, rice and fertilizer.', rating: 4.6, ratingCount: 21 },
    { owner: F.id, ownerName: F.name, ownerPhone: F.phone, photos: photos('cold_storage'), name: 'Farhan Cold Store - Jhang', city: 'Jhang', lat: 31.27, lng: 72.33, capacityTons: 400, storageTypes: ['Cold Storage'], facilities: ['Power backup', 'Loading dock'], ratePerTonDay: 38, minTons: 1, description: 'Potatoes, fruit and vegetables at 2-4 °C.', rating: 4.5, ratingCount: 11 }
  ]);
  for (const [k, who, crop, tons, st, startAgo] of [[0, u.farmer, 'Wheat', 40, 'stored', 30], [1, u.farmer2, 'Potato', 25, 'stored', 15], [0, u.buyer, 'Rice', 18, 'requested', 0], [1, u.farmer, 'Kinnow', 10, 'released', 90]]) {
    const w = fWh[k];
    const cost = tons * 60 * w.ratePerTonDay;
    await StorageBooking.create({
      number: await seq('storage-booking', StorageBooking, 2000), warehouse: w._id, warehouseName: w.name, city: w.city, owner: F.id, ownerName: F.name,
      farmer: who.id, farmerName: who.name, farmerPhone: who.phone, crop, quantityTons: tons, currentTons: st === 'released' ? 0 : tons, storageType: w.storageTypes[0],
      startDate: ago(startAgo), days: 60, endDate: ahead(60 - startAgo), rate: w.ratePerTonDay, storageCost: cost, handlingCost: 2000, total: cost + 2000,
      paidAmount: st === 'released' ? cost + 2000 : Math.round(cost / 2),
      payments: st === 'requested' ? [] : [{ amount: st === 'released' ? cost + 2000 : Math.round(cost / 2), method: 'Cash', at: ago(startAgo), note: 'Received', status: 'approved' }],
      status: st, history: [{ status: 'requested', at: ago(startAgo + 1) }]
    });
  }
  await Labour.create([{ owner: F.id, name: 'Akram', phone: DEMO_PHONE, role: 'Loader', dailyWage: 1500 }, { owner: F.id, name: 'Nadeem', phone: DEMO_PHONE, role: 'Guard', dailyWage: 1300 }]);

  // ---------------------------------------------------------------- chat
  const conv = await Conversation.create({
    members: [u.buyer.id, u.farmer.id], names: { [u.buyer.id]: u.buyer.name, [u.farmer.id]: u.farmer.name },
    topic: { kind: 'listing', ref: String(byTitle('Sehar Wheat')._id), title: 'Sehar Wheat (new crop)' }, lastAt: new Date(), unread: { [u.farmer.id]: 1 }
  });
  const msgs = [
    [u.buyer, 'Assalam o Alaikum, is the wheat still available? I need 500 kg.'],
    [u.farmer, 'Walaikum Assalam, yes. Fresh crop, 10% moisture.'],
    [u.buyer, 'Great, I placed the order and paid by Easypaisa. Please verify.']
  ];
  for (const [who, text] of msgs) {
    const m = await Message.create({ conv: conv._id, from: who.id, fromName: who.name, text });
    conv.lastText = text;
    conv.lastAt = m.createdAt;
    conv.lastBy = who.id;
  }
  await conv.save();

  // ---------------------------------------------------------------- notifications + favourites
  await Notification.create([
    { user: u.farmer.id, title: 'New order #' + (o1.number + 2), body: 'Bilal Traders ordered Sehar Wheat 500 kg', type: 'order' },
    { user: u.farmer.id, title: 'Your question was answered', body: 'Dr. Ayesha Khan answered: Yellow stripes on wheat leaves', type: 'query' },
    { user: u.buyer.id, title: 'Order delivered', body: 'Your Super Basmati Rice order was delivered', type: 'order' }
  ]);
  await Favorite.create({ user: u.buyer.id, kind: 'listing', ref: String(byTitle('Organic Tomatoes')._id), title: 'Organic Tomatoes', sub: 'Sahiwal · Sana Bibi', price: 'Rs 95/kg' });

  console.log('\nDemo data ready. Accounts (password in docs/DEMO.md):');
  PEOPLE.forEach(p => console.log('  ' + p.key.padEnd(10) + p.email));
  if (!(process.env.ADMIN_EMAILS || '').toLowerCase().includes('admin.demo@agrisphere.test') && (process.env.ADMIN_EMAILS || '').trim()) {
    console.log('\nNOTE: add admin.demo@agrisphere.test to ADMIN_EMAILS in backend/.env so the demo admin can open the admin console.');
  }
  await mongoose.disconnect();
}

main().catch(async (e) => {
  console.error('Seeding failed:', e.message);
  await mongoose.disconnect();
  process.exit(1);
});
