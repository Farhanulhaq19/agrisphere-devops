// Ai controller — BUSINESS LOGIC LAYER (module: ai).
// Each function handles one API endpoint declared in routes/ai/ai.routes.js
// and reads / writes data only through the models (data access layer).
// AI features:
//   AgriChatBot  - farming assistant anyone can ask, any time (English / Urdu)
//
// FREE by default. The server picks the first one available (or set AI_PROVIDER in backend/.env):
//   1. ollama    - free AI running on this computer (https://ollama.com). No account, no internet. DEFAULT.
//   2. groq      - free online AI (GROQ_API_KEY from console.groq.com, no card needed).
//   3. anthropic - Claude (paid, optional): ANTHROPIC_API_KEY.
//   4. offline   - built-in farming guide (always works, no AI).

const mongoose = require('mongoose');
const { h, bad, out } = require('../../utils/http');
const { rateLimit } = require('../../middleware/rateLimit.middleware');
const kb = require('../../utils/farmKB');
const { safe } = require('../../utils/safeLog');



const OLLAMA_URL = () => (process.env.OLLAMA_URL || 'http://127.0.0.1:11434').replace(/\/$/, '');
const OLLAMA_MODEL = () => process.env.OLLAMA_MODEL || 'gemma3:4b'; // small, reads photos, runs on a normal laptop
const GROQ_MODEL = () => process.env.GROQ_MODEL || 'llama-3.3-70b-versatile';
const GROQ_VISION_MODEL = () => process.env.GROQ_VISION_MODEL || 'meta-llama/llama-4-scout-17b-16e-instruct';
const CLAUDE_MODEL = 'claude-opus-5-5';

// ---------------------------------------------------------------- storage
const S = mongoose.Schema;
const AiChat = mongoose.models.AgriAiChat || mongoose.model('AgriAiChat', new S({
  user: { type: String, unique: true },
  messages: [{ role: { type: String, enum: ['user', 'assistant'] }, content: String, at: Date, source: String }]
}, { timestamps: true }));


// ---------------------------------------------------------------- which AI is available?
let ollamaOk = null; // cache the check for 60 s
let ollamaAt = 0;
async function ollamaUp() {
  if (ollamaOk !== null && Date.now() - ollamaAt < 60000) return ollamaOk;
  try {
    const r = await fetch(OLLAMA_URL() + '/api/tags', { signal: AbortSignal.timeout(2000) });
    const j = r.ok ? await r.json() : { models: [] };
    const want = OLLAMA_MODEL().split(':')[0];
    ollamaOk = (j.models || []).some(m => String(m.name || '').startsWith(want));
  } catch (e) {
    ollamaOk = false;
  }
  ollamaAt = Date.now();
  return ollamaOk;
}

async function provider() {
  const forced = String(process.env.AI_PROVIDER || '').toLowerCase();
  if (forced === 'offline') return 'offline';
  if (forced === 'ollama') return (await ollamaUp()) ? 'ollama' : 'offline';
  if (forced === 'groq') return process.env.GROQ_API_KEY ? 'groq' : 'offline';
  if (forced === 'anthropic') return process.env.ANTHROPIC_API_KEY ? 'anthropic' : 'offline';
  if (await ollamaUp()) return 'ollama';
  if (process.env.GROQ_API_KEY) return 'groq';
  if (process.env.ANTHROPIC_API_KEY) return 'anthropic';
  return 'offline';
}

// ---------------------------------------------------------------- one function per provider
async function ollamaChat(messages, { images, schema } = {}) {
  const msgs = messages.map(m => ({ ...m }));
  if (images && images.length) msgs[msgs.length - 1].images = images; // base64 without the data: prefix
  const r = await fetch(OLLAMA_URL() + '/api/chat', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      model: OLLAMA_MODEL(), messages: msgs, stream: false, keep_alive: '30m',
      options: { temperature: 0.3, num_ctx: 4096 },
      ...(schema ? { format: schema } : {})
    }),
    signal: AbortSignal.timeout(180000) // a laptop CPU can take a while for photos
  });
  if (!r.ok) throw new Error('Ollama error ' + r.status + ': ' + (await r.text()).slice(0, 200));
  const j = await r.json();
  return String((j.message && j.message.content) || '').trim();
}

async function groqChat(messages, { imageDataUrl, json } = {}) {
  const msgs = messages.map(m => ({ ...m }));
  if (imageDataUrl) {
    const last = msgs[msgs.length - 1];
    last.content = [{ type: 'text', text: last.content }, { type: 'image_url', image_url: { url: imageDataUrl } }];
  }
  const r = await fetch('https://api.groq.com/openai/v1/chat/completions', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + process.env.GROQ_API_KEY },
    body: JSON.stringify({
      model: imageDataUrl ? GROQ_VISION_MODEL() : GROQ_MODEL(), messages: msgs, temperature: 0.3, max_tokens: 2000,
      ...(json ? { response_format: { type: 'json_object' } } : {})
    }),
    signal: AbortSignal.timeout(60000)
  });
  if (r.status === 429) throw bad('The free chatbot limit was reached for a moment. Please try again in a minute.', 429);
  if (!r.ok) throw new Error('Groq error ' + r.status + ': ' + (await r.text()).slice(0, 200));
  const j = await r.json();
  return String((j.choices && j.choices[0] && j.choices[0].message && j.choices[0].message.content) || '').trim();
}

