# Multiplayer Guide

BioMech War supports **2–8 players** (with optional Biomech AI bots) using Godot's built-in **ENet** networking and **`S7-XXXX` Room Codes**.

> **Regular players do NOT need to set up any server.** Every desktop app ships pre-configured with the live public Room-Code Server at **`https://biomechwar.kodade.com`**.

---

## For Players (No Server Setup Needed)

Open **Multiplayer** from the main menu on both computers. Use **Customize** to adjust your operator, then return to **Multiplayer** for the lobby. Only the host can change the arena.

### 1. Same Wi-Fi / Same House
1. **Host:** Open BioMech War → enter your Callsign → click **HOST MATCH**.
   - You'll automatically receive a green **`ROOM CODE: S7-XXXX`** banner (click **COPY CODE**).
2. **Friend:** Paste the code into **Room Code** and click **JOIN BY CODE** (or type the Host's local IP like `192.168.1.42` and click **JOIN MATCH**).
3. **Host:** Click **START MATCH** on the right-hand Multiplayer panel.

### 2. Different Houses Over the Internet
Click **HOST MATCH** and check the NAT status. The game tries UPnP automatically. If the lobby shows **INTERNET READY (UPnP)**, share the room code and have your friend click **JOIN BY CODE**.

A room code looks up the host address. Match traffic goes directly to the host using ENet over UDP (default port `7777`). A valid code alone cannot guarantee that the host is reachable.

If you see **LAN ONLY (UPnP UNAVAILABLE)** or a friend cannot connect, try a [dedicated server](DEPLOY.md) reachable by both players. If you already share a private network such as Tailscale, your friend can enter the host's address on that network in **Join Address** and click **JOIN MATCH**.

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
