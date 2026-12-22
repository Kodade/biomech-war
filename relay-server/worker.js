/**
 * BioMech War — Cloudflare Worker Room-Code Server (biomechwar.kodade.com)
 *
 * Implements the exact same JSON API as relay-server/server.js using Cloudflare
 * Workers + KV (Free tier: 100k reads/day, 1k writes/day, $0/month).
 *
 * v0.2.0: rich room metadata (host name, map, mode, bot difficulty, player counts,
 * public/dedicated/internet-ready flags), heartbeats that refresh the TTL, and a
 * public server directory at GET /rooms.
 *
 * KV layout: each room is stored under its bare code (e.g. "S7-4829") with the full
 * record as the value. Public-directory fields are ALSO written into the key's KV
 * metadata, so GET /rooms is a single ROOMS.list() call with zero extra reads.
 *
 * Deploy:
 *   cd relay-server
 *   npx wrangler kv namespace create ROOMS   # paste the returned id into wrangler.toml
 *   npx wrangler deploy
 */

const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // excludes O, 0, I, 1
const TTL_SECONDS = 1800; // 30 minutes
const MAX_BODY_BYTES = 16 * 1024; // 16 KB
const RATE_LIMIT_WINDOW_MS = 60 * 1000; // 1 minute per-IP registration window
const MAX_REGISTRATIONS_PER_IP = 10; // max room creations per IP per window
const MAX_LISTED_ROOMS = 50;
const MAX_LIST_PAGES = 5; // safety cap: 5 x 1000 keys
const HEALTH_CACHE_MS = 60 * 1000; // /health is polled by the landing page; cache the count

const DEFAULT_HOST_NAME = "OPERATOR";
const DEFAULT_MAP_ID = "sector7_ruins";
const DEFAULT_GAME_MODE = "ffa";
const DEFAULT_BOT_DIFFICULTY = "veteran";
const DEFAULT_MATCH_STATE = "lobby";
const VALID_MATCH_STATES = new Set(["lobby", "loading", "playing", "post_match"]);

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Host-Token",
};

// Isolate-local cache for the /health public room count (best effort only).
let healthCache = { at: 0, count: 0 };
// Isolate-local per-IP registration timestamps (avoids burning KV write quota).
const registrationsByIp = new Map();
let nextQuotaSweep = 0;

function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
      ...CORS_HEADERS,
      ...extraHeaders,
    },
  });
}

function generateCode() {
  const bytes = new Uint8Array(4);
  crypto.getRandomValues(bytes);
  let suffix = "";
  for (let i = 0; i < 4; i++) {
    suffix += ALPHABET[bytes[i] % ALPHABET.length];
  }
  return `S7-${suffix}`;
}

// ---------------------------------------------------------------------------
// Sanitizers (kept identical to server.js)
// ---------------------------------------------------------------------------

/** Printable text only, trimmed, capped at maxLen; falls back to `fallback`. */
function cleanText(value, maxLen, fallback) {
  if (typeof value !== "string" && typeof value !== "number") return fallback;
  const text = String(value)
    .replace(/[\u0000-\u001f\u007f]/g, "")
    .trim()
    .slice(0, maxLen);
  return text || fallback;
}

/** Identifier such as a map id or game mode: lowercase [a-z0-9_-], max 32 chars. */
function cleanId(value, fallback) {
  if (typeof value !== "string") return fallback;
  const id = value.trim().toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 32);
  return id || fallback;
}

function clampInt(value, min, max, fallback) {
  const n = Number(value);
  if (value === null || value === undefined || value === "" || !Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, Math.round(n)));
}

function toBool(value, fallback) {
  if (typeof value === "boolean") return value;
  if (value === 1 || value === "1" || value === "true") return true;
  if (value === 0 || value === "0" || value === "false") return false;
  return fallback;
}

/** IP-ish / hostname string (max 64 chars), or "" when absent. */
function cleanAddress(value) {
  if (typeof value !== "string") return "";
  return value.trim().replace(/[^A-Za-z0-9.:\-\[\]]/g, "").slice(0, 64);
}

