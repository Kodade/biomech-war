extends Node
## BioMech War — Network Manager (Autoload: NetworkManager, path /root/NetworkManager).
##
## Milestone 5A: Localhost / LAN "Host-and-Join" using Godot's built-in ENet peer.
## Milestone 6B: Internet room codes (S7-XXXX via RoomCodeClient) + headless dedicated server.
##
## HOW IT WORKS (beginner overview)
##   * The HOST calls host_game(). Their game becomes the SERVER (peer id 1) and also plays.
##   * Friends call join_game(ip, port). Each becomes a CLIENT with a random peer id.
##   * When a client connects it sends its profile (callsign, Man/Woman, skin, primary)
##     to the server with an RPC. The server stores it in `players` and broadcasts the
##     full roster back to everyone, so every window shows the same Lobby Roster.
##   * When the host presses START MATCH, the server tells every peer (itself included)
##     to load Sector 7 Ruins at the same time.
##
## The server is the single source of truth ("authority") for the roster. Clients never
## edit `players` directly — they only receive copies via _rpc_sync_roster().
##
## Because this script is an Autoload, it lives at the same node path on every peer
## (/root/NetworkManager). Godot RPCs require identical node paths, so that's ideal.

## Fired whenever `players` changes (someone joined, left, or edited their loadout).
signal player_list_changed()
## Fired on a client once the host roster confirms membership.
signal connection_succeeded()
## Fired on a client when transport or lobby admission fails.
signal connection_failed(reason: String)
## Fired on a client when the host closed the match or the connection dropped.
signal server_disconnected()
## Milestone 6: fired on the host once the room server handed out a code (e.g. "S7-4829").
signal room_code_ready(code: String)
## Milestone 6: a room-code request failed (server offline, unknown code, ...).
## When hosting, the LAN match keeps running — only the code is missing.
signal room_code_failed(reason: String)
## v0.3.2 (Finding #5): the room server reported our advertised room code as gone (a
## heartbeat came back 404 / expired). GameConfig.active_room_code has already been
## cleared so no UI keeps advertising the dead code; `reregistering` is true when a fresh
## code has been requested (room_code_ready / room_code_failed will follow).
signal room_code_expired(old_code: String, reregistering: bool)
## v0.2.0: fired when UPnP NAT port mapping status changes (checking / internet ready / LAN only).
signal upnp_status_changed(status_text: String, internet_ready: bool)
## v0.2.0: fired when the public server browser list arrives from the matchmaker.
signal public_servers_updated(servers: Array)
## v0.2.1: fired whenever the server's match lifecycle state changes.
signal match_state_changed(new_state: int)

## Default ENet UDP port. Players must allow it through their firewall for LAN play.
const DEFAULT_PORT: int = 7777
## Total players in one match, host included on listen servers (DESIGN.md: 2–8 players).
const MAX_PLAYERS: int = 8
## Seconds a dedicated server waits in POST_MATCH before recycling back to LOBBY.
const DEDICATED_POST_MATCH_DELAY: float = 8.0
## v0.3.1 (Finding #6): after recycling to LOBBY, a dedicated server waits this long (so
## players land back in the lobby) before the next auto-start may fire.
const DEDICATED_LOBBY_COUNTDOWN: float = 5.0
## How often a dedicated server re-checks the auto-start condition while in LOBBY.
const DEDICATED_AUTOSTART_POLL: float = 1.0

## Explicit multiplayer match lifecycle state (published to room directory metadata).
enum MatchState { LOBBY, LOADING, PLAYING, POST_MATCH }

const ARENA_SCENE: String = "res://scenes/sector7_ruins.tscn"
const MENU_SCENE: String = "res://scenes/main.tscn"
## Callsigns are trimmed and capped so a huge name can't break the HUD / scoreboard.
const MAX_NAME_LENGTH: int = 16

## peer_id (int) -> { "name": String, "gender": String, "skin": String, "primary": String,
##                    "team": String }   ("team" = "resistance" / "biomech", v0.1.7)
## Kept in sync on every peer by the server.
var players: Dictionary = {}

## v0.1.7: lobby game mode + friendly fire, decided by the host and synced to every client
## together with the roster. Mirrored into GameConfig.game_mode / GameConfig.friendly_fire.
var game_mode: String = GameConfig.MODE_FFA
# Version 1 clients understand Short, partial bot rosters and Signal Theft.
const ROUND_PROTOCOL := 1
var _local_round_settings: Dictionary = {}
var friendly_fire: bool = false
## v0.1.9: Biomech bot difficulty preset ("recruit" / "veteran" / "terminator"), decided by
## the host and synced to every client with the roster. Mirrored into GameConfig.bot_difficulty.
var bot_difficulty: String = GameConfig.DIFF_VETERAN

## Human-readable reason for the most recent unexpected disconnect. The main menu reads
## this on _ready() so it can explain why the player was kicked back to the menu.
var last_disconnect_reason: String = ""
var lobby_notice: String = ""

const RoomCodeClientScript := preload("res://scripts/room_code_client.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")
const UpnpHelperScript := preload("res://scripts/upnp_helper.gd")

## Milestone 6: HTTP helper that registers / looks up S7-XXXX room codes.
var room_client: RoomCodeClientScript
## v0.2.0: async UPnP NAT port-mapping helper.
var upnp_helper: UpnpHelperScript

# A separate capability keeps older Classic peers compatible.
const YARD_PROTOCOL := 1
var _before_yard := {}

## v0.2.0: public server browser + UPnP state.
var is_public_room: bool = false
var server_display_name: String = ""
var upnp_external_ip: String = ""
var upnp_internet_ready: bool = false
var upnp_status_text: String = "LAN / DIRECT"
var _hosted_port: int = DEFAULT_PORT
var _advertised_address: String = ""
var _heartbeat_timer: Timer = null
var _dedicated_recycle_timer: Timer = null
## v0.3.1: repeating safety-net check so a dedicated server in LOBBY with enough players
## always starts (not only when a new profile happens to arrive).
var _dedicated_autostart_timer: Timer = null
## Ticks-msec before which auto-start is held back (lobby countdown after a recycle).
var _dedicated_autostart_not_before_msec: int = 0

## v0.2.1: explicit server match lifecycle state.
var match_state: MatchState = MatchState.LOBBY

# A round number belongs to one ENet connection. Peer 1 must load the map even
# on dedicated servers, where it has no player entry.
var _round_id: int = 0
var rotation := preload("res://scripts/arena_rotation.gd").new()
var _waiting_for_arena: Dictionary = {}
var _load_timer := Timer.new()

## Configurable post-match delay before a dedicated server recycles back to LOBBY.
var dedicated_post_match_delay: float = DEDICATED_POST_MATCH_DELAY

## True when this process was launched with `-- --dedicated-server` (headless host that
## does not play). A dedicated server never adds itself to `players`, so no avatar spawns.
var is_dedicated_server: bool = false
## Dedicated server only: auto-start the match once this many players are in the lobby
## (0 = never auto-start). Set with `--start-players <N>`.
var _dedicated_start_players: int = 0

## What the pending room-code request is for, so room_created / room_resolved / room_error
## from RoomCodeClient are routed correctly (and stale replies are ignored).
enum RoomRequest { NONE, HOSTING, JOINING }
var _room_request: RoomRequest = RoomRequest.NONE

var _room_lookup_id: int = 0
var _room_lookup_code: String = ""
var _host_directory_url: String = ""

# Bound both the ENet handshake and the wait for a confirmed roster entry.
const JOIN_TIMEOUT := 8.0
var _join_timer := Timer.new()


