extends Node
## Co-op Wave Survival Director (v0.1.8) for BioMech War.
##
## Drives 10 escalating waves of Biomech units across any arena map:
##   - T-800 ("standard"), T-850 ENFORCER ("enforcer"), and T-900 JUGGERNAUT BOSS ("juggernaut")
##   - Caps simultaneous active bots at MAX_ACTIVE_BOTS (8), feeding from a spawn queue as bots fall
##   - Runs 6.0s resupply intermissions between waves (heals living players, grants +1 squad life)
##   - Host-authoritative in multiplayer: only the host runs the waves and judges kills; clients
##     receive HUD state via MatchManager
##   - v0.2.1: every wave bot the host spawns is replicated to all clients with a reliable,
##     host-only spawn RPC (stable node name / entity id, tier, transform, initial HP & armor).
##     Each client acknowledges the spawn, and the bot only streams movement/state to peers that
##     acknowledged it, so no client ever receives an RPC for a node it does not have yet.
##     Removal is replicated with a reliable despawn RPC.
##   - Uses node-owned Timer children (no get_tree().create_timer lambdas)

const BotScene := preload("res://scenes/biomech_bot.tscn")

const MAX_WAVES: int = 10
const MAX_ACTIVE_BOTS: int = 8
const INTERMISSION_DURATION: float = 6.0
const SPAWN_FEED_INTERVAL: float = 0.85
const START_DELAY: float = 1.5
const INTERMISSION_SYNC_STEP: float = 0.25
const WAVE_HEAL_HP: float = 40.0
const WAVE_HEAL_ARMOR: float = 25.0
const DEFAULT_SQUAD_LIVES: int = 3

var _spawn_points: Array[Vector3] = []
var _patrol_routes: Array = []
var _bot_container: Node3D = null

var _current_wave: int = 0
var _total_in_wave: int = 0
var _enemies_remaining: int = 0
var _spawn_queue: Array[String] = []
var _active_bots: Array[Node3D] = []
var _spawned_in_wave: int = 0
var _next_spawn_idx: int = 0
var _intermission_left: float = 0.0
var _finished: bool = false
var _fallback_squad_lives: int = DEFAULT_SQUAD_LIVES

# Node-owned Timers (freed automatically with this WaveDirector)
var _start_delay_timer: Timer = null
var _spawn_timer: Timer = null
var _intermission_timer: Timer = null
var _intermission_tick_timer: Timer = null


func _ready() -> void:
	_build_timers()
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_signal("match_ended") and not mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.connect(_on_match_ended)


func _exit_tree() -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_signal("match_ended") and mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.disconnect(_on_match_ended)


func _build_timers() -> void:
	_start_delay_timer = Timer.new()
	_start_delay_timer.name = "StartDelayTimer"
	_start_delay_timer.one_shot = true
	_start_delay_timer.wait_time = START_DELAY
	_start_delay_timer.timeout.connect(_on_start_delay_timeout)
	add_child(_start_delay_timer)

	_spawn_timer = Timer.new()
	_spawn_timer.name = "SpawnFeedTimer"
	_spawn_timer.one_shot = false
	_spawn_timer.wait_time = SPAWN_FEED_INTERVAL
	_spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(_spawn_timer)

	_intermission_timer = Timer.new()
	_intermission_timer.name = "IntermissionTimer"
	_intermission_timer.one_shot = true
	_intermission_timer.wait_time = INTERMISSION_DURATION
	_intermission_timer.timeout.connect(_on_intermission_timeout)
	add_child(_intermission_timer)

	_intermission_tick_timer = Timer.new()
	_intermission_tick_timer.name = "IntermissionTickTimer"
	_intermission_tick_timer.one_shot = false
	_intermission_tick_timer.wait_time = INTERMISSION_SYNC_STEP
	_intermission_tick_timer.timeout.connect(_on_intermission_tick)
	add_child(_intermission_tick_timer)


## Configures the arena spawn points, patrol routes, and parent container for wave bots.
## In multiplayer, only the Host runs wave spawning; clients keep the container so they can
## build the bots the host replicates to them, and receive wave HUD state via MatchManager.
func setup(spawn_points: Array[Vector3], patrol_routes: Array, bot_container: Node3D) -> void:
	_spawn_points.clear()
	_spawn_points.assign(spawn_points)
	_patrol_routes = patrol_routes.duplicate(true)
	_bot_container = bot_container

	if _is_multiplayer() and not _is_host():
		return

	if _spawn_points.is_empty():
		_spawn_points.append(Vector3(0.0, 0.5, -12.0))

	if _start_delay_timer == null:
		_build_timers()

	_finished = false
	_current_wave = 0
	_sync_wave_state(0, 0, 0, 0.0)
	_start_delay_timer.start()


