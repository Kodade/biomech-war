#!/usr/bin/env node
/**
 * BioMech War — Zero-Dependency Room-Code Matchmaker Server
 *
 * Maps short, easy-to-text room codes (e.g. "S7-4829") to active game hosts
 * (IP address + ENet UDP port) with a 30-minute TTL.
 *
 * v0.2.0: rich room metadata, heartbeats (POST /rooms/:code/heartbeat or
 * PUT /rooms/:code) that refresh the TTL, and a public directory at GET /rooms.
 * Keep this file in full API parity with worker.js (Cloudflare deployment).
 *
 * Built with pure Node.js (`http`, `crypto`) and zero external npm packages.
 * Requires Node.js >= 18.
 *
 * Usage:
 *   node server.js               # Start server on PORT (default 8787)
 *   node server.js --self-test   # Run built-in endpoint smoke tests
 */

'use strict';

const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');

const DOCS_DIR = path.resolve(__dirname, '..', 'site');
const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
  '.woff': 'font/woff',
  '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml; charset=utf-8',
};

function tryServeDocs(req, res, rawPathname) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return false;
  }
  if (rawPathname === '/docs') {
    res.writeHead(301, { Location: '/docs/' });
    res.end();
    return true;
  }
  if (!rawPathname.startsWith('/docs/')) {
    return false;
  }
  if (!fs.existsSync(DOCS_DIR)) {
    sendJson(res, 404, { error: 'Docs not built yet. Run: uvx --with mkdocs-material mkdocs build' });
    return true;
  }

  let rel = decodeURIComponent(rawPathname.slice('/docs/'.length));
  if (!rel || rel.endsWith('/')) {
    rel += 'index.html';
  }
  const candidate = path.resolve(DOCS_DIR, rel);
  if (!candidate.startsWith(DOCS_DIR + path.sep) && candidate !== DOCS_DIR) {
    sendJson(res, 403, { error: 'Forbidden' });
    return true;
  }

  let target = candidate;
  if (fs.existsSync(target) && fs.statSync(target).isDirectory()) {
    target = path.join(target, 'index.html');
  }
  if (!fs.existsSync(target) || !fs.statSync(target).isFile()) {
    sendJson(res, 404, { error: 'Doc page not found' });
    return true;
  }

  const ext = path.extname(target).toLowerCase();
  res.writeHead(200, {
    'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
  });
  if (req.method === 'HEAD') {
    res.end();
    return true;
  }
  fs.createReadStream(target).pipe(res);
  return true;
}

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

const DEFAULT_PORT = 8787;
const DEFAULT_GAME_PORT = 7777;
const ROOM_TTL_MS = 30 * 60 * 1000; // 30 minutes
const CLEANUP_INTERVAL_MS = 60 * 1000; // 60 seconds
const MAX_BODY_BYTES = 16 * 1024; // 16 KB
const RATE_LIMIT_WINDOW_MS = 60 * 1000; // 1 minute per-IP registration window
const MAX_REGISTRATIONS_PER_IP = 10; // max room creations per IP per window

// Excludes visually ambiguous characters: O, 0, I, 1
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_PREFIX = 'S7-';
const CODE_RANDOM_LENGTH = 4;
const MAX_LISTED_ROOMS = 50;

const DEFAULT_HOST_NAME = 'OPERATOR';
const DEFAULT_MAP_ID = 'sector7_ruins';
const DEFAULT_GAME_MODE = 'ffa';
const DEFAULT_BOT_DIFFICULTY = 'veteran';
const DEFAULT_MATCH_STATE = 'lobby';
const VALID_MATCH_STATES = new Set(['lobby', 'loading', 'playing', 'post_match']);

// ---------------------------------------------------------------------------
// Sanitizers (kept identical to worker.js)
// ---------------------------------------------------------------------------

/** Printable text only, trimmed, capped at maxLen; falls back to `fallback`. */
function cleanText(value, maxLen, fallback) {
  if (typeof value !== 'string' && typeof value !== 'number') return fallback;
  const text = String(value)
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .trim()
    .slice(0, maxLen);
  return text || fallback;
}

/** Identifier such as a map id or game mode: lowercase [a-z0-9_-], max 32 chars. */
function cleanId(value, fallback) {
  if (typeof value !== 'string') return fallback;
  const id = value.trim().toLowerCase().replace(/[^a-z0-9_-]/g, '').slice(0, 32);
  return id || fallback;
}