func _ready() -> void:
	rotation.name = "ArenaRotation"
	add_child(rotation)
	# Start in a clean offline state so is_multiplayer_active() is false for Solo play.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	# v0.1.9: ProfileManager (an earlier autoload) has already restored the saved difficulty.
	bot_difficulty = GameConfig.bot_difficulty

	# These MultiplayerAPI signals drive the whole Host-and-Join flow.
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Milestone 6: room-code client lives as our child so it survives scene changes.
	room_client = RoomCodeClientScript.new()
	room_client.name = "RoomCodeClient"
	add_child(room_client)
	room_client.room_created.connect(_on_room_created)
	room_client.room_resolved.connect(_on_room_resolved)
	room_client.room_error.connect(_on_room_error)
	if room_client.has_signal("rooms_listed"):
		room_client.connect("rooms_listed", _on_rooms_listed)
	if room_client.has_signal("request_failed"):
		room_client.connect("request_failed", _on_room_request_failed)

	# v0.2.0: async UPnP helper + periodic room heartbeat timer (node-owned, no lambdas).
	upnp_helper = UpnpHelperScript.new()
	upnp_helper.name = "UpnpHelper"
	add_child(upnp_helper)
	upnp_helper.upnp_finished.connect(_on_upnp_finished)

	_heartbeat_timer = Timer.new()
	_heartbeat_timer.name = "RoomHeartbeatTimer"
	_heartbeat_timer.wait_time = 25.0
	_heartbeat_timer.one_shot = false
	_heartbeat_timer.timeout.connect(_on_heartbeat_timeout)
	add_child(_heartbeat_timer)

	_load_timer.name = "ArenaLoadTimeout"
	_load_timer.one_shot = true
	_load_timer.wait_time = 30.0
	_load_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_load_timer.timeout.connect(_on_load_timeout)
	add_child(_load_timer)

	_dedicated_recycle_timer = Timer.new()
	_dedicated_recycle_timer.name = "DedicatedRecycleTimer"
	_dedicated_recycle_timer.one_shot = true
	_dedicated_recycle_timer.timeout.connect(_on_dedicated_recycle_timeout)
	add_child(_dedicated_recycle_timer)

	_join_timer.one_shot = true
	_join_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_join_timer.timeout.connect(_on_join_timeout)
	add_child(_join_timer)

	_dedicated_autostart_timer = Timer.new()
	_dedicated_autostart_timer.name = "DedicatedAutoStartTimer"
	_dedicated_autostart_timer.one_shot = false
	_dedicated_autostart_timer.wait_time = DEDICATED_AUTOSTART_POLL
	_dedicated_autostart_timer.timeout.connect(_maybe_auto_start_dedicated)
	add_child(_dedicated_autostart_timer)

	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null:
		if mm.has_signal("match_ended"):
			mm.connect("match_ended", _on_match_ended)

	_parse_dedicated_server_args()


# ---------------------------------------------------------------------------
# State queries
# ---------------------------------------------------------------------------

## True while hosting, connecting, or connected. False in Solo (offline) mode.
func is_multiplayer_active() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


## True for the host AND in Solo mode (Solo has full local authority over everything).
func is_host() -> bool:
	return not is_multiplayer_active() or multiplayer.is_server()


## Callsign for a peer, with a safe fallback for peers we haven't heard from yet.
func get_player_display_name(peer_id: int) -> String:
	if players.has(peer_id):
		var entry: Dictionary = players[peer_id]
		return str(entry.get("name", "PLAYER %d" % peer_id))
	return "PLAYER %d" % peer_id


## Switchyard caps admission at the selected roster size.
func get_max_players() -> int:
	if GameConfig.private_yard:
		return 4 if GameConfig.is_tdm() else 2
	return MAX_PLAYERS


## Maximum remote ENet client peers to accept.
## Dedicated servers do not occupy a player slot (8 remote peers = 8 players).
## Listen hosts occupy peer id 1 (7 remote peers + 1 host = 8 players).
func get_max_remote_peers() -> int:
	return MAX_PLAYERS if is_dedicated_server else MAX_PLAYERS - 1


## Lowercase string identifier for the current MatchState (published to room metadata).
func get_match_state_name() -> String:
	match match_state:
		MatchState.LOADING:
			return "loading"
		MatchState.PLAYING:
			return "playing"
		MatchState.POST_MATCH:
			return "post_match"
		_:
			return "lobby"


## True when this server is currently in LOBBY, has open slots, and is accepting ENet connections.
func is_joinable() -> bool:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return false
	if match_state != MatchState.LOBBY:
		return false
	if players.size() >= get_max_players():
		return false
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.refuse_new_connections:
		return false
	return true


# ---------------------------------------------------------------------------
# Host / Join / Leave
# ---------------------------------------------------------------------------

## Become the server on `port`. Returns OK, or an Error (ERR_CANT_CREATE usually means
## the port is already in use — e.g. another BioMech War window is already hosting).
## `advertised_address` is preserved across peer reset so explicit/public host IPs survive.
func host_game(port: int = DEFAULT_PORT, advertised_address: String = "") -> Error:
	var next_advertised: String = advertised_address.strip_edges()
	if next_advertised == "" and not is_multiplayer_active() and _advertised_address != "":
		next_advertised = _advertised_address
	_reset_peer()
	_advertised_address = next_advertised
	last_disconnect_reason = ""

	var peer := ENetMultiplayerPeer.new()
	# create_server's second argument counts remote CLIENTS only:
	# - Dedicated servers do not play, so all MAX_PLAYERS (8) slots are remote peers.
	# - Listen hosts occupy peer id 1, so we allow MAX_PLAYERS - 1 (7) remote peers.
	var err: Error = peer.create_server(port, get_max_remote_peers())
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	_hosted_port = port
	match_state = MatchState.LOBBY
	# The host is always peer id 1. A dedicated server hosts but does not play, so it
	# stays out of the roster (and therefore gets no avatar in Sector 7 Ruins).
	if not is_dedicated_server:
		players[1] = _build_local_profile()
	# The host's menu choices become the lobby's mode / friendly-fire settings.
	game_mode = GameConfig.game_mode
	friendly_fire = GameConfig.friendly_fire
	bot_difficulty = GameConfig.bot_difficulty

	# v0.2.0: kick off async UPnP NAT port mapping on desktop hosts (skip on dedicated/headless).
	upnp_external_ip = ""
	upnp_internet_ready = false
	if is_dedicated_server or DisplayServer.get_name() == "headless" or OS.has_feature("dedicated_server"):
		upnp_internet_ready = not _advertised_address.is_empty()
		upnp_status_text = "DEDICATED / PUBLIC IP" if upnp_internet_ready else "DEDICATED / DIRECT"
		upnp_status_changed.emit(upnp_status_text, upnp_internet_ready)
	else:
		upnp_status_text = "CHECKING NAT (UPnP)..."
		upnp_status_changed.emit(upnp_status_text, false)
		if upnp_helper != null:
			upnp_helper.map_port_async(port)

	match_state_changed.emit(match_state)
	player_list_changed.emit()
	return OK


## Milestone 6: host on `port` AND ask the room server for a shareable S7-XXXX code.
## The ENet result is returned immediately; the code arrives later via room_code_ready
## (or room_code_failed — in which case LAN / direct-IP hosting keeps working as normal).
## `advertised_address` is the IP friends should connect to; leave it "" to send this
## machine's LAN IP (a public room server may substitute the caller's public IP).
func host_with_room_code(port: int = DEFAULT_PORT, advertised_address: String = "") -> Error:
	var err: Error = host_game(port, advertised_address)
	if err != OK:
		return err
	var address: String = _get_best_advertised_address()
	_room_request = RoomRequest.HOSTING
	var host_name: String = _get_host_display_name()
	_register_room_with_metadata(host_name, address, port)
	return OK


## v0.2.1: single typed metadata dictionary sent to the matchmaker on room registration and heartbeat.
func build_room_metadata() -> Dictionary:
	var internet_ok: bool = upnp_internet_ready or (is_dedicated_server and not _advertised_address.is_empty())
	var best_addr: String = _get_best_advertised_address()
	var public_ip: String = upnp_external_ip if upnp_external_ip != "" else _advertised_address
	var meta: Dictionary = {
		"host_name": _get_host_display_name(),
		"address": best_addr,
		"lan_ip": get_local_lan_address(),
		"map_id": GameConfig.selected_map_id,
		"game_mode": game_mode,
		"bot_difficulty": bot_difficulty,
		"players": players.size(),
		"max_players": get_max_players(),
		"public": is_public_room and not GameConfig.private_yard,
		"is_dedicated": is_dedicated_server,
		"internet_ready": internet_ok,
		"state": get_match_state_name(),
		"joinable": is_joinable(),
	}
	if public_ip != "":
		meta["public_ip"] = public_ip
	return meta


