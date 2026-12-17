'use strict';
// RS Auto Scan - Activation Code + Notice + AI Care Server (v12)
// Needs two settings (Environment Variables on Render):
//   MONGODB_URI = your MongoDB Atlas connection string
//   ADMIN_KEY   = your secret admin password (long, hard to guess)
// Optional (for the 2nd Customer Care, Gemini AI):
//   GEMINI_API_KEY = key from Google AI Studio (stays only here, never in the APK)
//   GEMINI_MODEL   = model name from AI Studio (if empty, a built-in list is tried)

const http = require('node:http');
const crypto = require('node:crypto');

const PORT = process.env.PORT || 3000;
const VALID_MS = 3 * 24 * 60 * 60 * 1000; // an unused code lives 3 days
const LOCK_MS = 10 * 60 * 1000; // 10 minutes lock
const DEVICE_FAILS = 3; // wrong codes before a phone is locked
const IP_FAILS = 20; // shared mobile networks need a higher limit
const ADMIN_FAILS = 10;
const FINE_TAKA = 200; // fine for an unused code that expired
const DAY_MS = 24 * 60 * 60 * 1000;
const ASK_PER_DEVICE = 25; // AI questions per phone per day
const ASK_PER_IP = 200;
const ASK_GLOBAL = 1500; // all phones together per day (cost guard)
const IMG_MAX_BYTES = 650000; // notice picture, after decoding
const DEFAULT_MODELS = [
  'gemini-3.5-flash',
  'gemini-3.8-flash',
  'gemini-3-flash-preview',
  'gemini-3.1-flash-lite',
  'gemini-2.5-flash',
];
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // no 0 O 1 I L

function makeCode() {
  const pick = () => ALPHABET[crypto.randomInt(ALPHABET.length)];
  const part = () => Array.from({ length: 4 }, pick).join('');
  return 'RS-' + part() + '-' + part();
}

function normalizeCode(text) {
  return String(text || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '')
    .replace(/^RS/, '')
    .replace(/^(.{4})(.{4}).*$/, 'RS-$1-$2');
}

// ---------------------------------------------------------------
// STORES (Mongo for real use, Memory for tests)
// ---------------------------------------------------------------
class MemoryStore {
  constructor() {
    this.codes = new Map();
    this.notes = [];
    this.imgs = new Map();
  }
  async get(code) {
    const d = this.codes.get(code);
    return d ? { ...d } : null;
  }
  async insert(doc) {
    if (this.codes.has(doc.code)) throw new Error('duplicate');
    this.codes.set(doc.code, { ...doc });
  }
  async update(code, patch) {
    const d = this.codes.get(code);
    if (d) Object.assign(d, patch);
  }
  async claim(code, deviceId, now) {
    const d = this.codes.get(code);
    if (!d || d.status !== 'issued' || !(d.expiresAt > now)) return null;
    Object.assign(d, { status: 'used', usedAt: now, deviceId });
    return { ...d };
  }
  async firstAvailable() {
    for (const d of this.codes.values()) {
      if (d.status === 'available') return { ...d };
    }
    return null;
  }
  async list(limit) {
    return [...this.codes.values()]
      .sort((a, b) => b.createdAt - a.createdAt)
      .slice(0, limit)
      .map((d) => ({ ...d }));
  }
  async expireOverdue(now) {
    for (const d of this.codes.values()) {
      if (d.status === 'issued' && d.expiresAt <= now) {
        Object.assign(d, { status: 'expired', fine: FINE_TAKA, finePaid: false });
      }
    }
  }
  async addNotice(n) {
    this.notes.push({ ...n });
  }
  async notices(limit) {
    return [...this.notes].sort((a, b) => b.at - a.at).slice(0, limit);
  }
  // for one customer: notices for everybody + notices only for this code
  async noticesFor(code, limit) {
    return [...this.notes]
      .filter((n) => !n.to || (code && n.to === code))
      .sort((a, b) => b.at - a.at)
      .slice(0, limit);
  }
  async deleteNotice(id) {
    this.notes = this.notes.filter((n) => n.id !== id);
    this.imgs.delete(id);
  }
  async putImage(id, mime, b64) {
    this.imgs.set(id, { mime, b64 });
  }
  async getImage(id) {
    const i = this.imgs.get(id);
    return i ? { ...i } : null;
  }
}

