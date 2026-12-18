// Live updates across API pods: events are delivered locally at once and written to the shared
// MongoDB collection, and events written by another pod are replayed to this pod's sockets.
const test = require('node:test');
const assert = require('node:assert/strict');
const realtime = require('../services/realtime.service');

const { POD_ID, applyRemote, setIo, setEvents } = realtime._test;

// a stand-in for the socket.io server that records what it was asked to send
function fakeIo() {
  const sent = [];
  return {
    sent,
    emit: (event, data) => sent.push({ to: 'everyone', event, data }),
    to: (room) => ({ emit: (event, data) => sent.push({ to: room, event, data }) })
  };
}

// a stand-in for the capped collection
function fakeCollection(fail) {
  const docs = [];
  return {
    docs,
    insertOne: (doc) => (fail ? Promise.reject(new Error('db down')) : (docs.push(doc), Promise.resolve({})))
  };
}

test('emitTo sends to the user room on this pod and publishes it for the other pods', () => {
  const io = fakeIo(); const col = fakeCollection();
  setIo(io); setEvents(col);
  realtime.emitTo('u1', 'notification', { id: 'n1', title: 'Hi' });
  assert.deepEqual(io.sent, [{ to: 'user:u1', event: 'notification', data: { id: 'n1', title: 'Hi' } }]);
  assert.equal(col.docs.length, 1);
  assert.equal(col.docs[0].origin, POD_ID);
  assert.equal(col.docs[0].kind, 'to');
  assert.equal(col.docs[0].userId, 'u1');
  assert.equal(col.docs[0].event, 'notification');
  assert.ok(col.docs[0].at instanceof Date);
});

test('broadcast sends to everyone on this pod and publishes it for the other pods', () => {
  const io = fakeIo(); const col = fakeCollection();
  setIo(io); setEvents(col);
  realtime.broadcast('catalog:changed', { kind: 'machinery' });
  assert.deepEqual(io.sent, [{ to: 'everyone', event: 'catalog:changed', data: { kind: 'machinery' } }]);
  assert.equal(col.docs[0].kind, 'all');
  assert.equal(col.docs[0].userId, null);
});

test('emitTo without a user does nothing', () => {
  const io = fakeIo(); const col = fakeCollection();
  setIo(io); setEvents(col);
  realtime.emitTo(null, 'notification', {});
  assert.equal(io.sent.length, 0);
  assert.equal(col.docs.length, 0);
});

test('events written by another pod are replayed to this pod', () => {
  const io = fakeIo();
  setIo(io); setEvents(null);
  applyRemote({ origin: 'other-pod', kind: 'to', userId: 'u7', event: 'chat', data: { text: 'salam' } });
  applyRemote({ origin: 'other-pod', kind: 'all', userId: null, event: 'catalog:changed', data: { kind: 'listing' } });
  assert.deepEqual(io.sent, [
    { to: 'user:u7', event: 'chat', data: { text: 'salam' } },
    { to: 'everyone', event: 'catalog:changed', data: { kind: 'listing' } }
  ]);
});

test('this pod ignores its own events, boot markers and malformed documents', () => {
  const io = fakeIo();
  setIo(io); setEvents(null);
  applyRemote({ origin: POD_ID, kind: 'all', event: 'catalog:changed', data: {} }); // own event: already delivered
  applyRemote({ origin: 'other-pod', kind: 'boot', event: null, data: null });       // marker document
  applyRemote(null);
  applyRemote({ origin: 'other-pod', kind: 'to', userId: null, event: 'chat', data: {} }); // no user to send to
  assert.equal(io.sent.length, 0);
});

test('a failing relay never breaks or delays the request that raised the event', async () => {
  const io = fakeIo();
  setIo(io); setEvents(fakeCollection(true));
  assert.doesNotThrow(() => realtime.broadcast('catalog:changed', { kind: 'warehouse' }));
  await new Promise((resolve) => setImmediate(resolve)); // lets the rejected insert settle: no unhandled rejection
  assert.equal(io.sent.length, 1); // the sockets on this pod still got it
});

test('without a database connection events stay local', () => {
  const io = fakeIo();
  setIo(io); setEvents(null);
  realtime.broadcast('catalog:changed', { kind: 'listing' });
  assert.equal(io.sent.length, 1);
});

test('after the tests the module is left without sockets', () => {
  setIo(null); setEvents(null);
  assert.doesNotThrow(() => realtime.broadcast('x', {}));
});