function clampInt(value, min, max, fallback) {
  const n = Number(value);
  if (value === null || value === undefined || value === '' || !Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, Math.round(n)));
}

function toBool(value, fallback) {
  if (typeof value === 'boolean') return value;
  if (value === 1 || value === '1' || value === 'true') return true;
  if (value === 0 || value === '0' || value === 'false') return false;
  return fallback;
}

/** IP-ish / hostname string (max 64 chars), or '' when absent. */
function cleanAddress(value) {
  if (typeof value !== 'string') return '';
  return value.trim().replace(/[^A-Za-z0-9.:\-\[\]]/g, '').slice(0, 64);
}

/** Match lifecycle state: lobby | loading | playing | post_match. */
function cleanState(value, fallback) {
  if (typeof value !== 'string') return fallback;
  const state = value.trim().toLowerCase();
  return VALID_MATCH_STATES.has(state) ? state : fallback;
}

/** Generate a 24-byte random hex host management token. */
function generateHostToken() {
  return crypto.randomBytes(24).toString('hex');
}

/** Extract bearer or X-Host-Token secret from request headers. */
function extractHostToken(req) {
  const auth = req.headers.authorization;
  if (typeof auth === 'string') {
    const match = auth.match(/^Bearer\s+(.+)$/i);
    if (match && match[1]) {
      return match[1].trim();
    }
  }
  const headerToken = req.headers['x-host-token'];
  if (typeof headerToken === 'string' && headerToken.trim()) {
    return headerToken.trim();
  }
  return '';
}

/** Constant-time token comparison. */
function tokensMatch(expected, actual) {
  if (typeof expected !== 'string' || typeof actual !== 'string' || !expected || !actual) {
    return false;
  }
  const a = Buffer.from(expected, 'utf8');
  const b = Buffer.from(actual, 'utf8');
  if (a.length !== b.length) {
    return false;
  }
  return crypto.timingSafeEqual(a, b);
}

/**
 * Applies optional metadata from `body` onto `room`. With `isCreate`, missing fields
 * get their defaults; otherwise only fields present in `body` change (heartbeat/PUT).
 */
function applyMetadata(room, body, isCreate) {
  const has = (key) => Object.prototype.hasOwnProperty.call(body, key);
  if (isCreate || has('host_name')) room.host_name = cleanText(body.host_name, 32, isCreate ? DEFAULT_HOST_NAME : room.host_name);
  if (isCreate || has('map_id')) room.map_id = cleanId(body.map_id, isCreate ? DEFAULT_MAP_ID : room.map_id);
  if (isCreate || has('game_mode')) room.game_mode = cleanId(body.game_mode, isCreate ? DEFAULT_GAME_MODE : room.game_mode);
  if (isCreate || has('bot_difficulty')) room.bot_difficulty = cleanId(body.bot_difficulty, isCreate ? DEFAULT_BOT_DIFFICULTY : room.bot_difficulty);
  if (isCreate || has('is_dedicated')) room.is_dedicated = toBool(body.is_dedicated, isCreate ? false : room.is_dedicated);
  if (isCreate || has('max_players')) room.max_players = clampInt(body.max_players, 2, 8, isCreate ? 8 : room.max_players);
  if (isCreate || has('players')) room.players = clampInt(body.players, 0, 8, isCreate ? (room.is_dedicated ? 0 : 1) : room.players);
  if (isCreate || has('public')) room.public = toBool(body.public, isCreate ? false : room.public);
  if (isCreate || has('internet_ready')) room.internet_ready = toBool(body.internet_ready, isCreate ? false : room.internet_ready);
  if (isCreate || has('state')) room.state = cleanState(body.state, isCreate ? DEFAULT_MATCH_STATE : (room.state || DEFAULT_MATCH_STATE));
  if (isCreate || has('joinable')) {
    const defaultJoinable = room.state === DEFAULT_MATCH_STATE && room.players < room.max_players;
    room.joinable = toBool(body.joinable, isCreate ? defaultJoinable : room.joinable);
  } else if (has('state') || has('players') || has('max_players')) {
    room.joinable = room.state === DEFAULT_MATCH_STATE && room.players < room.max_players;
  }
  if (has('lan_ip')) room.lan_ip = cleanAddress(body.lan_ip);
  if (has('public_ip')) room.public_ip = cleanAddress(body.public_ip);
  return room;
}