func _is_multiplayer() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and bool(nm.call("is_multiplayer_active"))


func _is_host() -> bool:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_host"):
		return bool(nm.call("is_host"))
	return true


func _is_match_active() -> bool:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("is_match_active"):
		return bool(mm.call("is_match_active"))
	return true


func _get_squad_lives() -> int:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null:
		var raw_lives: Variant = mm.get("squad_lives")
		if raw_lives is int:
			return int(raw_lives)
		if mm.has_method("get_squad_lives"):
			return int(mm.call("get_squad_lives"))
	return _fallback_squad_lives


func _sync_wave_state(wave_num: int, remaining: int, total: int, intermission: float) -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("sync_wave_state"):
		mm.call("sync_wave_state", wave_num, remaining, total, intermission, _get_squad_lives())


func _broadcast_banner(title: String, subtitle: String) -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("broadcast_wave_banner"):
		mm.call("broadcast_wave_banner", title, subtitle)


func _record_coop_wave(wave_num: int) -> void:
	if wave_num <= 0:
		return
	var pm: Node = get_node_or_null("/root/ProfileManager")
	if pm != null and pm.has_method("record_coop_wave"):
		pm.call("record_coop_wave", wave_num)


func _on_match_ended(_winner_name: String, _player_won: bool) -> void:
	_finished = true
	if _start_delay_timer != null:
		_start_delay_timer.stop()
	if _spawn_timer != null:
		_spawn_timer.stop()
	if _intermission_timer != null:
		_intermission_timer.stop()
	if _intermission_tick_timer != null:
		_intermission_tick_timer.stop()


func _on_start_delay_timeout() -> void:
	if _finished or not _is_match_active():
		return
	_start_wave(1)


## Returns the ordered spawn queue of bot tiers for the given wave (1..MAX_WAVES).
func _build_wave_roster(wave_num: int) -> Array[String]:
	var roster: Array[String] = []
	var std_count: int = 4
	var enf_count: int = 0
	var jug_count: int = 0

	match wave_num:
		1:
			std_count = 4
		2:
			std_count = 6
		3:
			std_count = 6
			enf_count = 1
		4:
			std_count = 7
			enf_count = 2
		5:
			std_count = 5
			jug_count = 1
		6:
			std_count = 8
			enf_count = 2
		7:
			std_count = 8
			enf_count = 3
		8:
			std_count = 9
			enf_count = 3
		9:
			std_count = 10
			enf_count = 4
		10:
			std_count = 8
			enf_count = 2
			jug_count = 2
		_:
			std_count = 8
			enf_count = 3

	# Interleave standard units first, then Enforcers and Juggernauts so bosses enter with escort.
	for _i: int in range(std_count):
		roster.append("standard")
	for _j: int in range(enf_count):
		roster.append("enforcer")
	for _k: int in range(jug_count):
		roster.append("juggernaut")
	return roster


func _start_wave(wave_num: int) -> void:
	if _finished or not _is_match_active():
		return

	_current_wave = wave_num
	_intermission_left = 0.0
	_spawn_queue = _build_wave_roster(wave_num)
	_total_in_wave = _spawn_queue.size()
	_enemies_remaining = _total_in_wave
	_spawned_in_wave = 0
	_active_bots.clear()

	_sync_wave_state(_current_wave, _enemies_remaining, _total_in_wave, 0.0)
	_record_coop_wave(_current_wave)

	if wave_num == 5:
		_broadcast_banner("BOSS WAVE 5", "T-900 JUGGERNAUT DETECTED")
	elif wave_num == MAX_WAVES:
		_broadcast_banner("FINAL WAVE 10", "SURVIVE THE BIOMECH ASSAULT")
	else:
		_broadcast_banner("WAVE %d / %d" % [wave_num, MAX_WAVES], "%d HOSTILES INBOUND" % _total_in_wave)

	# Spawn an initial batch immediately so action starts right away, then feed remaining via timer.
	var initial_batch: int = mini(3, _spawn_queue.size())
	for _i: int in range(initial_batch):
		_spawn_next_from_queue()

	if not _spawn_queue.is_empty():
		_spawn_timer.start()


func _on_spawn_timer_timeout() -> void:
	if _finished or not _is_match_active():
		_spawn_timer.stop()
		return
	_prune_invalid_bots()
	if _spawn_queue.is_empty():
		_spawn_timer.stop()
		return
	if _active_bots.size() < MAX_ACTIVE_BOTS:
		_spawn_next_from_queue()


func _prune_invalid_bots() -> void:
	var alive_list: Array[Node3D] = []
	for bot: Node3D in _active_bots:
		if is_instance_valid(bot) and bot.is_inside_tree():
			alive_list.append(bot)
	_active_bots = alive_list


