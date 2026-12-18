// Contact details — SERVICE (module: auth).
// Sign-up asks only for the email (that is what we verify). The mobile number and the
// address are asked the first time the user places an order, books a machine or asks for
// storage, and are kept on the account and profile so they are filled in next time.
const { ensureProfile, userModel } = require('../middleware/auth.middleware');
const { cleanPhone, PK_MOBILE } = require('../utils/phone');

/** Fill in the phone / address / city the user does not have yet (never overwrites). */
async function rememberContact(me, { phone, address, city } = {}) {
  if (!me || me.demo) return;
  try {
    const ph = cleanPhone(phone);
    if (PK_MOBILE.test(ph) && !me.phone) {
      const U = userModel();
      if (U) await U.updateOne({ _id: me.id }, { $set: { phone: ph } });
      me.phone = ph;
    }
    const p = await ensureProfile(me);
    if (!p) return;
    let changed = false;
    if (PK_MOBILE.test(ph) && !p.phone) { p.phone = ph; changed = true; }
    const a = String(address || '').trim();
    if (a.length >= 10 && !p.address) { p.address = a.slice(0, 200); changed = true; }
    const c = String(city || '').trim();
    if (c && !p.city) { p.city = c.slice(0, 60); changed = true; }
    if (changed) await p.save();
  } catch (e) {
    console.error('rememberContact:', e.message);
  }
}

module.exports = { rememberContact };