/** Match lifecycle state: lobby | loading | playing | post_match. */
function cleanState(value, fallback) {
  if (typeof value !== "string") return fallback;
  const state = value.trim().toLowerCase();
  return VALID_MATCH_STATES.has(state) ? state : fallback;
}

/** Generate a 24-byte random hex host management token. */
function generateHostToken() {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

/** Extract bearer or X-Host-Token secret from request headers. */
function extractHostToken(request) {
  const auth = request.headers.get("Authorization");
  if (typeof auth === "string") {
    const match = auth.match(/^Bearer\s+(.+)$/i);
    if (match && match[1]) {
      return match[1].trim();
    }
  }
  const headerToken = request.headers.get("X-Host-Token");
  if (typeof headerToken === "string" && headerToken.trim()) {
    return headerToken.trim();
  }
  return "";
}

/** Constant-time token comparison. */
function tokensMatch(expected, actual) {
  if (typeof expected !== "string" || typeof actual !== "string" || !expected || !actual) {
    return false;
  }
  if (expected.length !== actual.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < expected.length; i++) {
    diff |= expected.charCodeAt(i) ^ actual.charCodeAt(i);
  }
  return diff === 0;
}

function checkRegistrationQuota(ip, now = Date.now()) {
  const key = ip || "unknown";
  const cutoff = now - RATE_LIMIT_WINDOW_MS;
  // Sweep on traffic because an idle isolate has no reliable background timer.
  if (now >= nextQuotaSweep) {
    nextQuotaSweep = now + RATE_LIMIT_WINDOW_MS;
    for (const [address, timestamps] of registrationsByIp) {
      if (timestamps[timestamps.length - 1] <= cutoff) registrationsByIp.delete(address);
    }
  }
  const recent = (registrationsByIp.get(key) || []).filter((ts) => ts > cutoff);
  if (recent.length >= MAX_REGISTRATIONS_PER_IP) {
    registrationsByIp.set(key, recent);
    const retryAfterSec = Math.max(1, Math.ceil((recent[0] + RATE_LIMIT_WINDOW_MS - now) / 1000));
    return { allowed: false, retryAfterSec };
  }
  recent.push(now);
  registrationsByIp.set(key, recent);
  return { allowed: true, retryAfterSec: 0 };
}

/**
 * Applies optional metadata from `body` onto `room`. With `isCreate`, missing fields
 * get their defaults; otherwise only fields present in `body` change (heartbeat/PUT).
 */
function applyMetadata(room, body, isCreate) {
  const has = (key) => Object.prototype.hasOwnProperty.call(body, key);
  if (isCreate || has("host_name")) room.host_name = cleanText(body.host_name, 32, isCreate ? DEFAULT_HOST_NAME : room.host_name);
  if (isCreate || has("map_id")) room.map_id = cleanId(body.map_id, isCreate ? DEFAULT_MAP_ID : room.map_id);
  if (isCreate || has("game_mode")) room.game_mode = cleanId(body.game_mode, isCreate ? DEFAULT_GAME_MODE : room.game_mode);
  if (isCreate || has("bot_difficulty")) room.bot_difficulty = cleanId(body.bot_difficulty, isCreate ? DEFAULT_BOT_DIFFICULTY : room.bot_difficulty);
  if (isCreate || has("is_dedicated")) room.is_dedicated = toBool(body.is_dedicated, isCreate ? false : room.is_dedicated);
  if (isCreate || has("max_players")) room.max_players = clampInt(body.max_players, 2, 8, isCreate ? 8 : room.max_players);
  if (isCreate || has("players")) room.players = clampInt(body.players, 0, 8, isCreate ? (room.is_dedicated ? 0 : 1) : room.players);
  if (isCreate || has("public")) room.public = toBool(body.public, isCreate ? false : room.public);
  if (isCreate || has("internet_ready")) room.internet_ready = toBool(body.internet_ready, isCreate ? false : room.internet_ready);
  if (isCreate || has("state")) room.state = cleanState(body.state, isCreate ? DEFAULT_MATCH_STATE : (room.state || DEFAULT_MATCH_STATE));
  if (isCreate || has("joinable")) {
    const defaultJoinable = room.state === DEFAULT_MATCH_STATE && room.players < room.max_players;
    room.joinable = toBool(body.joinable, isCreate ? defaultJoinable : room.joinable);
  } else if (has("state") || has("players") || has("max_players")) {
    room.joinable = room.state === DEFAULT_MATCH_STATE && room.players < room.max_players;
  }
  if (has("lan_ip")) room.lan_ip = cleanAddress(body.lan_ip);
  if (has("public_ip")) room.public_ip = cleanAddress(body.public_ip);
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
    joinable: typeof room.joinable === "boolean" ? room.joinable : true,
    updated_at: room.updated_at,
    public: room.public === true,
  };
}

