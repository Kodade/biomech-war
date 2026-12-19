extends Node
## Co-op Wave Survival Director (v0.1.8) for BioMech War.
##
## Drives up to 10 escalating waves of Biomech units across any arena map:
##   - T-800 ("standard"), T-850 ENFORCER ("enforcer"), and T-900 JUGGERNAUT BOSS ("juggernaut")
##   - Caps simultaneous active bots at MAX_ACTIVE_BOTS (8), feeding from a spawn queue as bots fall
##   - Runs 5-9s resupply intermissions between waves (heals living players, grants +1 squad life)
##   - Host-authoritative in multiplayer: only the host runs the waves and judges kills; clients
##     receive HUD state via MatchManager
##   - v0.2.1: every wave bot the host spawns is replicated to all clients with a reliable,
##     host-only spawn RPC (stable node name / entity id, tier, transform, initial HP & armor).
##     Each client acknowledges the spawn, and the bot only streams movement/state to peers that
##     acknowledged it, so no client ever receives an RPC for a node it does not have yet.
##     Removal is replicated with a reliable despawn RPC.
##   - Uses node-owned Timer children (no get_tree().create_timer lambdas)
##   - v0.2.2 pacing (Design #8): a hand-authored WAVE_PLAN introduces each enemy tier on
##     its own wave, alternates high-pressure waves with breather waves (spawn feed speed,
##     opening batch, simultaneous cap and intermission length all follow the wave's pace),
##     and exposes the NEXT wave's composition during intermission through the
##     upcoming_wave_preview signal, get_upcoming_wave_summary(), and a preview banner.
##     Juggernaut bosses get an entry warning banner and an OVERCLOCKED phase banner.

## v0.2.2: emitted (host) when an intermission starts, describing the wave that follows.
## summary = get_wave_summary(next_wave). The HUD can also call get_wave_summary() itself on
## clients with the synced wave number, since the plan is a constant.
signal upcoming_wave_preview(wave_num: int, summary: Dictionary)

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
## Seconds into an intermission when the "INCOMING" preview banner is broadcast.
const PREVIEW_BANNER_DELAY: float = 2.0

## Pace profiles: how hard a wave pushes. Breathers feed slowly with a low cap so the squad
## can regroup; pressure and boss waves flood in fast. Intermission = rest AFTER the wave.
const PACE_PROFILES: Dictionary = {
	"intro":    {"feed": 1.0,  "batch": 2, "cap": 5, "intermission": 6.0},
	"pressure": {"feed": 0.6,  "batch": 4, "cap": 8, "intermission": 8.0},
	"breather": {"feed": 1.45, "batch": 2, "cap": 4, "intermission": 5.0},
	"boss":     {"feed": 0.9,  "batch": 3, "cap": 6, "intermission": 9.0},
}

## Hand-authored 10-wave plan. "new" names the tier this wave introduces (shown in the
## preview and the wave banner). Pressure and breather waves alternate after each intro.
const WAVE_PLAN: Array[Dictionary] = [
	{"standard": 4, "enforcer": 0, "juggernaut": 0, "pace": "intro",    "new": "standard",   "title": "FIRST CONTACT"},
	{"standard": 7, "enforcer": 0, "juggernaut": 0, "pace": "pressure", "new": "",           "title": "SWARM"},
	{"standard": 3, "enforcer": 1, "juggernaut": 0, "pace": "intro",    "new": "enforcer",   "title": "ENFORCER SIGHTED"},
	{"standard": 7, "enforcer": 2, "juggernaut": 0, "pace": "pressure", "new": "",           "title": "HEAVY PUSH"},
	{"standard": 3, "enforcer": 0, "juggernaut": 1, "pace": "boss",     "new": "juggernaut", "title": "BOSS: T-900 JUGGERNAUT"},
	{"standard": 4, "enforcer": 1, "juggernaut": 0, "pace": "breather", "new": "",           "title": "REGROUP"},
	{"standard": 8, "enforcer": 3, "juggernaut": 0, "pace": "pressure", "new": "",           "title": "ONSLAUGHT"},
	{"standard": 4, "enforcer": 2, "juggernaut": 0, "pace": "breather", "new": "",           "title": "LULL"},
	{"standard": 9, "enforcer": 4, "juggernaut": 0, "pace": "pressure", "new": "",           "title": "BREAKING POINT"},
	{"standard": 6, "enforcer": 2, "juggernaut": 2, "pace": "boss",     "new": "",           "title": "FINAL STAND"},
]

