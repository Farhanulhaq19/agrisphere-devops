// One-at-a-time lock per key (e.g. per machine), so two booking requests that
// arrive at the same moment cannot both pass the "is this slot free?" check.
// NFR-02 / TC-N2-02: 10 users booking the same slot -> exactly one succeeds.
//
// The API runs as several pods in Kubernetes, so the lock has two parts:
//  1. inside one process, requests for the same key wait in an in-memory queue;
//  2. across pods, the holder owns a document in MongoDB's "locks" collection
//     (its _id is the key, so only one insert can succeed). A lease makes the lock
//     expire if the pod that holds it dies.
// Without a database connection (unit tests) only the in-memory queue is used.
const crypto = require('crypto');
const mongoose = require('mongoose');

const LEASE_MS = 15000; // a dead pod's lock is taken over after this
const WAIT_MS = 10000; // stop waiting for a busy lock after this
const tails = new Map();

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function lockCollection() {
  return mongoose.connection.readyState === 1 ? mongoose.connection.collection('locks') : null;
}

async function acquire(col, key) {
  const owner = crypto.randomUUID();
  const giveUpAt = Date.now() + WAIT_MS;
  for (;;) {
    const now = new Date();
    try {
      await col.insertOne({ _id: key, owner, expiresAt: new Date(now.getTime() + LEASE_MS) });
      return owner;
    } catch (e) {
      if (e.code !== 11000) throw e; // only "someone else holds it" is retried
    }
    await col.deleteOne({ _id: key, expiresAt: { $lt: now } }); // holder died: free it
    if (Date.now() > giveUpAt) {
      const busy = new Error('This item is busy right now. Please try again.');
      busy.status = 503;
      throw busy;
    }
    await sleep(20 + Math.floor(Math.random() * 40));
  }
}

async function withLock(key, fn) {
  const prev = tails.get(key) || Promise.resolve();
  let release;
  const mine = new Promise((r) => { release = r; });
  const tail = prev.then(() => mine);
  tails.set(key, tail);
  await prev;
  let col = null;
  let owner = null;
  try {
    col = lockCollection();
    if (col) owner = await acquire(col, key);
    return await fn();
  } finally {
    if (owner) await col.deleteOne({ _id: key, owner }).catch(() => {});
    release();
    if (tails.get(key) === tail) tails.delete(key);
  }
}

module.exports = { withLock };
