# BioMech War — Room-Code Matchmaker Server

A tiny, zero-dependency Node.js HTTP server that turns a host's IP address and port into a short, easy-to-text room code like `S7-4829`.

- **No `npm install` needed** — uses only Node.js built-in `http` and `crypto` modules (`Node >= 18`).
- **30-minute TTL** — rooms automatically expire and get cleaned up every 60 seconds.
- **CORS enabled** — clean JSON responses and error codes.

## Quick Start (Local)

```bash
cd relay-server
node server.js
```

The server listens on `http://0.0.0.0:8787` by default (override with `PORT=9000 node server.js`).

## Run Smoke Tests

```bash
cd relay-server
npm test
```

## HTTP API

| Method & Path | Purpose | Example Response |
| :--- | :--- | :--- |
| `GET /health` | Health check + active room count | `200` `{ "ok": true, "rooms": 1 }` |
| `POST /rooms` | Register a host and get a `S7-XXXX` code | `201` `{ "code": "S7-4829", "address": "203.0.113.42", "port": 7777, "host_name": "Keith", "expires_in": 1800 }` |
| `GET /rooms/:code` | Look up a room (case-insensitive) | `200` `{ "code": "S7-4829", "address": "203.0.113.42", "port": 7777, "host_name": "Keith" }` |
| `DELETE /rooms/:code` | Close / remove a room | `200` `{ "ok": true }` |

### `POST /rooms` Request Body

```json
{
  "host_name": "Keith",
  "address": "",
  "port": 7777,
  "code": ""
}
```

- `address` is optional: if omitted or empty, the server automatically detects the caller's IP from `X-Forwarded-For` or `socket.remoteAddress`.
- `port` defaults to `7777`.
- `code` is optional: omit to auto-generate a unique `S7-XXXX` code (excluding ambiguous `O/0/I/1`).

## Deploy

See [../docs/DEPLOY.md](../docs/DEPLOY.md) for step-by-step instructions to deploy to **Fly.io**, **Render**, or **Docker**.