/** JSON view of a room as returned by POST/GET/heartbeat (internal auth fields hidden). */
function roomView(room) {
  const { host_token: _hostToken, ...view } = room;
  return view;
}

async function saveRoom(env, room) {
  await env.ROOMS.put(room.code, JSON.stringify(room), {
    expirationTtl: TTL_SECONDS,
    metadata: publicSummary(room), // well under KV's 1024-byte metadata limit
  });
}

/** Lists public rooms from KV key metadata. Returns [] on an empty namespace. */
async function listPublicRooms(env) {
  const rooms = [];
  let cursor = undefined;
  for (let page = 0; page < MAX_LIST_PAGES; page++) {
    const result = await env.ROOMS.list(cursor ? { cursor } : {});
    for (const key of result.keys || []) {
      const meta = key.metadata;
      if (meta && meta.public === true && typeof meta.code === "string") {
        const { public: _ignored, ...entry } = meta;
        rooms.push(entry);
      }
    }
    if (result.list_complete || !result.cursor) break;
    cursor = result.cursor;
  }
  rooms.sort((a, b) => (b.players || 0) - (a.players || 0) || (b.updated_at || 0) - (a.updated_at || 0));
  return rooms.slice(0, MAX_LISTED_ROOMS);
}

function nowSeconds() {
  return Math.floor(Date.now() / 1000);
}

async function readJsonBody(request, { allowEmpty = false } = {}) {
  const contentLength = Number(request.headers.get("Content-Length") || 0);
  if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
    return { error: "Request body too large", status: 413 };
  }
  // Content-Length can be absent. Bound memory even for many tiny chunks.
  const buffer = new Uint8Array(MAX_BODY_BYTES);
  let size = 0;
  if (request.body) {
    const reader = request.body.getReader();
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (size + value.byteLength > MAX_BODY_BYTES) {
          await reader.cancel().catch(() => {});
          return { error: "Request body too large", status: 413 };
        }
        buffer.set(value, size);
        size += value.byteLength;
      }
    } finally {
      reader.releaseLock();
    }
  }
  const text = new TextDecoder().decode(buffer.subarray(0, size)).trim();
  if (!text) {
    return allowEmpty ? { body: {} } : { error: "Invalid JSON body", status: 400 };
  }
  try {
    const parsed = JSON.parse(text);
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
      return { error: "Request body must be a JSON object", status: 400 };
    }
    return { body: parsed };
  } catch {
    return { error: "Invalid JSON body", status: 400 };
  }
}

function verifyRoomOwnership(request, room) {
  const token = extractHostToken(request);
  if (!token) {
    return json({ error: "Missing host token" }, 401);
  }
  if (!tokensMatch(room.host_token, token)) {
    return json({ error: "Invalid host token" }, 403);
  }
  return null;
}

// Static assets can return the entire MP4 even when a player requests a seek.
// Slice the response as it streams so concurrent viewers don't buffer 18 MB each.
function byteWindow(body, skip, remaining) {
  const reader = body.getReader();
  return new ReadableStream({
    async pull(controller) {
      while (true) {
        const { value, done } = await reader.read();
        if (done) throw new Error("Incomplete video asset");
        if (skip >= value.length) {
          skip -= value.length;
          continue;
        }
        const part = value.subarray(skip, skip + remaining);
        skip = 0;
        remaining -= part.length;
        controller.enqueue(part);
        if (remaining === 0) {
          controller.close();
          await reader.cancel();
        }
        return;
      }
    },
    cancel(reason) { return reader.cancel(reason); },
  });
}

