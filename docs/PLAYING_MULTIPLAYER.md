# Play with friends

One player hosts from their own game and the others join. A lobby holds up to eight players. Game traffic goes directly between the players and the host. The public directory at `biomechwar.kodade.com` only turns the host's address into a short room code and lists public games.

## Before you start

- **Everyone runs the same version.** Check the badge on the main menu. Mixed versions can fail to join or be blocked from starting. [Install or update](guide/install.md).
- **Choose a callsign.** Open **MULTIPLAYER** and type it in **Player Callsign**. It appears on the roster, scoreboard and kill feed.
- **Pick a host** with a reliable connection. If the host leaves, the room closes for everyone.

## Host and join

1. **Host:** open **MULTIPLAYER** and select **HOST MATCH**. Leave **List in Public Server Browser** unchecked for a private game.
    - **Expected result:** the lobby shows **ROOM CODE: S7-XXXX**, the roster and a **NAT:** status.
2. **Host:** select **COPY CODE** and send it to your friends.
3. **Friends:** open **MULTIPLAYER**, type the code in **Room Code (from the host)** and select **JOIN BY CODE**. The four characters after `S7-` also work on their own.
    - **Expected result:** **Joining…**, then your callsign on the roster. The host's game confirms each player. Lookup and confirmation each time out after eight seconds. **CANCEL JOIN** stops a stuck attempt.
4. **Host:** open **MAP & MATCH SETTINGS** to choose the arena, mode, round preset, bots and difficulty. Guests can use **CHOOSE TEAM** in Team Deathmatch. With bots off, each team needs at least one player. **BACK TO LOBBY** returns to the roster.
5. **Host:** select **START MATCH**. The match clock waits until every admitted player has loaded. If loading takes over 30 seconds, everyone returns to the lobby.
6. **After the results:** the host selects **RETURN TO LOBBY**. Guests stay connected and see **WAITING FOR HOST** until then. Change the map or mode and start again with the same group.

**LEAVE LOBBY** or **LEAVE MATCH** disconnects you. If the host leaves, guests see **HOST DISCONNECTED — PRESS ESC TO RETURN TO MENU**.

Anyone with the code or the host's address can try to join, even when the game is not listed. Share the code only with people you want to play with.

### Join from the public server browser

Select **PUBLIC SERVERS** in **MULTIPLAYER** to see listed games with their mode, difficulty, players and code. Select **JOIN** on a row. **IN MATCH**, **FULL** and **LOCKED** rows cannot be joined. **REFRESH** reloads the list. To list your own game, check **List in Public Server Browser** before **HOST MATCH**.

## Round settings

In **MAP & MATCH SETTINGS**, move right from Mode to choose **Classic** or **Short**:

- **Classic:** ten minutes, 25 kills in Free-for-All or 35 in Team Deathmatch, or ten co-op waves.
- **Short:** four minutes, 10 or 15 kills, or co-op through the first Enforcer wave.

Move right from **BOT DIFFICULTY** to add up to five bots. Co-op supplies its own enemies. The host can change rules between rounds without disconnecting anyone.

If the host sees an update warning, have the named guest update to the host's version.

## Arena rotation

1. In a hosted lobby, choose **SET UP ROTATION**.
2. Select three different arenas. Picking an arena that is already used swaps the two slots.
3. Choose **SAVE & ENABLE ROTATION**.

The order is saved on the host's computer, but rotation starts off in each new lobby. It works in Free-for-All, Team Deathmatch and co-op. Choosing Signal Theft or Switchyard stops it.

After each of the first two matches, everyone can vote once for the scheduled arena (left) or the alternate (right). Wait for votes before the host selects **RETURN TO LOBBY**. Ties and empty ballots keep the scheduled arena. To pick a map yourself, select **STOP ROTATION** or finish the third match.

## Switchyard 12

A private duel or 2v2 in a rail yard, with no bots. Keep public listing off.

1. **Host:** open **FIELD TRIALS → Switchyard 12**, select **Duel** or **2v2**, choose pickups and a starting end, then select **APPLY TO LOBBY**.
2. Check the roster: exactly two people for Duel, or four, two per team, for 2v2. Change sides with **MAP & MATCH SETTINGS** (host) or **CHOOSE TEAM** (guest).
3. **Host:** select **START MATCH**.

- **Classic** pickups put both power weapons at Dispatch.
- **Split Power** leaves ammo at Dispatch and moves the RPG-7 to the mail car and the Phase-40 to the service trench. A reminder repeats every minute.
- The round preset sets the time and kill limits.
- After a completed round, **RETURN TO LOBBY** swaps ends and keeps teams together. Someone leaving during loading or play cancels the round. A replacement can join in the lobby.

To return to normal play, the host chooses a standard mode in **MAP & MATCH SETTINGS** or applies a saved kit.

