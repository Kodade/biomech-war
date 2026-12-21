# Play with friends

Use **v0.7.0 on every machine** for same-lobby rematches, map changes and synchronized loading.

## Host and join

1. Choose a callsign in **Customize** and open **Multiplayer**. The host selects **Host Match**. Leave the public listing unchecked to keep the room out of the browser. Anyone with the code or address can still try to join.
2. When a code appears, select **Copy Code** and send it to your friends. Each friend enters it in **Room Code** and selects **Join by Code**. Four characters also work without the `S7-` prefix.
3. Wait for everyone to appear on the roster. A successful code lookup only supplies the host address. The host must confirm each player before they enter the lobby. Use **Cancel Join** to retry. Directory lookup and host confirmation each have an eight-second timeout.
4. The host opens **Map & Match Settings** to select the arena and mode. In Team Deathmatch, guests can use **Choose Team**. With bots off, both teams need a player. Use **Back to Lobby** to check the lineup.
5. Select **Start Match**. The clock waits for all admitted players to load. If deployment takes over 30 seconds, the host returns the group to the lobby. A player leaving during deployment can also cancel the start if a team becomes empty.
6. After the results appear, the host selects **Return to Lobby**. Guests stay connected. Change the map or mode and start again with the same group. **Leave Lobby** disconnects you. If the host leaves, the room closes.

## Round settings

In **Map & Match Settings**, move right from Mode to choose Short. FFA ends at 10 kills and Team Deathmatch at 15, each with a four-minute limit. Short co-op ends after the first Enforcer wave. Classic uses ten minutes, 25 or 35 kills, or ten survival waves. Move right from Bot Difficulty to set up to five bots. Survival supplies its own enemies.

A guest on the earlier development build can still join Classic with competitive bots off or set to five. If the host sees an update warning, have the named guest update or restore those Classic settings. The host can change rules between rounds without disconnecting the group.

## Arena rotation

In a hosted lobby, choose **Set Up Rotation**, select three different arenas and choose **Save & Enable Rotation**. Picking a duplicate swaps the two slots. The order is saved on the host’s machine. Rotations start off in each new lobby. They work in FFA, Team Deathmatch and co-op. Selecting Signal Theft or Switchyard stops the rotation.

After the first two matches, vote once for the scheduled arena on the left or the alternate on the right. Wait for votes before the host selects **Return to Lobby**. Ties and empty ballots keep the scheduled arena. A departing guest’s vote is removed. Older compatible guests follow the chosen arena without a ballot. The saved order survives a vote. To choose a map manually, select **Stop Rotation** or finish the third match.

## Switchyard 12

Keep public listing off. The host opens **Field Trials → Switchyard 12**, selects Duel or 2v2, chooses pickups and a starting end, then selects **Apply to Lobby**. Everyone needs the updated build. This trial runs on a player’s machine and uses no bots.

- **Duel** needs exactly two people. The host starts at the selected end.
- **2v2** needs four people, two per team. Resistance starts at the selected end. Use **Map & Match Settings** as host or **Choose Team** as a guest to change sides.
- **Classic** puts both power weapons at Dispatch. **Split Power** leaves ammo there. Find the RPG-7 in the mail car and the Phase-40 in the service trench. Reminders repeat every minute.

Check the roster and select **Start Match**. The round preset controls time and kills independently of pickups. After a completed round, **Return to Lobby** swaps ends and keeps teams together. A departure during loading or play cancels the round. A replacement can join in the lobby and the starting ends stay the same.

To leave the trial together, the host can choose a standard mode under **Map & Match Settings** or apply a saved kit. Guests can apply only the opening gun. You cannot overwrite kits with trial settings. Trials leave career records and Continue unchanged.

For a local regression check after importing the project in Godot 4.7.2, run `python3 tests/run_trial_peers.py yard_duel` and `python3 tests/run_trial_peers.py yard_teams`. They start isolated loopback peers and check both pickup layouts, mirrored spawns, lobby return and a mid-round departure.

