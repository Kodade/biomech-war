# Multiplayer Guide

BioMech War supports **2–8 players** (with optional Biomech AI bots) using Godot's built-in **ENet** networking and **`S7-XXXX` Room Codes**.

> **Regular players do NOT need to set up any server.** Every desktop app ships pre-configured with the live public Room-Code Server at **`https://biomechwar.kodade.com`**.

---

## For Players (No Server Setup Needed)

### 1. Same Wi-Fi / Same House
1. **Host:** Open BioMech War → enter your Callsign → click **HOST MATCH**.
   - You'll automatically receive a green **`ROOM CODE: S7-XXXX`** banner (click **COPY CODE**).
2. **Friend:** Paste the code into **Room Code** and click **JOIN BY CODE** (or type the Host's local IP like `192.168.1.42` and click **JOIN MATCH**).
3. **Host:** Click **START MATCH** on the right-hand Multiplayer panel.

### 2. Different Houses Over the Internet
Because match traffic travels directly from the Host's computer over **UDP port `7777`**, home routers block outside friends unless the Host uses one of these two quick options:

- **Option A — Free Tailscale (Easiest, zero router settings):**
  1. Both you and your friend install [Tailscale](https://tailscale.com) (free, takes 2 minutes).
  2. **Host:** Click **HOST MATCH**.
  3. **Friend:** Enter the Host's Tailscale IP (`100.x.y.z`) in **Join Address** and click **JOIN MATCH**.
- **Option B — Router Port Forward (`S7-XXXX` Room Codes):**
  1. **Host:** Forward **UDP port `7777`** on your home router to your computer's local IP.
  2. **Host:** Click **HOST MATCH** → copy the **`S7-XXXX`** room code and text it to your friends.
  3. **Friends:** Paste the code into **Room Code** → click **JOIN BY CODE**!

*(Zero-router-config online play via WebRTC NAT traversal or public dedicated servers is planned for **v0.2.0** — see the [Roadmap](ROADMAP.md).)*

### 3. Testing Two Windows on One Computer (macOS)
```bash
/Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/biomech-war --position 40,80 --resolution 800x550 &
/Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/biomech-war --position 860,80 --resolution 800x550 &
```
Press **`Esc`** in Window 1 to unlock the mouse cursor (the multiplayer match keeps running), then click Window 2.

---

## For Self-Hosters (Optional)

Because BioMech War is open-core (**GNU AGPL-3.0**), anyone can run their own Room-Code Server or Headless Dedicated Game Server for free:

- **Local Room-Code Server:** `node relay-server/server.js` (listens on `http://127.0.0.1:8787`; change the **Matchmaker URL** in the Start Menu to point at it).
- **Serverless Cloudflare Worker + KV:** See `relay-server/worker.js` and `relay-server/wrangler.toml`.
- **Headless Dedicated Game Server:**
  ```bash
  godot --headless --path . -- --dedicated-server --port 7777 --room-server https://biomechwar.kodade.com --start-players 2
  ```
  See [Server Deployment & Hosting](DEPLOY.md) for full self-hosting instructions.