func _spawn_next_from_queue() -> void:
	if _spawn_queue.is_empty() or _bot_container == null or not is_instance_valid(_bot_container):
		return
	if _active_bots.size() >= MAX_ACTIVE_BOTS:
		return

	var tier: String = String(_spawn_queue.pop_front())
	_spawned_in_wave += 1

	var spawn_idx: int = _pick_spawn_index()
	var spawn_pos: Vector3 = _spawn_points[spawn_idx]
	var route: Array[Vector3] = _get_patrol_route(spawn_idx)

	var bot_node: Node = BotScene.instantiate()
	var bot: Node3D = bot_node as Node3D
	bot.name = "WaveBot_%d_%d" % [_current_wave, _spawned_in_wave]
	bot.set_multiplayer_authority(1)
	bot.set("team_id", "biomech")
	bot.set("no_respawn", true)
	bot.set("bot_tier", tier)
	bot.set("bot_name", _make_bot_name(tier, _spawned_in_wave))
	bot.position = spawn_pos
	bot.set("patrol_waypoints", route)

	if bot.has_signal("bot_eliminated"):
		bot.connect("bot_eliminated", _on_bot_eliminated)

	var replicate: bool = _is_multiplayer() and _is_host()
	if replicate:
		bot.set("replicated_spawn", true)
		if bot.has_signal("despawning"):
			bot.connect("despawning", _on_wave_bot_despawning)

	_bot_container.add_child(bot)
	_active_bots.append(bot)

	# Replicate after add_child so the tier / difficulty stats computed in _ready() are sent.
	if replicate:
		_rpc_spawn_wave_bot.rpc(
			String(bot.name),
			tier,
			String(bot.get("bot_name")),
			bot.global_position,
			bot.rotation.y,
			route,
			float(bot.get("hp")),
			float(bot.get("armor"))
		)


# ---------------------------------------------------------------------------
# v0.2.1 multiplayer replication (host -> clients)
# ---------------------------------------------------------------------------

## Host -> clients: create one wave bot. "authority" = only the host (peer 1) may send it.
## The node name doubles as the bot's stable entity id on every peer.
@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_wave_bot(
	node_name: String,
	tier: String,
	display_name: String,
	spawn_pos: Vector3,
	yaw: float,
	route: Array,
	initial_hp: float,
	initial_armor: float
) -> void:
	if _is_host():
		return
	if _bot_container == null or not is_instance_valid(_bot_container):
		return
	if not node_name.begins_with("WaveBot_"):
		return
	if _bot_container.get_node_or_null(NodePath(node_name)) == null:
		var bot: Node3D = BotScene.instantiate() as Node3D
		bot.name = node_name
		bot.set_multiplayer_authority(1)
		bot.set("team_id", "biomech")
		bot.set("no_respawn", true)
		bot.set("bot_tier", tier)
		bot.set("bot_name", display_name)
		var typed_route: Array[Vector3] = []
		for pt in route:
			if pt is Vector3:
				typed_route.append(pt as Vector3)
		bot.set("patrol_waypoints", typed_route)
		bot.position = spawn_pos
		bot.rotation.y = yaw
		_bot_container.add_child(bot)
		bot.set("hp", initial_hp)
		bot.set("armor", initial_armor)
	# Tell the host this node now exists here, so it may start streaming its state to us.
	_rpc_ack_wave_bot.rpc_id(1, node_name)


## Client -> host: "WaveBot_x_y exists on my side". Only the host acts on it.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ack_wave_bot(node_name: String) -> void:
	if not _is_host() or _bot_container == null or not is_instance_valid(_bot_container):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var bot: Node = _bot_container.get_node_or_null(NodePath(node_name))
	if bot != null and bot.has_method("add_replica_peer"):
		bot.call("add_replica_peer", sender)


## Host -> clients: remove a wave bot (normally already freed by its own corpse timer).
@rpc("authority", "call_remote", "reliable")
func _rpc_despawn_wave_bot(node_name: String) -> void:
	if _is_host() or _bot_container == null or not is_instance_valid(_bot_container):
		return
	if not node_name.begins_with("WaveBot_"):
		return
	var bot: Node = _bot_container.get_node_or_null(NodePath(node_name))
	if bot != null and not bot.is_queued_for_deletion():
		bot.queue_free()


func _on_wave_bot_despawning(bot: Node3D) -> void:
	if not _is_multiplayer() or not _is_host() or not is_inside_tree():
		return
	_rpc_despawn_wave_bot.rpc(String(bot.name))


func _make_bot_name(tier: String, index_in_wave: int) -> String:
	match tier:
		"juggernaut":
			return "T-900 JUGGERNAUT"
		"enforcer":
			return "T-850 ENFORCER"
		_:
			return "T-800 W%d-%02d" % [_current_wave, index_in_wave]


