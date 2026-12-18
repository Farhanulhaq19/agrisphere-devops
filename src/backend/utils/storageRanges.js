// Safe temperature / humidity for stored crops (module: warehouse).
// Common storage guidance; used to warn the farmer and owner when a reading is out of range.
const BY_CROP = [
  { words: ['potato', 'aloo'], cold: { tMin: 2, tMax: 5, hMin: 85, hMax: 95 } },
  { words: ['onion', 'pyaz'], cold: { tMin: 0, tMax: 4, hMin: 65, hMax: 75 }, dry: { tMin: 20, tMax: 32, hMin: 0, hMax: 70 } },
  { words: ['kinnow', 'orange', 'citrus', 'malta'], cold: { tMin: 4, tMax: 8, hMin: 85, hMax: 95 } },
  { words: ['apple', 'seb'], cold: { tMin: 0, tMax: 4, hMin: 85, hMax: 95 } },
  { words: ['mango', 'aam'], cold: { tMin: 10, tMax: 13, hMin: 85, hMax: 95 } },
  { words: ['tomato', 'tamatar'], cold: { tMin: 8, tMax: 12, hMin: 85, hMax: 95 } },
  { words: ['wheat', 'gandum', 'rice', 'chawal', 'maize', 'makai', 'corn', 'grain'], dry: { tMin: 0, tMax: 30, hMin: 0, hMax: 65 } }
];
const BY_TYPE = {
  'Cold Storage': { tMin: 0, tMax: 8, hMin: 80, hMax: 95 },
  'Dry Store': { tMin: 0, tMax: 32, hMin: 0, hMax: 65 },
  'Grain Silo': { tMin: 0, tMax: 30, hMin: 0, hMax: 65 },
  'Open Yard': { tMin: 0, tMax: 40, hMin: 0, hMax: 80 }
};

function safeRange(crop, storageType) {
  const t = String(crop || '').toLowerCase();
  const c = BY_CROP.find(x => x.words.some(w => t.includes(w)));
  const cold = storageType === 'Cold Storage';
  return (c && (cold ? c.cold : c.dry)) || BY_TYPE[storageType] || BY_TYPE['Dry Store'];
}

// "Temperature 9 °C is above the safe 2–5 °C" ... or '' when fine
function checkReading(row, range) {
  const out = [];
  if (row.temperature !== undefined && row.temperature !== null) {
    if (row.temperature > range.tMax) out.push(`Temperature ${row.temperature} °C is above the safe ${range.tMin}–${range.tMax} °C`);
    if (row.temperature < range.tMin) out.push(`Temperature ${row.temperature} °C is below the safe ${range.tMin}–${range.tMax} °C`);
  }
  if (row.humidity !== undefined && row.humidity !== null) {
    if (row.humidity > range.hMax) out.push(`Humidity ${row.humidity}% is above the safe ${range.hMin}–${range.hMax}%`);
    if (row.humidity < range.hMin) out.push(`Humidity ${row.humidity}% is below the safe ${range.hMin}–${range.hMax}%`);
  }
  return out.join('; ');
}

module.exports = { safeRange, checkReading };
