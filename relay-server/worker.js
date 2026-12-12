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
const MAX_LISTED_ROOMS = 50;
const MAX_LIST_PAGES = 5; // safety cap: 5 x 1000 keys
const HEALTH_CACHE_MS = 60 * 1000; // /health is polled by the landing page; cache the count

const DEFAULT_HOST_NAME = "OPERATOR";
const DEFAULT_MAP_ID = "sector7_ruins";
const DEFAULT_GAME_MODE = "ffa";
const DEFAULT_BOT_DIFFICULTY = "veteran";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

// Isolate-local cache for the /health public room count (best effort only).
let healthCache = { at: 0, count: 0 };

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
      ...CORS_HEADERS,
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
  if (isCreate || has("max_players")) room.max_players = clampInt(body.max_players, 2, 8, isCreate ? 8 : room.max_players);
  if (isCreate || has("players")) room.players = clampInt(body.players, 1, 8, isCreate ? 1 : room.players);
  if (isCreate || has("public")) room.public = toBool(body.public, isCreate ? false : room.public);
  if (isCreate || has("is_dedicated")) room.is_dedicated = toBool(body.is_dedicated, isCreate ? false : room.is_dedicated);
  if (isCreate || has("internet_ready")) room.internet_ready = toBool(body.internet_ready, isCreate ? false : room.internet_ready);
  if (has("lan_ip")) room.lan_ip = cleanAddress(body.lan_ip);
  if (has("public_ip")) room.public_ip = cleanAddress(body.public_ip);
  return room;
}

/** Public-directory view of a room (never includes address / IPs). */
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
    updated_at: room.updated_at,
    public: room.public === true,
  };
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

async function readBody(request) {
  try {
    const body = await request.json();
    if (body === null || typeof body !== "object" || Array.isArray(body)) return null;
    return body;
  } catch {
    return null;
  }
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
      const body = await readBody(request);
      if (!body) {
        return json({ error: "Invalid JSON body" }, 400);
      }

      const port = Number(body.port || 7777);
      if (!Number.isInteger(port) || port < 1 || port > 65535) {
        return json({ error: "Invalid port" }, 400);
      }

      const clientIp =
        request.headers.get("CF-Connecting-IP") ||
        request.headers.get("X-Forwarded-For")?.split(",")[0]?.trim() ||
        "";
      // `host` is accepted as an alias for `address`.
      const address = cleanAddress(body.address) || cleanAddress(body.host) || clientIp;
      if (!address) {
        return json({ error: "Could not determine host address" }, 400);
      }

      let code = body.code ? String(body.code).trim().toUpperCase() : "";
      if (code && !/^[A-Z0-9-]{3,16}$/.test(code)) {
        return json({ error: "Invalid custom room code (use 3-16 letters, digits, or hyphens)" }, 400);
      }
      if (!code) {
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
      const room = applyMetadata({ code, address, port, created_at: now, updated_at: now }, body, true);
      if (!room.public_ip && clientIp) room.public_ip = cleanAddress(clientIp);
      await saveRoom(env, room);

      return json({ ...room, expires_in: TTL_SECONDS }, 201);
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
      let body = {};
      const text = (await request.text()).trim();
      if (text) {
        try {
          const parsed = JSON.parse(text);
          if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error();
          body = parsed;
        } catch {
          return json({ error: "Invalid JSON body" }, 400);
        }
      }

      let room;
      try {
        room = JSON.parse(raw);
      } catch {
        return json({ error: "Room record corrupted" }, 500);
      }
      // Fill defaults for rooms registered by pre-v0.2.0 clients.
      room = { ...applyMetadata({ ...room }, {}, true), ...room };
      applyMetadata(room, body, false);
      const newAddress = cleanAddress(body.host) || cleanAddress(body.address);
      if (newAddress) room.address = newAddress;
      room.updated_at = nowSeconds();
      await saveRoom(env, room);
      return json({ ok: true, ...room, expires_in: TTL_SECONDS }, 200);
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
        return json(JSON.parse(raw), 200);
      }

      if (request.method === "DELETE") {
        await env.ROOMS.delete(code);
        return json({ ok: true }, 200);
      }
    }

    if (env.ASSETS) {
      return env.ASSETS.fetch(request);
    }
    return json({ error: "Not found" }, 404);
  },
};
