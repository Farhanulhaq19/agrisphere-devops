// Pre-demo check: runs the main flow of Machinery, Warehouse, Fertilizer Supplier and Marketplace
// with the demo accounts. Usage: npm run demo:check   (then npm run seed:demo to reset the data)
const BASE = process.argv[2] || 'http://localhost:' + (process.env.PORT || 5000);
const PW = process.argv[3] || process.env.DEMO_PASSWORD || 'Demo@12345';
let pass = 0, fail = 0;
const tok = {};

async function call(who, method, path, body) {
  const r = await fetch(BASE + (path.startsWith('/auth') ? '/api' : '/api/agri') + path, {
    method,
    headers: { 'content-type': 'application/json', ...(tok[who] ? { authorization: 'Bearer ' + tok[who] } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  let data; try { data = await r.json(); } catch { data = null; }
  return { s: r.status, d: data };
}
async function step(fr, label, who, method, path, body) {
  const r = await call(who, method, path, body);
  const ok = r.s >= 200 && r.s < 300;
  ok ? pass++ : fail++;
  console.log(`${ok ? 'PASS' : 'FAIL'} ${fr.padEnd(6)} ${who.padEnd(9)} ${label}${ok ? '' : `  -> ${r.s} ${JSON.stringify(r.d).slice(0, 160)}`}`);
  return r.d;
}
// a step that must be refused (wrong input) — passes when the server says no
async function refuse(fr, label, who, method, path, body) {
  const r = await call(who, method, path, body);
  const ok = r.s >= 400 && r.s < 500;
  ok ? pass++ : fail++;
  console.log(`${ok ? 'PASS' : 'FAIL'} ${fr.padEnd(6)} ${who.padEnd(9)} ${label}${ok ? ` (refused: ${(r.d && r.d.message) || r.s})` : '  -> was accepted'}`);
}
const id = (x) => x && (x.id || x._id);
const list = (x) => (Array.isArray(x) ? x : (x && (x.items || x.machines || x.warehouses || x.bookings || x.products || x.orders || x.listings || x.offers)) || []);
const soon = (d) => new Date(Date.now() + d * 864e5).toISOString();

(async () => {
  for (const [who, email] of [['farmer', 'farmer.demo'], ['buyer', 'buyer.demo'], ['supplier', 'supplier.demo'], ['mach', 'machinery.demo'], ['wh', 'warehouse.demo']]) {
    const r = await call(who, 'POST', '/auth/login', { email: email + '@agrisphere.test', password: PW });
    tok[who] = r.d && ((r.d.data && r.d.data.token) || r.d.token);
    console.log(`${tok[who] ? 'PASS' : 'FAIL'} login  ${who.padEnd(9)} ${email}${tok[who] ? '' : '  -> ' + r.s + ' ' + JSON.stringify(r.d)}`);
    tok[who] ? pass++ : fail++;
  }

  console.log('\n--- Registration and login');
  {
    // sign-up asks only for the email (verified with a code); the phone is asked at the first order
    const r = await call('x', 'POST', '/auth/signup', { name: 'Email Only', email: 'email.only@agrisphere.test', password: 'Strong@123', role: 'Farmer' });
    const ok = r.s >= 200 && r.s < 300 && r.d && r.d.data && r.d.data.needsVerification;
    ok ? pass++ : fail++;
    console.log(`${ok ? 'PASS' : 'FAIL'} FR-01  x         signs up with email only (no phone), code sent${ok ? '' : '  -> ' + r.s + ' ' + JSON.stringify(r.d)}`);
  }
  {
    const r = await call('x', 'POST', '/auth/login', { email: 'farmer.demo@agrisphere.test', password: PW });
    const ok = !!(r.d && r.d.data && r.d.data.token);
    ok ? pass++ : fail++;
    console.log(`${ok ? 'PASS' : 'FAIL'} FR-02  farmer    logs in with email and password${ok ? '' : '  -> ' + r.s + ' ' + JSON.stringify(r.d)}`);
  }
  await refuse('FR-02', 'wrong password shows an error', 'x', 'POST', '/auth/login', { email: 'farmer.demo@agrisphere.test', password: 'Wrong@1234' });
  await refuse('FR-01', 'email already registered', 'x', 'POST', '/auth/signup', { name: 'Test User', email: 'farmer.demo@agrisphere.test', password: 'Strong@123', role: 'Farmer' });
  await refuse('FR-01', 'weak password rejected', 'x', 'POST', '/auth/signup', { name: 'Test User', email: 'weak.check@agrisphere.test', password: 'password1', role: 'Farmer' });
  await refuse('FR-03', 'wrong mobile number on profile refused', 'farmer', 'PUT', '/profile', { phone: '12345' });
  await step('FR-03', 'user updates profile', 'farmer', 'PUT', '/profile', { city: 'Okara' });

  console.log('\n--- Machinery');
  const m = await step('FR-04', 'owner adds a machine', 'mach', 'POST', '/machinery-owner/machines', { name: 'Demo Rotavator', category: 'Rotavator', forRent: true, rentPerDay: 6000, rentPerHour: 900, minHours: 2, location: 'Okara', city: 'Okara', description: 'Test machine' });
  await step('FR-05', 'owner updates machine status', 'mach', 'PATCH', `/machinery-owner/machines/${id(m)}/status`, { status: 'available' });
  const ms = list(await step('FR-12', 'farmer views all machinery', 'farmer', 'GET', '/machinery'));
  const target = id(m) || id(ms.find((x) => x.status === 'available'));
  const bk = await step('FR-13', 'farmer books a slot', 'farmer', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(3), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara, Chak 12', phone: '03001234567', notes: 'Wheat field' });
  await step('FR-06', 'owner views schedule', 'mach', 'GET', '/machinery-owner/schedule');
  await step('FR-07', 'owner accepts the request', 'mach', 'PATCH', `/machinery-bookings/${id(bk)}/respond`, { action: 'accept' });
  await step('FR-11', 'owner starts the job', 'mach', 'PATCH', `/machinery-bookings/${id(bk)}/progress`, { status: 'in_progress' });
  await step('FR-14', 'farmer tracks booking', 'farmer', 'GET', `/machinery-bookings/${id(bk)}`);
  await step('FR-11', 'owner completes the job', 'mach', 'PATCH', `/machinery-bookings/${id(bk)}/progress`, { status: 'completed' });
  await step('FR-15', 'farmer pays', 'farmer', 'POST', `/machinery-bookings/${id(bk)}/pay`, { method: 'Cash', amount: 1 });
  await step('FR-08', 'owner views earnings', 'mach', 'GET', '/machinery-owner/earnings');
  await step('FR-16', 'farmer booking history', 'farmer', 'GET', '/machinery-bookings/mine');
  await step('FR-17', 'farmer rates', 'farmer', 'POST', `/machinery-bookings/${id(bk)}/rate`, { stars: 5, rating: 5, comment: 'Good work' });
  const tech = await step('FR-09', 'owner adds a technician', 'mach', 'POST', '/machinery-owner/technicians', { name: 'Akram Ali', phone: '03111234567', skill: 'Tractor driver', skills: ['Tractor'] });
  await step('FR-10', 'owner logs maintenance', 'mach', 'POST', '/machinery-owner/maintenance', { technicianId: id(tech), machineId: id(m) || target, type: 'Oil change', title: 'Oil change', dueAt: soon(10), date: soon(10), cost: 2500 });

  console.log('\n--- Warehouse');
  const w = await step('FR-24', 'owner adds a warehouse', 'wh', 'POST', '/warehouse-owner/warehouses', { name: 'Demo Cold Store', city: 'Okara', location: 'Okara', address: 'GT Road, Okara', capacityTons: 500, availableTons: 500, ratePerTonDay: 40, pricePerTonMonth: 1200, storageTypes: ['Cold Storage', 'Dry Store'], minTons: 1 });
  await step('FR-25', 'owner edits the warehouse', 'wh', 'PUT', `/warehouse-owner/warehouses/${id(w)}`, { ...w, description: 'Updated' });
  await step('FR-26', 'owner adds labour', 'wh', 'POST', '/warehouse-owner/labour', { name: 'Bashir', phone: '03221234567', role: 'Loader', skill: 'Loading', dailyWage: 1500 });
  const ws = list(await step('FR-30', 'farmer views warehouses', 'farmer', 'GET', '/warehouses'));
  const wid = id(w) || id(ws[0]);
  const sb = await step('FR-31', 'farmer requests space', 'farmer', 'POST', `/warehouses/${wid}/request`, { crop: 'Potato', quantityTons: 5, days: 60, startDate: soon(2), storageType: (w && (w.storageTypes || [])[0]) || 'Cold Storage', needLoading: true, phone: '03001234567' });
  await step('FR-33', 'machinery owner requests space', 'mach', 'POST', `/warehouses/${wid}/request`, { crop: 'Wheat', quantityTons: 2, days: 30, startDate: soon(2), storageType: (w && (w.storageTypes || [])[0]) || 'Cold Storage', phone: '03001234567' });
  await step('FR-37', 'supplier requests space', 'supplier', 'POST', `/warehouses/${wid}/request`, { crop: 'Urea bags', quantityTons: 3, days: 30, startDate: soon(2), storageType: (w && (w.storageTypes || [])[0]) || 'Cold Storage', phone: '03001234567' });
  await step('FR-27', 'owner approves request', 'wh', 'PATCH', `/storage-bookings/${id(sb)}/respond`, { action: 'approve' });
  await step('FR-29', 'owner marks loaded/stored', 'wh', 'PATCH', `/storage-bookings/${id(sb)}/stored`, { tons: 5 });
  await step('FR-27', 'owner adds a reading', 'wh', 'POST', `/storage-bookings/${id(sb)}/readings`, { temperature: 4, humidity: 85, tempC: 4 });
  await step('FR-32', 'farmer monitors stock', 'farmer', 'GET', `/storage-bookings/${id(sb)}`);
  await step('FR-28', 'farmer pays storage', 'farmer', 'POST', `/storage-bookings/${id(sb)}/pay`, { method: 'Cash', amount: 1000 });
  await step('FR-28', 'owner views payments', 'wh', 'GET', '/warehouse-owner/payments');
  await step('FR-29', 'owner releases stock', 'wh', 'PATCH', `/storage-bookings/${id(sb)}/release`, {});

  console.log('\n--- Fertilizer supplier');
  const p = await step('FR-39', 'supplier adds fertilizer', 'supplier', 'POST', '/supplier/products', { title: 'Demo DAP 50kg', category: 'Fertilizer', pricePerKg: 260, price: 13000, quantityKg: 1000, stock: 20, unit: 'bag', brand: 'Engro', location: 'Okara' });
  await step('FR-40', 'supplier updates stock/price', 'supplier', 'PATCH', `/supplier/products/${id(p)}`, { pricePerKg: 250, quantityKg: 900 });
  const mk = list(await step('FR-43', 'farmer views inputs', 'farmer', 'GET', '/listings?kind=input&category=Fertilizer'));
  const pid = id(p) || id(mk[0]);
  await step('FR-44', 'farmer adds input to cart', 'farmer', 'POST', '/cart', { listingId: pid, listing: pid, qtyKg: 50 });
  const ord = await step('FR-44', 'farmer places order (COD)', 'farmer', 'POST', '/orders', { name: 'Demo Farmer', phone: '03001234567', city: 'Okara', address: 'House 1, Chak 12, Okara', payment: 'COD', deliveryType: 'delivery' });
  const so = list(await step('FR-41', 'supplier sees input orders', 'supplier', 'GET', '/supplier/orders'));
  const oid = id(Array.isArray(ord) ? ord[0] : (ord && ord.orders ? ord.orders[0] : ord)) || id(so[0]);
  await step('FR-41', 'supplier accepts order', 'supplier', 'PATCH', `/orders/${oid}/status`, { status: 'confirmed' });
  await step('FR-45', 'farmer requests expert', 'farmer', 'POST', '/queries', { subject: 'Wheat fertilizer', details: 'Which fertilizer should I use for wheat at the tillering stage?', crop: 'Wheat' });
  await step('FR-43', 'farmer filters inputs by crop', 'farmer', 'GET', '/listings?kind=input&crop=Wheat');
  await step('FR-41', 'supplier dispatches order', 'supplier', 'PATCH', `/orders/${oid}/status`, { status: 'picked_up' });
  await step('FR-41', 'supplier marks delivered', 'supplier', 'PATCH', `/orders/${oid}/status`, { status: 'out_for_delivery' });
  await step('FR-52', 'buyer confirms received', 'farmer', 'PATCH', `/orders/${oid}/status`, { status: 'delivered' });
  await step('FR-44', 'farmer orders again', 'farmer', 'POST', '/cart', { listingId: pid, qtyKg: 10 });
  const o2 = await step('FR-44', 'second order placed', 'farmer', 'POST', '/orders', { name: 'Demo Farmer', phone: '03001234567', city: 'Okara', address: 'House 1, Chak 12, Okara', payment: 'COD', deliveryType: 'delivery' });
  await step('FR-41', 'supplier rejects an order', 'supplier', 'PATCH', `/orders/${id(o2)}/status`, { status: 'rejected' });
  await step('FR-42', 'supplier sees expert queries', 'supplier', 'GET', '/expert/queries');
  const sv = await step('FR-42', 'supplier adds expert service', 'supplier', 'POST', '/supplier/services', { title: 'Soil testing', fee: 1500, crops: ['Wheat', 'Rice'], description: 'Lab test with fertilizer plan' });
  await step('FR-45', 'farmer finds service for wheat', 'farmer', 'GET', '/expert-services?crop=Wheat');
  const rq = await step('FR-45', 'farmer requests the expert', 'farmer', 'POST', `/expert-services/${id(sv)}/request`, { crop: 'Wheat', message: 'Need a soil test before sowing wheat' });
  await step('FR-47', 'farmer edits the request', 'farmer', 'PATCH', `/expert-requests/${id(rq)}`, { message: 'Need a soil test on 5 acres before sowing wheat' });
  await step('FR-42', 'supplier accepts the request', 'supplier', 'PATCH', `/expert-requests/${id(rq)}/respond`, { action: 'accept' });
  const rq2 = await step('FR-45', 'farmer sends a second request', 'farmer', 'POST', `/expert-services/${id(sv)}/request`, { crop: 'Rice', message: 'Check soil for rice nursery please' });
  await step('FR-42', 'supplier rejects a request', 'supplier', 'PATCH', `/expert-requests/${id(rq2)}/respond`, { action: 'reject' });
  await step('FR-47', 'farmer sees request statuses', 'farmer', 'GET', '/expert-requests/mine');
  await step('FR-54', 'farmer gets notifications', 'farmer', 'GET', '/notifications');

  console.log('\n--- Marketplace (farmer + market person)');
  const l = await step('FR-46', 'farmer lists produce', 'farmer', 'POST', '/listings', { title: 'Demo Basmati Rice', category: 'Grains', pricePerKg: 180, quantityKg: 2000, location: 'Okara', grade: 'A', phone: '03001234567' });
  await step('FR-49', 'market person views products', 'buyer', 'GET', '/listings?kind=produce');
  const of = await step('FR-50', 'market person makes offer', 'buyer', 'POST', `/listings/${id(l)}/offers`, { pricePerKg: 165, qtyKg: 500, message: 'Can pick up Friday' });
  await step('FR-46', 'farmer counters (negotiate)', 'farmer', 'PATCH', `/offers/${id(of)}/respond`, { action: 'counter', pricePerKg: 172 });
  await step('FR-50', 'market person accepts counter', 'buyer', 'PATCH', `/offers/${id(of)}/respond`, { action: 'accept' });
  await step('FR-47', 'farmer manages requests', 'farmer', 'GET', '/offers');
  await step('FR-52', 'market person manages orders', 'buyer', 'GET', '/orders');
  await step('FR-47', 'farmer sees sales', 'farmer', 'GET', '/orders/sales');
  await step('FR-48', 'market person adds product', 'buyer', 'POST', '/listings', { title: 'Demo Onion lot', category: 'Vegetables', pricePerKg: 90, quantityKg: 800, location: 'Lahore', phone: '03001234567' });
  const mpb = await step('FR-22', 'market person books machinery', 'buyer', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(9), quantity: 1, rateUnit: 'day', fieldLocation: 'Lahore', phone: '03001234567' });
  await step('FR-07', 'owner accepts market person booking', 'mach', 'PATCH', `/machinery-bookings/${id(mpb)}/respond`, { action: 'accept' });
  await refuse('FR-13', 'same slot booked twice is refused', 'wh', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(9), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03001234567' });
  await step('FR-35', 'market person requests space', 'buyer', 'POST', `/warehouses/${wid}/request`, { crop: 'Onion', quantityTons: 2, days: 20, startDate: soon(3), storageType: (w && (w.storageTypes || [])[0]) || 'Cold Storage', phone: '03001234567' });
  await step('FR-19', 'warehouse owner books machinery', 'wh', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(12), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03001234567' });

  console.log('\n--- Holds (cart 30 min, requests 30 min) and warehouse space');
  {
    const stock = async () => { const r = await call('farmer', 'GET', `/listings/${pid}`); return Number(r.d && r.d.quantityKg); };
    const before = await stock();
    const c = await step('HOLD', 'add 20 kg to cart', 'buyer', 'POST', '/cart', { listingId: pid, qtyKg: 20 });
    const held = await stock();
    let good = held === before - 20;
    good ? pass++ : fail++;
    console.log(`${good ? 'PASS' : 'FAIL'} HOLD   buyer     cart holds the stock (${before} -> ${held})`);
    const line = ((c && c.items) || []).find(i => i.listingId === String(pid));
    good = !!line && line.secondsLeft > 0;
    good ? pass++ : fail++;
    console.log(`${good ? 'PASS' : 'FAIL'} HOLD   buyer     cart shows time left (${line ? line.secondsLeft : '-'} s)`);
    const holdMin = Number(c && c.holdMinutes);
    if (holdMin && holdMin <= 0.2) {
      await new Promise(r => setTimeout(r, holdMin * 60000 + 1500));
      const after = await call('buyer', 'GET', '/cart');
      const back = await stock();
      good = back === before && !((after.d && after.d.items) || []).some(i => i.listingId === String(pid));
      good ? pass++ : fail++;
      console.log(`${good ? 'PASS' : 'FAIL'} HOLD   buyer     after ${holdMin * 60} s the item left the cart and stock went back (${back})`);
    } else {
      await call('buyer', 'DELETE', `/cart/${line && line.id}`);
      const back = await stock();
      good = back === before;
      good ? pass++ : fail++;
      console.log(`${good ? 'PASS' : 'FAIL'} HOLD   buyer     removing from cart gives the stock back (${back})  [timed release: start the server with CART_HOLD_MIN=0.1 to test]`);
    }
    const mb = await step('HOLD', 'machinery request shows slot hold', 'farmer', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(60), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03001234567' });
    good = mb && mb.secondsLeft > 0;
    good ? pass++ : fail++;
    console.log(`${good ? 'PASS' : 'FAIL'} HOLD   farmer    slot held for ${mb ? Math.round(mb.secondsLeft / 60) : '-'} min while the owner decides`);

    // many farmers share one warehouse; each storage type has its own space; only overlapping dates count
    const w2 = await step('SPACE', 'owner adds Cold 10 t + Dry 50 t', 'wh', 'POST', '/warehouse-owner/warehouses', { name: 'Space Test Store', city: 'Okara', ratePerTonDay: 40, minTons: 1, storageTypes: ['Cold Storage', 'Dry Store'], spaces: [{ storageType: 'Cold Storage', tons: 10 }, { storageType: 'Dry Store', tons: 50 }], capacityTons: 60 });
    const req = (who, type, tons, startDay, days) => call(who, 'POST', `/warehouses/${id(w2)}/request`, { crop: 'Potato', quantityTons: tons, days, startDate: soon(startDay), storageType: type, phone: '03001234567' });
    const r1 = await req('farmer', 'Cold Storage', 8, 2, 30);
    const r2 = await req('buyer', 'Cold Storage', 5, 2, 30);
    const r3 = await req('buyer', 'Cold Storage', 5, 40, 20);
    const r4 = await req('supplier', 'Dry Store', 40, 2, 30);
    const sp = await call('farmer', 'GET', `/warehouses/${id(w2)}?from=${soon(5).slice(0, 10)}&days=10`);
    const cold = ((sp.d && sp.d.space) || []).find(x => x.storageType === 'Cold Storage');
    for (const [ok, label] of [
      [r1.s === 201, 'farmer books 8 t of Cold Storage'],
      [r2.s === 409, `second farmer refused 5 t Cold Storage on the same dates (${r2.d && r2.d.message})`],
      [r3.s === 201, 'same 5 t accepted for later dates (date-aware)'],
      [r4.s === 201, '40 t Dry Store booked alongside (own space per type)'],
      [cold && cold.freeTons === 2, `page shows ${cold ? cold.freeTons : '-'} t Cold Storage free for those dates`]
    ]) {
      ok ? pass++ : fail++;
      console.log(`${ok ? 'PASS' : 'FAIL'} SPACE  ${label}`);
    }
  }

  console.log('\n--- Improvements: calculator, calendars, storage sale, receipt, alerts, group booking, usage');
  {
    const ok = (good, tag, label) => { good ? pass++ : fail++; console.log(`${good ? 'PASS' : 'FAIL'} ${tag.padEnd(6)} ${label}`); };
    // fertilizer calculator: 5 acres of wheat -> 5 bags DAP + 10 bags Urea, with suppliers in stock
    const plan = await step('CALC', 'fertilizer plan for 5 acres of wheat', 'farmer', 'GET', '/fertilizer-plan?crop=Wheat&acres=5');
    const dap = ((plan && plan.items) || []).find(i => i.product === 'DAP');
    const urea = ((plan && plan.items) || []).find(i => i.product === 'Urea');
    ok(dap && dap.bags === 5 && urea && urea.bags === 10, 'CALC', `bags worked out (DAP ${dap && dap.bags}, Urea ${urea && urea.bags})`);
    ok(dap && dap.offers.length > 0 && plan.cheapestTotal > 0, 'CALC', `cheapest suppliers found, total Rs ${plan && plan.cheapestTotal}`);
    await refuse('CALC', 'unknown crop refused', 'farmer', 'GET', '/fertilizer-plan?crop=Banana&acres=2');

    // availability calendars
    const mc = await step('CAL', 'machine page has booked slots', 'farmer', 'GET', `/machinery/${target}`);
    ok(Array.isArray(mc && mc.bookedSlots), 'CAL', `machine calendar data (${mc && mc.bookedSlots ? mc.bookedSlots.length : 0} booked slots)`);
    const wcal = await step('CAL', 'warehouse free space by day', 'farmer', 'GET', `/warehouses/${wid}/calendar?days=35`);
    const t0 = wcal && wcal.types && Object.values(wcal.types)[0];
    ok(t0 && t0.free.length === 35, 'CAL', `35 days of free tons per storage type (${wcal ? Object.keys(wcal.types).join(', ') : '-'})`);

    // sell from storage + receipt + reading alert + price alert
    const wtype = (w && (w.storageTypes || [])[0]) || 'Cold Storage';
    const s2 = await step('STORE', 'farmer stores 2 t potato', 'farmer', 'POST', `/warehouses/${wid}/request`, { crop: 'Potato', quantityTons: 2, days: 90, startDate: soon(0.01), storageType: wtype, phone: '03001234567' });
    await step('STORE', 'owner approves', 'wh', 'PATCH', `/storage-bookings/${id(s2)}/respond`, { action: 'approve' });
    await step('STORE', 'owner marks stored', 'wh', 'PATCH', `/storage-bookings/${id(s2)}/stored`, { tons: 2 });
    const sold = await step('SELL', 'farmer lists 500 kg from storage', 'farmer', 'POST', `/storage-bookings/${id(s2)}/sell`, { quantityKg: 500, pricePerKg: 70, grade: 'Grade A' });
    ok(sold && sold.fromStorage && sold.fromStorage.bookingId === String(id(s2)), 'SELL', `listing says "collect from ${sold && sold.fromStorage && sold.fromStorage.warehouseName}"`);
    await refuse('SELL', 'cannot list more than is in store', 'farmer', 'POST', `/storage-bookings/${id(s2)}/sell`, { quantityKg: 5000, pricePerKg: 70 });
    const rc = await step('RCPT', 'farmer gets warehouse receipt', 'farmer', 'GET', `/storage-bookings/${id(s2)}/receipt`);
    if (rc && rc.verifyUrl) {
      const good = await (await fetch(rc.verifyUrl)).text();
      const fake = await (await fetch(rc.verifyUrl.replace(/\/[^/]+$/, '/FAKE00000000'))).text();
      ok(good.includes('Genuine') && fake.includes('Not a genuine'), 'RCPT', `QR check page: real receipt genuine, fake one refused (${rc.receiptNo})`);
    } else ok(false, 'RCPT', 'QR check page');
    const rd = await step('ALERT', 'owner adds a 12 °C reading', 'wh', 'POST', `/storage-bookings/${id(s2)}/readings`, { temperature: 12, humidity: 90 });
    const last = rd && (rd.readings || []).slice(-1)[0];
    ok(last && /above the safe/.test(last.alert || ''), 'ALERT', `out-of-range warning: "${last && last.alert}"`);
    const pa = await step('PRICE', 'farmer sets price alert for stored potato', 'farmer', 'POST', '/price-alerts', { crop: 'Potato', targetPrice: 1, storageBookingId: id(s2) });
    await new Promise(r => setTimeout(r, 4500));
    const pl = await call('farmer', 'GET', '/price-alerts');
    const mine = ((pl.d && pl.d.items) || []).find(x => x.id === id(pa));
    if (mine && mine.active === false) ok(true, 'PRICE', `alert reached and farmer told (market Rs ${mine.lastPrice}/kg)`);
    else console.log(`INFO  PRICE  alert saved; it is checked every 5 min (start the server with PRICE_ALERT_EVERY_SEC=3 to see it fire here)`);

    // per-acre price, transport, diesel estimate, group booking with a neighbour
    const am = await step('ACRE', 'owner adds machine priced per acre', 'mach', 'POST', '/machinery-owner/machines', { name: 'Acre Test Tractor', category: 'Tractor', forRent: true, rentPerAcre: 2000, acresPerHour: 2, transportCharge: 1000, fuelLitresPerAcre: 4, city: 'Okara' });
    const gb = await step('ACRE', 'farmer books 10 acres with a neighbour (4 acres)', 'farmer', 'POST', `/machinery/${id(am)}/book`, { type: 'rent', startAt: soon(20), rateUnit: 'acre', quantity: 10, fieldLocation: 'Okara', phone: '03001234567', group: [{ name: 'Aslam', phone: '03007654321', acres: 4 }] });
    ok(gb && gb.total === 21000 && gb.group && gb.group[0].share === 8500 && gb.myShare === 12500, 'ACRE', `total Rs ${gb && gb.total}: neighbour Rs ${gb && gb.group && gb.group[0] && gb.group[0].share}, farmer Rs ${gb && gb.myShare} (transport split)`);
    ok(gb && gb.fuelLitres === 40, 'ACRE', `diesel estimate ${gb && gb.fuelLitres} L`);
    await refuse('ACRE', 'group acres must leave some for the farmer', 'farmer', 'POST', `/machinery/${id(am)}/book`, { type: 'rent', startAt: soon(25), rateUnit: 'acre', quantity: 4, fieldLocation: 'Okara', phone: '03001234567', group: [{ name: 'Aslam', acres: 4 }] });

    // batch number and expiry, verified filter
    await refuse('EXPIRY', 'expired pesticide cannot be listed', 'supplier', 'POST', '/supplier/products', { title: 'Old Spray', category: 'Pesticide', quantityKg: 10, pricePerKg: 900, unit: 'bottle', phone: '03001234567', expiryDate: soon(-5) });
    const fresh = await step('EXPIRY', 'pesticide with batch and expiry listed', 'supplier', 'POST', '/supplier/products', { title: 'Fresh Spray', category: 'Pesticide', quantityKg: 10, pricePerKg: 900, unit: 'bottle', phone: '03001234567', batchNo: 'B-77', expiryDate: soon(300) });
    ok(fresh && fresh.batchNo === 'B-77' && !!fresh.expiryDate, 'EXPIRY', 'batch number and expiry saved');
    const vl = list(await step('VERIFY', 'buyer filters verified suppliers only', 'buyer', 'GET', '/listings?kind=input&verified=1'));
    ok(vl.every(x => x.verified === true), 'VERIFY', `${vl.length} results, all verified`);

    // owner usage charts
    const mu = await step('USAGE', 'machinery owner usage (30 days)', 'mach', 'GET', '/machinery-owner/usage');
    ok(mu && mu.perDay && mu.perDay.length === 30 && mu.machines.length > 0, 'USAGE', `top machine busy ${mu && mu.machines[0] ? mu.machines[0].busyDays : '-'} of 30 days`);
    const wu = await step('USAGE', 'warehouse owner usage (30 days)', 'wh', 'GET', '/warehouse-owner/usage');
    ok(wu && wu.perDay && wu.perDay.length === 30, 'USAGE', `average ${wu && wu.averagePercent}% full`);
  }

  console.log('\n--- Non-functional');
  {
    // TC-N2-02: 10 booking requests for the same slot at the same moment -> exactly 1 accepted, 9 refused
    const who = ['farmer', 'buyer', 'wh', 'supplier', 'farmer', 'buyer', 'wh', 'supplier', 'farmer', 'buyer'];
    const slot = soon(20);
    const rs = await Promise.all(who.map(w => call(w, 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: slot, quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03001234567' })));
    const okN = rs.filter(r => r.s >= 200 && r.s < 300).length;
    const good = okN === 1 && rs.filter(r => r.s === 409).length === 9;
    good ? pass++ : fail++;
    console.log(`${good ? 'PASS' : 'FAIL'} NFR-02 10 users  same slot at once: ${okN} booked, ${10 - okN} refused`);
  }
  {
    // TC-N2-01: owner changes machine availability, another user's app hears it within 2 seconds
    const { io } = require('socket.io-client');
    const sock = io(BASE, { auth: { token: tok.farmer }, transports: ['websocket'], reconnection: false });
    await new Promise((ok) => { sock.on('connect', ok); sock.on('connect_error', ok); setTimeout(ok, 3000); });
    const heard = new Promise((ok) => { sock.on('catalog:changed', (d) => d && d.kind === 'machinery' && ok(Date.now())); setTimeout(() => ok(0), 5000); });
    const t0 = Date.now();
    await call('mach', 'PATCH', `/machinery-owner/machines/${id(m)}/status`, { status: 'maintenance' });
    const t1 = await heard;
    const ms = t1 ? t1 - t0 : -1;
    const good = sock.connected && ms >= 0 && ms <= 2000;
    good ? pass++ : fail++;
    console.log(`${good ? 'PASS' : 'FAIL'} NFR-02 live      availability change seen by another user in ${ms < 0 ? 'never' : ms + ' ms'}`);
    sock.close();
    await call('mach', 'PATCH', `/machinery-owner/machines/${id(m)}/status`, { status: 'available' });
  }
  console.log('\n--- Contact details: asked at the first order, kept on the profile');
  {
    const meOf = async (who) => (await call(who, 'GET', '/me')).d || {};
    const before = await meOf('buyer');
    await call('buyer', 'PUT', '/profile', { phone: '', address: '' }); // like a new email-only account
    const blank = await meOf('buyer');
    await step('CONTACT', 'buyer (no phone yet) adds to cart', 'buyer', 'POST', '/cart', { listingId: pid, qtyKg: 2 });
    await step('CONTACT', 'first order with phone and address', 'buyer', 'POST', '/orders', { name: 'Bilal Traders', phone: '03195082175', city: 'Lahore', address: 'Shop 4, Akbari Mandi, Lahore', payment: 'COD', deliveryType: 'standard' });
    const after = await meOf('buyer');
    const kept = !blank.phone && after.phone === '03195082175' && /Akbari Mandi/.test((after.profile || {}).address || '');
    kept ? pass++ : fail++;
    console.log(`${kept ? 'PASS' : 'FAIL'} CONTACT buyer     phone and address saved on the profile${kept ? '' : '  -> ' + JSON.stringify({ blank: blank.phone, phone: after.phone, address: (after.profile || {}).address })}`);
    if (before.phone) await call('buyer', 'PUT', '/profile', { phone: before.phone, address: (before.profile || {}).address || '' });

    // the number typed on a first machine booking is kept too
    const fBefore = await meOf('farmer');
    await call('farmer', 'PUT', '/profile', { phone: '' });
    const fb = await step('CONTACT', 'farmer (no phone yet) books with a phone', 'farmer', 'POST', `/machinery/${target}/book`, { type: 'rent', startAt: soon(45), quantity: 1, rateUnit: 'day', fieldLocation: 'Okara', phone: '03195082175' });
    const fAfter = await meOf('farmer');
    const fKept = fAfter.phone === '03195082175';
    fKept ? pass++ : fail++;
    console.log(`${fKept ? 'PASS' : 'FAIL'} CONTACT farmer    booking phone saved on the profile${fKept ? '' : '  -> ' + JSON.stringify({ phone: fAfter.phone })}`);
    if (id(fb)) await call('farmer', 'PATCH', `/machinery-bookings/${id(fb)}/cancel`, {});
    if (fBefore.phone) await call('farmer', 'PUT', '/profile', { phone: fBefore.phone });
  }
  console.log(`\n${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
})();
