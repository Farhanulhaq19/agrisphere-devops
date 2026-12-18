// How long a request holds stock / a slot / space before it is released automatically.
// Change the minutes here (or set the env variables) — everything else reads from this file.
const min = (v, d) => { const n = Number(v); return n > 0 ? n : d; };

module.exports = {
  // cart: stock is kept for the buyer, then goes back on sale
  CART_HOLD_MIN: min(process.env.CART_HOLD_MIN, 30),
  // machinery: a booking request holds its slot until the owner answers, at most this long
  MACHINE_REQUEST_HOLD_MIN: min(process.env.MACHINE_REQUEST_HOLD_MIN, 30),
  // warehouse: a storage request holds its space until the owner answers, at most this long
  STORAGE_REQUEST_HOLD_MIN: min(process.env.STORAGE_REQUEST_HOLD_MIN, 30),
  // how often expired holds are released
  SWEEP_EVERY_SEC: min(process.env.HOLD_SWEEP_SEC, 30)
};