// Claude (optional, paid). Loaded only when used.
async function claudeChat(system, messages) {
  const Anthropic = require('@anthropic-ai/sdk');
  const client = new Anthropic();
  const res = await client.beta.messages.create({
    model: CLAUDE_MODEL, max_tokens: 4000,
    betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default',
    output_config: { effort: 'low' }, system, messages
  });
  if (res.stop_reason === 'refusal') return '';
  return res.content.filter(b => b.type === 'text').map(b => b.text).join('\n').trim();
}

const needUser = (req) => { if (req.me.demo) throw bad('Please log in to use AgriChatBot', 401); };
const chatLimit = rateLimit({ windowMs: 15 * 60 * 1000, max: 40, message: 'Too many questions in a short time. Please wait a few minutes.' });

// ---------------------------------------------------------------- AgriChatBot
const CHAT_SYSTEM = `You are AgriChatBot, the farming assistant inside AgriSphere, an app for farmers, buyers, suppliers, machinery and warehouse owners in Pakistan.

Who you help: small and medium farmers, many with basic literacy, often on a phone in the field. Answer like a friendly, experienced agronomist from Punjab / Sindh / KPK.

How to answer:
- Be practical and short: a direct answer first, then at most 3-6 short bullet points or steps. Use simple words.
- Use local context: Pakistani crops (wheat, rice, cotton, sugarcane, maize, potato, citrus/kinnow, mango, vegetables), local seasons (Rabi / Kharif), local units (acre, maund = 40 kg, bag = 50 kg) and prices in Rs.
- For pesticides and fertilizers give the common active ingredient and typical dose per acre, and always add: read the label, wear protection, respect the waiting period before harvest.
- If a question needs a photo, a soil test, or a site visit, say so and suggest "Ask an Expert" in the app.
- If you are not sure, say so honestly instead of guessing. Never invent prices, laws or brand claims; for current market rates point to the AgriSphere marketplace or local mandi.
- You can also explain how to use AgriSphere: selling produce, checkout with Cash / Easypaisa / card, renting machinery, booking warehouse space, chatting with sellers.
- Stay on farming, food, livestock, rural business and the app. Politely decline unrelated requests.
- Reply in the same language as the user. If the user writes in Urdu or Roman Urdu, reply in simple Urdu.`;

function alternate(list) {
  const outList = [];
  for (const m of list) {
    const last = outList[outList.length - 1];
    if (last && last.role === m.role) last.content += '\n\n' + m.content;
    else outList.push({ role: m.role, content: m.content });
  }
  while (outList.length && outList[0].role !== 'user') outList.shift();
  return outList;
}

const getAiChat = h(async (req, res) => {
  needUser(req);
  const c = await AiChat.findOne({ user: req.me.id });
  const p = await provider();
  res.json({ items: c ? c.messages.slice(-60).map(m => ({ role: m.role, content: m.content, at: m.at, source: m.source })) : [], ready: true, provider: p });
});

const removeAiChat = h(async (req, res) => {
  needUser(req);
  await AiChat.deleteOne({ user: req.me.id });
  res.json({ ok: true });
});

const createAiChat = h(async (req, res) => {
  needUser(req);
  const text = String((req.body || {}).text || '').trim().slice(0, 2000);
  if (!text) throw bad('Type your question');
  const urdu = (req.body || {}).lang === 'ur';
  const c = (await AiChat.findOne({ user: req.me.id })) || new AiChat({ user: req.me.id, messages: [] });
  const history = alternate([...c.messages.slice(-12).map(m => ({ role: m.role, content: m.content })), { role: 'user', content: text }]);
  const system = CHAT_SYSTEM + (urdu ? '\n\nThe app is set to Urdu: reply in simple Urdu script.' : '') + `\n\nThe user's name is ${req.me.name}.`;

  let p = await provider();
  let reply = '';
  try {
    if (p === 'ollama') reply = await ollamaChat([{ role: 'system', content: system }, ...history]);
    else if (p === 'groq') reply = await groqChat([{ role: 'system', content: system }, ...history]);
    else if (p === 'anthropic') reply = await claudeChat(system, history);
  } catch (e) {
    if (e.status === 429) throw e;
    console.warn('AI provider failed, using built-in guide:', safe(e.message));
    ollamaOk = null; // re-check next time
    p = 'offline';
  }
  if (!reply) {
    p = 'offline';
    reply = kb.answer(text, urdu);
  }
  c.messages.push({ role: 'user', content: text, at: new Date() }, { role: 'assistant', content: reply, at: new Date(), source: p });
  if (c.messages.length > 100) c.messages = c.messages.slice(-100);
  await c.save();
  res.json({ reply, at: new Date(), source: p });
});

const getAiStatus = h(async (req, res) => {
  const p = await provider();
  res.json({ provider: p, model: p === 'ollama' ? OLLAMA_MODEL() : p === 'groq' ? GROQ_MODEL() : p === 'anthropic' ? CLAUDE_MODEL : 'built-in guide' });
});

 // used by /api/health

module.exports = {
  getAiChat,
  removeAiChat,
  createAiChat,
  getAiStatus,
  provider,
  chatLimit
};
