/**
 * BioMech War — Cloudflare Worker Room-Code Server (biomechwar.kodade.com)
 *
 * Implements the exact same JSON API as relay-server/server.js using Cloudflare
 * Workers + KV (Free tier: 100k reads/day, 1k writes/day, $0/month).
 *
 * Deploy:
 *   cd relay-server
 *   npx wrangler kv namespace create ROOMS   # paste the returned id into wrangler.toml
 *   npx wrangler deploy
 */

const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // excludes O, 0, I, 1
const TTL_SECONDS = 1800; // 30 minutes

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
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

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (request.method === "GET" && path === "/") {
      return Response.redirect(`${url.origin}/docs/`, 302);
    }

    if (request.method === "GET" && path === "/health") {
      return json({
        ok: true,
        service: "BioMech War Room-Code Server (Cloudflare Worker)",
        domain: "biomechwar.kodade.com",
      });
    }

    if (path === "/docs" || path.startsWith("/docs/")) {
      if (path === "/docs" && !url.pathname.endsWith("/")) {
        return Response.redirect(`${url.origin}/docs/`, 301);
      }
      if (env.ASSETS) {
        return env.ASSETS.fetch(request);
      }
    }

    if (request.method === "POST" && path === "/rooms") {
      let body = {};
      try {
        body = await request.json();
      } catch {
        return json({ error: "Invalid JSON body" }, 400);
      }

      const hostName = String(body.host_name || "OPERATOR").trim().slice(0, 24) || "OPERATOR";
      const port = Number(body.port || 7777);
      if (!Number.isInteger(port) || port < 1 || port > 65535) {
        return json({ error: "Invalid port" }, 400);
      }

      const clientIp =
        request.headers.get("CF-Connecting-IP") ||
        request.headers.get("X-Forwarded-For")?.split(",")[0]?.trim() ||
        "";
      const address = String(body.address || "").trim() || clientIp;
      if (!address) {
        return json({ error: "Could not determine host address" }, 400);
      }

      let code = body.code ? String(body.code).trim().toUpperCase() : "";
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

      const record = { code, host_name: hostName, address, port };
      await env.ROOMS.put(code, JSON.stringify(record), { expirationTtl: TTL_SECONDS });

      return json({ ...record, expires_in: TTL_SECONDS }, 201);
    }

    const roomMatch = path.match(/^\/rooms\/([A-Za-z0-9-]+)$/);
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

    return json({ error: "Not found" }, 404);
  },
};
