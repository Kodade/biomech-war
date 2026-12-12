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
## Fired on a client once it has connected to the host.
signal connection_succeeded()
## Fired on a client when it could not reach the host (bad IP, host not running, ...).
signal connection_failed(reason: String)
## Fired on a client when the host closed the match or the connection dropped.
signal server_disconnected()
## Milestone 6: fired on the host once the room server handed out a code (e.g. "S7-4829").
signal room_code_ready(code: String)
## Milestone 6: a room-code request failed (server offline, unknown code, ...).
## When hosting, the LAN match keeps running — only the code is missing.
signal room_code_failed(reason: String)

## Default ENet UDP port. Players must allow it through their firewall for LAN play.
const DEFAULT_PORT: int = 7777
## Total players in one match, host included (DESIGN.md: 2–8 players).
const MAX_PLAYERS: int = 8

const ARENA_SCENE: String = "res://scenes/sector7_ruins.tscn"
const MENU_SCENE: String = "res://scenes/main.tscn"
## Callsigns are trimmed and capped so a huge name can't break the HUD / scoreboard.
const MAX_NAME_LENGTH: int = 16

## peer_id (int) -> { "name": String, "gender": String, "skin": String, "primary": String }
## Kept in sync on every peer by the server.
var players: Dictionary = {}

## Human-readable reason for the most recent unexpected disconnect. The main menu reads
## this on _ready() so it can explain why the player was kicked back to the menu.
var last_disconnect_reason: String = ""

const RoomCodeClientScript := preload("res://scripts/room_code_client.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")

## Milestone 6: HTTP helper that registers / looks up S7-XXXX room codes.
var room_client: RoomCodeClientScript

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


func _ready() -> void:
	# Start in a clean offline state so is_multiplayer_active() is false for Solo play.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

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


# ---------------------------------------------------------------------------
# Host / Join / Leave
# ---------------------------------------------------------------------------

## Become the server on `port`. Returns OK, or an Error (ERR_CANT_CREATE usually means
## the port is already in use — e.g. another BioMech War window is already hosting).
func host_game(port: int = DEFAULT_PORT) -> Error:
	_reset_peer()
	last_disconnect_reason = ""

	var peer := ENetMultiplayerPeer.new()
	# create_server's second argument counts CLIENTS only; the host takes one of the
	# MAX_PLAYERS slots, so we allow MAX_PLAYERS - 1 remote connections.
	var err: Error = peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	# The host is always peer id 1. A dedicated server hosts but does not play, so it
	# stays out of the roster (and therefore gets no avatar in Sector 7 Ruins).
	if not is_dedicated_server:
		players[1] = _build_local_profile()
	player_list_changed.emit()
	return OK


## Milestone 6: host on `port` AND ask the room server for a shareable S7-XXXX code.
## The ENet result is returned immediately; the code arrives later via room_code_ready
## (or room_code_failed — in which case LAN / direct-IP hosting keeps working as normal).
## `advertised_address` is the IP friends should connect to; leave it "" to send this
## machine's LAN IP (a public room server may substitute the caller's public IP).
func host_with_room_code(port: int = DEFAULT_PORT, advertised_address: String = "") -> Error:
	var err: Error = host_game(port)
	if err != OK:
		return err
	var address: String = advertised_address.strip_edges()
	if address.is_empty():
		address = get_local_lan_address()
	_room_request = RoomRequest.HOSTING
	var host_name: String = "DEDICATED SERVER" if is_dedicated_server else _clean_name(GameConfig.player_name, 1)
	room_client.create_room(GameConfig.room_server_url, host_name, address, port)
	return OK


## Milestone 6: look up `code` on the room server, then join_game() the address it returns.
## Results arrive via connection_succeeded / connection_failed (or room_code_failed if the
## code could not be resolved).
func join_by_room_code(code: String) -> void:
	_room_request = RoomRequest.JOINING
	room_client.resolve_room(GameConfig.room_server_url, code)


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
	return OK


## Leave the lobby / match and go back to offline Solo mode. Safe to call any time.
func disconnect_game() -> void:
	_reset_peer()
	player_list_changed.emit()


## Host-only: lock the lobby and send every peer into the selected arena map together.
func start_multiplayer_match() -> void:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	# Late joiners would arrive mid-match with no spawn logic yet, so close the doors.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		enet.refuse_new_connections = true
	var target_scene: String = MapRegistryScript.get_scene_path(GameConfig.selected_map_id)
	# Make sure everyone has the final roster + bot + map settings before the scene loads.
	_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp, GameConfig.selected_map_id)
	_rpc_load_arena.rpc(target_scene)


## Re-send our profile after the player edits Callsign / Man-Woman / Skin / Primary
## while sitting in the lobby, so every roster updates live.
func update_local_profile() -> void:
	if not is_multiplayer_active():
		return
	var profile: Dictionary = _build_local_profile()
	if multiplayer.is_server():
		players[1] = profile
		_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp, GameConfig.selected_map_id)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_register_player.rpc_id(1, profile)


## Host-only: toggle "Include Biomech AI Bots" and tell every client.
func set_include_bots(enabled: bool) -> void:
	GameConfig.include_bots_in_mp = enabled
	if is_multiplayer_active() and multiplayer.is_server():
		_rpc_sync_roster.rpc(players, enabled, GameConfig.selected_map_id)


