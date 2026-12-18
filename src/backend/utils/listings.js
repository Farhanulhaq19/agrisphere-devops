const { Listing } = require('../models/product_selling/listing.model'); const { Profile } = require('../models/auth/profile.model');
const { bad } = require('./http');
const { cleanPhotos } = require('./uploads');
const { num } = require('./geo');
const { requirePhone, cleanPhone, PK_MOBILE } = require('./phone');
const { stockPhoto } = require('./crops');

// Used by farmers (produce) and suppliers (farm inputs)
async function createListing(me, b) {
  if (!b.title || !String(b.title).trim()) throw bad('Enter the product / produce name');
  const qty = Number(b.quantityKg);
  const price = Number(b.pricePerKg);
  if (!Number.isFinite(qty) || qty <= 0 || qty > 1e8) throw bad('Enter a valid quantity');
  if (!Number.isFinite(price) || price <= 0 || price > 1e7) throw bad('Enter a valid price');
  const profile = me.demo ? null : await Profile.findOne({ user: me.id });
  const supplier = me.role === 'supplier';
  const sellerPhone = await requirePhone(me, b.phone, profile);
  // no photo taken? show a stock photo of the crop so buyers still see what it is
  let photos = cleanPhotos(b.photos);
  if (!photos.length) { const s = stockPhoto(b.title); if (s) photos = [s]; }
  return Listing.create({
    sellerPhone,
    seller: me.id,
    sellerName: supplier ? ((profile && profile.businessName) || me.name) : me.name,
    sellerRole: supplier ? 'supplier' : 'farmer',
    kind: supplier ? 'input' : 'produce',
    location: b.location || (profile && profile.city) || 'Islamabad',
    title: String(b.title).trim(),
    category: b.category || (supplier ? 'Seeds' : 'Grains'),
    crops: cleanCrops(b.crops),
    brand: b.brand || '',
    unit: b.unit || 'kg',
    grade: b.grade || 'Grade A',
    pricePerKg: price,
    quantityKg: qty,
    availableUntil: b.availableUntil ? new Date(b.availableUntil) : undefined,
    description: b.description || '',
    photos,
    lat: num(b.lat),
    lng: num(b.lng),
    address: String(b.address || '').slice(0, 160),
    verified: supplier ? !!(profile && profile.verified) : true,
    batchNo: supplier ? String(b.batchNo || '').trim().slice(0, 40) : undefined,
    expiryDate: supplier ? cleanExpiry(b.expiryDate) : undefined,
    rating: 0,
    reviews: 0
  });
}

// inputs: expiry date printed on the pack; an expired pack cannot be listed
function cleanExpiry(v) {
  if (v === undefined || v === null || v === '') return undefined;
  const d = new Date(v);
  if (isNaN(d.getTime())) throw bad('Enter a valid expiry date');
  if (d.getTime() < Date.now()) throw bad('This product has already expired');
  return d;
}

// FR-43: crops a seed / fertilizer / pesticide is suitable for
function cleanCrops(v) {
  const list = Array.isArray(v) ? v : String(v || '').split(',');
  return [...new Set(list.map(x => String(x).trim()).filter(Boolean).map(x => x.slice(0, 30)))].slice(0, 12);
}

// fields a seller may change later
function applyListingEdit(l, b) {
  if (b.crops !== undefined) l.crops = cleanCrops(b.crops);
  if (b.title !== undefined && String(b.title).trim()) l.title = String(b.title).trim();
  if (b.category !== undefined) l.category = b.category;
  if (b.grade !== undefined) l.grade = b.grade;
  if (b.pricePerKg !== undefined) {
    const v = Number(b.pricePerKg);
    if (!Number.isFinite(v) || v <= 0 || v > 1e7) throw bad('Enter a valid price');
    l.pricePerKg = v;
  }
  if (b.quantityKg !== undefined) {
    const v = Number(b.quantityKg);
    if (!Number.isFinite(v) || v < 0 || v > 1e8) throw bad('Enter a valid quantity');
    l.quantityKg = v;
  }
  if (b.status && ['active', 'paused'].includes(b.status)) l.status = b.status;
  if (b.description !== undefined) l.description = b.description;
  if (b.brand !== undefined) l.brand = b.brand;
  if (b.batchNo !== undefined) l.batchNo = String(b.batchNo || '').trim().slice(0, 40);
  if (b.expiryDate !== undefined) l.expiryDate = cleanExpiry(b.expiryDate);
  if (b.photos !== undefined) l.photos = cleanPhotos(b.photos);
  if (b.phone !== undefined) {
    const p = cleanPhone(b.phone);
    if (!PK_MOBILE.test(p)) throw bad('Enter a valid mobile number, e.g. 03001234567');
    l.sellerPhone = p;
  }
  if (b.location !== undefined) l.location = b.location;
  if (b.address !== undefined) l.address = String(b.address).slice(0, 160);
  if (b.lat !== undefined) l.lat = num(b.lat);
  if (b.lng !== undefined) l.lng = num(b.lng);
}

module.exports = { createListing, applyListingEdit };