class MongoStore {
  constructor(db) {
    this.codes = db.collection('codes');
    this.notes = db.collection('notices');
    this.imgs = db.collection('noticeImages');
  }
  async init() {
    await this.codes.createIndex({ code: 1 }, { unique: true });
  }
  async get(code) {
    return this.codes.findOne({ code }, { projection: { _id: 0 } });
  }
  async insert(doc) {
    await this.codes.insertOne({ ...doc });
  }
  async update(code, patch) {
    await this.codes.updateOne({ code }, { $set: patch });
  }
  async claim(code, deviceId, now) {
    const r = await this.codes.findOneAndUpdate(
      { code, status: 'issued', expiresAt: { $gt: now } },
      { $set: { status: 'used', usedAt: now, deviceId } },
      { returnDocument: 'after', projection: { _id: 0 } }
    );
    return r && r.value !== undefined ? r.value : r;
  }
  async firstAvailable() {
    return this.codes.findOne({ status: 'available' }, { projection: { _id: 0 } });
  }
  async list(limit) {
    return this.codes
      .find({}, { projection: { _id: 0 } })
      .sort({ createdAt: -1 })
      .limit(limit)
      .toArray();
  }
  async expireOverdue(now) {
    await this.codes.updateMany(
      { status: 'issued', expiresAt: { $lte: now } },
      { $set: { status: 'expired', fine: FINE_TAKA, finePaid: false } }
    );
  }
  async addNotice(n) {
    await this.notes.insertOne({ ...n });
  }
  async notices(limit) {
    return this.notes
      .find({}, { projection: { _id: 0 } })
      .sort({ at: -1 })
      .limit(limit)
      .toArray();
  }
  async noticesFor(code, limit) {
    const who = code ? [{ to: { $exists: false } }, { to: '' }, { to: code }] : [{ to: { $exists: false } }, { to: '' }];
    return this.notes
      .find({ $or: who }, { projection: { _id: 0 } })
      .sort({ at: -1 })
      .limit(limit)
      .toArray();
  }
  async deleteNotice(id) {
    await this.notes.deleteOne({ id });
    await this.imgs.deleteOne({ id });
  }
  async putImage(id, mime, b64) {
    await this.imgs.insertOne({ id, mime, b64 });
  }
  async getImage(id) {
    return this.imgs.findOne({ id }, { projection: { _id: 0 } });
  }
}

// ---------------------------------------------------------------
// WRONG-CODE LIMITER (kept in memory)
// ---------------------------------------------------------------
class Limiter {
  constructor() {
    this.map = new Map();
  }
  limitFor(key) {
    if (key.startsWith('d:')) return DEVICE_FAILS;
    if (key.startsWith('a:')) return ADMIN_FAILS;
    return IP_FAILS;
  }
  // milliseconds still locked, or 0
  locked(keys, now) {
    let wait = 0;
    for (const k of keys) {
      const e = this.map.get(k);
      if (e && e.until > now) wait = Math.max(wait, e.until - now);
    }
    return wait;
  }
  fail(keys, now) {
    for (const k of keys) {
      let e = this.map.get(k);
      if (!e || now - e.at > LOCK_MS) e = { n: 0, until: 0, at: now };
      e.n += 1;
      e.at = now;
      if (e.n >= this.limitFor(k)) {
        e.until = now + LOCK_MS;
        e.n = 0;
      }
      this.map.set(k, e);
    }
    if (this.map.size > 5000) {
      for (const [k, e] of this.map) {
        if (e.until < now && now - e.at > LOCK_MS) this.map.delete(k);
      }
    }
  }
  reset(key) {
    this.map.delete(key);
  }
}

// counts requests inside a time window (notices, AI questions)
class Rate {
  constructor() {
    this.map = new Map();
  }
  hit(key, limit, windowMs, now) {
    let e = this.map.get(key);
    if (!e || now - e.start >= windowMs) e = { start: now, n: 0 };
    e.n += 1;
    this.map.set(key, e);
    if (this.map.size > 5000) {
      for (const [k, v] of this.map) {
        if (now - v.start > DAY_MS) this.map.delete(k);
      }
    }
    return e.n <= limit;
  }
}

// ---------------------------------------------------------------
// LOGIC
// ---------------------------------------------------------------
async function ensureReady(store) {
  if (await store.firstAvailable()) return;
  for (let i = 0; i < 5; i++) {
    try {
      await store.insert({ code: makeCode(), status: 'available', createdAt: Date.now() });
      return;
    } catch (e) {
      // same code twice (very rare): try again
    }
  }
}

// Admin gives the ready code to a customer. The 3 day clock starts now.
async function issueCode(store, info, now) {
  await ensureReady(store);
  const c = await store.firstAvailable();
  const patch = {
    status: 'issued',
    issuedTo: String(info.name || '').slice(0, 80),
    phone: String(info.phone || '').slice(0, 30),
    taka: Number(info.taka) || 0,
    issuedAt: now,
    expiresAt: now + VALID_MS,
  };
  await store.update(c.code, patch);
  await ensureReady(store); // next customer's code appears
  return { ...c, ...patch };
}

