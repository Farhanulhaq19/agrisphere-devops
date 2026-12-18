// Common Pakistani crops: names people type or say, a stock photo (assets/photos, served at /stock)
// and a usual mandi price (Rs/kg) used when AgriSphere has no recent listings for that crop.
const fs = require('fs');
const path = require('path');

const PHOTO_DIR = path.join(__dirname, '..', '..', 'assets', 'photos');

const CROPS = [
  { key: 'wheat', name: 'Wheat', urdu: 'گندم', words: ['wheat', 'gandum', 'گندم', 'atta'], price: 110 },
  { key: 'rice', name: 'Rice', urdu: 'چاول', words: ['rice', 'basmati', 'chawal', 'چاول', 'دھان', 'paddy'], price: 240 },
  { key: 'potato', name: 'Potato', urdu: 'آلو', words: ['potato', 'aloo', 'آلو'], price: 55 },
  { key: 'onion', name: 'Onion', urdu: 'پیاز', words: ['onion', 'pyaz', 'پیاز'], price: 70 },
  { key: 'tomato', name: 'Tomato', urdu: 'ٹماٹر', words: ['tomato', 'tamatar', 'ٹماٹر'], price: 90 },
  { key: 'kinnow', name: 'Kinnow', urdu: 'کینو', words: ['kinnow', 'kinno', 'orange', 'کینو', 'کنو', 'مالٹا'], price: 130 },
  { key: 'maize', name: 'Maize', urdu: 'مکئی', words: ['maize', 'corn', 'makai', 'مکئی', 'مکی'], price: 65 },
  { key: 'cotton', name: 'Cotton', urdu: 'کپاس', words: ['cotton', 'phutti', 'kapas', 'کپاس', 'پھٹی'], price: 200 },
  { key: 'chilli', name: 'Red Chilli', urdu: 'لال مرچ', words: ['chilli', 'chili', 'mirch', 'مرچ'], price: 400 },
  { key: 'mango', name: 'Mango', urdu: 'آم', words: ['mango', 'aam', 'chaunsa', 'آم'], price: 170 }
];

// first crop whose word appears in the text (English or Urdu)
function cropFor(text) {
  const t = String(text || '').toLowerCase();
  return CROPS.find(c => c.words.some(w => t.includes(w))) || null;
}

// "/stock/potato.jpg" when a stock photo exists for this product name, else ''
function stockPhoto(text) {
  const extra = [['dap', 'dap'], ['urea', 'urea'], ['seed', 'tile_seeds'], ['sprayer', 'sprayer'], ['fertili', 'tile_fertilizer']];
  const c = cropFor(text);
  let key = c ? c.key : '';
  if (!key) {
    const t = String(text || '').toLowerCase();
    const hit = extra.find(([w]) => t.includes(w));
    key = hit ? hit[1] : '';
  }
  return key && fs.existsSync(path.join(PHOTO_DIR, key + '.jpg')) ? '/stock/' + key + '.jpg' : '';
}

module.exports = { CROPS, cropFor, stockPhoto, PHOTO_DIR };