/** Public-directory view of a room (never includes address / IPs / host_token). */
function publicSummary(room) {
  return {
    code: room.code,
    host_name: room.host_name,
    map_id: room.map_id,
    game_mode: room.game_mode,
    bot_difficulty: room.bot_difficulty,
    players: room.players,
    max_players: room.max_players,
    is_dedicated: room.is_dedicated,
    internet_ready: room.internet_ready,
    state: room.state || DEFAULT_MATCH_STATE,
    joinable: typeof room.joinable === 'boolean' ? room.joinable : true,
    updated_at: room.updated_at,
  };
}

/** JSON view of a room as returned by POST/GET/heartbeat (internal expiry & auth fields hidden). */
function roomView(room) {
  const { expires_at: _expiresAt, host_token: _hostToken, ...view } = room;
  return view;
}

// ---------------------------------------------------------------------------
// Room Store & Helpers
// ---------------------------------------------------------------------------

function createRoomStore() {
  /** @type {Map<string, object>} code -> room record (see applyMetadata for fields). */
  const rooms = new Map();

  function purgeExpired(now = Date.now()) {
    let removed = 0;
    for (const [code, room] of rooms.entries()) {
      if (room.expires_at <= now) {
        rooms.delete(code);
        removed += 1;
      }
    }
    return removed;
  }

  function generateCode() {
    for (let attempt = 0; attempt < 64; attempt += 1) {
      let suffix = '';
      for (let i = 0; i < CODE_RANDOM_LENGTH; i += 1) {
        suffix += CODE_ALPHABET[crypto.randomInt(0, CODE_ALPHABET.length)];
      }
      const candidate = `${CODE_PREFIX}${suffix}`;
      if (!rooms.has(candidate)) {
        return candidate;
      }
    }
    throw new Error('Failed to generate a unique room code');
  }

  function count() {
    purgeExpired();
    return rooms.size;
  }

  function create({ address, port, customCode, publicIp, body }) {
    const now = Date.now();
    purgeExpired(now);

    let code;
    if (customCode) {
      code = customCode.trim().toUpperCase();
      if (!/^[A-Z0-9-]{3,16}$/.test(code)) {
        const err = new Error('Invalid custom room code (use 3-16 letters, digits, or hyphens)');
        err.statusCode = 400;
        throw err;
      }
      if (rooms.has(code)) {
        const err = new Error('Room code already in use');
        err.statusCode = 409;
        throw err;
      }
    } else {
      code = generateCode();
    }

    const nowSec = Math.floor(now / 1000);
    const hostToken = generateHostToken();
    const room = applyMetadata(
      { code, address, port, host_token: hostToken, created_at: nowSec, updated_at: nowSec, expires_at: now + ROOM_TTL_MS },
      body || {},
      true,
    );
    if (!room.public_ip && publicIp) room.public_ip = cleanAddress(publicIp);
    rooms.set(code, room);
    return room;
  }

  /** Refreshes a room's TTL and applies optional metadata updates. null if missing. */
  function heartbeat(rawCode, body) {
    const room = get(rawCode);
    if (!room) {
      return null;
    }
    applyMetadata(room, body || {}, false);
    const newAddress = cleanAddress(body && body.address) || cleanAddress(body && body.host);
    if (newAddress) room.address = newAddress;
    const now = Date.now();
    room.updated_at = Math.floor(now / 1000);
    room.expires_at = now + ROOM_TTL_MS;
    return room;
  }

  /** Public rooms only, most players first then newest, capped at MAX_LISTED_ROOMS. */
  function listPublic() {
    purgeExpired();
    return [...rooms.values()]
      .filter((room) => room.public === true)
      .sort((a, b) => b.players - a.players || b.updated_at - a.updated_at)
      .slice(0, MAX_LISTED_ROOMS)
      .map(publicSummary);
  }

  function get(rawCode) {
    const code = rawCode.trim().toUpperCase();
    const room = rooms.get(code);
    if (!room) {
      return null;
    }
    if (room.expires_at <= Date.now()) {
      rooms.delete(code);
      return null;
    }
    return room;
  }

  function remove(rawCode) {
    const code = rawCode.trim().toUpperCase();
    return rooms.delete(code);
  }

  return { count, create, get, heartbeat, listPublic, remove, purgeExpired };
}