## v0.2.0: request the active public server list from the matchmaker.
func fetch_public_servers() -> void:
	if room_client == null:
		public_servers_updated.emit([])
		return
	room_client.list_public_rooms(GameConfig.room_server_url)


## v0.2.0: push updated room metadata (public flag, player count, map, UPnP status) to the matchmaker.
func refresh_room_listing() -> void:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	if GameConfig.active_room_code == "":
		return
	_send_room_heartbeat()


## Milestone 6: look up `code` on the room server, then join_game() the address it returns.
## Results arrive via connection_succeeded / connection_failed (or room_code_failed if the
## code could not be resolved).
## v0.3.2 (Finding #9): returns this lookup's id. A newer call supersedes every older one.
func join_by_room_code(code: String) -> int:
	if not _join_timer.is_stopped():
		_reset_peer()
	_room_lookup_id += 1
	_room_lookup_code = RoomCodeClientScript.normalize_code(code)
	if not RoomCodeClientScript.is_valid_code(_room_lookup_code):
		room_client.cancel_pending_request()
		_room_request = RoomRequest.NONE
		room_code_failed.emit("\"%s\" is not a valid room code. Codes look like S7-4829." % code.strip_edges())
		return _room_lookup_id
	_room_request = RoomRequest.JOINING
	room_client.resolve_room(GameConfig.room_server_url, code)
	return _room_lookup_id


## v0.3.2 (Finding #9): id of the most recent join-by-code lookup (0 = none yet).
func get_room_lookup_id() -> int:
	return _room_lookup_id


## v0.3.2 (Finding #9): true while `lookup_id` is the latest lookup and still pending.
func is_room_lookup_pending(lookup_id: int) -> bool:
	return lookup_id == _room_lookup_id and _room_request == RoomRequest.JOINING


## Cancel any pending join-by-code lookup so a late reply can never call join_game().
## Bumps the lookup id so even replies for the same code are treated as stale.
func cancel_room_lookup() -> void:
	_room_lookup_id += 1
	_room_lookup_code = ""
	if _room_request == RoomRequest.JOINING:
		room_client.cancel_pending_request()
		_room_request = RoomRequest.NONE


## Best-guess LAN IPv4 for this machine, preferring home-router ranges (192.168.x.x),
## then 10.x.x.x, then 172.16-31.x.x (often Docker/VM bridges, so ranked last).
## Falls back to 127.0.0.1 so same-PC testing still works.
func get_local_lan_address() -> String:
	var best: String = "127.0.0.1"
	var best_rank: int = 99
	for raw_addr in IP.get_local_addresses():
		var addr: String = str(raw_addr)
		if not addr.is_valid_ip_address() or addr.contains(":"):
			continue  # skip IPv6 / junk
		var rank: int = 99
		if addr.begins_with("192.168."):
			rank = 0
		elif addr.begins_with("10."):
			rank = 1
		elif addr.begins_with("172."):
			var second: int = addr.get_slice(".", 1).to_int()
			if second >= 16 and second <= 31:
				rank = 2
		if rank < best_rank:
			best_rank = rank
			best = addr
	return best