async function activate(store, limiter, req, now) {
  const deviceId = String(req.deviceId || '');
  if (deviceId.length < 8 || deviceId.length > 64) {
    return { ok: false, reason: 'bad_request' };
  }
  const keys = ['d:' + deviceId, 'i:' + (req.ip || '?')];
  const wait = limiter.locked(keys, now);
  if (wait > 0) return { ok: false, reason: 'locked', waitSeconds: Math.ceil(wait / 1000) };

  const fail = (reason) => {
    limiter.fail(keys, now);
    const w = limiter.locked(keys, now);
    if (w > 0) return { ok: false, reason: 'locked', waitSeconds: Math.ceil(w / 1000) };
    return { ok: false, reason };
  };

  const code = normalizeCode(req.code);
  const doc = code ? await store.get(code) : null;
  // A code that was never given to a customer counts as a wrong code.
  if (!doc || doc.status === 'available') return fail('wrong');
  if (doc.status === 'revoked') return { ok: false, reason: 'revoked' };
  if (doc.status === 'expired') return { ok: false, reason: 'expired' };
  if (doc.status === 'used') {
    if (doc.deviceId === deviceId) return { ok: true, code };
    return fail('used');
  }
  if (doc.status === 'issued') {
    if (doc.expiresAt <= now) {
      await store.update(code, { status: 'expired', fine: FINE_TAKA, finePaid: false });
      await ensureReady(store);
      return { ok: false, reason: 'expired' };
    }
    const got = await store.claim(code, deviceId, now);
    if (!got) return fail('used');
    limiter.reset('d:' + deviceId);
    await ensureReady(store);
    return { ok: true, code };
  }
  return fail('wrong');
}

// Admin got the 200 taka fine from the customer.
async function markFinePaid(store, code, now) {
  const doc = await store.get(normalizeCode(code));
  if (!doc || doc.status !== 'expired' || !(doc.fine > 0)) return false;
  await store.update(doc.code, { finePaid: true, finePaidAt: now });
  return true;
}

// The app asks this at start. Only the owner phone learns "revoked".
async function checkLicense(store, req) {
  const doc = await store.get(normalizeCode(req.code));
  const revoked =
    !!doc && doc.status === 'revoked' && !!doc.deviceId && doc.deviceId === String(req.deviceId || '');
  return { revoked };
}

async function revokeCode(store, code, now) {
  const doc = await store.get(normalizeCode(code));
  if (!doc) return false;
  if (doc.status === 'revoked') return true;
  await store.update(doc.code, { status: 'revoked', revokedAt: now });
  return true;
}

// The code of this phone, only when the phone really owns an active code.
async function ownerCode(store, codeText, deviceId) {
  const code = normalizeCode(codeText);
  if (!code) return '';
  const doc = await store.get(code);
  if (doc && doc.status === 'used' && doc.deviceId && doc.deviceId === String(deviceId || '')) return code;
  return '';
}

// Notices for one customer: everybody's notices + notices meant only for him.
async function noticesForCustomer(store, req) {
  const mine = await ownerCode(store, req.code, req.deviceId);
  const list = await store.noticesFor(mine, 30);
  return list.map((n) => ({ id: n.id, text: n.text, at: n.at, img: !!n.img, personal: !!n.to }));
}

// Checks a picture sent by the admin (only PNG or JPEG, small).
function decodeImage(b64, mime) {
  if (!b64) return null;
  if (mime !== 'image/png' && mime !== 'image/jpeg') return { error: 'bad_image' };
  const s = String(b64);
  if (s.length > 900000) return { error: 'too_big' };
  if (!/^[A-Za-z0-9+/=\r\n]+$/.test(s)) return { error: 'bad_image' };
  const buf = Buffer.from(s, 'base64');
  if (buf.length < 100) return { error: 'bad_image' };
  if (buf.length > IMG_MAX_BYTES) return { error: 'too_big' };
  const png = buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47;
  const jpg = buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff;
  if ((mime === 'image/png' && !png) || (mime === 'image/jpeg' && !jpg)) return { error: 'bad_image' };
  return { b64: buf.toString('base64'), mime };
}

// Admin sends a notice (text and/or picture) to everybody or to one customer.
async function addNotice(store, b, now) {
  const text = String(b.text || '').trim().slice(0, 1000);
  const img = decodeImage(b.image, b.mime);
  if (img && img.error) return { ok: false, reason: img.error };
  if (!text && !img) return { ok: false, reason: 'empty' };
  let to = '';
  let toName = '';
  if (b.to) {
    to = normalizeCode(b.to);
    const doc = to ? await store.get(to) : null;
    if (!doc || doc.status !== 'used') return { ok: false, reason: 'no_customer' };
    toName = String(doc.issuedTo || '').slice(0, 80);
  }
  const id = crypto.randomUUID();
  if (img) await store.putImage(id, img.mime, img.b64);
  await store.addNotice({ id, text, at: now, to, toName, img: !!img });
  return { ok: true, id };
}