## Picks a spawn point that balances rotation and distance from living players
## so reinforcements never materialize directly on top of an operator.
func _pick_spawn_index() -> int:
	var count: int = _spawn_points.size()
	if count <= 1:
		return 0

	var player_positions: Array[Vector3] = []
	var tree: SceneTree = get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("player"):
			if node is Node3D and is_instance_valid(node):
				if node.has_method("is_dead") and bool(node.call("is_dead")):
					continue
				player_positions.append((node as Node3D).global_position)

	if player_positions.is_empty():
		var idx: int = _next_spawn_idx % count
		_next_spawn_idx += 1
		return idx

	# Rotate starting index each spawn so bots spread out across all arena lanes
	# while rejecting any spawn within 10m of a living player if a safer one exists.
	var start_idx: int = _next_spawn_idx % count
	_next_spawn_idx += 1
	var best_idx: int = start_idx
	var best_min_dist: float = -1.0

	for offset: int in range(count):
		var candidate_idx: int = (start_idx + offset) % count
		var sp: Vector3 = _spawn_points[candidate_idx]
		var nearest_player: float = INF
		for p_pos: Vector3 in player_positions:
			nearest_player = minf(nearest_player, sp.distance_to(p_pos))
		if nearest_player >= 12.0:
			return candidate_idx
		if nearest_player > best_min_dist:
			best_min_dist = nearest_player
			best_idx = candidate_idx

	return best_idx


func _get_patrol_route(spawn_idx: int) -> Array[Vector3]:
	var route: Array[Vector3] = []
	if spawn_idx >= 0 and spawn_idx < _patrol_routes.size():
		var raw_route: Variant = _patrol_routes[spawn_idx]
		if raw_route is Array:
			for pt in raw_route:
				if pt is Vector3:
					route.append(pt as Vector3)
	return route


func _on_bot_eliminated(bot: Node3D) -> void:
	if _finished:
		return
	if not _active_bots.has(bot):
		return
	_active_bots.erase(bot)

	_enemies_remaining = maxi(0, _enemies_remaining - 1)
	_sync_wave_state(_current_wave, _enemies_remaining, _total_in_wave, 0.0)
	_record_coop_wave(_current_wave)

	# Immediately feed the next bot if the queue still has units waiting.
	if not _spawn_queue.is_empty() and _active_bots.size() < MAX_ACTIVE_BOTS:
		_spawn_next_from_queue()

	if _enemies_remaining <= 0 and _spawn_queue.is_empty():
		_on_wave_cleared()


func _on_wave_cleared() -> void:
	if _finished or not _is_match_active():
		return

	_spawn_timer.stop()

	if _current_wave >= MAX_WAVES:
		_finished = true
		_sync_wave_state(MAX_WAVES, 0, _total_in_wave, 0.0)
		_record_coop_wave(MAX_WAVES)
		_broadcast_banner("RESISTANCE SURVIVED", "ALL 10 BIOMECH WAVES REPELLED")
		var mm: Node = get_node_or_null("/root/MatchManager")
		if mm != null and mm.has_method("end_coop_match"):
			mm.call("end_coop_match", true, MAX_WAVES)
		return

	# Resupply living players and grant +1 Squad Life between waves.
	_heal_living_players()
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("add_squad_life"):
		mm.call("add_squad_life", 1)
	else:
		_fallback_squad_lives += 1

	_intermission_left = INTERMISSION_DURATION
	_broadcast_banner(
		"WAVE %d CLEARED — RESUPPLYING" % _current_wave,
		"+40 HP  |  +25 ARMOR  |  +1 SQUAD LIFE"
	)
	_sync_wave_state(_current_wave, 0, _total_in_wave, _intermission_left)
	_intermission_timer.start()
	_intermission_tick_timer.start()


func _heal_living_players() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("player"):
		if not is_instance_valid(node):
			continue
		if node.has_method("is_dead") and bool(node.call("is_dead")):
			continue
		if node.has_method("heal_between_waves"):
			node.call("heal_between_waves", WAVE_HEAL_HP, WAVE_HEAL_ARMOR)


func _on_intermission_tick() -> void:
	if _finished or not _is_match_active():
		_intermission_tick_timer.stop()
		return
	_intermission_left = maxf(0.0, _intermission_timer.time_left)
	_sync_wave_state(_current_wave, 0, _total_in_wave, _intermission_left)


func _on_intermission_timeout() -> void:
	_intermission_tick_timer.stop()
	if _finished or not _is_match_active():
		return
	_intermission_left = 0.0
	_start_wave(_current_wave + 1)
