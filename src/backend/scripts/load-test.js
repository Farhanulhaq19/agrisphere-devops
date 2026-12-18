// NFR-01 / TC-N1-01 load test: 100 virtual users book machinery, pay, and order inputs at the same time.
// Pass = at least 95% of requests finish within 5 seconds.
//
// Usage (backend running):  npm run load:test            (100 users)
//                           node scripts/load-test.js http://localhost:5000 100
// Afterwards reset the demo data:  npm run seed:demo
//
// It runs on your own computer, so the network is fast. To estimate a 3G phone (1 Mbps) it also
// reports each request's time plus 300 ms round trip and the download time of the response at 1 Mbps.
const BASE = process.argv[2] || 'http://localhost:' + (process.env.PORT || 5000);
const USERS = Number(process.argv[3] || 100);
const PW = process.env.DEMO_PASSWORD || 'Demo@12345';
const LIMIT_MS = 5000;
const RTT_3G = 300; // ms
const BYTES_PER_MS_3G = 1e6 / 8 / 1000; // 1 Mbps

const samples = []; // { action, ms, ms3g, status }

async function call(token, method, path, body, action) {
  const t0 = performance.now();
  let status, bytes = 0, data = null;
  try {
    const r = await fetch(BASE + (path.startsWith('/auth') ? '/api' : '/api/agri') + path, {
      method,
      headers: { 'content-type': 'application/json', ...(token ? { authorization: 'Bearer ' + token } : {}) },
      body: body ? JSON.stringify(body) : undefined
    });
    status = r.status;
    const txt = await r.text();
    bytes = Buffer.byteLength(txt);
    try { data = JSON.parse(txt); } catch { data = null; }
  } catch (e) {
    status = -1;
  }
  const ms = performance.now() - t0;
  const up = body ? Buffer.byteLength(JSON.stringify(body)) : 0;
  if (action) samples.push({ action, ms, ms3g: ms + RTT_3G + (bytes + up) / BYTES_PER_MS_3G, status, msg: data && data.message });
  return { status, data };
}

async function login(email) {
  const r = await call(null, 'POST', '/auth/login', { email, password: PW });
  const t = r.data && r.data.data && r.data.data.token;
  if (!t) throw new Error('Login failed for ' + email + ' (' + r.status + '). Run npm run seed:demo, wait a few minutes if logins are rate-limited.');
  return t;
}

const pct = (arr, p) => { const s = [...arr].sort((a, b) => a - b); return s.length ? s[Math.min(s.length - 1, Math.ceil(p / 100 * s.length) - 1)] : 0; };
const id = (x) => x && (x.id || x._id);
const day = (n) => new Date(Date.now() + n * 864e5).toISOString();

(async () => {
  const tok = {
    farmer: await login('farmer.demo@agrisphere.test'),
    buyer: await login('buyer.demo@agrisphere.test'),
    wh: await login('warehouse.demo@agrisphere.test'),
    supplier: await login('supplier.demo@agrisphere.test'),
    mach: await login('machinery.demo@agrisphere.test')
  };
  const renters = [tok.farmer, tok.buyer, tok.wh, tok.supplier];

  // a machine just for this test, so every virtual user gets their own free day
  const m = (await call(tok.mach, 'POST', '/machinery-owner/machines', { name: 'Load Test Tractor', category: 'Tractor', forRent: true, rentPerDay: 5000, rentPerHour: 800, minHours: 2, location: 'Okara', city: 'Okara' })).data;
  const p = (await call(tok.supplier, 'POST', '/supplier/products', { title: 'Load Test Urea', category: 'Fertilizer', pricePerKg: 100, quantityKg: 1000000, unit: 'kg', crops: ['Wheat'] })).data;
  if (!id(m) || !id(p)) throw new Error('Could not create the test machine / product');

  console.log(`Running ${USERS} virtual users against ${BASE} ...`);
  const tStart = performance.now();
  await Promise.all(Array.from({ length: USERS }, async (_, i) => {
    const me = renters[i % renters.length];
    await call(me, 'GET', '/machinery', null, 'view machinery');
    // FR-13 booking
    const b = (await call(me, 'POST', `/machinery/${id(m)}/book`, { type: 'rent', startAt: day(40 + i * 2), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03001234567' }, 'book machinery')).data;
    if (id(b)) {
      await call(tok.mach, 'PATCH', `/machinery-bookings/${id(b)}/respond`, { action: 'accept' }, 'accept booking');
      // FR-15 payment
      await call(me, 'POST', `/machinery-bookings/${id(b)}/pay`, { method: 'Cash', amount: 5000 }, 'pay booking');
    }
    // FR-44 / FR-51 ordering (a supplier does not buy its own product)
    const buyer = me === tok.supplier ? tok.farmer : me;
    await call(buyer, 'POST', '/cart', { listingId: id(p), qtyKg: 10 }, 'add to cart');
    await call(buyer, 'POST', '/orders', { name: 'Load Test', phone: '03001234567', city: 'Okara', address: 'House 1, Chak 12, Okara', payment: 'COD', deliveryType: 'delivery' }, 'place order');
  }));
  const total = (performance.now() - tStart) / 1000;

  // clean up the test machine and product
  await call(tok.mach, 'DELETE', `/machinery-owner/machines/${id(m)}`);
  await call(tok.supplier, 'DELETE', `/supplier/products/${id(p)}`);

  const ok = samples.filter(s => s.status >= 200 && s.status < 500);
  const errors = samples.length - ok.length;
  for (const s of samples.filter(x => !(x.status >= 200 && x.status < 500))) console.log(`  server error: ${s.action} -> ${s.status} ${s.msg || ''}`);
  const ms = samples.map(s => s.ms), ms3g = samples.map(s => s.ms3g);
  const within = ms.filter(x => x <= LIMIT_MS).length / ms.length * 100;
  const within3g = ms3g.filter(x => x <= LIMIT_MS).length / ms3g.length * 100;

  console.log('\nAction             Requests   Median   95th pct   95th pct on 3G (est.)');
  for (const a of [...new Set(samples.map(s => s.action))]) {
    const r = samples.filter(s => s.action === a);
    console.log(`${a.padEnd(18)} ${String(r.length).padStart(8)} ${String(Math.round(pct(r.map(x => x.ms), 50))).padStart(6)} ms ${String(Math.round(pct(r.map(x => x.ms), 95))).padStart(7)} ms ${String(Math.round(pct(r.map(x => x.ms3g), 95))).padStart(10)} ms`);
  }
  console.log(`\nAll requests: ${samples.length} in ${total.toFixed(1)} s, server errors: ${errors}`);
  console.log(`95th percentile: ${Math.round(pct(ms, 95))} ms (local), ${Math.round(pct(ms3g, 95))} ms (3G estimate)`);
  console.log(`Finished within 5 s: ${within.toFixed(1)}% (local), ${within3g.toFixed(1)}% (3G estimate)`);
  const pass = errors === 0 && within3g >= 95;
  console.log(`\nNFR-01 ${pass ? 'PASS' : 'FAIL'}: ${USERS} concurrent users, at least 95% of requests within 5 s`);
  process.exit(pass ? 0 : 1);
})().catch(e => { console.error(e.message); process.exit(1); });
