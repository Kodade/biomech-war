class_name ArenaSession
extends Node
## Shared Arena Session component for BioMech War arena maps.
##
## Centralizes the gameplay & networking contract shared across all four arenas
## (Sector 7 Ruins, Bio-Vault, Deadlock Bridge, Foundry 09):
## - Atmospheric quality preset lookup from GameConfig ("low" / "medium" / "high")
## - MatchManager.start_match() bootstrap BEFORE spawning bots & players
## - Deterministic pickup spawning ("Pickup_0" .. "Pickup_N")
## - Bot spawning (Co-op WaveDirector, multiplayer include_bots_in_mp gate, TDM balancing)
## - Solo & multiplayer deterministic player spawning ("Player_<peer_id>")
## - Multiplayer peer_disconnected / server_disconnected signal lifecycle
## - Safe spawn-point copying & out-of-bounds fall rescue
##
## All spawned pickups, bots, WaveDirector, and players are attached directly to
## the arena root node so deterministic node paths remain identical for RPCs.

const PlayerScene := preload("res://scenes/player.tscn")
const BotScene := preload("res://scenes/biomech_bot.tscn")
const PickupScript := preload("res://scripts/pickup.gd")
const WaveDirectorScript := preload("res://scripts/wave_director.gd")
const MapRegistryScript := preload("res://scripts/map_registry.gd")

const DEFAULT_ATMOSPHERE_QUALITY: String = "medium"
const TDM_RESISTANCE_NAMES: Array[String] = ["RES-01", "RES-02", "RES-03", "RES-04", "RES-05"]
const TDM_BIOMECH_NAMES: Array[String] = [
	"T-800 ALPHA",
	"T-800 BRAVO",
	"T-800 CHARLIE",
	"T-800 DELTA",
	"T-800 ECHO",
]

var _arena: Node3D = null
var _player_spawn_points: Array[Vector3] = []
var _acoustics_map_id: String = ""


## Creates, configures, and attaches an ArenaSession child node to `arena`.
static func attach(arena: Node3D, player_spawn_points: Array[Vector3]) -> ArenaSession:
	var session := ArenaSession.new()
	session.name = "ArenaSession"
	session.configure(arena, player_spawn_points)
	arena.add_child(session)
	return session