## Signal Theft

Leave public listing off. The host opens **Field Trials → Signal Theft**, checks the team and bot settings, then selects **Back to Lobby → Start Match**. Guests can use **Choose Team**. Everyone needs the updated build.

Follow the live marker on Deadlock Bridge. The site moves every 45 seconds from the outer deck to the west lower platform, east lower platform and east road. Lamps, sound and a next-site marker give ten seconds of warning. Use the end ramps to change levels.

- Hold the site alone or with teammates for one point per second. Extra teammates do not speed up scoring. Kills, empty sites and contested sites score nothing.
- Tap **T / R3** to place a four-second team marker. Hold to cycle through Move, Cover and Need Ammo, then release on the order you want. Change Team Ping in Settings → Controls → Equipment. Older profiles retain custom T or R3 bindings, so you may need to assign a free input.
- Reach 90 points or lead at five minutes. A tie starts a 30-second overtime on the outer deck. Hold for five uninterrupted seconds to win, or the match ends in a draw.
- Compare hold and contest seconds on the scoreboard. **Return to Lobby** swaps human teams after a completed round.

## When a friend cannot join

- **Same Wi-Fi** — Enter the host's LAN address (for example `192.168.1.42`) and port under **Direct IP**, then select **Join by IP**. Use `127.0.0.1` only when both instances run on the same machine.
- **Different households** — The public directory at `https://biomechwar.kodade.com` supplies room codes. Game traffic travels directly to the host over UDP, usually port `7777`. The host tries UPnP automatically. Even **Internet Ready** cannot confirm a connection from another network. If the router reports **LAN Only** or connections time out, use an existing shared private network address or a [reachable dedicated server](DEPLOY.md).
- **Missing or expired code** — Check that both players use the same matchmaker URL. Ask the host for the current code or use a direct connection. An unavailable directory does not prevent LAN hosting.

## Rehearse locally

Run `bash tests/run_all.sh` from the repository with Godot 4.7.2, Node.js, Python 3 and GNU `timeout` available. Set `GODOT` to an absolute executable path if needed. The suite uses isolated profiles, a local directory, a host and separate client processes. It checks rematches, slow loads, disconnects and replicated results across all four arenas and three modes with one delayed, lossy connection. The scripts accelerate scoring and match endings.

After Godot import, run `python3 tests/run_trial_peers.py round_presets` for two-peer Short, Classic and sampler checks. Run `python3 tests/run_trial_peers.py signal_theft` for three-peer scoring, ping visibility and a second round with swapped sides. Both use local ENet and isolated profiles.

## Cross-household feedback

The automated checks run locally. We haven’t tested two consecutive rematches across households for v0.7.0. To [share feedback](https://github.com/Kodade/biomech-war/issues), have two friends in separate households join by code with matching callsigns. Finish Team Deathmatch, compare scores and winners, return to the same lobby, change maps and finish Free for All. Return to the lobby again and play a second rematch. Record each player's platform, connection status, any disconnect and all three result screens. Keep the room code and addresses private.

## For Self-Hosters (Optional)

Because BioMech War is open-core (**GNU AGPL-3.0**), anyone can run their own Room-Code Server or Headless Dedicated Game Server for free:

- **Local Room-Code Server:** `node relay-server/server.js` (listens on `http://127.0.0.1:8787`; change the **Matchmaker URL** in the Start Menu to point at it).
- **Serverless Cloudflare Worker + KV:** See `relay-server/worker.js` and `relay-server/wrangler.toml`.
- **Headless Dedicated Game Server:**
  ```bash
  godot --headless --path . -- --dedicated-server --port 7777 --room-server https://biomechwar.kodade.com --start-players 2
  ```
  See [Server Deployment & Hosting](DEPLOY.md) for full self-hosting instructions.
