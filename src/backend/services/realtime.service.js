// realtime.service — SERVICE LAYER.
// Live updates over WebSockets (socket.io). Every logged-in app joins a room named after
// its user id; the server pushes new chat messages and notifications there instantly.
//
// Several API pods: a pod only knows the sockets that are connected to itself, so an event
// raised on one pod must also reach the sockets on the others. Every event is therefore also
// written to a small capped MongoDB collection ("realtime_events"). Each pod follows that
// collection with a tailable cursor and replays the events that came from other pods to its
// own sockets, which takes a few milliseconds. It needs nothing besides the MongoDB the API
// already uses (no Redis, no replica set). With a single pod it simply does nothing extra.
const os = require('os');
const crypto = require('crypto');
const mongoose = require('mongoose');
const { Server } = require('socket.io');
const { identify } = require('../middleware/auth.middleware');

const COLLECTION = 'realtime_events';
const POD_ID = `${os.hostname()}:${process.pid}:${crypto.randomBytes(3).toString('hex')}`;

let io = null;
let events = null; // the capped collection, set once the relay is running
let relayStopped = false;
let lastWarn = 0;

function warnOnce(text) {
  const now = Date.now();
  if (now - lastWarn > 60000) {
    lastWarn = now;
    console.warn(text);
  }
}

function initRealtime(httpServer) {
  io = new Server(httpServer, { cors: { origin: process.env.CORS_ORIGIN || '*' } });
  io.use(async (socket, next) => {
    try {
      const token = socket.handshake.auth && socket.handshake.auth.token;
      const me = await identify({ headers: { authorization: token ? 'Bearer ' + token : '' } });
      if (!me || me.invalid || me.demo) return next(new Error('unauthorized'));
      socket.data.me = me;
      next();
    } catch (e) {
      next(new Error('unauthorized'));
    }
  });
  io.on('connection', (socket) => {
    socket.join('user:' + socket.data.me.id);
  });
  return io;
}

// Deliver to the sockets of this pod. Safe to call before init.
function deliver(kind, userId, event, data) {
  if (!io) return;
  if (kind === 'to') {
    if (userId) io.to('user:' + String(userId)).emit(event, data);
  } else {
    io.emit(event, data);
  }
}

// Tell the other pods. Fire and forget: a problem with the relay must never fail a request.
function publish(kind, userId, event, data) {
  if (!events) return;
  events
    .insertOne({ origin: POD_ID, kind, userId: userId ? String(userId) : null, event, data, at: new Date() })
    .catch((e) => warnOnce('Realtime relay: could not publish an event: ' + e.message));
}

// Send an event to one user (all their open devices, on every pod). Safe to call before init.
function emitTo(userId, event, data) {
  if (!userId) return;
  deliver('to', userId, event, data);
  publish('to', userId, event, data);
}

// Send an event to every connected app on every pod (NFR-02: availability changes visible within 2 seconds).
function broadcast(event, data) {
  deliver('all', null, event, data);
  publish('all', null, event, data);
}

// An event that another pod wrote: hand it to this pod's sockets.
function applyRemote(doc) {
  if (!doc || !doc.event || doc.origin === POD_ID) return;
  deliver(doc.kind === 'to' ? 'to' : 'all', doc.userId, doc.event, doc.data);
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function ensureCollection() {
  const db = mongoose.connection.db;
  try {
    await db.createCollection(COLLECTION, { capped: true, size: 1024 * 1024, max: 2000 });
  } catch (e) {
    if (e.code !== 48 && !/already exists/i.test(e.message)) throw e; // 48 = the collection exists
  }
  return db.collection(COLLECTION);
}

// Read the new events until the cursor dies or the relay is stopped.
async function follow(col) {
  // a tailable cursor on an empty capped collection is closed at once, so a marker is always there
  await col.insertOne({ origin: POD_ID, kind: 'boot', userId: null, event: null, data: null, at: new Date() });
  const cursor = col.find({ at: { $gte: new Date(Date.now() - 2000) } }, { tailable: true, awaitData: true, maxAwaitTimeMS: 1000 });
  try {
    while (!relayStopped && !cursor.closed) {
      const doc = await cursor.tryNext(); // null = nothing new within maxAwaitTimeMS
      if (doc) {
        try { applyRemote(doc); } catch (e) { warnOnce('Realtime relay: could not deliver an event: ' + e.message); }
      }
    }
  } finally {
    await cursor.close().catch(() => {});
  }
}

// Start once MongoDB is connected. Keeps running (and reconnecting) until stopRelay().
function startRelay() {
  if (events || relayStopped) return;
  (async () => {
    while (!relayStopped) {
      try {
        const col = await ensureCollection();
        events = col;
        await follow(col);
      } catch (e) {
        if (!relayStopped) warnOnce('Realtime relay: restarting after an error: ' + e.message);
      }
      if (!relayStopped) await sleep(1000);
    }
  })();
}

function stopRelay() {
  relayStopped = true;
  events = null;
}

module.exports = {
  initRealtime, emitTo, broadcast, startRelay, stopRelay,
  // for the unit tests
  _test: { POD_ID, applyRemote, setIo: (x) => { io = x; }, setEvents: (x) => { events = x; } }
};
