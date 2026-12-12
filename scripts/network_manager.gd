extends Node
## BioMech War — Network Manager (Autoload: NetworkManager, path /root/NetworkManager).
##
## Milestone 5A: Localhost / LAN "Host-and-Join" using Godot's built-in ENet peer.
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


func _ready() -> void:
	# Start in a clean offline state so is_multiplayer_active() is false for Solo play.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	# These MultiplayerAPI signals drive the whole Host-and-Join flow.
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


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
	# The host is always peer id 1.
	players[1] = _build_local_profile()
	player_list_changed.emit()
	return OK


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


## Host-only: lock the lobby and send every peer into Sector 7 Ruins together.
func start_multiplayer_match() -> void:
	if not is_multiplayer_active() or not multiplayer.is_server():
		return
	# Late joiners would arrive mid-match with no spawn logic yet, so close the doors.
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		enet.refuse_new_connections = true
	# Make sure everyone has the final roster + bot setting before the scene loads.
	_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp)
	_rpc_load_arena.rpc()


## Re-send our profile after the player edits Callsign / Man-Woman / Skin / Primary
## while sitting in the lobby, so every roster updates live.
func update_local_profile() -> void:
	if not is_multiplayer_active():
		return
	var profile: Dictionary = _build_local_profile()
	if multiplayer.is_server():
		players[1] = profile
		_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_rpc_register_player.rpc_id(1, profile)


## Host-only: toggle "Include Biomech AI Bots" and tell every client.
func set_include_bots(enabled: bool) -> void:
	GameConfig.include_bots_in_mp = enabled
	if is_multiplayer_active() and multiplayer.is_server():
		_rpc_sync_roster.rpc(players, enabled)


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
	_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp)


## Server -> Everyone (including the server itself via call_local): authoritative roster.
@rpc("authority", "call_local", "reliable")
func _rpc_sync_roster(roster: Dictionary, include_bots: bool) -> void:
	players = roster.duplicate(true)
	GameConfig.include_bots_in_mp = include_bots
	player_list_changed.emit()


## Server -> Everyone: load the arena. call_local makes the host load it too.
@rpc("authority", "call_local", "reliable")
func _rpc_load_arena() -> void:
	GameConfig.kills = 0
	GameConfig.deaths = 0
	# Deferred so we don't swap scenes in the middle of processing network packets.
	get_tree().call_deferred("change_scene_to_file", ARENA_SCENE)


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
		_rpc_sync_roster.rpc(players, GameConfig.include_bots_in_mp)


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
# Helpers
# ---------------------------------------------------------------------------

## Close any existing ENet peer and fall back to offline mode.
func _reset_peer() -> void:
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
	if primary != "AR-15" and primary != "MP5":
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