## Connect to a host. Returns OK if the attempt *started*; the real result arrives
## later via connection_succeeded / connection_failed (ENet is asynchronous).
func join_game(address: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	_reset_peer()
	last_disconnect_reason = ""

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	_join_timer.start(JOIN_TIMEOUT)
	return OK


## Includes the optional directory lookup, transport handshake and roster confirmation.
func is_join_pending() -> bool:
	return _room_request == RoomRequest.JOINING or not _join_timer.is_stopped()


## Leave the lobby / match and go back to offline Solo mode. Safe to call any time.
func disconnect_game() -> void:
	_reset_peer()
	player_list_changed.emit()


## Alias for disconnect_game() — cleanly leaves the match and unmaps any active UPnP port.
func leave_game() -> void:
	disconnect_game()


func can_select_yard() -> bool:
	return is_multiplayer_active() and multiplayer.is_server() and not is_public_room \
		and not is_dedicated_server and match_state == MatchState.LOBBY and _waiting_for_arena.is_empty()


func select_yard(teams: bool, split: bool, reverse: bool) -> void:
	if not can_select_yard():
		return
	rotation.reset()
	_apply_yard(true, split, reverse)
	_set_mode(GameConfig.MODE_TDM if teams else GameConfig.MODE_FFA)


func _apply_yard(enabled: bool, split := false, reverse := false) -> void:
	if enabled and not GameConfig.private_yard:
		_before_yard = {"mode": GameConfig.game_mode, "team": GameConfig.player_team}
	elif not enabled and GameConfig.private_yard:
		GameConfig.game_mode = _before_yard.mode
		GameConfig.player_team = _before_yard.team
		_before_yard.clear()
	if enabled or GameConfig.private_yard:
		GameConfig.private_yard = enabled
		GameConfig.split_power = enabled and split
		GameConfig.reverse_yard = enabled and reverse


func _yard_block_reason() -> String:
	if multiplayer.is_server() and (is_public_room or is_dedicated_server):
		return "Switchyard requires a private host."
	if players.size() != get_max_players():
		return "Switchyard needs exactly %d players." % get_max_players()
	var resistance := 0
	for id in players:
		if not is_same(players[id].get("yard_protocol"), YARD_PROTOCOL):
			return "All players need the Switchyard update."
		var team := str(players[id].get("team", ""))
		if GameConfig.is_tdm() and not _is_valid_team(team):
			return "Choose a valid team."
		if team == GameConfig.TEAM_RESISTANCE:
			resistance += 1
	if GameConfig.is_tdm() and resistance != 2:
		return "Choose two players per team."
	return ""


## Shared by the lobby Start button and the authoritative start command.
func start_block_reason() -> String:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return "Only the host can start a match."
	if match_state != MatchState.LOBBY or not _waiting_for_arena.is_empty():
		return "A match is already in progress."
	if players.is_empty():
		return "Waiting for a player to join."
	if GameConfig.private_yard:
		var reason := _yard_block_reason()
		if reason != "":
			return reason
	if _needs_round_protocol():
		for id in players:
			if id != 1 and players[id].get("round_protocol", 0) != ROUND_PROTOCOL:
				return "%s needs an update. Use Classic with bots off or set to 5." % get_player_display_name(id)
	if game_mode == GameConfig.MODE_SIGNAL:
		if is_public_room or is_dedicated_server or not GameConfig.is_signal_theft():
			return "Signal Theft requires a private Deadlock Bridge room."
		if _needs_opposing_team():
			return "Join opposite teams or enable bots for Signal Theft."
	if _needs_opposing_team():
		return "Join opposite teams or enable bots to start Team Deathmatch."
	return ""


func _needs_round_protocol() -> bool:
	if GameConfig.private_yard or game_mode == GameConfig.MODE_SIGNAL or GameConfig.is_short_round():
		return true
	# Classic survival ignores the competitive bot count.
	return game_mode != GameConfig.MODE_COOP and GameConfig.bot_count not in [0, GameConfig.MAX_BOTS]


func _needs_opposing_team() -> bool:
	# ArenaSession assigns the first bot to the smaller side on every map.
	return game_mode in [GameConfig.MODE_TDM, GameConfig.MODE_SIGNAL] and not GameConfig.include_bots_in_mp and not _both_teams_present()


func _both_teams_present() -> bool:
	var teams: Dictionary = {}
	for id in players:
		teams[get_player_team(id)] = true
	return teams.has(GameConfig.TEAM_RESISTANCE) and teams.has(GameConfig.TEAM_BIOMECH)


## Host-only: lock the lobby and send every peer into the selected arena map together.
func start_multiplayer_match() -> void:
	if start_block_reason() != "":
		return
	if _dedicated_recycle_timer != null:
		_dedicated_recycle_timer.stop()
	# Late joiners would arrive mid-match with no spawn logic yet, so close the doors.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		enet.refuse_new_connections = true
	_waiting_for_arena = {1: true}
	for id in players:
		_waiting_for_arena[id] = true
	_load_timer.start()
	if not rotation.itinerary.is_empty():
		GameConfig.selected_map_id = rotation.itinerary[rotation.index]
	var target_scene: String = MapRegistryScript.get_scene_path(GameConfig.selected_map_id)
	if GameConfig.private_yard:
		target_scene = GameConfig.SWITCHYARD_PATH
	# Make sure everyone has the final roster + bot + map + mode settings before the scene loads.
	_broadcast_roster()
	_rpc_load_arena.rpc(_round_id + 1, target_scene)
	rotation.deployed(_round_id)


## A listen host can keep the same room, players and connection for a rematch.
func return_to_lobby() -> void:
	if is_dedicated_server or match_state != MatchState.POST_MATCH:
		return
	if is_multiplayer_active() and multiplayer.is_server():
		rotation.advance()
		_reopen_lobby()


func _reopen_lobby() -> void:
	# Switchyard flips the spawn ends. Signal Theft swaps the roster itself.
	if match_state == MatchState.POST_MATCH and GameConfig.private_yard:
		GameConfig.reverse_yard = not GameConfig.reverse_yard
	if match_state == MatchState.POST_MATCH and GameConfig.is_signal_theft():
		for player in players.values():
			player.team = "biomech" if player.team == "resistance" else "resistance"
		GameConfig.player_team = get_player_team(1)
	_load_timer.stop()
	_waiting_for_arena.clear()
	_dedicated_recycle_timer.stop()
	multiplayer.multiplayer_peer.refuse_new_connections = false
	_rpc_return_to_lobby.rpc(_round_id)
	_broadcast_roster()


## Dedicated server only: cleanly reset back to LOBBY and re-open ENet admission so the
## next match can start without restarting the server process.
func recycle_dedicated_lobby() -> void:
	if not is_dedicated_server or not is_multiplayer_active() or not multiplayer.is_server():
		return
	_reopen_lobby()
	print("[BioMech War] Dedicated server recycled to LOBBY (accepting new connections).")
	# v0.3.1 (Finding #6): players who stayed connected never re-register, so nothing used
	# to re-trigger the auto-start and the server sat in LOBBY forever. Arm the lobby
	# countdown; the poll timer (and any new registration) starts the next match after it.
	_dedicated_autostart_not_before_msec = Time.get_ticks_msec() + int(DEDICATED_LOBBY_COUNTDOWN * 1000.0)
	if _dedicated_start_players > 0 and players.size() >= _dedicated_start_players:
		print("[BioMech War] %d player(s) still connected - next match in %.0fs." % [players.size(), DEDICATED_LOBBY_COUNTDOWN])
	_ensure_dedicated_autostart_poll()


## Stop the match clock and unload the arena on every peer.
func _stop_server_match() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	tree.paused = false
	var current: Node = tree.current_scene
	if GameConfig.private_yard and match_state in [MatchState.PLAYING, MatchState.POST_MATCH] and is_instance_valid(current):
		# Freeze actors now. Keep their RPC paths alive briefly on the host for
		# movement packets sent before guests received the return command.
		current.process_mode = Node.PROCESS_MODE_DISABLED
		if multiplayer.is_server():
			var peer := multiplayer.multiplayer_peer
			await tree.create_timer(0.25).timeout
			if multiplayer.multiplayer_peer != peer or tree.current_scene != current or match_state != MatchState.LOBBY:
				return
	if current == null or current.scene_file_path != MENU_SCENE:
		tree.call_deferred("change_scene_to_file", MENU_SCENE)


## Re-send our profile after the player edits Callsign / Man-Woman / Skin / Primary
## while sitting in the lobby, so every roster updates live.
func update_local_profile() -> void:
	if not is_multiplayer_active() or match_state != MatchState.LOBBY:
		return
	var profile: Dictionary = _build_local_profile()
	if multiplayer.is_server():
		players[1] = profile
		_broadcast_roster()
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_register_player.rpc_id(1, profile)


## Apply both selectors as one roster update, including between rounds.
func set_round_settings(preset: String, count: int) -> void:
	if not is_host() or match_state != MatchState.LOBBY or not _waiting_for_arena.is_empty():
		return
	if preset not in [GameConfig.ROUND_CLASSIC, GameConfig.ROUND_SHORT]:
		return
	if count < 0 or count > GameConfig.MAX_BOTS:
		return
	GameConfig.round_preset = preset
	GameConfig.bot_count = count
	_broadcast_roster()


## Compatibility for existing lobby callers.
func set_include_bots(enabled: bool) -> void:
	var count := GameConfig.bot_count if GameConfig.bot_count > 0 else GameConfig.MAX_BOTS
	set_round_settings(GameConfig.round_preset, count if enabled else 0)


## Select the arena map by registry ID; if hosting in multiplayer, sync live to all clients.
func set_selected_map(map_id: String) -> void:
	if match_state != MatchState.LOBBY:
		return
	if not rotation.itinerary.is_empty() and map_id != rotation.itinerary[rotation.index]:
		return
	if GameConfig.private_yard or GameConfig.is_signal_theft() or not MapRegistryScript.is_valid_map(map_id):
		return
	GameConfig.selected_map_id = map_id
	if is_multiplayer_active() and multiplayer.is_server():
		_broadcast_roster()


## v0.1.7: choose Free-For-All ("ffa") or Team Deathmatch ("tdm"). Offline this just stores
## the choice; the host syncs it live to every client. Clients cannot change the mode.
## v0.1.8: Co-op Wave Survival ("coop") puts every player on the Resistance side and turns
## friendly fire off by default.
func set_game_mode(mode_id: String) -> void:
	if match_state != MatchState.LOBBY:
		return
	if not is_valid_mode(mode_id):
		return
	if is_multiplayer_active() and not multiplayer.is_server():
		return
	_apply_yard(false)
	_set_mode(mode_id)


func _set_mode(mode_id: String) -> void:
	if not rotation.supports(mode_id):
		rotation.reset()
	if mode_id == GameConfig.MODE_SIGNAL:
		GameConfig.selected_map_id = "deadlock_bridge"
	var previous_mode: String = game_mode
	GameConfig.game_mode = mode_id
	game_mode = mode_id
	if mode_id == GameConfig.MODE_COOP:
		if previous_mode != GameConfig.MODE_COOP:
			GameConfig.friendly_fire = false
			friendly_fire = false
		GameConfig.player_team = GameConfig.TEAM_RESISTANCE
		_force_all_resistance()
	elif GameConfig.is_tdm() and previous_mode != mode_id and not _both_teams_present():
		# FFA and Co-op often leave everyone on one side. Keep the first
		# player's side and alternate in peer order only for an empty team.
		var ids := players.keys()
		ids.sort()
		for index in range(1, ids.size(), 2):
			var player: Dictionary = players[ids[index]]
			if get_player_team(ids[index]) == GameConfig.TEAM_RESISTANCE:
				player["team"] = GameConfig.TEAM_BIOMECH
			else:
				player["team"] = GameConfig.TEAM_RESISTANCE
	_broadcast_roster()


## v0.1.9: choose the Biomech bot difficulty (GameConfig.DIFF_*). Offline this just stores
## the choice; the host syncs it live to every client. Clients cannot change it.
func set_bot_difficulty(diff_id: String) -> void:
	var id: String = diff_id.to_lower()
	if not GameConfig.is_valid_difficulty(id):
		return
	if is_multiplayer_active() and not multiplayer.is_server():
		return
	GameConfig.bot_difficulty = id
	bot_difficulty = id
	_broadcast_roster()


## v0.1.8: true for every game mode ID this build understands ("ffa", "tdm", "coop").
func is_valid_mode(mode_id: String) -> bool:
	return mode_id in [GameConfig.MODE_FFA, GameConfig.MODE_TDM, GameConfig.MODE_COOP, GameConfig.MODE_SIGNAL]


## v0.1.7: host-only friendly-fire toggle (Team Deathmatch). Offline it just stores the choice.
func set_friendly_fire(enabled: bool) -> void:
	if is_multiplayer_active() and not multiplayer.is_server():
		return
	GameConfig.friendly_fire = enabled
	friendly_fire = enabled
	_broadcast_roster()


## v0.1.7: pick our Team Deathmatch side ("resistance" / "biomech"). In a lobby the server
## updates our roster entry and broadcasts it, so every window shows the new team tag.
func set_local_team(team_id: String) -> void:
	if match_state != MatchState.LOBBY:
		return
	if not _is_valid_team(team_id):
		return
	# v0.1.8: Co-op has one side only — everyone defends as Resistance.
	if game_mode == GameConfig.MODE_COOP:
		team_id = GameConfig.TEAM_RESISTANCE
	GameConfig.player_team = team_id
	if not is_multiplayer_active():
		return
	if multiplayer.is_server():
		if players.has(1):
			players[1]["team"] = team_id
			_broadcast_roster()
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_request_team.rpc_id(1, team_id)


## v0.1.7: a peer's team ("resistance" / "biomech"), or "" if unknown. In solo, the local
## player's team is GameConfig.player_team.
func get_player_team(peer_id: int) -> String:
	if players.has(peer_id):
		var entry: Dictionary = players[peer_id]
		var team: String = str(entry.get("team", GameConfig.TEAM_NONE))
		return team if _is_valid_team(team) else GameConfig.TEAM_NONE
	if not is_multiplayer_active():
		return GameConfig.player_team
	return GameConfig.TEAM_NONE


## Server only: send the roster + every lobby setting to all peers (and apply it locally).
## Safe to call offline or on a client (does nothing).
func _broadcast_roster() -> void:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	# Keep the original six arguments and integer peer keys. Older builds ignore
	# extra profile fields. The lowest ID also works on a server without an avatar.
	var wire := players.duplicate(true)
	if not wire.is_empty():
		wire[wire.keys().min()]["round_rules"] = {
			"rotation_protocol": rotation.PROTOCOL,
			"preset": GameConfig.round_preset, "count": GameConfig.bot_count,
		}
		if GameConfig.private_yard:
			wire[1].round_rules.yard = {"protocol": YARD_PROTOCOL, "split": GameConfig.split_power,
				"reverse": GameConfig.reverse_yard}
	_rpc_sync_roster.rpc(wire, GameConfig.include_bots_in_mp, GameConfig.selected_map_id,
		game_mode, friendly_fire, bot_difficulty)
	refresh_room_listing()


# ---------------------------------------------------------------------------
# RPCs
# ---------------------------------------------------------------------------

## Client -> Server: "here is my profile". Any peer may call it, but only the server acts.
@rpc("any_peer", "reliable")
func _rpc_register_player(profile: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	var is_new_peer: bool = not players.has(sender_id)
	if is_new_peer and not is_joinable():
		multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		return
	if match_state != MatchState.LOBBY:
		return
	var clean: Dictionary = _sanitize_profile(profile, sender_id)
	if game_mode == GameConfig.MODE_COOP:
		# v0.1.8 Co-op: every operator fights on the Resistance side.
		clean["team"] = GameConfig.TEAM_RESISTANCE
	elif is_new_peer and GameConfig.is_tdm():
		# Auto-balance: a peer joining a Team Deathmatch lobby goes to the smaller team.
		clean["team"] = _pick_balanced_team()
	elif not is_new_peer:
		# Profile edits (callsign, skin, ...) keep the team the server already holds;
		# team changes go through set_local_team() -> _rpc_request_team().
		var existing: Dictionary = players[sender_id]
		clean["team"] = str(existing.get("team", clean["team"]))
	players[sender_id] = clean
	_broadcast_roster()
	_maybe_auto_start_dedicated()


## Client -> Server: "put me on this team". Only the server acts.
@rpc("any_peer", "reliable")
func _rpc_request_team(team_id: String) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0 or not players.has(sender_id) or not _is_valid_team(team_id):
		return
	# v0.3.1 (Finding #13): no side switching once a match is loading / running.
	if match_state != MatchState.LOBBY:
		return
	if game_mode == GameConfig.MODE_COOP:
		team_id = GameConfig.TEAM_RESISTANCE  # v0.1.8: no side switching in Co-op
	players[sender_id]["team"] = team_id
	_broadcast_roster()


## Server -> Everyone (including the server itself via call_local): authoritative roster + settings.
@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(
	roster: Dictionary,
	include_bots: bool,
	map_id: String = "sector7_ruins",
	mode_id: String = "ffa",
	ff_enabled: bool = false,
	diff_id: String = "veteran"
) -> void:
	if not _sent_by_server():
		return
	var awaiting_roster := not _join_timer.is_stopped()
	if awaiting_roster and not roster.has(multiplayer.get_unique_id()):
		return
	players = roster.duplicate(true)
	var rules: Dictionary = {}
	if not players.is_empty():
		var carrier: Dictionary = players[players.keys().min()]
		rules = carrier.get("round_rules", {})
		carrier.erase("round_rules")
	if not multiplayer.is_server():
		if _local_round_settings.is_empty():
			_local_round_settings = {"preset": GameConfig.round_preset, "count": GameConfig.bot_count}
		var yard: Dictionary = rules.get("yard", {})
		var enabled := is_same(yard.get("protocol"), YARD_PROTOCOL) and mode_id in [GameConfig.MODE_FFA, GameConfig.MODE_TDM]
		_apply_yard(enabled, is_same(yard.get("split"), true), is_same(yard.get("reverse"), true))
		rotation.host_supports_votes = is_same(rules.get("rotation_protocol"), rotation.PROTOCOL)
		# Legacy hosts only advertise bots on/off and always play Classic.
		GameConfig.round_preset = GameConfig.ROUND_SHORT if rules.get("preset") == GameConfig.ROUND_SHORT else GameConfig.ROUND_CLASSIC
		var count := int(rules.get("count", GameConfig.MAX_BOTS))
		GameConfig.bot_count = clampi(count, 1, GameConfig.MAX_BOTS) if include_bots else 0
	if MapRegistryScript.is_valid_map(map_id):
		GameConfig.selected_map_id = map_id
	else:
		GameConfig.selected_map_id = MapRegistryScript.DEFAULT_MAP_ID
	_apply_mode_settings(mode_id, ff_enabled)
	_apply_difficulty(diff_id)
	if awaiting_roster:
		_join_timer.stop()
		connection_succeeded.emit()
	player_list_changed.emit()


## Server -> Everyone: load the selected arena. call_local makes the host load it too.
@rpc("authority", "call_local", "reliable")
func _rpc_load_arena(round_id: int, scene_path: String) -> void:
	if not _sent_by_server() or match_state != MatchState.LOBBY or round_id <= _round_id:
		return
	if is_join_pending() or (not multiplayer.is_server() and not players.has(multiplayer.get_unique_id())):
		return  # A connection still registering is outside the locked roster.
	if not _is_known_arena_scene(scene_path):
		return
	# The final roster and settings arrive first on the same reliable channel.
	_round_id = round_id
	_set_match_state(MatchState.LOADING)
	GameConfig.kills = 0
	GameConfig.deaths = 0
	_load_arena.call_deferred(round_id, scene_path)


func _load_arena(round_id: int, scene_path: String) -> void:
	if match_state != MatchState.LOADING or round_id != _round_id:
		return
	await Deployment.begin("Switchyard 12" if GameConfig.private_yard else MapRegistryScript.get_display_name(GameConfig.selected_map_id))
	if match_state == MatchState.LOADING and round_id == _round_id:
		get_tree().change_scene_to_file(scene_path)


## ArenaSession calls this after the arena's _ready has finished.
func arena_loaded() -> void:
	if match_state != MatchState.LOADING:
		return
	if multiplayer.is_server():
		_mark_loaded(1, _round_id)
	else:
		_rpc_arena_loaded.rpc_id(1, _round_id)


@rpc("any_peer", "reliable")
func _rpc_arena_loaded(round_id: int) -> void:
	if multiplayer.is_server():
		_mark_loaded(multiplayer.get_remote_sender_id(), round_id)


func _mark_loaded(id: int, round_id: int) -> void:
	if match_state != MatchState.LOADING or round_id != _round_id:
		return
	if _waiting_for_arena.erase(id) and _waiting_for_arena.is_empty():
		_load_timer.stop()
		_rpc_begin_round.rpc(round_id)


@rpc("authority", "call_local", "reliable")
func _rpc_begin_round(round_id: int) -> void:
	if _sent_by_server() and match_state == MatchState.LOADING and round_id == _round_id:
		_set_match_state(MatchState.PLAYING)


func _on_load_timeout() -> void:
	if match_state == MatchState.LOADING and multiplayer.is_server():
		print("[BioMech War] Arena load timed out waiting for ", _waiting_for_arena.keys())
		_cancel_loading()


func _cancel_loading() -> void:
	if is_dedicated_server:
		recycle_dedicated_lobby()
	else:
		_reopen_lobby()


## Server -> Everyone: return to the lobby without disconnecting.
@rpc("authority", "call_local", "reliable")
func _rpc_return_to_lobby(round_id: int) -> void:
	if not _sent_by_server() or round_id != _round_id or match_state == MatchState.LOBBY:
		return
	rotation.clear_ballot()
	if GameConfig.private_yard and match_state == MatchState.PLAYING:
		lobby_notice = "Switchyard cancelled. A player left."
	if match_state == MatchState.LOADING:
		Deployment.hide()
		lobby_notice = "Deployment cancelled. A player left or took too long to load. Check teams and try again."
	_stop_server_match()
	_set_match_state(MatchState.LOBBY)


## v0.3.1 (Finding #13): session-wide RPCs (roster, map load, return to lobby) are already
## "authority" (the server, peer 1), but every receiver re-checks the sender explicitly so a
## misconfigured authority can never let a client drive everyone's session. 0 = a local
## call_local invocation on the server itself.
func _sent_by_server() -> bool:
	var sender: int = multiplayer.get_remote_sender_id()
	return sender == 1 or (sender == 0 and multiplayer.is_server())


func _is_known_arena_scene(scene_path: String) -> bool:
	if GameConfig.private_yard:
		return scene_path == GameConfig.SWITCHYARD_PATH and _yard_block_reason().is_empty()
	if scene_path == ARENA_SCENE:
		return true
	for map_id in MapRegistryScript.get_all_ids():
		if MapRegistryScript.get_scene_path(map_id) == scene_path:
			return true
	return false


# ---------------------------------------------------------------------------
# MultiplayerAPI signal handlers
# ---------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	# A transport connection takes a slot even before it supplies a profile.
	# Scope the deadline to this server so a later session cannot inherit it.
	var server := multiplayer.multiplayer_peer
	await get_tree().create_timer(JOIN_TIMEOUT).timeout
	if multiplayer.multiplayer_peer == server and not players.has(id) and id in multiplayer.get_peers():
		server.disconnect_peer(id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	var removed: bool = players.erase(id)
	if removed:
		rotation.departed(id)
		_broadcast_roster()
	if removed and GameConfig.private_yard and match_state in [MatchState.LOADING, MatchState.PLAYING]:
		_reopen_lobby()
		return
	if removed and match_state == MatchState.LOADING:
		# Re-check the remaining roster before releasing the barrier.
		if players.is_empty() or _needs_opposing_team():
			_cancel_loading()
		else:
			_mark_loaded(id, _round_id)
		return
	# Dedicated server: if the last player left during a match or post-match, recycle immediately.
	if is_dedicated_server and players.is_empty() and match_state != MatchState.LOBBY:
		print("[BioMech War] All players disconnected — recycling dedicated server to LOBBY.")
		recycle_dedicated_lobby()


## Client only: the handshake with the host completed.
func _on_connected_to_server() -> void:
	if not _join_timer.is_stopped():
		_rpc_register_player.rpc_id(1, _build_local_profile())


func _on_join_timeout() -> void:
	_fail_join("The host did not confirm your spot in the lobby in time.")


func _on_connection_failed() -> void:
	_fail_join("Could not reach the host. Check the IP / port and that the host is running.")


func _fail_join(reason: String) -> void:
	disconnect_game()
	connection_failed.emit(reason)


## Client only: the host left or the connection dropped.
func _on_server_disconnected() -> void:
	if not _join_timer.is_stopped():
		_fail_join("The host closed the connection before you joined the lobby.")
		return
	last_disconnect_reason = "Disconnected: the host closed the match or the connection was lost."
	disconnect_game()
	server_disconnected.emit()
	# If we were mid-match, return to the menu (it will show last_disconnect_reason).
	var current: Node = get_tree().current_scene
	if current != null and current.scene_file_path != MENU_SCENE:
		get_tree().call_deferred("change_scene_to_file", MENU_SCENE)


# ---------------------------------------------------------------------------
# Milestone 6: RoomCodeClient signal handlers
# ---------------------------------------------------------------------------

func _on_room_created(code: String, address: String, port: int) -> void:
	var still_hosting: bool = is_multiplayer_active() and multiplayer.is_server()
	if _room_request != RoomRequest.HOSTING or not still_hosting:
		# The host left before the server answered: don't leave a ghost room behind.
		room_client.delete_room(_host_directory_url, code)
		return
	_room_request = RoomRequest.NONE
	GameConfig.active_room_code = code
	# The map, roster or match state can change while registration is in flight.
	refresh_room_listing()
	if _heartbeat_timer != null:
		_heartbeat_timer.start()
	if is_dedicated_server:
		print("[BioMech War] ROOM CODE: %s  (players connect to %s:%d)" % [code, address, port])
	room_code_ready.emit(code)


func _on_room_resolved(code: String, address: String, port: int, host_name: String) -> void:
	if _room_request != RoomRequest.JOINING:
		return
	if RoomCodeClientScript.normalize_code(code) != _room_lookup_code:
		_on_room_error("Room server returned a different room code.")
		return
	_room_request = RoomRequest.NONE
	print("[BioMech War] Room %s -> %s:%d (host %s)" % [code, address, port, host_name])
	var err: Error = join_game(address, port)
	if err != OK:
		connection_failed.emit("Could not start connection to %s:%d for room %s: %s" % [
			address, port, code, error_string(err)])


func _on_room_error(message: String) -> void:
	if _room_request == RoomRequest.NONE:
		return
	_room_request = RoomRequest.NONE
	if is_dedicated_server:
		print("[BioMech War] Room code unavailable: %s  (LAN / direct-IP join still works)" % message)
	room_code_failed.emit(message)


## v0.3.2 (Finding #5): background heartbeat / directory failures. A heartbeat 404 means
## the room server already forgot our code (TTL lapsed while the host was asleep, KV
## eviction, server redeploy...). Stop advertising it and try to register a fresh one.
func _on_room_request_failed(message: String) -> void:
	var code: String = GameConfig.active_room_code
	if code == "" or not message.contains("(heartbeat 404)") or not message.contains(code):
		return
	_handle_room_code_expired(code)


func _handle_room_code_expired(code: String) -> void:
	GameConfig.active_room_code = ""
	if _heartbeat_timer != null:
		_heartbeat_timer.stop()
	if room_client != null and room_client.has_method("clear_host_token"):
		room_client.clear_host_token(code)
	var still_hosting: bool = is_multiplayer_active() and multiplayer.is_server()
	var reregistering: bool = still_hosting and _room_request == RoomRequest.NONE
	print("[BioMech War] Room code %s expired on the room server%s." % [
		code, " - requesting a fresh code" if reregistering else ""])
	if reregistering:
		_room_request = RoomRequest.HOSTING
		_register_room_with_metadata(_get_host_display_name(), _get_best_advertised_address(), _hosted_port)
	room_code_expired.emit(code, reregistering)


func _on_rooms_listed(rooms: Array) -> void:
	public_servers_updated.emit(rooms)


func _on_upnp_finished(success: bool, external_ip: String, status_message: String) -> void:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	if success:
		upnp_external_ip = external_ip
		upnp_internet_ready = true
		upnp_status_text = "INTERNET READY (UPnP)"
		print("[BioMech War] UPnP port %d/UDP mapped -> %s" % [_hosted_port, external_ip])
	else:
		upnp_external_ip = ""
		upnp_internet_ready = false
		upnp_status_text = "LAN ONLY (UPnP UNAVAILABLE)"
		if status_message != "":
			print("[BioMech War] UPnP unavailable: %s" % status_message)
	upnp_status_changed.emit(upnp_status_text, upnp_internet_ready)

	# Immediately refresh room registration / heartbeat with the updated external IP and metadata.
	if GameConfig.active_room_code != "":
		if room_client != null:
			_send_room_heartbeat()


func _on_heartbeat_timeout() -> void:
	refresh_room_listing()


func _on_dedicated_recycle_timeout() -> void:
	if is_dedicated_server and match_state == MatchState.POST_MATCH:
		recycle_dedicated_lobby()


func _on_match_ended(_winner_name: String, _player_won: bool) -> void:
	# MatchManager receives the host's reliable result on every peer.
	if not is_multiplayer_active() or match_state != MatchState.PLAYING:
		return
	_set_match_state(MatchState.POST_MATCH)
	if is_dedicated_server and multiplayer.is_server():
		if players.is_empty() or dedicated_post_match_delay <= 0.0:
			recycle_dedicated_lobby()
		elif _dedicated_recycle_timer != null:
			print("[BioMech War] Match finished — recycling dedicated server to LOBBY in %.1fs." % dedicated_post_match_delay)
			_dedicated_recycle_timer.start(dedicated_post_match_delay)


func _set_match_state(new_state: MatchState) -> void:
	if match_state == new_state:
		return
	match_state = new_state
	match_state_changed.emit(match_state)
	refresh_room_listing()


# ---------------------------------------------------------------------------
# Milestone 6: Headless dedicated server
# ---------------------------------------------------------------------------
# Launch examples (everything after the lone `--` is passed to the game, not Godot):
#   godot --headless --path . -- --dedicated-server
#   godot --headless --path . -- --dedicated-server --port 7777 \
#         --room-server http://my-relay.example.com:8787 --address 203.0.113.5 --start-players 2
#   ./BioMechWar.x86_64 --headless -- --dedicated-server --port 7777
#
#   --dedicated-server     Host without playing (no local avatar). Required.
#   --port <N>             ENet UDP port (default 7777).
#   --room-server <URL>    Register an S7-XXXX code on this room server.
#   --address <IP>         Address friends should connect to (implies room registration).
#   --start-players <N>    Auto-start the match once N players have joined (default: never).
#   --map <ID>             Arena map ID to host (default: sector7_ruins; see map_registry.gd).
#   --mode <ffa|tdm|coop>  Game mode: Free-For-All (default), Team Deathmatch, or
#                          Co-op Wave Survival (v0.1.8).
#   --difficulty <recruit|veteran|terminator>
#                          Biomech bot difficulty preset (v0.1.9, default: veteran).
#   --public               Advertise this dedicated server in the Public Server Browser (v0.2.0).
#   --server-name <NAME>   Custom display name shown in the Public Server Browser (v0.2.0).

func _parse_dedicated_server_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.has("--dedicated-server"):
		return

	is_dedicated_server = true
	var port: int = DEFAULT_PORT
	var advertised: String = ""
	var register_room: bool = false

	var i: int = 0
	while i < args.size():
		var arg: String = args[i]
		var value: String = args[i + 1] if i + 1 < args.size() else ""
		match arg:
			"--port":
				if value.is_valid_int() and value.to_int() >= 1 and value.to_int() <= 65535:
					port = value.to_int()
				else:
					push_warning("[BioMech War] Ignoring invalid --port '%s'; using %d." % [value, DEFAULT_PORT])
				i += 1
			"--room-server":
				if value != "":
					GameConfig.room_server_url = value
					register_room = true
				i += 1
			"--address":
				if value != "":
					advertised = value
					register_room = true
				i += 1
			"--public":
				is_public_room = true
				register_room = true
			"--server-name":
				if value != "":
					server_display_name = value.strip_edges().left(32)
				i += 1
			"--start-players":
				if value.is_valid_int():
					_dedicated_start_players = clampi(value.to_int(), 0, MAX_PLAYERS)
				i += 1
			"--map":
				if MapRegistryScript.is_valid_map(value):
					GameConfig.selected_map_id = value
				else:
					push_warning("[BioMech War] Ignoring unknown --map '%s'; valid IDs: %s. Using '%s'." % [
						value, ", ".join(MapRegistryScript.get_all_ids()), GameConfig.selected_map_id])
				i += 1
			"--mode":
				var mode_arg: String = value.to_lower()
				if is_valid_mode(mode_arg) and mode_arg != GameConfig.MODE_SIGNAL:
					GameConfig.game_mode = mode_arg
					if mode_arg == GameConfig.MODE_COOP:
						GameConfig.friendly_fire = false
				else:
					push_warning("[BioMech War] Ignoring unknown --mode '%s'; use ffa, tdm or coop. Using '%s'." % [
						value, GameConfig.game_mode])
				i += 1
			"--difficulty":
				var diff_arg: String = value.to_lower()
				if GameConfig.is_valid_difficulty(diff_arg):
					GameConfig.bot_difficulty = diff_arg
				else:
					push_warning("[BioMech War] Ignoring unknown --difficulty '%s'; use recruit, veteran or terminator. Using '%s'." % [
						value, GameConfig.bot_difficulty])
				i += 1
		i += 1

	GameConfig.player_name = server_display_name if server_display_name != "" else "DEDICATED SERVER"
	var err: Error
	if register_room:
		err = host_with_room_code(port, advertised)
	else:
		err = host_game(port)

	if err != OK:
		printerr("[BioMech War] Dedicated server FAILED to host on UDP port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return

	print("[BioMech War] Dedicated server hosting on UDP port %d (max %d players)." % [port, MAX_PLAYERS])
	if server_display_name != "":
		print("[BioMech War] Server name: %s" % server_display_name)
	if is_public_room:
		print("[BioMech War] Public server browser: ENABLED")
	print("[BioMech War] Arena map: %s (%s)" % [
		MapRegistryScript.get_display_name(GameConfig.selected_map_id), GameConfig.selected_map_id])
	var mode_desc: String = "Free-For-All"
	if GameConfig.is_tdm():
		mode_desc = "Team Deathmatch (Resistance vs. Biomech)"
	elif GameConfig.is_coop():
		mode_desc = "Co-op Wave Survival (%d waves)" % MatchManager.COOP_MAX_WAVES
	print("[BioMech War] Game mode: %s" % mode_desc)
	print("[BioMech War] Bot difficulty: %s" % GameConfig.get_difficulty_display_name())
	print("[BioMech War] LAN address: %s:%d" % [get_local_lan_address(), port])
	if register_room:
		print("[BioMech War] Registering room code with %s ..." % GameConfig.room_server_url)
	if _dedicated_start_players > 0:
		print("[BioMech War] Match auto-starts when %d player(s) have joined." % _dedicated_start_players)


## Dedicated server only: start the match once enough players are in the lobby.
## v0.3.1 (Finding #6): called on every registration, after every recycle, and once a second
## by the poll timer, so it fires whenever state == LOBBY and the threshold is met.
## match_state is the single source of truth (start_multiplayer_match moves it to LOADING,
## so this can never double-start).
func _maybe_auto_start_dedicated() -> void:
	if not is_dedicated_server or _dedicated_start_players <= 0:
		return
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	_ensure_dedicated_autostart_poll()
	if match_state != MatchState.LOBBY:
		return
	if players.size() < _dedicated_start_players:
		return
	if Time.get_ticks_msec() < _dedicated_autostart_not_before_msec:
		return  # Lobby countdown after a recycle; the poll timer retries.
	if start_block_reason() != "":
		return
	print("[BioMech War] %d player(s) ready - starting match." % players.size())
	start_multiplayer_match()


func _ensure_dedicated_autostart_poll() -> void:
	if _dedicated_autostart_timer == null or not _dedicated_autostart_timer.is_inside_tree():
		return
	if is_dedicated_server and _dedicated_start_players > 0 and _dedicated_autostart_timer.is_stopped():
		_dedicated_autostart_timer.start()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## Close any existing ENet peer and fall back to offline mode.
func _reset_peer() -> void:
	_apply_yard(false)
	rotation.reset()
	# Milestone 6: a host leaving takes its room code down with it (fire-and-forget; the
	# server would expire it anyway). Cancel any pending "host with code" request too.
	_join_timer.stop()
	room_client.cancel_pending_request()
	_room_request = RoomRequest.NONE
	var peer := multiplayer.multiplayer_peer
	var active := is_multiplayer_active() and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED
	var was_host: bool = active and multiplayer.is_server()
	if was_host and GameConfig.active_room_code != "":
		room_client.delete_room(_host_directory_url, GameConfig.active_room_code)
	GameConfig.active_room_code = ""
	if _heartbeat_timer != null:
		_heartbeat_timer.stop()
	if _dedicated_recycle_timer != null:
		_dedicated_recycle_timer.stop()
	if _dedicated_autostart_timer != null:
		_dedicated_autostart_timer.stop()
	_dedicated_autostart_not_before_msec = 0

	# v0.2.0: remove any UPnP port mapping created while hosting.
	if upnp_helper != null:
		upnp_helper.unmap_port()
	upnp_external_ip = ""
	upnp_internet_ready = false
	upnp_status_text = "LAN / DIRECT"
	_advertised_address = ""
	_load_timer.stop()
	_waiting_for_arena.clear()
	_round_id = 0
	lobby_notice = ""
	Deployment.hide()
	match_state = MatchState.LOBBY

	if active:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	if not _local_round_settings.is_empty():
		GameConfig.round_preset = _local_round_settings.preset
		GameConfig.bot_count = _local_round_settings.count
		_local_round_settings.clear()
	# Back offline: the lobby settings follow this machine's own menu choices again.
	game_mode = GameConfig.game_mode
	friendly_fire = GameConfig.friendly_fire
	bot_difficulty = GameConfig.bot_difficulty


## v0.2.0: returns the display name advertised to the room server / public browser.
func _get_host_display_name() -> String:
	if server_display_name.strip_edges() != "":
		return server_display_name.strip_edges()
	if is_dedicated_server:
		return "DEDICATED SERVER"
	return _clean_name(GameConfig.player_name, 1)


## v0.2.0: prefers explicit --address, then UPnP external IP, then local LAN IP.
func _get_best_advertised_address() -> String:
	if _advertised_address != "":
		return _advertised_address
	if upnp_external_ip != "":
		return upnp_external_ip
	return get_local_lan_address()


## v0.2.1: register the hosted room using the single typed RoomCodeClient contract.
func _register_room_with_metadata(host_name: String, address: String, port: int) -> void:
	if room_client == null:
		return
	var metadata: Dictionary = build_room_metadata()
	_host_directory_url = GameConfig.room_server_url
	room_client.register_room(_host_directory_url, host_name, address, port, metadata)


## v0.2.1: send a room heartbeat using the single typed RoomCodeClient contract.
## Includes `address` (explicit or UPnP external IP) plus match `state` and `joinable`.
func _send_room_heartbeat() -> void:
	if room_client == null or GameConfig.active_room_code == "":
		return
	var metadata: Dictionary = build_room_metadata()
	room_client.heartbeat_room(_host_directory_url, GameConfig.active_room_code, metadata)


## Snapshot of this machine's choices from GameConfig.
func _build_local_profile() -> Dictionary:
	return {
		"rotation_protocol": rotation.PROTOCOL,
		"yard_protocol": YARD_PROTOCOL,
		"round_protocol": ROUND_PROTOCOL,
		"name": _clean_name(GameConfig.player_name, multiplayer.get_unique_id()),
		"gender": GameConfig.character_gender,
		"skin": GameConfig.character_skin,
		"primary": GameConfig.starting_primary,
		"team": GameConfig.player_team if _is_valid_team(GameConfig.player_team) else GameConfig.TEAM_RESISTANCE,
	}


## v0.1.7: copy the host's mode / friendly fire into GameConfig and adopt the team the server
## holds for us (it may have auto-balanced us onto the other side).
func _apply_mode_settings(mode_id: String, ff_enabled: bool) -> void:
	var mode: String = mode_id if is_valid_mode(mode_id) else GameConfig.MODE_FFA
	game_mode = mode
	friendly_fire = ff_enabled
	GameConfig.game_mode = mode
	GameConfig.friendly_fire = ff_enabled
	var my_id: int = multiplayer.get_unique_id()
	if players.has(my_id):
		var my_team: String = get_player_team(my_id)
		if my_team != "":
			GameConfig.player_team = my_team
	# v0.1.8: Co-op — we are always Resistance, whatever the roster says.
	if mode == GameConfig.MODE_COOP:
		GameConfig.player_team = GameConfig.TEAM_RESISTANCE


## v0.1.9: copy the host's bot difficulty into GameConfig (unknown IDs fall back to Veteran).
func _apply_difficulty(diff_id: String) -> void:
	var id: String = diff_id.to_lower()
	if not GameConfig.is_valid_difficulty(id):
		id = GameConfig.DIFF_VETERAN
	bot_difficulty = id
	GameConfig.bot_difficulty = id


## v0.1.8 (server): move every roster entry onto the Resistance side for Co-op.
func _force_all_resistance() -> void:
	for raw_id in players.keys():
		var entry: Dictionary = players[raw_id]
		entry["team"] = GameConfig.TEAM_RESISTANCE


func _is_valid_team(team_id: String) -> bool:
	return team_id == GameConfig.TEAM_RESISTANCE or team_id == GameConfig.TEAM_BIOMECH


## Server-side auto-balance: the team with fewer human players (ties -> Resistance).
func _pick_balanced_team() -> String:
	var resistance_count: int = 0
	var biomech_count: int = 0
	for raw_id in players.keys():
		var team: String = get_player_team(int(raw_id))
		if team == GameConfig.TEAM_BIOMECH:
			biomech_count += 1
		elif team == GameConfig.TEAM_RESISTANCE:
			resistance_count += 1
	return GameConfig.TEAM_BIOMECH if biomech_count < resistance_count else GameConfig.TEAM_RESISTANCE


## Server-side guard: never trust raw client data. Only known cosmetic/loadout values are
## accepted, so a modified client can't inject weird strings (cosmetics stay cosmetic).
func _sanitize_profile(profile: Dictionary, peer_id: int) -> Dictionary:
	var gender: String = str(profile.get("gender", "Man"))
	if gender != "Man" and gender != "Woman":
		gender = "Man"
	var skin: String = str(profile.get("skin", "Human Resistance"))
	if skin != "Human Resistance" and skin != "Biomech Infiltrator":
		skin = "Human Resistance"
	var primary: String = str(profile.get("primary", "AR-15"))
	if primary not in ["AR-15", "MP5", "M870", "M24"]:
		primary = "AR-15"
	var team: String = str(profile.get("team", GameConfig.TEAM_RESISTANCE))
	if not _is_valid_team(team):
		team = GameConfig.TEAM_RESISTANCE
	return {
		# A peer can advertise only its own compatibility, never the lobby rules.
		"rotation_protocol": rotation.PROTOCOL if is_same(profile.get("rotation_protocol"), rotation.PROTOCOL) else 0,
		"yard_protocol": YARD_PROTOCOL if is_same(profile.get("yard_protocol"), YARD_PROTOCOL) else 0,
		"round_protocol": ROUND_PROTOCOL if is_same(profile.get("round_protocol"), ROUND_PROTOCOL) else 0,
		"name": _clean_name(str(profile.get("name", "")), peer_id),
		"gender": gender,
		"skin": skin,
		"primary": primary,
		"team": team,
	}


func _clean_name(raw: String, peer_id: int) -> String:
	var cleaned: String = raw.strip_edges().left(MAX_NAME_LENGTH)
	if cleaned.is_empty():
		return "PLAYER %d" % peer_id
	return cleaned