const TIER_LABELS: Dictionary = {
	"standard": "T-800",
	"splicer": "SPLICER",
	"enforcer": "T-850 ENFORCER",
	"juggernaut": "T-900 JUGGERNAUT",
}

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
var _active_cap: int = MAX_ACTIVE_BOTS
var _preview_sent: bool = false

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


## Plan entry for a wave (1..MAX_WAVES); waves past the plan reuse the last pressure wave.
static func get_wave_plan(wave_num: int) -> Dictionary:
	if wave_num >= 1 and wave_num <= WAVE_PLAN.size():
		return WAVE_PLAN[wave_num - 1]
	return {"standard": 8, "enforcer": 3, "juggernaut": 0, "pace": "pressure", "new": "", "title": "OVERRUN"}


static func get_pace_profile(pace: String) -> Dictionary:
	return PACE_PROFILES.get(pace, PACE_PROFILES["pressure"])


## Human/HUD-friendly composition summary for any wave. Safe to call on clients.
## {
##   "wave": int, "title": String, "pace": "intro"|"pressure"|"breather"|"boss",
##   "counts": {"standard": int, "enforcer": int, "juggernaut": int}, "total": int,
##   "new_tier": String ("" if none), "is_boss": bool, "is_final": bool,
##   "text": "6x T-800  ·  2x T-850 ENFORCER  ·  2x T-900 JUGGERNAUT"
## }
static func get_wave_summary(wave_num: int) -> Dictionary:
	var plan: Dictionary = get_wave_plan(wave_num)
	var counts: Dictionary = {
		"standard": int(plan.get("standard", 0)),
		"enforcer": int(plan.get("enforcer", 0)),
		"juggernaut": int(plan.get("juggernaut", 0)),
	}
	var parts: PackedStringArray = []
	for tier: String in ["standard", "enforcer", "juggernaut"]:
		var n: int = int(counts[tier])
		if n > 0:
			var label: String = "%dx %s" % [n, TIER_LABELS[tier]]
			if String(plan.get("new", "")) == tier:
				label += " (NEW)"
			parts.append(label)
	return {
		"wave": wave_num,
		"title": String(plan.get("title", "")),
		"pace": String(plan.get("pace", "pressure")),
		"counts": counts,
		"total": int(counts["standard"]) + int(counts["enforcer"]) + int(counts["juggernaut"]),
		"new_tier": String(plan.get("new", "")),
		"is_boss": int(counts["juggernaut"]) > 0,
		"is_final": wave_num >= GameConfig.wave_limit(),
		"text": "  ·  ".join(parts),
	}


## Summary of the wave that comes next (empty once the final wave has started).
func get_upcoming_wave_summary() -> Dictionary:
	if _current_wave >= GameConfig.wave_limit():
		return {}
	return _session_summary(_current_wave + 1)


func _session_summary(wave_num: int) -> Dictionary:
	var info := get_wave_summary(wave_num)
	if wave_num == 4 and GameConfig.support_enabled(GameConfig.SupportTrial.SPLICER):
		info.counts.standard -= 1
		info.counts.splicer = 1
		info.new_tier = "splicer"
		info.title = "SPLICER"
		info.text = "6x T-800  ·  2x ENFORCER  ·  1x SPLICER"
	return info