## Signal Theft

Hold a moving site on Deadlock Bridge. Keep public listing off.

1. **Host:** open **FIELD TRIALS → Signal Theft**, check teams and bots, then select **BACK TO LOBBY → START MATCH**. Guests can use **CHOOSE TEAM**.
2. Follow the live marker. Every 45 seconds the site moves between the outer deck, the west lower platform, the east lower platform and the east road. Lamps, sound and a next-site marker give ten seconds of warning. Use the end ramps to change levels.

**Scoring**

- Hold the site with no enemy on it to score one point per second. Extra teammates do not score faster. Kills, empty sites and contested sites score nothing.
- First to 90 points, or the leader at five minutes, wins. A tie starts 30 seconds of overtime on the outer deck. Hold it for five uninterrupted seconds to win, or the match is a draw.
- The scoreboard compares hold and contest seconds. **RETURN TO LOBBY** swaps human teams after a completed round.

**Team Ping:** tap **T** or **R3** for a four-second marker. Hold to cycle through **Move**, **Cover** and **Need Ammo**, then release on the one you want.

## When a friend cannot join

Work through these in order.

1. **Same version?** Compare the main menu badges.
2. **Same Wi-Fi or home network?** Skip the code. The host finds their LAN address, such as `192.168.1.42` (System Settings → Network on macOS, `ipconfig` on Windows). The friend enters it under **Direct IP / Host or join port**, keeps port `7777` and selects **JOIN BY IP**. Use `127.0.0.1` only for two copies on the same computer.
3. **Different households?** Read the host's **NAT** status in the lobby.
    - **INTERNET READY (UPnP)** means the router accepted a port forward. It cannot confirm that players on other networks can connect.
    - **LAN ONLY (UPnP UNAVAILABLE)** means outside players probably cannot reach the host. Forward **UDP 7777** to the host's computer on the router, or use the next option.
4. **Use a shared private network.** Install [Tailscale](https://tailscale.com/) on every machine and join the same tailnet. The host shares their Tailscale address (it starts with `100.`). Friends use **JOIN BY IP** with that address and port `7777`.
5. **Firewall.** Allow BioMech War through the host's firewall. On Windows, allow private networks when prompted.
6. **Code not found or expired.** Codes stay valid while the host's lobby is open. Ask for the current code. Check that everyone uses the same **Matchmaker URL**, normally `https://biomechwar.kodade.com`. LAN and Tailscale play works even if the directory is unreachable.
7. **Still stuck?** A [dedicated server](DEPLOY.md) on a reachable machine avoids home router limits.

## Cross-household feedback

Automated tests cover rematches and simulated network problems on one machine. Two consecutive rematches across different households have **not yet been tested for v0.9.3**. You can help:

1. Two friends in separate households join one host by code.
2. Finish Team Deathmatch and compare scores and the winner on every screen.
3. Return to the same lobby, change the map and finish Free-for-All.
4. Return again and play one more match.

[Share the results](https://github.com/Kodade/biomech-war/issues) with each player's platform, the host's NAT status, any disconnects and all three result screens. Keep the room code and addresses private.

## Rehearse locally

For testers working from a Git checkout with Godot 4.7.2, Node.js, Python 3 and GNU `timeout`: run `bash tests/run_all.sh`. Set `GODOT` to the editor's absolute path if needed. The suite starts a local directory, a host and separate client processes with isolated profiles. It covers rematches, slow loads, disconnects and results across all four arenas and three modes, with one delayed and lossy connection. The scripts speed up scoring and match endings.

After a Godot import, these run individual scenarios over local ENet:

- `python3 tests/run_network_matrix.py --rematch` — a three-player rehearsal with two rematches;
- `python3 tests/run_trial_peers.py round_presets` — Short, Classic and sampler rounds between two peers;
- `python3 tests/run_trial_peers.py signal_theft` — three-peer scoring, pings and swapped sides;
- `python3 tests/run_trial_peers.py yard_duel` and `yard_teams` — both Switchyard pickup layouts, mirrored spawns, lobby return and a mid-round departure.

## For Self-Hosters (Optional)

BioMech War is open source under the **GNU AGPL-3.0**. Anyone can run their own room-code directory or dedicated game server:

- **Local room-code server:** `node relay-server/server.js` listens on `http://127.0.0.1:8787`. Set **Matchmaker URL** in **MULTIPLAYER** to point at it.
- **Cloudflare Worker and KV:** see `relay-server/worker.js` and `relay-server/wrangler.toml`.
- **Headless dedicated game server:**

    ```bash
    godot --headless --path . -- --dedicated-server --port 7777 --room-server https://biomechwar.kodade.com --start-players 2
    ```

See [Server deployment and hosting](DEPLOY.md) for full instructions.
