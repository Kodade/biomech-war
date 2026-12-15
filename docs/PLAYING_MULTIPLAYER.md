# Play with friends

Use the **same build** on every machine. The rematch and loading changes described here are in the development build. The public v0.4.7 download predates them.

## Host and join

1. Choose a callsign in **Customize** and open **Multiplayer**. The host selects **Host Match**. Leave the public listing unchecked to keep the room out of the browser. Anyone with the code or address can still try to join.
2. When a code appears, select **Copy Code** and send it to your friends. Each friend enters it in **Room Code** and selects **Join by Code**. Four characters also work without the `S7-` prefix.
3. Wait for everyone to appear on the roster. A successful code lookup only supplies the host address. The host must confirm each player before they enter the lobby. Use **Cancel Join** to retry. Directory lookup and host confirmation each have an eight-second timeout.
4. The host opens **Map & Match Settings** to select the arena and mode. In Team Deathmatch, guests can use **Choose Team**. With bots off, both teams need a player. Use **Back to Lobby** to check the lineup.
5. Select **Start Match**. The clock waits for all admitted players to load. If deployment takes over 30 seconds, the host returns the group to the lobby. A player leaving during deployment can also cancel the start if a team becomes empty.
6. After the results appear, the host selects **Return to Lobby**. Guests stay connected. Change the map or mode and start again with the same group. **Leave Lobby** disconnects you. If the host leaves, the room closes.

## When a friend cannot join

- **Same Wi-Fi** — Enter the host's LAN address (for example `192.168.1.42`) and port under **Direct IP**, then select **Join by IP**. Use `127.0.0.1` only when both instances run on the same machine.
- **Different households** — The public directory at `https://biomechwar.kodade.com` supplies room codes. Game traffic travels directly to the host over UDP, usually port `7777`. The host tries UPnP automatically. Even **Internet Ready** cannot confirm a connection from another network. If the router reports **LAN Only** or connections time out, use an existing shared private network address or a [reachable dedicated server](DEPLOY.md).
- **Missing or expired code** — Check that both players use the same matchmaker URL. Ask the host for the current code or use a direct connection. An unavailable directory does not prevent LAN hosting.

## Rehearse locally

Run `bash tests/run_all.sh` from the repository with Godot 4.7.2, Node.js, Python 3 and GNU `timeout` available. Set `GODOT` to an absolute executable path if needed. The suite uses isolated profiles, a local directory, a host and separate client processes. It checks rematches, slow loads, disconnects and replicated results across all four arenas and three modes with one delayed, lossy connection. The scripts accelerate scoring and match endings.

For the live test, have two friends in separate households join by code with matching callsigns. Finish Team Deathmatch, compare scores and winners, return to the same lobby, change maps and finish Free for All. Record each player's platform, connection status, any disconnect and both result screens. Keep the room code and addresses private.

## For Self-Hosters (Optional)

Because BioMech War is open-core (**GNU AGPL-3.0**), anyone can run their own Room-Code Server or Headless Dedicated Game Server for free:

- **Local Room-Code Server:** `node relay-server/server.js` (listens on `http://127.0.0.1:8787`; change the **Matchmaker URL** in the Start Menu to point at it).
- **Serverless Cloudflare Worker + KV:** See `relay-server/worker.js` and `relay-server/wrangler.toml`.
- **Headless Dedicated Game Server:**
  ```bash
  godot --headless --path . -- --dedicated-server --port 7777 --room-server https://biomechwar.kodade.com --start-players 2
  ```
  See [Server Deployment & Hosting](DEPLOY.md) for full self-hosting instructions.