## Returns a defensive copy of a spawn-point array so callers cannot mutate the map's list.
static func copy_spawn_points(points: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.assign(points)
	return out


## Normalizes an atmospheric quality string to "low", "medium", or "high".
static func normalize_atmosphere_quality(value: String) -> String:
	var q: String = value.strip_edges().to_lower()
	if q == "low" or q == "medium" or q == "high":
		return q
	return DEFAULT_ATMOSPHERE_QUALITY


## Configures the owning arena node and its safe player spawn points.
func configure(arena: Node3D, player_spawn_points: Array[Vector3]) -> void:
	_arena = arena
	_player_spawn_points = copy_spawn_points(player_spawn_points)


## Listen for disconnects immediately. Solo starts now, multiplayer waits for
## every admitted peer (including the server) to finish building the arena.
func start_session(pickup_defs: Array, bot_spawns: Array) -> void:
	# Validate before the match clock, scoring, HUD and spawns read the rules.
	GameConfig.validate_solo_session(_arena.scene_file_path)
	if GameConfig.game_mode == GameConfig.MODE_SIGNAL and get_map_id() != "deadlock_bridge":
		GameConfig.game_mode = GameConfig.MODE_FFA
	connect_network_signals()
	if is_multiplayer():
		# Only the host releases this barrier. A timeout returns us to the lobby.
		NetworkManager.match_state_changed.connect(_on_load_finished.bind(pickup_defs, bot_spawns), CONNECT_ONE_SHOT)
		_arena.ready.connect(_report_ready, CONNECT_ONE_SHOT)
		return
	_begin_match(pickup_defs, bot_spawns)


## Player cameras only exist after the host starts the round. Draw the arena
## once from a spawn point first, so cold shader compilation precedes readiness.
func _report_ready() -> void:
	if Deployment.visible and not _player_spawn_points.is_empty():
		var camera := Camera3D.new()
		add_child(camera)
		camera.global_position = _player_spawn_points[0] + Vector3.UP * 1.6
		camera.make_current()
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		camera.free()
		Deployment.waiting_for_players()
	NetworkManager.arena_loaded()


func _on_load_finished(state: int, pickup_defs: Array, bot_spawns: Array) -> void:
	if state == NetworkManager.MatchState.PLAYING:
		_begin_match(pickup_defs, bot_spawns)


func _begin_match(pickup_defs: Array, bot_spawns: Array) -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("start_match"):
		mm.start_match()

	if GameConfig.is_practice():
		spawn_players()
		if GameConfig.route_code != "":
			var run := preload("res://scripts/local_challenge.gd").new()
			run.name = "LocalChallenge"
			_arena.add_child(run)
			run.start(_arena.get_node("Player"), pickup_defs, GameConfig.route_code)
		else:
			var practice := preload("res://scripts/sector7_practice.gd").new()
			practice.name = "Sector7Practice"
			_arena.add_child(practice)
			practice.start(self, _arena.get_node("Player"), pickup_defs)
	else:
		spawn_pickups(pickup_defs)
		spawn_bots(bot_spawns)
		spawn_players()
		if GameConfig.is_signal_theft():
			var objective := preload("res://scripts/signal_theft/controller.gd").new()
			objective.name = "SignalTheft"
			_arena.add_child(objective)
	apply_arena_acoustics()
	Deployment.finish()


func _exit_tree() -> void:
	disconnect_network_signals()
	# Returning to the menu (or switching arenas) frees the arena: fade its ambience
	# out. Only this arena's bed is stopped, so a freshly loaded arena keeps its own.
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("stop_arena_ambience") and _acoustics_map_id != "":
		am.call("stop_arena_ambience", _acoustics_map_id)


## v0.4.0: tunes the World reverb and starts this arena's ambient loop.
func apply_arena_acoustics() -> void:
	_acoustics_map_id = get_map_id()
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("set_arena_acoustics"):
		am.call("set_arena_acoustics", _acoustics_map_id)


## Map id of the owning arena: its scene file name (e.g. "bio_vault"), falling back
## to GameConfig.selected_map_id, then Sector 7.
func get_map_id() -> String:
	if _arena != null and _arena.scene_file_path != "":
		var from_scene: String = _arena.scene_file_path.get_file().get_basename()
		# Switchyard has its own mix but stays outside the classic map registry.
		if _arena.scene_file_path == GameConfig.SWITCHYARD_PATH or MapRegistryScript.is_valid_map(from_scene):
			return from_scene
	var cfg: Node = get_node_or_null("/root/GameConfig")
	if cfg != null:
		var selected: Variant = cfg.get("selected_map_id")
		if selected is String and MapRegistryScript.is_valid_map(String(selected)):
			return String(selected)
	return MapRegistryScript.DEFAULT_MAP_ID


## Reads the atmospheric quality preset ("low", "medium", "high") from GameConfig,
## defaulting safely to "medium" if not configured.
func get_atmosphere_quality() -> String:
	var cfg: Node = get_node_or_null("/root/GameConfig")
	if cfg != null:
		if cfg.has_method("get_atmosphere_quality"):
			var raw_q: Variant = cfg.call("get_atmosphere_quality")
			if raw_q is String and String(raw_q).strip_edges() != "":
				return normalize_atmosphere_quality(String(raw_q))
		for prop_name: String in ["atmosphere_quality", "atmospheric_quality", "graphics_quality"]:
			var raw_val: Variant = cfg.get(prop_name)
			if raw_val is String and String(raw_val).strip_edges() != "":
				return normalize_atmosphere_quality(String(raw_val))
	return DEFAULT_ATMOSPHERE_QUALITY


## Returns a defensive copy of the arena's player spawn points.
func get_player_spawn_points() -> Array[Vector3]:
	return copy_spawn_points(_player_spawn_points)


## Returns the nearest spawn point in horizontal (XZ) distance from `from`.
func nearest_spawn_point(from: Vector3) -> Vector3:
	if _player_spawn_points.is_empty():
		return Vector3.ZERO
	var best: Vector3 = _player_spawn_points[0]
	var best_dist: float = INF
	for p: Vector3 in _player_spawn_points:
		var d: float = Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_dist:
			best_dist = d
			best = p
	return best


## Safety net: teleports any authoritative CharacterBody3D that falls below
## `fall_rescue_y` back onto the nearest safe spawn point.
func rescue_fallen_bodies(fall_rescue_y: float) -> void:
	if _arena == null or _player_spawn_points.is_empty():
		return
	var mp: bool = is_multiplayer()
	for child in _arena.get_children():
		if not (child is CharacterBody3D):
			continue
		var body: CharacterBody3D = child as CharacterBody3D
		if body.global_position.y > fall_rescue_y:
			continue
		if mp and not body.is_multiplayer_authority():
			continue
		body.global_position = nearest_spawn_point(body.global_position)
		body.velocity = Vector3.ZERO


# =========================================================================
#  NETWORKING & MODE HELPERS
# =========================================================================

func is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func is_tdm() -> bool:
	return GameConfig.has_method("is_tdm") and bool(GameConfig.call("is_tdm"))


func is_coop() -> bool:
	return GameConfig.has_method("is_coop") and bool(GameConfig.call("is_coop"))


func get_local_player_team() -> String:
	var raw_team: Variant = GameConfig.get("player_team")
	if raw_team is String and String(raw_team) != "":
		return String(raw_team)
	return "resistance"


func connect_network_signals() -> void:
	if not is_multiplayer():
		return
	if multiplayer != null and not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("server_disconnected"):
		if not nm.is_connected("server_disconnected", _on_server_disconnected):
			nm.connect("server_disconnected", _on_server_disconnected)


func disconnect_network_signals() -> void:
	if multiplayer != null and multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("server_disconnected"):
		if nm.is_connected("server_disconnected", _on_server_disconnected):
			nm.disconnect("server_disconnected", _on_server_disconnected)


func _on_peer_disconnected(id: int) -> void:
	if _arena == null:
		return
	var remote_player := _arena.get_node_or_null("Player_%d" % id)
	if remote_player != null:
		remote_player.queue_free()


func _on_server_disconnected() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		tree.change_scene_to_file("res://scenes/main.tscn")


# =========================================================================
#  PICKUPS, BOTS & PLAYERS (deterministic names on arena root)
# =========================================================================

## Spawns deterministic pickups ("Pickup_0" .. "Pickup_N") from [Vector3, PickupType] pairs.
func spawn_pickups(pickup_defs: Array) -> void:
	if _arena == null:
		return
	for idx: int in range(pickup_defs.size()):
		var entry: Array = pickup_defs[idx]
		add_pickup(entry[0] as Vector3, int(entry[1]), idx)


func add_pickup(pos: Vector3, p_type: int, idx: int) -> Area3D:
	var p := Area3D.new()
	p.name = "Pickup_%d" % idx
	p.set_script(PickupScript)
	p.pickup_type = p_type
	p.position = pos
	p.add_to_group("pickup")
	_arena.add_child(p)
	return p


## Mirrored starts beside the unobstructed outer lane. Bots and players share slots.
var _signal_slots := {"resistance": 0, "biomech": 0}


func _signal_spawn(team: String) -> Vector3:
	var slot: int = _signal_slots[team]
	_signal_slots[team] += 1
	var side := 1 if team == "resistance" else -1
	return Vector3(-6.55 + (slot % 3 - 1) * 1.25, 0.5, side * (24 + 1.5 * floori(slot / 3.0)))


func spawn_bots(bot_spawns: Array) -> void:
	if _arena == null:
		return

	# Co-op Wave Survival: skip static bots and launch the 10-wave WaveDirector.
	if is_coop():
		var bot_spawn_points: Array[Vector3] = []
		var patrol_routes: Array = []
		for raw_info in bot_spawns:
			var info_arr: Array = raw_info as Array
			bot_spawn_points.append(info_arr[1] as Vector3)
			patrol_routes.append(info_arr[2])
		var director: Node = WaveDirectorScript.new()
		director.name = "WaveDirector"
		_arena.add_child(director)
		director.call("setup", bot_spawn_points, patrol_routes, _arena)
		return

	# All peers take the same prefix so bot IDs and patrol routes agree.
	var count := mini(GameConfig.competitive_bot_count(), bot_spawns.size())
	var tdm_active: bool = is_tdm()
	var tdm_assignments: Array[Dictionary] = []
	if tdm_active:
		tdm_assignments = build_tdm_bot_assignments(count)

	for idx: int in range(count):
		var info: Array = bot_spawns[idx]
		var bot := BotScene.instantiate()
		# Deterministic node name & host authority so RPCs match across host and clients.
		bot.name = "Bot_%d" % idx
		bot.set_multiplayer_authority(1)
		if tdm_active and idx < tdm_assignments.size():
			var assign_entry: Dictionary = tdm_assignments[idx]
			bot.team_id = String(assign_entry.get("team", "biomech"))
			bot.bot_name = String(assign_entry.get("name", String(info[0])))
		else:
			bot.team_id = ""
			bot.bot_name = String(info[0])
		bot.position = _signal_spawn(bot.team_id) if GameConfig.is_signal_theft() else info[1] as Vector3
		var waypoints: Array[Vector3] = []
		waypoints.assign(info[2])
		bot.patrol_waypoints = waypoints
		_arena.add_child(bot)


## Builds balanced Resistance / Biomech team & callsign assignments for TDM bots.
func build_tdm_bot_assignments(total_bots: int) -> Array[Dictionary]:
	var res_humans: int = 0
	var bio_humans: int = 0
	var prefer_enemy_team: String = "biomech"
	if is_multiplayer():
		var nm: Node = get_node_or_null("/root/NetworkManager")
		if nm != null:
			var players_dict: Dictionary = nm.players
			var peer_ids: Array[int] = []
			for raw_id in players_dict.keys():
				peer_ids.append(int(raw_id))
			peer_ids.sort()
			for i: int in range(peer_ids.size()):
				var pid: int = peer_ids[i]
				var p_team: String = "resistance" if i % 2 == 0 else "biomech"
				if nm.has_method("get_player_team"):
					var raw_t: Variant = nm.call("get_player_team", pid)
					if raw_t is String and String(raw_t) != "":
						p_team = String(raw_t)
				if p_team == "biomech":
					bio_humans += 1
				else:
					res_humans += 1
	else:
		var local_team: String = get_local_player_team()
		if local_team == "biomech":
			bio_humans = 1
			prefer_enemy_team = "resistance"
		else:
			res_humans = 1
			prefer_enemy_team = "biomech"

	var res_total: int = res_humans
	var bio_total: int = bio_humans
	var res_idx: int = 0
	var bio_idx: int = 0
	var assignments: Array[Dictionary] = []

	for _i: int in range(total_bots):
		var chosen_team: String
		if res_total < bio_total:
			chosen_team = "resistance"
		elif bio_total < res_total:
			chosen_team = "biomech"
		else:
			chosen_team = prefer_enemy_team

		var chosen_name: String
		if chosen_team == "resistance":
			chosen_name = TDM_RESISTANCE_NAMES[res_idx % TDM_RESISTANCE_NAMES.size()]
			res_idx += 1
			res_total += 1
		else:
			chosen_name = TDM_BIOMECH_NAMES[bio_idx % TDM_BIOMECH_NAMES.size()]
			bio_idx += 1
			bio_total += 1
		assignments.append({"team": chosen_team, "name": chosen_name})

	return assignments


## Spawns either the solo local player at spawn point 0 or one deterministic
## PlayerScene ("Player_<peer_id>") per connected multiplayer peer.
func spawn_players() -> void:
	if _arena == null or _player_spawn_points.is_empty():
		return
	var tdm_active: bool = is_tdm()
	var coop_active: bool = is_coop()
	if not is_multiplayer():
		var player := PlayerScene.instantiate()
		player.team_id = "resistance" if coop_active else (get_local_player_team() if tdm_active else "")
		player.position = _player_spawn_points[0]
		if GameConfig.is_signal_theft():
			player.position = _signal_spawn(player.team_id)
			player.rotation.y = PI if player.position.z < 0 else 0.0
		_arena.add_child(player)
		return

	# Multiplayer mode: deterministically spawn one PlayerScene per connected peer.
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return

	var players_dict: Dictionary = nm.players
	var peer_ids: Array[int] = []
	for raw_id in players_dict.keys():
		peer_ids.append(int(raw_id))
	peer_ids.sort()

	var yard_slots := {"resistance": 0, "biomech": 2}
	for idx: int in range(peer_ids.size()):
		var pid: int = peer_ids[idx]
		var info: Dictionary = players_dict[pid] if players_dict.has(pid) else {}
		var player := PlayerScene.instantiate()
		player.name = "Player_%d" % pid
		player.peer_id = pid
		if nm.has_method("get_player_display_name"):
			player.display_name = String(nm.get_player_display_name(pid))
		else:
			player.display_name = String(info.get("name", "Player %d" % pid))
		player.remote_gender = String(info.get("gender", "Man"))
		player.remote_skin = String(info.get("skin", "Human Resistance"))
		if coop_active:
			player.team_id = "resistance"
		elif tdm_active:
			var p_team: String = "resistance" if idx % 2 == 0 else "biomech"
			if nm.has_method("get_player_team"):
				var raw_t: Variant = nm.call("get_player_team", pid)
				if raw_t is String and String(raw_t) != "":
					p_team = String(raw_t)
			player.team_id = p_team
		else:
			player.team_id = ""
		player.set_multiplayer_authority(pid)
		player.position = _signal_spawn(player.team_id) if GameConfig.is_signal_theft() else _player_spawn_points[idx % _player_spawn_points.size()]
		if GameConfig.private_yard:
			# Each end has two lanes. Duellists take the first lane at opposite ends.
			var slot: int = yard_slots[player.team_id] if tdm_active else idx * 2
			if tdm_active:
				yard_slots[player.team_id] += 1
			player.position = _player_spawn_points[slot]
		_arena.add_child(player)
