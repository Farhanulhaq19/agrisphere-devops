// Profile controller — BUSINESS LOGIC LAYER (module: auth).
// Each function handles one API endpoint declared in routes/auth/profile.routes.js
// and reads / writes data only through the models (data access layer).

const { Notification } = require('../../models/notifications/notification.model');
const { h, bad, out } = require('../../utils/http');
const { ensureProfile, userModel } = require('../../middleware/auth.middleware');
const { cleanPhone, PK_MOBILE } = require('../../utils/phone');



// Call this right after login: creates the role profile (supplier, expert...) if it does not exist yet
const getMe = h(async (req, res) => {
  const me = req.me;
  let profile = null;
  let unread = 0;
  if (!me.demo) {
    profile = await ensureProfile(me);
    unread = await Notification.countDocuments({ user: me.id, read: false });
  }
  res.json({ id: me.id, name: me.name, email: me.email, role: me.role, roles: me.roles || [me.role], phone: me.phone || '', demo: !!me.demo, profile: profile ? out(profile) : null, unread });
});

const EDITABLE = ['name', 'phone', 'businessName', 'city', 'address', 'licenseNo', 'categories', 'specialization', 'experienceYears', 'bio', 'farmLocation'];

const updateProfile = h(async (req, res) => {
  if (req.me.demo) throw bad('Log in to edit your profile', 401);
  const p = await ensureProfile(req.me);
  const b = { ...(req.body || {}) };
  if (b.phone !== undefined) {
    // the mobile number lives on the account too (owners and buyers see it), so keep both the same
    b.phone = cleanPhone(b.phone);
    if (b.phone && !PK_MOBILE.test(b.phone)) throw bad('Enter a valid mobile number, e.g. 03001234567');
    const U = userModel();
    if (U) await U.updateOne({ _id: req.me.id }, { $set: { phone: b.phone } });
  }
  EDITABLE.forEach(k => { if (b[k] !== undefined) p[k] = b[k]; });
  await p.save();
  res.json(out(p));
});

const getNotifications = h(async (req, res) => {
  const items = await Notification.find({ user: req.me.id }).sort({ createdAt: -1 }).limit(50);
  res.json({ unread: items.filter(n => !n.read).length, items: items.map(out) });
});

const postNotificationsRead = h(async (req, res) => {
  await Notification.updateMany({ user: req.me.id, read: false }, { read: true });
  res.json({ ok: true });
});

module.exports = {
  getMe,
  updateProfile,
  getNotifications,
  postNotificationsRead
};
