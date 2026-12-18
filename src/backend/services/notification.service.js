// Notification service — SERVICE LAYER. In-app notification + live socket event + phone push
// for requests, orders, payments and tracking (used by every module).
const { Notification } = require('../models/notifications/notification.model');

async function notify(user, title, body, type, ref) {
  try {
    const n = await Notification.create({ user: String(user), title, body, type: type || 'info', ref: ref || '' });
    // lazy requires: realtime and push services load the auth middleware, which loads this file
    require('./realtime.service').emitTo(user, 'notification', { id: String(n._id), title, body, type: n.type, ref: n.ref });
    require('./push.service').sendPush(user, title, body, { type: n.type, ref: n.ref }).catch(() => { /* push is best-effort */ });
  } catch (e) { /* notifications must never break the action */ }
}

module.exports = { notify };