// ---------------------------------------------------------------
// AI CARE (Gemini). The key lives only on this server.
// ---------------------------------------------------------------
const AI_RULES = [
  'তুমি RS Auto Scan এর 2য় Customer Care। তুমি Dhaka এর গ্যারেজের Mechanic দের গাড়ির OBD Code বুঝাও।',
  'নিয়ম:',
  '- সহজ বাংলায়, ছোট ছোট বাক্যে লেখো। Part এর নাম English এ লিখতে পারো।',
  '- Code বা সমস্যা বুঝালে এই ক্রমে লেখো: সমস্যা কী, কেন হয়, Step 1 Step 2 Step 3 কী করবে, খরচ কেমন (টাকার সংখ্যা বানাবে না), ঝুঁকি।',
  '- Sensor বা Part গাড়ির ঠিক কোথায় আছে সেটা নিশ্চিত না হলে বানিয়ে বলবে না। বলবে "নিশ্চিত না, Service Manual দেখুন"।',
  '- ECU তে Write, Calibration, Reset, Airbag বা High Voltage Battery তে হাত দেওয়ার ধাপ কখনো বলবে না। এগুলো বিশেষজ্ঞের কাজ বলবে।',
  '- "App এর জানা তথ্য" দেওয়া থাকলে সেটার সাথে মিলিয়ে উত্তর দাও, উল্টো কথা বলবে না।',
  '- গাড়ি বা Code বুঝতে না পারলে সৎভাবে বলো যে নিশ্চিত না।',
  '- উত্তর 1500 অক্ষরের মধ্যে রাখো। বড় বড় Markdown চিহ্ন (**, #) ব্যবহার করবে না।',
  'উত্তরের একদম শেষে ঠিক এই ২ লাইন লেখো:',
  'VIDEO: YouTube এ খোঁজার জন্য ৩ থেকে ৬টা English শব্দ (Code ও গাড়ির নাম সহ)',
  'CONFIDENT: yes অথবা no (তুমি উত্তর নিয়ে নিশ্চিত হলে yes, না হলে no)',
].join('\n');

function parseAnswer(raw) {
  let confident = true;
  let video = '';
  const keep = [];
  for (const ln of String(raw || '').replace(/\r/g, '').split('\n')) {
    const m1 = ln.match(/^\s*\**\s*VIDEO\s*:\s*\**\s*(.*)$/i);
    const m2 = ln.match(/^\s*\**\s*CONFIDENT\s*:\s*\**\s*(yes|no)/i);
    if (m1) {
      video = m1[1].replace(/[^A-Za-z0-9 .+-]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 80);
      continue;
    }
    if (m2) {
      confident = m2[1].toLowerCase() === 'yes';
      continue;
    }
    keep.push(ln);
  }
  const answer = keep
    .join('\n')
    .replace(/\*\*/g, '')
    .replace(/^\s*[*-]\s+/gm, '• ')
    .replace(/^#+\s*/gm, '')
    .trim()
    .slice(0, 3000);
  return { answer, confident, video };
}

let workingModel = '';
let listedModels = false;

async function logModels(deps) {
  if (listedModels) return;
  listedModels = true;
  try {
    const r = await deps.fetch('https://generativelanguage.googleapis.com/v1beta/models?pageSize=100', {
      headers: { 'x-goog-api-key': deps.geminiKey },
    });
    const d = await r.json();
    const names = (d.models || [])
      .filter((m) => (m.supportedGenerationMethods || []).includes('generateContent'))
      .map((m) => String(m.name || '').replace('models/', ''));
    console.error('Gemini models you can use (put one in GEMINI_MODEL):', names.slice(0, 60).join(', '));
  } catch (e) {
    console.error('Gemini model list failed:', e && e.message);
  }
}

async function askGemini(deps, q) {
  const order = [workingModel, deps.geminiModel, ...DEFAULT_MODELS].filter(Boolean);
  const models = [...new Set(order)];
  const info = [];
  if (q.car) info.push('গাড়ি: ' + q.car);
  if (q.known) info.push('App এর জানা তথ্য: ' + q.known);
  info.push('Mechanic এর প্রশ্ন: ' + q.question);
  const body = {
    system_instruction: { parts: [{ text: AI_RULES }] },
    contents: [{ role: 'user', parts: [{ text: info.join('\n') }] }],
    generationConfig: { temperature: 0.3, maxOutputTokens: 2048 },
  };
  for (const m of models) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 40000);
    let resp;
    try {
      resp = await deps.fetch(
        'https://generativelanguage.googleapis.com/v1beta/models/' + encodeURIComponent(m) + ':generateContent',
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'x-goog-api-key': deps.geminiKey },
          body: JSON.stringify(body),
          signal: ctrl.signal,
        }
      );
    } catch (e) {
      clearTimeout(timer);
      console.error('Gemini network error:', e && e.message);
      return { ok: false, reason: 'ai_error' };
    }
    clearTimeout(timer);
    if (resp.status === 404 || resp.status === 400) {
      let t = '';
      try { t = (await resp.text()).slice(0, 160); } catch (e) { /* ignore */ }
      console.error('Gemini model ' + m + ' not usable (' + resp.status + '): ' + t);
      continue;
    }
    if (resp.status === 429) return { ok: false, reason: 'ai_busy' };
    if (resp.status === 401 || resp.status === 403) {
      console.error('Gemini key refused (' + resp.status + '). Check GEMINI_API_KEY.');
      return { ok: false, reason: 'ai_key' };
    }
    if (!resp.ok) {
      console.error('Gemini error status ' + resp.status);
      return { ok: false, reason: 'ai_error' };
    }
    let data;
    try { data = await resp.json(); } catch (e) { return { ok: false, reason: 'ai_error' }; }
    const parts = (((data.candidates || [])[0] || {}).content || {}).parts || [];
    const text = parts.map((p) => p.text || '').join('');
    if (!text.trim()) return { ok: false, reason: 'ai_error' };
    workingModel = m;
    const r = parseAnswer(text);
    if (!r.answer) return { ok: false, reason: 'ai_error' };
    return { ok: true, answer: r.answer, confident: r.confident, video: r.video };
  }
  await logModels(deps);
  return { ok: false, reason: 'ai_error' };
}