/**
 * Extracts a clean client IP from X-Forwarded-For or socket.remoteAddress.
 */
function inferClientAddress(req) {
  const forwarded = req.headers['x-forwarded-for'];
  let ip = '';
  if (typeof forwarded === 'string' && forwarded.trim().length > 0) {
    ip = forwarded.split(',')[0].trim();
  } else if (req.socket && req.socket.remoteAddress) {
    ip = req.socket.remoteAddress;
  }

  // Strip IPv4-mapped IPv6 prefix (e.g. "::ffff:127.0.0.1" -> "127.0.0.1")
  if (ip.startsWith('::ffff:')) {
    ip = ip.slice(7);
  }
  return ip || '127.0.0.1';
}

function sendJson(res, statusCode, payload, extraHeaders = {}) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Host-Token',
    'Cache-Control': 'no-store',
    ...extraHeaders,
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const contentLength = Number(req.headers['content-length'] || 0);
    if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
      const err = new Error('Request body too large');
      err.statusCode = 413;
      req.resume();
      reject(err);
      return;
    }

    const chunks = [];
    let totalBytes = 0;
    let settled = false;

    req.on('data', (chunk) => {
      if (settled) {
        return;
      }
      totalBytes += chunk.length;
      if (totalBytes > MAX_BODY_BYTES) {
        settled = true;
        const err = new Error('Request body too large');
        err.statusCode = 413;
        req.resume();
        reject(err);
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
      if (settled) {
        return;
      }
      settled = true;
      const raw = Buffer.concat(chunks).toString('utf8').trim();
      if (!raw) {
        resolve({});
        return;
      }
      try {
        const parsed = JSON.parse(raw);
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
          const err = new Error('Request body must be a JSON object');
          err.statusCode = 400;
          reject(err);
          return;
        }
        resolve(parsed);
      } catch {
        const err = new Error('Invalid JSON body');
        err.statusCode = 400;
        reject(err);
      }
    });

    req.on('error', (err) => {
      if (!settled) {
        settled = true;
        reject(err);
      }
    });
  });
}

// ---------------------------------------------------------------------------
// HTTP Server Factory
// ---------------------------------------------------------------------------

