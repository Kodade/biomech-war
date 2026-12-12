# Multiplayer Guide (Same PC, LAN, Tailscale & Internet Room Codes)

BioMech War supports **2–8 players** (with optional Biomech AI bots) using Godot's built-in **ENet** networking and **`S7-XXXX` Room Codes**.

---

## Option 1: Two Windows on One Computer (Testing)

1. **Tab 1 — Start the local Room-Code Server:**
   ```bash
   node ~/projects/biomech-war/relay-server/server.js
   ```
   *(Leave this tab running. It is a background JSON API for the game — not a web page. You can check `http://127.0.0.1:8787/health` in a browser if you want to verify it's alive.)*

2. **Tab 2 (`Cmd + T`) — Open two game windows side-by-side:**
   ```bash
   /Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/biomech-war --position 40,80 --resolution 800x550 &
   /Applications/Godot.app/Contents/MacOS/Godot --path ~/projects/biomech-war --position 860,80 --resolution 800x550 &
   ```

3. **Connect both windows:**
   - **Window 1:** Click **HOST MATCH** → click **COPY CODE** on the green `ROOM CODE: S7-XXXX` banner.
   - **Window 2:** Paste the code into **Room Code** and click **JOIN BY CODE**.
   - **Window 1:** Click **START MATCH** (on the right-hand Multiplayer column, not Solo Deploy).

4. **Switching between windows while playing:** Press **`Esc`** in Window 1 to unlock the mouse cursor (the multiplayer match stays running), then click Window 2.

---

## Option 2: Two Computers on the Same Wi-Fi (LAN)

1. **Host:** Find your local Wi-Fi IP:
   - **macOS:** `ipconfig getifaddr en0` (e.g. `192.168.1.42`)
   - **Windows:** `ipconfig` (look for `IPv4 Address`)
   - **Linux:** `hostname -I`
2. **Host:** Open BioMech War and click **HOST MATCH** (default port `7777`).
3. **Friend:** Type the host's IP (`192.168.1.42`) into **Join Address** and click **JOIN MATCH**.
   - *(Or run `node relay-server/server.js` on the Host, set Friend's **Matchmaker URL** to `http://192.168.1.42:8787`, and use the `S7-XXXX` room code.)*

---

## Option 3: Different Houses Over the Internet — Free Tailscale (Easiest)

No router port-forwarding and no cloud server required:

1. Both you and your friend install [Tailscale](https://tailscale.com) (free) and join the same Tailnet (or share the host machine).
2. **Host:** Click **HOST MATCH**.
3. **Friend:** Enter the Host's Tailscale IP (`100.x.y.z`) in **Join Address** and click **JOIN MATCH**.

---

## Option 4: Different Houses Over the Internet — Public `S7-XXXX` Room Codes (`https://biotechwar.kodade.com`)

BioMech War ships pre-configured with **`https://biotechwar.kodade.com`** as the default Matchmaker URL so friends don't have to type a server address. You can host it for **$0/month** in either of two ways:

### Path A: Ubuntu Home Server + Cloudflare Tunnel (Recommended)
1. Copy `relay-server/` to `/opt/biomech-war/relay-server` on your Ubuntu server and install the systemd service:
   ```bash
   sudo cp relay-server/ubuntu/biomech-war-rooms.service /etc/systemd/system/
   sudo systemctl enable --now biomech-war-rooms
   ```
2. Route `biotechwar.kodade.com` → `http://127.0.0.1:8787` using `relay-server/ubuntu/cloudflared-config.yml` (`cloudflared tunnel route dns <tunnel> biotechwar.kodade.com`).
3. Verify in a browser: `https://biotechwar.kodade.com/health` returns `{"ok":true,"rooms":0}`.

### Path B: Cloudflare Workers + KV (Serverless, $0 Free Tier)
```bash
cd relay-server
npx wrangler kv namespace create ROOMS   # paste id into relay-server/wrangler.toml
npx wrangler deploy
```

### Hosting Actual Match Traffic (UDP Port `7777`)
Forward **UDP port `7777`** on your router to your Ubuntu server (or Host machine), or launch the headless dedicated server:
```bash
godot --headless --path . -- --dedicated-server --port 7777 --room-server https://biotechwar.kodade.com --start-players 2
```
Share the printed **`S7-XXXX`** code with your friends — they paste it into **Room Code** and click **JOIN BY CODE**!