async function serveVideo(request, assets) {
  const response = await assets.fetch(request);
  const size = Number(response.headers.get("Content-Length") || response.headers.get("X-Video-Bytes"));
  if (response.status !== 200 || !size || response.headers.has("Content-Encoding")) return response;

  const headers = new Headers(response.headers);
  headers.set("Accept-Ranges", "bytes");
  const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get("Range"));
  const validator = request.headers.get("If-Range");
  if (request.method === "HEAD" || !range || (!range[1] && !range[2]) ||
      (validator && validator !== headers.get("ETag"))) {
    return new Response(response.body, { headers });
  }
  const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
  const end = range[1] && range[2] ? Math.min(size - 1, Number(range[2])) : size - 1;
  if (start > end) {
    await response.body.cancel();
    return new Response(null, { status: 416, headers: { "Content-Range": `bytes */${size}` } });
  }
  const length = end - start + 1;
  headers.set("Content-Range", `bytes ${start}-${end}/${size}`);
  headers.set("Content-Length", String(length));
  let body = response.body;
  if (length !== size) {
    body = byteWindow(body, start, length);
    // Workers sets Content-Length from the stream rather than the header.
    if (typeof FixedLengthStream !== "undefined") body = body.pipeThrough(new FixedLengthStream(length));
  }
  return new Response(body, { status: 206, headers });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (request.method === "GET" && path === "/health") {
      let publicRooms = healthCache.count;
      if (Date.now() - healthCache.at > HEALTH_CACHE_MS) {
        try {
          publicRooms = (await listPublicRooms(env)).length;
          healthCache = { at: Date.now(), count: publicRooms };
        } catch {
          // KV hiccup: keep the last known count; health itself is still OK.
        }
      }
      return json({
        ok: true,
        service: "BioMech War Room-Code Server (Cloudflare Worker)",
        domain: "biomechwar.kodade.com",
        public_rooms: publicRooms,
      });
    }

    if (path === "/docs" && !url.pathname.endsWith("/")) {
      return Response.redirect(`${url.origin}/docs/`, 301);
    }

    // GET /rooms — public server directory (private rooms are never listed).
    if (request.method === "GET" && path === "/rooms") {
      try {
        const rooms = await listPublicRooms(env);
        return json({ ok: true, rooms }, 200);
      } catch {
        return json({ ok: false, rooms: [], error: "Room directory unavailable" }, 503);
      }
    }

    if (request.method === "POST" && path === "/rooms") {
      const clientIp =
        request.headers.get("CF-Connecting-IP") ||
        request.headers.get("X-Forwarded-For")?.split(",")[0]?.trim() ||
        "";
      const quota = checkRegistrationQuota(clientIp);
      if (!quota.allowed) {
        return json(
          { error: "Too many room registrations from this IP; please wait and try again" },
          429,
          { "Retry-After": String(quota.retryAfterSec) },
        );
      }

      const parsedBody = await readJsonBody(request, { allowEmpty: true });
      if (parsedBody.error) {
        return json({ error: parsedBody.error }, parsedBody.status);
      }
      const body = parsedBody.body;

      const port = Number(body.port || 7777);
      if (!Number.isInteger(port) || port < 1 || port > 65535) {
        return json({ error: "Invalid port" }, 400);
      }

      // `host` is accepted as an alias for `address`.
      const address = cleanAddress(body.address) || cleanAddress(body.host) || clientIp;
      if (!address) {
        return json({ error: "Could not determine host address" }, 400);
      }

      let code = body.code ? String(body.code).trim().toUpperCase() : "";
      if (code && !/^[A-Z0-9-]{3,16}$/.test(code)) {
        return json({ error: "Invalid custom room code (use 3-16 letters, digits, or hyphens)" }, 400);
      }
      if (code) {
        // A requested custom code must never silently replace a live room: the
        // existing host would keep heartbeating while joiners are routed to the
        // newcomer. Refuse with 409 so the client can pick another code.
        // (KV is eventually consistent, so this is a best-effort guard; the
        // host_token check on heartbeat/delete still protects ownership.)
        const existing = await env.ROOMS.get(code);
        if (existing) {
          return json({ error: "Room code already in use", code }, 409);
        }
      } else {
        // Generated codes: retry on collision instead of overwriting.
        for (let tries = 0; tries < 8; tries++) {
          const candidate = generateCode();
          const existing = await env.ROOMS.get(candidate);
          if (!existing) {
            code = candidate;
            break;
          }
        }
      }
      if (!code) {
        return json({ error: "Could not allocate unique room code" }, 503);
      }

      const now = nowSeconds();
      const hostToken = generateHostToken();
      const room = applyMetadata(
        { code, address, port, host_token: hostToken, created_at: now, updated_at: now },
        body,
        true,
      );
      if (!room.public_ip && clientIp) room.public_ip = cleanAddress(clientIp);
      await saveRoom(env, room);

      return json({ ...roomView(room), host_token: room.host_token, expires_in: TTL_SECONDS }, 201);
    }

    // POST /rooms/:code/heartbeat — refresh TTL + optionally update metadata.
    const heartbeatMatch = path.match(/^\/rooms\/([A-Za-z0-9-]+)\/heartbeat$/);
    const roomMatch = path.match(/^\/rooms\/([A-Za-z0-9-]+)$/);
    const isHeartbeat =
      (heartbeatMatch && request.method === "POST") || (roomMatch && request.method === "PUT");
    if (isHeartbeat) {
      const code = (heartbeatMatch || roomMatch)[1].toUpperCase();
      const raw = await env.ROOMS.get(code);
      if (!raw) {
        return json({ error: "Room not found or expired" }, 404);
      }
      let room;
      try {
        room = JSON.parse(raw);
      } catch {
        return json({ error: "Room record corrupted" }, 500);
      }

      const authError = verifyRoomOwnership(request, room);
      if (authError) {
        return authError;
      }

      const parsedBody = await readJsonBody(request, { allowEmpty: true });
      if (parsedBody.error) {
        return json({ error: parsedBody.error }, parsedBody.status);
      }
      const body = parsedBody.body;

      // Fill defaults for rooms registered by pre-v0.2.0 clients.
      room = { ...applyMetadata({ ...room }, {}, true), ...room };
      applyMetadata(room, body, false);
      const newAddress = cleanAddress(body.address) || cleanAddress(body.host);
      if (newAddress) room.address = newAddress;
      room.updated_at = nowSeconds();
      await saveRoom(env, room);
      return json({ ok: true, ...roomView(room), expires_in: TTL_SECONDS }, 200);
    }

    if (heartbeatMatch) {
      return json({ error: "Method not allowed" }, 405);
    }

    if (roomMatch) {
      const code = roomMatch[1].toUpperCase();

      if (request.method === "GET") {
        const raw = await env.ROOMS.get(code);
        if (!raw) {
          return json({ error: "Room not found or expired" }, 404);
        }
        return json(roomView(JSON.parse(raw)), 200);
      }

      if (request.method === "DELETE") {
        const raw = await env.ROOMS.get(code);
        if (!raw) {
          return json({ error: "Room not found or expired" }, 404);
        }
        let room;
        try {
          room = JSON.parse(raw);
        } catch {
          return json({ error: "Room record corrupted" }, 500);
        }
        const authError = verifyRoomOwnership(request, room);
        if (authError) {
          return authError;
        }
        await env.ROOMS.delete(code);
        return json({ ok: true }, 200);
      }
    }

    if (env.ASSETS) {
      if ((path === "/media/gameplay.mp4" || path === "/media/hero.mp4") && ["GET", "HEAD"].includes(request.method)) {
        return serveVideo(request, env.ASSETS);
      }
      return env.ASSETS.fetch(request);
    }
    return json({ error: "Not found" }, 404);
  },
};