function createMatchmakerServer(options = {}) {
  const store = createRoomStore();
  const maxRegistrationsPerIp = Number.isInteger(options.maxRegistrationsPerIp) && options.maxRegistrationsPerIp > 0
    ? options.maxRegistrationsPerIp
    : MAX_REGISTRATIONS_PER_IP;
  const rateLimitWindowMs = Number.isInteger(options.rateLimitWindowMs) && options.rateLimitWindowMs > 0
    ? options.rateLimitWindowMs
    : RATE_LIMIT_WINDOW_MS;
  /** @type {Map<string, number[]>} ip -> recent registration timestamps */
  const registrationsByIp = new Map();

  function checkRegistrationQuota(ip, now = Date.now()) {
    const key = ip || 'unknown';
    const cutoff = now - rateLimitWindowMs;
    const recent = (registrationsByIp.get(key) || []).filter((ts) => ts > cutoff);
    if (recent.length >= maxRegistrationsPerIp) {
      registrationsByIp.set(key, recent);
      const retryAfterSec = Math.max(1, Math.ceil((recent[0] + rateLimitWindowMs - now) / 1000));
      return { allowed: false, retryAfterSec };
    }
    recent.push(now);
    registrationsByIp.set(key, recent);
    return { allowed: true, retryAfterSec: 0 };
  }

  function pruneRateLimits(now = Date.now()) {
    const cutoff = now - rateLimitWindowMs;
    for (const [ip, timestamps] of registrationsByIp.entries()) {
      const recent = timestamps.filter((ts) => ts > cutoff);
      if (recent.length === 0) {
        registrationsByIp.delete(ip);
      } else {
        registrationsByIp.set(ip, recent);
      }
    }
  }

  function verifyRoomOwnership(req, res, rawCode) {
    const room = store.get(rawCode);
    if (!room) {
      sendJson(res, 404, { error: 'Room not found or expired' });
      return null;
    }
    const token = extractHostToken(req);
    if (!token) {
      sendJson(res, 401, { error: 'Missing host token' });
      return null;
    }
    if (!tokensMatch(room.host_token, token)) {
      sendJson(res, 403, { error: 'Invalid host token' });
      return null;
    }
    return room;
  }

  const cleanupTimer = setInterval(() => {
    store.purgeExpired();
    pruneRateLimits();
  }, CLEANUP_INTERVAL_MS);
  // Don't keep the Node event loop alive solely for the cleanup timer.
  cleanupTimer.unref();

  async function handleHeartbeat(req, res, rawCode) {
    if (!verifyRoomOwnership(req, res, rawCode)) {
      return;
    }
    const body = await readJsonBody(req);
    const room = store.heartbeat(rawCode, body);
    if (!room) {
      sendJson(res, 404, { error: 'Room not found or expired' });
      return;
    }
    sendJson(res, 200, { ok: true, ...roomView(room), expires_in: Math.floor(ROOM_TTL_MS / 1000) });
  }

  const server = http.createServer(async (req, res) => {
    // Handle CORS preflight
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Host-Token',
      });
      res.end();
      return;
    }

    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    const pathname = url.pathname.replace(/\/+$/, '') || '/';

    try {
      // Static MkDocs site at /docs/ (when built into ../site)
      if (tryServeDocs(req, res, url.pathname)) {
        return;
      }

      // GET /health
      if (pathname === '/health') {
        if (req.method !== 'GET') {
          sendJson(res, 405, { error: 'Method not allowed' });
          return;
        }
        sendJson(res, 200, { ok: true, rooms: store.count(), public_rooms: store.listPublic().length });
        return;
      }

      // GET /rooms (public directory)  &  POST /rooms (register)
      if (pathname === '/rooms') {
        if (req.method === 'GET') {
          sendJson(res, 200, { ok: true, rooms: store.listPublic() });
          return;
        }
        if (req.method !== 'POST') {
          sendJson(res, 405, { error: 'Method not allowed' });
          return;
        }
        const clientIp = inferClientAddress(req);
        const quota = checkRegistrationQuota(clientIp);
        if (!quota.allowed) {
          sendJson(
            res,
            429,
            { error: 'Too many room registrations from this IP; please wait and try again' },
            { 'Retry-After': String(quota.retryAfterSec) },
          );
          return;
        }
        const body = await readJsonBody(req);

        // `host` is accepted as an alias for `address`.
        const address = cleanAddress(body.address) || cleanAddress(body.host) || clientIp;

        let port = DEFAULT_GAME_PORT;
        if (body.port !== undefined && body.port !== null && body.port !== '') {
          const parsedPort = Number(body.port);
          if (!Number.isInteger(parsedPort) || parsedPort < 1 || parsedPort > 65535) {
            sendJson(res, 400, { error: 'Invalid port (must be an integer between 1 and 65535)' });
            return;
          }
          port = parsedPort;
        }

        const customCode = typeof body.code === 'string' && body.code.trim() ? body.code : '';

        const room = store.create({ address, port, customCode, publicIp: clientIp, body });
        sendJson(res, 201, { ...roomView(room), host_token: room.host_token, expires_in: Math.floor(ROOM_TTL_MS / 1000) });
        return;
      }

      // POST /rooms/:code/heartbeat  (PUT /rooms/:code is handled below)
      const heartbeatMatch = pathname.match(/^\/rooms\/([^/]+)\/heartbeat$/);
      if (heartbeatMatch) {
        if (req.method !== 'POST') {
          sendJson(res, 405, { error: 'Method not allowed' });
          return;
        }
        await handleHeartbeat(req, res, decodeURIComponent(heartbeatMatch[1]));
        return;
      }

      // GET /rooms/:code  &  DELETE /rooms/:code
      const roomMatch = pathname.match(/^\/rooms\/([^/]+)$/);
      if (roomMatch) {
        const rawCode = decodeURIComponent(roomMatch[1]);

        if (req.method === 'GET') {
          const room = store.get(rawCode);
          if (!room) {
            sendJson(res, 404, { error: 'Room not found or expired' });
            return;
          }
          sendJson(res, 200, roomView(room));
          return;
        }

        if (req.method === 'PUT') {
          await handleHeartbeat(req, res, rawCode);
          return;
        }

        if (req.method === 'DELETE') {
          if (!verifyRoomOwnership(req, res, rawCode)) {
            return;
          }
          store.remove(rawCode);
          sendJson(res, 200, { ok: true });
          return;
        }

        sendJson(res, 405, { error: 'Method not allowed' });
        return;
      }

      sendJson(res, 404, { error: 'Not found' });
    } catch (err) {
      const status = err && err.statusCode ? err.statusCode : 500;
      const message = status >= 500 ? 'Internal server error' : err.message;
      sendJson(res, status, { error: message });
    }
  });

  server.on('close', () => {
    clearInterval(cleanupTimer);
  });

  return server;
}

