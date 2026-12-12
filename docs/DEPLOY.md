# BioMech War — Deployment & Shipping Guide

This guide walks you and your friend through three things in plain English:

1. **Running & deploying the Room-Code Server** so hosts get a short code like `S7-4829`.
2. **Running a headless cloud dedicated server** so neither player has to port-forward their home router.
3. **Exporting standalone desktop apps** (`.dmg` for macOS, `.exe` for Windows, binary for Linux) so your friend can double-click and play without installing Godot.

---

## 1. The Room-Code Matchmaker Server (`relay-server/`)

The room-code server is a tiny Node.js service with **zero external dependencies**. When someone hosts a match, BioMech War sends a `POST /rooms` request and gets back a 30-minute code like `S7-4829`. Friends type `S7-4829` into the menu, the game looks up the host's IP & port via `GET /rooms/S7-4829`, and connects over ENet UDP.

### Option A: Run Locally (Testing on One PC or Home Wi-Fi)

Requires **Node.js 18+** (`node -v` to check).

```bash
node relay-server/server.js
```

You should see:

```text
BioMech War Room-Code Server listening on http://0.0.0.0:8787
```

Verify it works in another terminal (or run the built-in smoke tests):

```bash
cd relay-server
npm test
```

### Option B: Deploy Free/Cheap to Fly.io (Recommended)

Fly.io gives you an HTTPS URL like `https://biomech-war-rooms.fly.dev` and automatically scales to zero when nobody is playing.

1. Install the Fly CLI ([fly.io/docs/flyctl/install](https://fly.io/docs/flyctl/install/)) and log in:
   ```bash
   fly auth login
   ```
2. From inside the `relay-server/` folder, launch and deploy:
   ```bash
   cd relay-server
   fly launch --copy-config --no-deploy
   fly deploy
   ```
   *(If `biomech-war-rooms` is already taken on Fly.io, `fly launch` will let you pick a unique app name.)*
3. Test your live server:
   ```bash
   curl https://<your-app-name>.fly.dev/health
   # -> {"ok":true,"rooms":0}
   ```

### Option C: Deploy to Render (Web UI, No CLI Needed)

1. Push this repo to GitHub.
2. Go to [render.com](https://render.com) -> **New +** -> **Web Service** -> connect your repo.
3. Set these fields:
   - **Root Directory:** `relay-server`
   - **Runtime:** `Node` (or `Docker` using `relay-server/Dockerfile`)
   - **Build Command:** *(leave blank — zero dependencies!)*
   - **Start Command:** `node server.js`
   - **Health Check Path:** `/health`
4. Click **Create Web Service**. Once live, copy your `https://<your-service>.onrender.com` URL.

> **Tip:** Point BioMech War at your deployed room server URL (`https://<your-app>.fly.dev` or `https://<your-service>.onrender.com`) in the in-game Room Server field.

---

## 2. Running a Headless Cloud Dedicated Server

Why use a dedicated server? Home routers block unsolicited incoming UDP packets unless you set up port forwarding (UDP `7777`) or use a mesh VPN like Tailscale. Running a headless Godot server on any small Linux VPS (e.g., Hetzner, DigitalOcean, Oracle Free Tier, or a home machine with UDP `7777` forwarded) lets everyone join with just a room code!

### Steps on a Linux Server

1. Install Godot 4 (same version as your project, e.g. 4.3+):
   ```bash
   # Example: download the Linux x86_64 binary from godotengine.org and put it on your PATH
   chmod +x Godot_v4.*_linux.x86_64
   sudo mv Godot_v4.*_linux.x86_64 /usr/local/bin/godot
   ```
2. Open **UDP port `7777`** in your server firewall / cloud security group:
   ```bash
   sudo ufw allow 7777/udp
   ```
3. Clone the repo and start the headless dedicated server, passing your Room-Code Server URL:
   ```bash
   godot --headless --path /path/to/biomech-war -- \
     --dedicated-server \
     --port 7777 \
     --room-server https://<your-app-name>.fly.dev
   ```
4. Watch the server console output — it will register itself with the room-code server and print the active `S7-XXXX` room code for you and your friend to join!

> **Keep it running after you close SSH:** Run the command inside `tmux` or `screen`, or wrap it in a `systemd` service.

---

## 3. Exporting Standalone Desktop Builds (No Godot Required for Friends!)

Once you export BioMech War, your friend does **not** need Godot installed — just send them the built file.

### One-Time Setup: Install Godot Export Templates

Before your first export, Godot needs its platform export templates:

1. Open `project.godot` in the **Godot 4 Editor**.
2. In the top menu bar, click **Editor -> Manage Export Templates**.
3. Click **Download and Install** and wait for it to finish.

### Export with One Command

We include pre-configured presets in `export_presets.cfg` (`macOS`, `Windows Desktop`, `Linux`) and a helper script at `scripts/build_desktop.sh`:

```bash
# Build all three platforms
./scripts/build_desktop.sh all

# Or build just one platform
./scripts/build_desktop.sh macos
./scripts/build_desktop.sh windows
./scripts/build_desktop.sh linux
```

The script automatically finds `godot`, `godot4`, `~/.local/bin/godot`, or `/Applications/Godot.app/Contents/MacOS/Godot` (you can also override it with `GODOT_BIN=/path/to/godot ./scripts/build_desktop.sh macos`).

Your finished builds appear in `builds/` (which is git-ignored so large binaries aren't committed):

| Platform | Output File |
| :--- | :--- |
| **macOS** | `builds/macos/BioMechWar.dmg` |
| **Windows** | `builds/windows/BioMechWar.exe` |
| **Linux** | `builds/linux/BioMechWar.x86_64` |

### Signing & Apple Notarization (macOS Releases)

Official Kodade macOS releases are signed with `Developer ID Application: Keith Bloemendaal (7J7BA9AK78)` and notarized + stapled with Apple's Notary Service using the shared `kodade-notarize` keychain profile (`scripts/sign_macos_dmg.sh`).

Once GitHub Actions uploads `BioMechWar-macOS.zip` to a `v*` release, run from your MacBook (where the login keychain is unlocked):

```bash
./scripts/sign_macos_dmg.sh v0.1.6
```

This downloads `BioMechWar-macOS.zip`, signs `BioMech War.app` with Hardened Runtime + Godot JIT entitlements, builds and signs `BioMechWar-<tag>-macOS-signed.dmg`, submits it to Apple Notary Service (`--keychain-profile kodade-notarize --wait`), staples the ticket, verifies with `spctl`, and uploads it straight to the GitHub Release.

### First-Launch Notes (Unsigned Local Exports)

For locally exported unsigned test builds:

- **macOS (`.dmg`):** Official releases from `https://biomechwar.kodade.com/#download` are signed and notarized (open directly with zero Gatekeeper warnings). For local unsigned exports, use *Right-Click -> Open* or *System Settings -> Privacy & Security -> Open Anyway*.
- **Windows (`.exe`):** Because `embed_pck=true` is enabled, `BioMechWar.exe` is a single self-contained file! If Windows SmartScreen pops up, click **More info -> Run anyway**.
- **Linux (`.x86_64`):** Run `chmod +x BioMechWar.x86_64 && ./BioMechWar.x86_64`.

---

## Quick Playtest Checklist

1. Start/verify your Room-Code Server (`curl https://<your-server>/health` returns `{"ok":true,"rooms":0}`).
2. Launch the exported `BioMech War` app (or run the headless dedicated server).
3. Host a match -> copy the `S7-XXXX` room code -> text it to your friend.
4. Friend enters `S7-XXXX` and clicks Join -> drop into **Sector 7 Ruins**!