## Returns the ordered spawn queue of bot tiers for the given wave (1..MAX_WAVES).
## Heavies are spread through the queue (never all at the end) and a boss always walks in
## behind a small escort, so new tiers are introduced readably instead of dog-piled.
func _build_wave_roster(wave_num: int) -> Array[String]:
	var plan: Dictionary = get_wave_plan(wave_num)
	var std_count: int = int(plan.get("standard", 0))
	var enf_count: int = int(plan.get("enforcer", 0))
	var jug_count: int = int(plan.get("juggernaut", 0))

	var roster: Array[String] = []
	for _i: int in range(std_count):
		roster.append("standard")
	# Enforcers: evenly interleaved, starting after the first standard units.
	for j: int in range(enf_count):
		var slot: int = mini(roster.size(), int(float(j + 1) * float(std_count) / float(enf_count + 1)) + j)
		roster.insert(maxi(1, slot), "enforcer")
	# Juggernauts: the first after a 2-unit escort, any second one at the back half.
	for k: int in range(jug_count):
		var jslot: int = mini(2, roster.size()) if k == 0 else int(roster.size() / 2.0) + k
		roster.insert(mini(jslot, roster.size()), "juggernaut")
	if wave_num == 4 and GameConfig.support_enabled(GameConfig.SupportTrial.SPLICER):
		roster[1] = "splicer"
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

	# Pace: breathers trickle in under a low cap, pressure / boss waves flood in.
	var summary: Dictionary = _session_summary(wave_num)
	var pace: Dictionary = get_pace_profile(String(summary["pace"]))
	_active_cap = clampi(int(pace.get("cap", MAX_ACTIVE_BOTS)), 1, MAX_ACTIVE_BOTS)
	_spawn_timer.wait_time = float(pace.get("feed", SPAWN_FEED_INTERVAL))

	_sync_wave_state(_current_wave, _enemies_remaining, _total_in_wave, 0.0)
	_record_coop_wave(_current_wave)

	var title: String = String(summary["title"])
	if summary["is_final"]:
		_broadcast_banner("FINAL WAVE %d — %s" % [wave_num, title], String(summary["text"]))
	elif bool(summary["is_boss"]):
		_broadcast_banner("BOSS WAVE %d — %s" % [wave_num, title], String(summary["text"]))
	elif summary.new_tier == "splicer":
		_broadcast_banner("WAVE 4 — SPLICER", "Shoot either end of the green cable to stop repairs")
	elif String(summary["new_tier"]) != "":
		_broadcast_banner("WAVE %d / %d — %s" % [wave_num, GameConfig.wave_limit(), title],
			"NEW THREAT: %s  |  %d HOSTILES" % [TIER_LABELS.get(summary["new_tier"], "?"), _total_in_wave])
	else:
		var pace_tag: String = "BREATHER" if summary["pace"] == "breather" else "HIGH PRESSURE"
		_broadcast_banner("WAVE %d / %d — %s" % [wave_num, GameConfig.wave_limit(), title],
			"%s  |  %d HOSTILES INBOUND" % [pace_tag, _total_in_wave])

	# Spawn an initial batch immediately so action starts right away, then feed remaining via timer.
	var initial_batch: int = mini(int(pace.get("batch", 3)), _spawn_queue.size())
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
	if _active_bots.size() < _active_cap:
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
	if _active_bots.size() >= _active_cap:
		return

	var spawn_idx: int = _pick_spawn_index()
	if spawn_idx < 0:
		return  # All lanes still occupied. The spawn timer retries this unit.
	var tier: String = String(_spawn_queue.pop_front())
	_spawned_in_wave += 1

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
	if bot.has_signal("phase_shifted"):
		bot.connect("phase_shifted", _on_bot_phase_shifted)

	var replicate: bool = _is_multiplayer() and _is_host()
	if replicate:
		bot.set("replicated_spawn", true)
		if bot.has_signal("despawning"):
			bot.connect("despawning", _on_wave_bot_despawning)

	_bot_container.add_child(bot)
	_active_bots.append(bot)

	# Boss entry warning (the bot itself plays its crouch-and-rise telegraph on every peer).
	if tier == "juggernaut":
		_broadcast_banner("⚠ T-900 JUGGERNAUT ENTERING", "BOSS INBOUND — FOCUS FIRE, IT OVERCLOCKS BELOW 50%")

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


func _on_bot_phase_shifted(_bot: Node3D, phase: String) -> void:
	if _finished or phase != "overclocked":
		return
	_broadcast_banner("T-900 OVERCLOCKED", "BOSS ENRAGED — FASTER BURSTS, TAKE COVER")


func _make_bot_name(tier: String, index_in_wave: int) -> String:
	if tier == "splicer":
		return "SPLICER"
	match tier:
		"juggernaut":
			return "T-900 JUGGERNAUT"
		"enforcer":
			return "T-850 ENFORCER"
		_:
			return "T-800 W%d-%02d" % [_current_wave, index_in_wave]


