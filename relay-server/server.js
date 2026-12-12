#!/usr/bin/env node
/**
 * BioMech War — Zero-Dependency Room-Code Matchmaker Server
 *
 * Maps short, easy-to-text room codes (e.g. "S7-4829") to active game hosts
 * (IP address + ENet UDP port) with a 30-minute TTL.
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

// Excludes visually ambiguous characters: O, 0, I, 1
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_PREFIX = 'S7-';
const CODE_RANDOM_LENGTH = 4;

// ---------------------------------------------------------------------------
// Room Store & Helpers
// ---------------------------------------------------------------------------

function createRoomStore() {
  /** @type {Map<string, { code: string, host_name: string, address: string, port: number, created_at: number, expires_at: number }>} */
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

  function create({ hostName, address, port, customCode }) {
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

    const room = {
      code,
      host_name: hostName,
      address,
      port,
      created_at: now,
      expires_at: now + ROOM_TTL_MS,
    };
    rooms.set(code, room);
    return room;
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

  return { count, create, get, remove, purgeExpired };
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

function sendJson(res, statusCode, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0;

    req.on('data', (chunk) => {
      totalBytes += chunk.length;
      if (totalBytes > MAX_BODY_BYTES) {
        const err = new Error('Request body too large');
        err.statusCode = 413;
        reject(err);
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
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

    req.on('error', (err) => reject(err));
  });
}

// ---------------------------------------------------------------------------
// HTTP Server Factory
// ---------------------------------------------------------------------------

function createMatchmakerServer() {
  const store = createRoomStore();

  const cleanupTimer = setInterval(() => {
    store.purgeExpired();
  }, CLEANUP_INTERVAL_MS);
  // Don't keep the Node event loop alive solely for the cleanup timer.
  cleanupTimer.unref();

  const server = http.createServer(async (req, res) => {
    // Handle CORS preflight
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type',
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
        sendJson(res, 200, { ok: true, rooms: store.count() });
        return;
      }

      // POST /rooms
      if (pathname === '/rooms') {
        if (req.method !== 'POST') {
          sendJson(res, 405, { error: 'Method not allowed' });
          return;
        }
        const body = await readJsonBody(req);

        const rawHostName = typeof body.host_name === 'string' ? body.host_name.trim() : '';
        const hostName = (rawHostName || 'Sector 7 Host').slice(0, 64);

        const rawAddress = typeof body.address === 'string' ? body.address.trim() : '';
        const address = rawAddress || inferClientAddress(req);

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

        const room = store.create({ hostName, address, port, customCode });
        sendJson(res, 201, {
          code: room.code,
          address: room.address,
          port: room.port,
          host_name: room.host_name,
          expires_in: Math.floor(ROOM_TTL_MS / 1000),
        });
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
          sendJson(res, 200, {
            code: room.code,
            address: room.address,
            port: room.port,
            host_name: room.host_name,
          });
          return;
        }

        if (req.method === 'DELETE') {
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
    assert.deepEqual(data, { ok: true, rooms: 0 });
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
    const createdCode = data.code;
    console.log(`PASS  POST /rooms -> ${createdCode} (${data.address}:${data.port})`);

    // 3. GET /health (1 active room)
    res = await fetch(`${baseUrl}/health`);
    data = await res.json();
    assert.deepEqual(data, { ok: true, rooms: 1 });
    console.log('PASS  GET /health (rooms === 1)');

    // 4. GET /rooms/:code (case-insensitive lookup)
    res = await fetch(`${baseUrl}/rooms/${createdCode.toLowerCase()}`);
    assert.equal(res.status, 200);
    data = await res.json();
    assert.deepEqual(data, {
      code: createdCode,
      address: '203.0.113.42',
      port: 7777,
      host_name: 'Keith',
    });
    console.log(`PASS  GET /rooms/${createdCode.toLowerCase()} (case-insensitive)`);

    // 5. POST /rooms (custom code + explicit address + custom port)
    res = await fetch(`${baseUrl}/rooms`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        host_name: 'Sector7 Dedicated',
        address: '198.51.100.7',
        port: 7788,
        code: 's7-test',
      }),
    });
    assert.equal(res.status, 201);
    data = await res.json();
    assert.equal(data.code, 'S7-TEST');
    assert.equal(data.address, '198.51.100.7');
    assert.equal(data.port, 7788);
    console.log('PASS  POST /rooms (custom code + explicit address/port)');

    // 6. DELETE /rooms/:code
    res = await fetch(`${baseUrl}/rooms/${createdCode}`, { method: 'DELETE' });
    assert.equal(res.status, 200);
    data = await res.json();
    assert.deepEqual(data, { ok: true });
    console.log(`PASS  DELETE /rooms/${createdCode}`);

    // 7. GET /rooms/:code after delete -> 404
    res = await fetch(`${baseUrl}/rooms/${createdCode}`);
    assert.equal(res.status, 404);
    data = await res.json();
    assert.deepEqual(data, { error: 'Room not found or expired' });
    console.log(`PASS  GET /rooms/${createdCode} -> 404 after delete`);

    // 8. OPTIONS preflight CORS check
    res = await fetch(`${baseUrl}/rooms`, { method: 'OPTIONS' });
    assert.equal(res.status, 204);
    assert.equal(res.headers.get('access-control-allow-origin'), '*');
    console.log('PASS  OPTIONS /rooms (CORS preflight)');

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