// A customer asks the AI. Only a phone with an active code may ask.
async function ask(store, rate, deps, req, now) {
  const deviceId = String(req.deviceId || '');
  if (!(await ownerCode(store, req.code, deviceId))) return { ok: false, reason: 'no_license' };
  if (!deps.geminiKey) return { ok: false, reason: 'ai_off' };
  const question = String(req.question || '').trim().slice(0, 600);
  if (!question) return { ok: false, reason: 'empty' };
  const okDevice = rate.hit('q:' + deviceId, deps.askPerDevice || ASK_PER_DEVICE, DAY_MS, now);
  const okIp = rate.hit('qi:' + (req.ip || '?'), ASK_PER_IP, DAY_MS, now);
  const okAll = rate.hit('qg', deps.askGlobal || ASK_GLOBAL, DAY_MS, now);
  if (!okDevice || !okIp || !okAll) return { ok: false, reason: 'limit' };
  return askGemini(deps, {
    question,
    car: String(req.car || '').slice(0, 80),
    known: String(req.known || '').slice(0, 1500),
  });
}

// ---------------------------------------------------------------
// HTTP
// ---------------------------------------------------------------
function sameText(a, b) {
  const ha = crypto.createHash('sha256').update(String(a)).digest();
  const hb = crypto.createHash('sha256').update(String(b)).digest();
  return crypto.timingSafeEqual(ha, hb);
}

function clientIp(req) {
  const xf = req.headers['x-forwarded-for'];
  if (xf) return String(xf).split(',')[0].trim();
  return req.socket.remoteAddress || '?';
}

function readJson(req, max) {
  const limit = max || 20000;
  return new Promise((resolve, reject) => {
    let size = 0;
    const parts = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > limit) {
        reject(new Error('too big'));
        req.destroy();
        return;
      }
      parts.push(c);
    });
    req.on('end', () => {
      try {
        const text = Buffer.concat(parts).toString('utf8');
        resolve(text ? JSON.parse(text) : {});
      } catch (e) {
        reject(new Error('bad json'));
      }
    });
    req.on('error', reject);
  });
}

