// Fertilizer calculator (module: agri_inputs): bags per acre for common crops in Punjab.
// General guidance from typical extension advice (50 kg bags); a soil test gives the exact dose.
const PLAN = {
  Wheat:     { DAP: 1,   Urea: 2,   SOP: 0,   note: 'DAP at sowing; Urea in two splits (1st and 2nd irrigation).' },
  Rice:      { DAP: 1,   Urea: 1.5, SOP: 0.5, note: 'DAP at transplanting; Urea in two splits at 15 and 35 days.' },
  Maize:     { DAP: 1.5, Urea: 3,   SOP: 1,   note: 'DAP and SOP at sowing; Urea in three splits.' },
  Cotton:    { DAP: 1,   Urea: 2.5, SOP: 0.5, note: 'DAP at sowing; Urea from first irrigation till flowering.' },
  Sugarcane: { DAP: 2,   Urea: 4,   SOP: 1,   note: 'DAP and SOP at planting; Urea in three splits up to June.' },
  Potato:    { DAP: 2,   Urea: 2,   SOP: 2,   note: 'All DAP and SOP at sowing; Urea at earthing up.' },
  Vegetables:{ DAP: 1,   Urea: 1.5, SOP: 1,   note: 'DAP and SOP at sowing; Urea in small splits.' }
};
const NAMES = { DAP: 'DAP', Urea: 'Urea', SOP: 'SOP' };

function planFor(crop, acres) {
  const key = Object.keys(PLAN).find(k => k.toLowerCase() === String(crop || '').trim().toLowerCase());
  if (!key) return null;
  const a = Math.max(0.25, Math.min(1000, Number(acres) || 1));
  const p = PLAN[key];
  const items = Object.keys(NAMES)
    .filter(n => p[n] > 0)
    .map(n => ({ product: n, perAcre: p[n], bags: Math.ceil(p[n] * a) }));
  return { crop: key, acres: a, note: p.note, items };
}

module.exports = { planFor, CROPS: Object.keys(PLAN) };