## Select the arena map by registry ID; if hosting in multiplayer, sync live to all clients.
func set_selected_map(map_id: String) -> void:
	if not MapRegistryScript.is_valid_map(map_id):
		return
	GameConfig.selected_map_id = map_id
	if is_multiplayer_active() and multiplayer.is_server():
		_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp, GameConfig.selected_map_id)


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
	players[sender_id] = _sanitize_profile(profile, sender_id)
	_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp, GameConfig.selected_map_id)
	_maybe_auto_start_dedicated()


## Server -> Everyone (including the server itself via call_local): authoritative roster + settings.
@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(roster: Dictionary, include_bots: bool, map_id: String = "sector7_ruins") -> void:
	players = roster.duplicate(true)
	GameConfig.include_bots_in_mp = include_bots
	if MapRegistryScript.is_valid_map(map_id):
		GameConfig.selected_map_id = map_id
	else:
		GameConfig.selected_map_id = MapRegistryScript.DEFAULT_MAP_ID
	player_list_changed.emit()


## Server -> Everyone: load the selected arena. call_local makes the host load it too.
@rpc("authority", "call_local", "reliable")
func _rpc_load_arena(scene_path: String = "") -> void:
	GameConfig.kills = 0
	GameConfig.deaths = 0
	var target_scene: String = scene_path if scene_path != "" else MapRegistryScript.get_scene_path(GameConfig.selected_map_id)
	# Deferred so we don't swap scenes in the middle of processing network packets.
	get_tree().call_deferred("change_scene_to_file", target_scene)


# ---------------------------------------------------------------------------
# MultiplayerAPI signal handlers
# ---------------------------------------------------------------------------

func _on_peer_connected(_id: int) -> void:
	# Nothing to do yet: the new client registers itself via _rpc_register_player
	# right after its own connected_to_server signal fires.
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if players.erase(id):
		_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp, GameConfig.selected_map_id)


## Client only: the handshake with the host completed.
func _on_connected_to_server() -> void:
	_rpc_register_player.rpc_id(1, _build_local_profile())
	connection_succeeded.emit()


## Client only: the host never answered (wrong IP/port, firewall, host not running).
func _on_connection_failed() -> void:
	_reset_peer()
	player_list_changed.emit()
	connection_failed.emit("Could not reach the host. Check the IP / port and that the host is running.")


## Client only: the host left or the connection dropped.
func _on_server_disconnected() -> void:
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
		room_client.delete_room(GameConfig.room_server_url, code)
		return
	_room_request = RoomRequest.NONE
	GameConfig.active_room_code = code
	if is_dedicated_server:
		print("[BioMech War] ROOM CODE: %s  (players connect to %s:%d)" % [code, address, port])
	room_code_ready.emit(code)


func _on_room_resolved(code: String, address: String, port: int, host_name: String) -> void:
	if _room_request != RoomRequest.JOINING:
		return  # Stale reply (e.g. the player started hosting meanwhile).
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
		i += 1

	GameConfig.player_name = "DEDICATED SERVER"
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
	print("[BioMech War] Arena map: %s (%s)" % [
		MapRegistryScript.get_display_name(GameConfig.selected_map_id), GameConfig.selected_map_id])
	print("[BioMech War] LAN address: %s:%d" % [get_local_lan_address(), port])
	if register_room:
		print("[BioMech War] Registering room code with %s ..." % GameConfig.room_server_url)
	if _dedicated_start_players > 0:
		print("[BioMech War] Match auto-starts when %d player(s) have joined." % _dedicated_start_players)


## Dedicated server only: start the match once enough players are in the lobby.
func _maybe_auto_start_dedicated() -> void:
	if not is_dedicated_server or _dedicated_start_players <= 0:
		return
	if players.size() < _dedicated_start_players:
		return
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.refuse_new_connections:
		return  # Already started.
	print("[BioMech War] %d player(s) ready - starting match." % players.size())
	start_multiplayer_match()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## Close any existing ENet peer and fall back to offline mode.
func _reset_peer() -> void:
	# Milestone 6: a host leaving takes its room code down with it (fire-and-forget; the
	# server would expire it anyway). Cancel any pending "host with code" request too.
	var was_host: bool = is_multiplayer_active() and multiplayer.is_server()
	if was_host and GameConfig.active_room_code != "":
		room_client.delete_room(GameConfig.room_server_url, GameConfig.active_room_code)
	GameConfig.active_room_code = ""
	if _room_request == RoomRequest.HOSTING:
		_room_request = RoomRequest.NONE

	if is_multiplayer_active():
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()


## Snapshot of this machine's choices from GameConfig.
func _build_local_profile() -> Dictionary:
	return {
		"name": _clean_name(GameConfig.player_name, multiplayer.get_unique_id()),
		"gender": GameConfig.character_gender,
		"skin": GameConfig.character_skin,
		"primary": GameConfig.starting_primary,
	}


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
	return {
		"name": _clean_name(str(profile.get("name", "")), peer_id),
		"gender": gender,
		"skin": skin,
		"primary": primary,
	}


func _clean_name(raw: String, peer_id: int) -> String:
	var cleaned: String = raw.strip_edges().left(MAX_NAME_LENGTH)
	if cleaned.is_empty():
		return "PLAYER %d" % peer_id
	return cleaned