function send(res, status, body, type) {
  const isText = typeof body === 'string';
  res.writeHead(status, {
    'Content-Type': type || (isText ? 'text/plain; charset=utf-8' : 'application/json; charset=utf-8'),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(isText ? body : JSON.stringify(body));
}

function createHandler(store, adminKey, limiter, deps) {
  const rate = new Rate();
  const cfg = deps || {};
  return async (req, res) => {
    const url = new URL(req.url, 'http://x');
    const path = url.pathname;
    const now = Date.now();
    const ip = clientIp(req);
    try {
      if (req.method === 'GET' && path === '/') return send(res, 200, 'RS Auto Scan Server OK');
      if (req.method === 'GET' && path === '/admin') {
        return send(res, 200, ADMIN_HTML, 'text/html; charset=utf-8');
      }
      if (req.method === 'GET' && path === '/api/notices') {
        // old apps: notices for everybody only
        const list = await store.noticesFor('', 20);
        return send(res, 200, { notices: list.map((n) => ({ id: n.id, text: n.text, at: n.at, img: !!n.img })) });
      }
      if (req.method === 'POST' && path === '/api/notices') {
        if (!rate.hit('n:' + ip, 300, 10 * 60 * 1000, now)) return send(res, 429, { ok: false, reason: 'slow_down' });
        const b = await readJson(req);
        return send(res, 200, { notices: await noticesForCustomer(store, { code: b.code, deviceId: b.deviceId }) });
      }
      if (req.method === 'GET' && path.startsWith('/api/notice/img/')) {
        if (!rate.hit('m:' + ip, 600, 10 * 60 * 1000, now)) return send(res, 429, { ok: false, reason: 'slow_down' });
        const img = await store.getImage(path.slice('/api/notice/img/'.length));
        if (!img) return send(res, 404, { ok: false, reason: 'not_found' });
        res.writeHead(200, {
          'Content-Type': img.mime,
          'Cache-Control': 'public, max-age=86400',
          'X-Content-Type-Options': 'nosniff',
        });
        return res.end(Buffer.from(img.b64, 'base64'));
      }
      if (req.method === 'POST' && path === '/api/ask') {
        const b = await readJson(req, 12000);
        return send(res, 200, await ask(store, rate, cfg, { ...b, ip }, now));
      }
      if (req.method === 'POST' && path === '/api/activate') {
        const b = await readJson(req);
        return send(res, 200, await activate(store, limiter, { code: b.code, deviceId: b.deviceId, ip }, now));
      }
      if (req.method === 'POST' && path === '/api/check') {
        const b = await readJson(req);
        return send(res, 200, await checkLicense(store, { code: b.code, deviceId: b.deviceId }));
      }

      if (path.startsWith('/api/admin/')) {
        const akeys = ['a:' + ip];
        const wait = limiter.locked(akeys, now);
        if (wait > 0) return send(res, 429, { ok: false, reason: 'locked' });
        const key = req.headers['x-admin-key'] || '';
        if (!adminKey || !sameText(key, adminKey)) {
          limiter.fail(akeys, now);
          return send(res, 401, { ok: false, reason: 'bad_key' });
        }
        if (req.method === 'GET' && path === '/api/admin/codes') {
          await store.expireOverdue(now);
          await ensureReady(store);
          const list = await store.list(1000);
          return send(res, 200, { now, codes: list });
        }
        if (req.method === 'POST' && path === '/api/admin/issue') {
          const b = await readJson(req);
          const c = await issueCode(store, b, now);
          return send(res, 200, { ok: true, code: c });
        }
        if (req.method === 'POST' && path === '/api/admin/revoke') {
          const b = await readJson(req);
          return send(res, 200, { ok: await revokeCode(store, b.code, now) });
        }
        if (req.method === 'POST' && path === '/api/admin/fine/paid') {
          const b = await readJson(req);
          await store.expireOverdue(now);
          return send(res, 200, { ok: await markFinePaid(store, b.code, now) });
        }
        if (req.method === 'POST' && path === '/api/admin/notice') {
          const b = await readJson(req, 1000000);
          const r = await addNotice(store, b, now);
          return send(res, r.ok ? 200 : 400, r);
        }
        if (req.method === 'POST' && path === '/api/admin/notice/delete') {
          const b = await readJson(req);
          await store.deleteNotice(String(b.id || ''));
          return send(res, 200, { ok: true });
        }
        if (req.method === 'GET' && path === '/api/admin/notices') {
          const list = await store.notices(50);
          return send(res, 200, {
            notices: list.map((n) => ({ id: n.id, text: n.text, at: n.at, to: n.to || '', toName: n.toName || '', img: !!n.img })),
          });
        }
      }
      return send(res, 404, { ok: false, reason: 'not_found' });
    } catch (e) {
      console.error('Error:', e && e.message);
      return send(res, 500, { ok: false, reason: 'server_error' });
    }
  };
}

// ---------------------------------------------------------------
// ADMIN PANEL PAGE (opens in the phone browser: /admin)
// ---------------------------------------------------------------
const ADMIN_HTML = String.raw`<!doctype html>
<html lang="bn"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>RS Admin Panel</title>
<style>
:root{--bg:#0b1426;--box:#111d33;--fg:#eef2f8;--mut:#9fb0c8;--line:#2b3a52;--blue:#1565c0;--green:#2e7d32;--red:#c62828;--amber:#f9a825}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font-family:system-ui,sans-serif;font-size:16px;padding:14px;max-width:720px;margin-inline:auto}
h1{font-size:22px;margin:0 0 10px}
h2{font-size:19px;margin:22px 0 8px}
.card{background:var(--box);border:1px solid var(--line);border-radius:14px;padding:14px;margin:10px 0}
input,textarea,select{width:100%;padding:12px;margin:5px 0;border-radius:10px;border:1px solid var(--line);background:#0b1426;color:var(--fg);font-size:17px}
button{border:0;border-radius:12px;padding:13px 16px;font-size:17px;font-weight:700;color:#fff;background:var(--blue);margin:4px 4px 4px 0}
button.g{background:var(--green)} button.r{background:var(--red)} button.n{background:#455a64}
.code{font-size:30px;font-weight:800;letter-spacing:2px;text-align:center;margin:8px 0;word-break:break-all}
.warn{background:#5a4300;border-radius:10px;padding:10px;margin:8px 0;line-height:1.4}
.badge{display:inline-block;border-radius:20px;padding:3px 10px;font-size:14px;font-weight:700}
.b-issued{background:#f9a825;color:#000}.b-used{background:#2e7d32}.b-expired{background:#6d4c41}.b-revoked{background:#c62828}.b-available{background:#1565c0}
.mut{color:var(--mut);font-size:14px}
.row{border-top:1px solid var(--line);padding:10px 0}
#msg{min-height:1.4em;font-weight:700;margin:6px 0}
.hide{display:none}
</style></head><body>
<h1>RS Auto Scan - Admin Panel</h1>
<div id="msg" role="status"></div>

<div id="login" class="card">
  <div>Admin Key লিখুন</div>
  <input id="key" type="password" autocomplete="off" placeholder="Admin Key">
  <button id="loginBtn" type="button">ঢুকুন</button>
</div>

<div id="main" class="hide">
  <h2>Activation Code</h2>
  <div class="card">
    <div class="warn">3 দিনের ভিতরে Code ব্যবহার করেন। 3 দিনের ভিতরে ব্যবহার না করলে Code নষ্ট হয়ে যাবে।</div>
    <div class="mut">পরের কাস্টমারের Code (তৈরি আছে):</div>
    <div class="code" id="ready">...</div>
    <input id="cname" placeholder="কাস্টমারের নাম">
    <input id="cphone" placeholder="ফোন" inputmode="tel">
    <select id="ctaka"><option value="2000">2000 টাকা (1টা Software)</option><option value="4000">4000 টাকা</option></select>
    <button id="issueBtn" class="g" type="button">কাস্টমারকে দিলাম (3 দিন শুরু)</button>
    <div id="issued" class="hide">
      <div class="mut">এই Code কাস্টমারকে পাঠান:</div>
      <div class="code" id="issuedCode"></div>
      <button id="copyBtn" type="button">Message Copy করুন</button>
    </div>
  </div>

  <h2>সব Code</h2>
  <div class="card"><div id="stats" class="mut"></div><div id="list"></div>
    <button id="refresh" class="n" type="button">Refresh</button></div>

  <h2>Notice (সবার কাছে)</h2>
  <div class="card">
    <textarea id="ntext" rows="3" maxlength="500" placeholder="Notice লিখুন (নতুন দাম, Update ইত্যাদি)"></textarea>
    <button id="nsend" type="button">সবার কাছে পাঠান</button>
    <div id="nlist"></div>
  </div>
  <button id="logout" class="n" type="button">বের হই</button>
</div>

<script>
var $ = function (id) { return document.getElementById(id); };
var KEY = '';
try { KEY = sessionStorage.getItem('rsk') || ''; } catch (e) {}
var NOTICE_LINE = '3 দিনের ভিতরে Code ব্যবহার করেন। 3 দিনের ভিতরে ব্যবহার না করলে Code নষ্ট হয়ে যাবে।';
var lastIssued = '';

function say(t, bad) { var m = $('msg'); m.textContent = t; m.style.color = bad ? '#ff8a80' : '#a5d6a7'; }
function api(method, path, body) {
  return fetch(path, {
    method: method,
    headers: { 'Content-Type': 'application/json', 'x-admin-key': KEY },
    body: body ? JSON.stringify(body) : undefined
  }).then(function (r) {
    if (r.status === 401) { throw new Error('Key ভুল'); }
    if (r.status === 429) { throw new Error('অনেকবার ভুল, 10 মিনিট পর চেষ্টা করুন'); }
    return r.json();
  });
}
function el(tag, cls, text) {
  var e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text !== undefined) e.textContent = text;
  return e;
}
function fmt(ms) { return ms ? new Date(ms).toLocaleString('en-GB') : '-'; }
function left(ms) {
  if (ms <= 0) return '0';
  var h = Math.floor(ms / 3600000);
  return h >= 24 ? Math.floor(h / 24) + ' দিন ' + (h % 24) + ' ঘণ্টা' : h + ' ঘণ্টা';
}
var LABEL = { issued: 'বাকি আছে (ব্যবহার হয়নি)', used: 'ব্যবহার হইছে', expired: 'মেয়াদ শেষ', revoked: 'বন্ধ', available: 'তৈরি (দেওয়া হয়নি)' };

function load() {
  return api('GET', '/api/admin/codes').then(function (d) {
    var now = d.now, list = d.codes, ready = '...', c = { issued: 0, used: 0, expired: 0, revoked: 0 };
    var box = $('list'); box.textContent = '';
    list.forEach(function (x) {
      if (x.status === 'available') { if (ready === '...') ready = x.code; return; }
      c[x.status] = (c[x.status] || 0) + 1;
      var row = el('div', 'row');
      var top = el('div'); top.appendChild(el('b', null, x.code + ' '));
      top.appendChild(el('span', 'badge b-' + x.status, LABEL[x.status] || x.status));
      row.appendChild(top);
      row.appendChild(el('div', 'mut', 'কাকে: ' + (x.issuedTo || '-') + ' | ফোন: ' + (x.phone || '-') + ' | ' + (x.taka || 0) + ' টাকা'));
      row.appendChild(el('div', 'mut', 'দেওয়া: ' + fmt(x.issuedAt) + (x.status === 'issued' ? ' | মেয়াদ বাকি: ' + left(x.expiresAt - now) : '')));
      if (x.status === 'used') row.appendChild(el('div', 'mut', 'ব্যবহার: ' + fmt(x.usedAt)));
      if (x.status === 'revoked') row.appendChild(el('div', 'mut', 'বন্ধ: ' + fmt(x.revokedAt)));
      if (x.status === 'issued' || x.status === 'used') {
        var b = el('button', 'r', 'বন্ধ করুন');
        b.type = 'button';
        b.onclick = function () {
          if (!confirm(x.code + ' বন্ধ করবেন? Customer এর phone ও বন্ধ হবে।')) return;
          api('POST', '/api/admin/revoke', { code: x.code }).then(function () { say('বন্ধ হয়েছে'); load(); }).catch(function (e) { say(e.message, true); });
        };
        row.appendChild(b);
      }
      box.appendChild(row);
    });
    $('ready').textContent = ready;
    $('stats').textContent = 'বাকি আছে: ' + c.issued + ' | ব্যবহার হইছে: ' + c.used + ' | মেয়াদ শেষ: ' + c.expired + ' | বন্ধ: ' + c.revoked;
  });
}
function loadNotices() {
  return api('GET', '/api/admin/notices').then(function (d) {
    var box = $('nlist'); box.textContent = '';
    d.notices.forEach(function (n) {
      var row = el('div', 'row');
      row.appendChild(el('div', null, n.text));
      row.appendChild(el('div', 'mut', fmt(n.at)));
      var b = el('button', 'n', 'মুছুন'); b.type = 'button';
      b.onclick = function () { api('POST', '/api/admin/notice/delete', { id: n.id }).then(loadNotices); };
      row.appendChild(b);
      box.appendChild(row);
    });
  });
}
function enter() {
  $('login').className = 'card hide'; $('main').className = '';
  load().then(loadNotices).catch(function (e) {
    say(e.message, true);
    $('login').className = 'card'; $('main').className = 'hide';
  });
}
$('loginBtn').onclick = function () {
  KEY = $('key').value.trim();
  try { sessionStorage.setItem('rsk', KEY); } catch (e) {}
  enter();
};
$('logout').onclick = function () {
  KEY = ''; try { sessionStorage.removeItem('rsk'); } catch (e) {}
  location.reload();
};
$('refresh').onclick = function () { load().catch(function (e) { say(e.message, true); }); };
$('issueBtn').onclick = function () {
  var name = $('cname').value.trim();
  if (!name) { say('কাস্টমারের নাম লিখুন', true); return; }
  api('POST', '/api/admin/issue', { name: name, phone: $('cphone').value.trim(), taka: $('ctaka').value })
    .then(function (d) {
      lastIssued = d.code.code;
      $('issuedCode').textContent = lastIssued;
      $('issued').className = '';
      $('cname').value = ''; $('cphone').value = '';
      say('Code দেওয়া হয়েছে, 3 দিনের হিসাব শুরু');
      return load();
    }).catch(function (e) { say(e.message, true); });
};
$('copyBtn').onclick = function () {
  var text = 'RS Auto Scan Activation Code: ' + lastIssued + '\n' + NOTICE_LINE;
  if (navigator.clipboard) {
    navigator.clipboard.writeText(text).then(function () { say('Copy হয়েছে ✅'); }, function () { say('Copy হয়নি', true); });
  } else { say('Copy হয়নি, Code হাতে লিখে পাঠান', true); }
};
$('nsend').onclick = function () {
  var t = $('ntext').value.trim();
  if (!t) { say('Notice লিখুন', true); return; }
  api('POST', '/api/admin/notice', { text: t }).then(function () {
    $('ntext').value = ''; say('Notice পাঠানো হয়েছে ✅'); return loadNotices();
  }).catch(function (e) { say(e.message, true); });
};
if (KEY) { enter(); }
</script></body></html>`;

// ---------------------------------------------------------------
// START
// ---------------------------------------------------------------
async function main() {
  const uri = process.env.MONGODB_URI || '';
  const adminKey = process.env.ADMIN_KEY || '';
  if (!uri || !adminKey) {
    console.error('MONGODB_URI and ADMIN_KEY must be set.');
    process.exit(1);
  }
  if (adminKey.length < 12) {
    console.error('ADMIN_KEY is too short. Use at least 12 characters.');
    process.exit(1);
  }
  const { MongoClient } = require('mongodb');
  const client = new MongoClient(uri);
  await client.connect();
  const store = new MongoStore(client.db('rsautoscan'));
  await store.init();
  await ensureReady(store);
  const limiter = new Limiter();
  const deps = {
    fetch: globalThis.fetch,
    geminiKey: process.env.GEMINI_API_KEY || '',
    geminiModel: process.env.GEMINI_MODEL || '',
  };
  if (!deps.geminiKey) console.log('GEMINI_API_KEY not set: 2nd Customer Care (AI) is off.');
  http.createServer(createHandler(store, adminKey, limiter, deps)).listen(PORT, () => {
    console.log('RS Auto Scan server running on port ' + PORT);
  });
  setInterval(() => {
    store.expireOverdue(Date.now()).then(() => ensureReady(store)).catch(() => {});
  }, 10 * 60 * 1000);
}

if (require.main === module) {
  main().catch((e) => {
    console.error('Start failed:', e && e.message);
    process.exit(1);
  });
}

module.exports = { Rate, addNotice, noticesForCustomer, ask, parseAnswer, decodeImage, markFinePaid, FINE_TAKA, MemoryStore, Limiter, createHandler, activate, issueCode, revokeCode, checkLicense, ensureReady, normalizeCode, makeCode, VALID_MS, LOCK_MS };