## Prefer open ground behind cover. Rotate equivalent safe lanes and fall back
## to a distant free point when every lane is exposed.
func _pick_spawn_index() -> int:
	var count := _spawn_points.size()
	var players: Array[Vector3] = []
	var exclude: Array[RID] = []
	for group in ["player", "biomech_bot"]:
		for actor in get_tree().get_nodes_in_group(group):
			if actor is CollisionObject3D:
				exclude.append(actor.get_rid())
			if group == "player" and actor is Node3D and not (actor.has_method("is_dead") and actor.is_dead()):
				players.append(actor.global_position)

	var space := get_viewport().find_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.8
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = capsule
	probe.collision_mask = 1
	var best := -1
	var best_score := -INF
	for offset in count:
		var idx := (_next_spawn_idx + offset) % count
		var point := _spawn_points[idx]
		# A batch can spawn in one physics frame. Newly added bodies aren't in
		# the space query yet, so check their positions before ranking cover.
		var reserved := false
		for bot in _active_bots:
			if is_instance_valid(bot) and bot.global_position.distance_squared_to(point) < 2.25:
				reserved = true
				break
		if reserved:
			continue
		probe.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP)
		var occupied := not space.intersect_shape(probe, 1).is_empty()
		var nearest := INF
		var exposed := false
		for player in players:
			nearest = minf(nearest, point.distance_to(player))
			var ray := PhysicsRayQueryParameters3D.create(player + Vector3.UP * 1.6, point + Vector3.UP * 1.4, 1, exclude)
			if space.intersect_ray(ray).is_empty():
				exposed = true
		# Distance breaks ties up to the original 12 m safe distance.
		var score := minf(nearest, 12.0)
		if occupied:
			score -= 100.0
		if exposed:
			score -= 20.0
		if score > best_score:
			best = idx
			best_score = score
	_next_spawn_idx = best + 1
	return best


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
	if not _spawn_queue.is_empty() and _active_bots.size() < _active_cap:
		_spawn_next_from_queue()

	if _enemies_remaining <= 0 and _spawn_queue.is_empty():
		_on_wave_cleared()


func _on_wave_cleared() -> void:
	if _finished or not _is_match_active():
		return

	_spawn_timer.stop()

	if _current_wave >= GameConfig.wave_limit():
		_finished = true
		_sync_wave_state(_current_wave, 0, _total_in_wave, 0.0)
		_record_coop_wave(_current_wave)
		_broadcast_banner("RESISTANCE SURVIVED", "ALL %d BIOMECH WAVES REPELLED" % _current_wave)
		var mm: Node = get_node_or_null("/root/MatchManager")
		if mm != null and mm.has_method("end_coop_match"):
			mm.call("end_coop_match", true, _current_wave)
		return

	# Resupply living players and grant +1 Squad Life between waves.
	_heal_living_players()
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("add_squad_life"):
		mm.call("add_squad_life", 1)
	else:
		_fallback_squad_lives += 1

	# Rest length follows the wave just survived (longer after pressure / boss waves).
	var pace: Dictionary = get_pace_profile(String(get_wave_plan(_current_wave).get("pace", "pressure")))
	var rest: float = float(pace.get("intermission", INTERMISSION_DURATION))
	_intermission_left = rest
	_preview_sent = false
	_broadcast_banner(
		"WAVE %d CLEARED — RESUPPLYING" % _current_wave,
		"+40 HP  |  +25 ARMOR  |  +1 SQUAD LIFE"
	)
	_sync_wave_state(_current_wave, 0, _total_in_wave, _intermission_left)
	upcoming_wave_preview.emit(_current_wave + 1, get_upcoming_wave_summary())
	_intermission_timer.wait_time = rest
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
	# Once the "cleared" banner has had its moment, preview what's coming next.
	if not _preview_sent and _intermission_timer.wait_time - _intermission_left >= PREVIEW_BANNER_DELAY:
		_preview_sent = true
		var next: Dictionary = get_upcoming_wave_summary()
		var tag: String = "BOSS" if bool(next["is_boss"]) else String(next["pace"]).to_upper()
		_broadcast_banner(
			"INCOMING: WAVE %d — %s" % [_current_wave + 1, String(next["title"])],
			"%s  |  %s" % [tag, String(next["text"])]
		)


func _on_intermission_timeout() -> void:
	_intermission_tick_timer.stop()
	if _finished or not _is_match_active():
		return
	_intermission_left = 0.0
	_start_wave(_current_wave + 1)