// ---------------------------------------------------------------------------
// Built-in Smoke Test (`node server.js --self-test`)
// ---------------------------------------------------------------------------

async function runSelfTest() {
  const server = createMatchmakerServer();

  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  try {
    // 1. GET /health (empty)
    let res = await fetch(`${baseUrl}/health`);
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
    let data = await res.json();
    assert.deepEqual(data, { ok: true, rooms: 0, public_rooms: 0 });
    console.log('PASS  GET /health (initial)');

    // 2. POST /rooms (auto code + inferred IP + default port)
    res = await fetch(`${baseUrl}/rooms`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Forwarded-For': '203.0.113.42, 10.0.0.1',
      },
      body: JSON.stringify({ host_name: 'Keith' }),
    });
    assert.equal(res.status, 201);
    data = await res.json();
    assert.match(data.code, /^S7-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}$/);
    assert.equal(data.address, '203.0.113.42');
    assert.equal(data.port, 7777);
    assert.equal(data.host_name, 'Keith');
    assert.equal(data.expires_in, 1800);
    assert.equal(typeof data.host_token, 'string');
    assert.equal(data.host_token.length, 48);
    const createdCode = data.code;
    const createdToken = data.host_token;
    console.log(`PASS  POST /rooms -> ${createdCode} (${data.address}:${data.port}, host_token issued)`);

    // 3. GET /health (1 active room)
    res = await fetch(`${baseUrl}/health`);
    data = await res.json();
    assert.deepEqual(data, { ok: true, rooms: 1, public_rooms: 0 });
    console.log('PASS  GET /health (rooms === 1)');

    // 4. GET /rooms/:code (case-insensitive lookup; host_token must never leak)
    res = await fetch(`${baseUrl}/rooms/${createdCode.toLowerCase()}`);
    assert.equal(res.status, 200);
    data = await res.json();
    assert.equal(data.code, createdCode);
    assert.equal(data.address, '203.0.113.42');
    assert.equal(data.port, 7777);
    assert.equal(data.host_name, 'Keith');
    // v0.2.0+ metadata defaults
    assert.equal(data.map_id, 'sector7_ruins');
    assert.equal(data.game_mode, 'ffa');
    assert.equal(data.bot_difficulty, 'veteran');
    assert.equal(data.players, 1);
    assert.equal(data.max_players, 8);
    assert.equal(data.public, false);
    assert.equal(data.is_dedicated, false);
    assert.equal(data.internet_ready, false);
    assert.equal(data.state, 'lobby');
    assert.equal(data.joinable, true);
    assert.equal(data.expires_at, undefined);
    assert.equal(data.host_token, undefined);
    console.log(`PASS  GET /rooms/${createdCode.toLowerCase()} (case-insensitive, host_token hidden)`);

    // 5. POST /rooms (custom code + explicit address + custom port)
    res = await fetch(`${baseUrl}/rooms`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        host_name: 'Sector7 Dedicated',
        address: '198.51.100.7',
        port: 7788,
        code: 's7-test',
        is_dedicated: true,
        players: 0,
      }),
    });
    assert.equal(res.status, 201);
    data = await res.json();
    assert.equal(data.code, 'S7-TEST');
    assert.equal(data.address, '198.51.100.7');
    assert.equal(data.port, 7788);
    assert.equal(data.is_dedicated, true);
    assert.equal(data.players, 0);
    assert.equal(data.joinable, true);
    console.log('PASS  POST /rooms (custom code + explicit address/port + dedicated 0 players)');

    // 5b. POST /rooms with rich metadata (public room, sanitized + clamped)
    res = await fetch(`${baseUrl}/rooms`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        host_name: 'A Very Long Operator Callsign That Exceeds Limits',
        address: '198.51.100.9',
        port: 7777,
        map_id: 'Neon_District',
        game_mode: 'tdm',
        bot_difficulty: 'terminator',
        players: 99,
        max_players: 1,
        public: true,
        internet_ready: true,
        lan_ip: '192.168.1.20',
      }),
    });
    assert.equal(res.status, 201);
    data = await res.json();
    const publicCode = data.code;
    assert.equal(data.host_name.length, 32);
    assert.equal(data.map_id, 'neon_district');
    assert.equal(data.players, 8);
    assert.equal(data.max_players, 2);
    assert.equal(data.public, true);
    assert.equal(data.internet_ready, true);
    assert.equal(data.lan_ip, '192.168.1.20');
    console.log(`PASS  POST /rooms (rich metadata) -> ${publicCode}`);

    // 5c. GET /rooms lists only public rooms, without addresses or host_token
    res = await fetch(`${baseUrl}/rooms`);
    assert.equal(res.status, 200);
    data = await res.json();
    assert.equal(data.ok, true);
    assert.equal(data.rooms.length, 1);
    assert.equal(data.rooms[0].code, publicCode);
    assert.equal(data.rooms[0].game_mode, 'tdm');
    assert.equal(data.rooms[0].address, undefined);
    assert.equal(data.rooms[0].lan_ip, undefined);
    assert.equal(data.rooms[0].host_token, undefined);
    assert.deepEqual(Object.keys(data.rooms[0]).sort(), [
      'bot_difficulty', 'code', 'game_mode', 'host_name', 'internet_ready', 'is_dedicated',
      'joinable', 'map_id', 'max_players', 'players', 'state', 'updated_at',
    ]);
    console.log('PASS  GET /rooms (public only, no addresses or tokens)');

    // 5d. Ownership enforcement: mutations without or with wrong token are rejected (401/403)
    res = await fetch(`${baseUrl}/rooms/${createdCode}/heartbeat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ players: 5 }),
    });
    assert.equal(res.status, 401);
    res = await fetch(`${baseUrl}/rooms/${createdCode}/heartbeat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: 'Bearer wrong-token',
      },
      body: JSON.stringify({ players: 5 }),
    });
    assert.equal(res.status, 403);
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, { method: 'PUT' });
    assert.equal(res.status, 401);
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, { method: 'DELETE' });
    assert.equal(res.status, 401);
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, {
      method: 'DELETE',
      headers: { 'X-Host-Token': 'wrong-token' },
    });
    assert.equal(res.status, 403);
    console.log('PASS  Ownership enforcement (401 without token, 403 with wrong token)');

    // 5e. Authorized heartbeat updates metadata + public address and persists on resolve
    res = await fetch(`${baseUrl}/rooms/${createdCode}/heartbeat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${createdToken}`,
      },
      body: JSON.stringify({
        players: 3,
        map_id: 'foundry',
        public: true,
        address: '203.0.113.50',
        state: 'playing',
        joinable: false,
      }),
    });
    assert.equal(res.status, 200);
    data = await res.json();
    assert.equal(data.ok, true);
    assert.equal(data.players, 3);
    assert.equal(data.map_id, 'foundry');
    assert.equal(data.address, '203.0.113.50');
    assert.equal(data.host_name, 'Keith');
    assert.equal(data.state, 'playing');
    assert.equal(data.joinable, false);
    assert.equal(data.host_token, undefined);
    assert.equal(data.expires_in, 1800);

    // Verify public address persisted on subsequent GET /rooms/:code resolution
    res = await fetch(`${baseUrl}/rooms/${createdCode}`);
    assert.equal(res.status, 200);
    data = await res.json();
    assert.equal(data.address, '203.0.113.50');
    assert.equal(data.state, 'playing');
    assert.equal(data.joinable, false);

    res = await fetch(`${baseUrl}/rooms`);
    data = await res.json();
    assert.equal(data.rooms.length, 2);
    assert.equal(data.rooms[0].code, publicCode); // 8 players sorts first
    console.log('PASS  POST /rooms/:code/heartbeat (authorized + address persistence + listing)');

    // 5f. PUT /rooms/:code via X-Host-Token + heartbeat on unknown room -> 404
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, {
      method: 'PUT',
      headers: { 'X-Host-Token': createdToken },
    });
    assert.equal(res.status, 200);
    data = await res.json();
    assert.equal(data.players, 3);
    res = await fetch(`${baseUrl}/rooms/S7-ZZZZ/heartbeat`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${createdToken}` },
    });
    assert.equal(res.status, 404);
    res = await fetch(`${baseUrl}/health`);
    data = await res.json();
    assert.equal(data.public_rooms, 2);
    console.log('PASS  PUT /rooms/:code (X-Host-Token) + heartbeat 404 + /health public_rooms');

    // 6. DELETE /rooms/:code (authorized)
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${createdToken}` },
    });
    assert.equal(res.status, 200);
    data = await res.json();
    assert.deepEqual(data, { ok: true });
    console.log(`PASS  DELETE /rooms/${createdCode} (authorized)`);

    // 7. GET /rooms/:code after delete -> 404
    res = await fetch(`${baseUrl}/rooms/${createdCode}`);
    assert.equal(res.status, 404);
    data = await res.json();
    assert.deepEqual(data, { error: 'Room not found or expired' });
    console.log(`PASS  GET /rooms/${createdCode} -> 404 after delete`);

    // 8. Oversized request body -> 413
    res = await fetch(`${baseUrl}/rooms`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Forwarded-For': '198.51.100.88',
      },
      body: JSON.stringify({ host_name: 'X'.repeat(MAX_BODY_BYTES + 128) }),
    });
    assert.equal(res.status, 413);
    console.log('PASS  POST /rooms oversized body -> 413');

    // 9. Per-IP registration quota -> 429
    const quotaServer = createMatchmakerServer({ maxRegistrationsPerIp: 2, rateLimitWindowMs: 60_000 });
    await new Promise((resolve) => quotaServer.listen(0, '127.0.0.1', resolve));
    const quotaUrl = `http://127.0.0.1:${quotaServer.address().port}`;
    try {
      for (let i = 0; i < 2; i += 1) {
        const okRes = await fetch(`${quotaUrl}/rooms`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': '198.51.100.99' },
          body: JSON.stringify({ host_name: `QuotaHost${i}` }),
        });
        assert.equal(okRes.status, 201);
      }
      const blockedRes = await fetch(`${quotaUrl}/rooms`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': '198.51.100.99' },
        body: JSON.stringify({ host_name: 'QuotaBlocked' }),
      });
      assert.equal(blockedRes.status, 429);
      assert.ok(Number(blockedRes.headers.get('retry-after')) >= 1);
      console.log('PASS  Per-IP registration quota -> 429');
    } finally {
      await new Promise((resolve) => quotaServer.close(resolve));
    }

    // 10. OPTIONS preflight CORS check
    res = await fetch(`${baseUrl}/rooms`, { method: 'OPTIONS' });
    assert.equal(res.status, 204);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
    assert.match(res.headers.get('access-control-allow-headers') || '', /Authorization/);
    assert.match(res.headers.get('access-control-allow-headers') || '', /X-Host-Token/);
    console.log('PASS  OPTIONS /rooms (CORS preflight + auth headers)');

    console.log('\nAll relay-server smoke tests passed!');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

// ---------------------------------------------------------------------------
// Entrypoint
// ---------------------------------------------------------------------------

if (require.main === module) {
  if (process.argv.includes('--self-test') || process.argv.includes('--test')) {
    runSelfTest().catch((err) => {
      console.error('FAIL:', err);
      process.exitCode = 1;
    });
  } else {
    const port = Number(process.env.PORT) || DEFAULT_PORT;
    const host = '0.0.0.0';
    const server = createMatchmakerServer();

    server.listen(port, host, () => {
      console.log(`BioMech War Room-Code Server listening on http://${host}:${port}`);
    });

    const shutdown = (signal) => {
      console.log(`Received ${signal}, shutting down...`);
      server.close(() => process.exit(0));
    };
    process.on('SIGINT', () => shutdown('SIGINT'));
    process.on('SIGTERM', () => shutdown('SIGTERM'));
  }
}

module.exports = { createMatchmakerServer };
