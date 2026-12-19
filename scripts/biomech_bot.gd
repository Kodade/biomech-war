extends CharacterBody3D
## Biomech Combat Bot (T-800 series) for Sector 7 Ruins.
##
## Milestone 4A: the bot is no longer a back-and-forth target dummy. It runs a
## small 4-state AI "brain" (a finite state machine):
##
##   PATROL  -> walk a loop of waypoints, scanning for the player.
##   CHASE   -> player seen within DETECT_RANGE (or recently seen): run toward them.
##              If line-of-sight breaks, keep hunting the LAST KNOWN position
##              for MEMORY_TIME seconds before giving up and resuming patrol.
##   ATTACK  -> player within ATTACK_RANGE with clear line-of-sight: strafe
##              sideways (dodging) and fire 3-round bursts of crimson plasma.
##   STUNNED -> hit by a flashbang: stagger for STUN_TIME seconds, no shooting.
##
## Everything else from Milestone 3B is preserved:
## - 100 HP + 50 Armor, 2x headshots via the "head_hitbox" Area3D
## - articulated CharacterRig visuals (walk, stagger, hit flash, death collapse)
## - 5 second respawn at the original spawn point
##
## Fairness notes (keep combat tense but beatable):
## - each plasma bolt deals 9 damage with ~4 degrees of random spread
## - a short "reaction delay" before the first burst after spotting you
## - v0.2.2: every burst is telegraphed by a visible WIND-UP (rifle raised, muzzle
##   charging, eyes pulsing) so players can read and dodge incoming fire
## - TDM: bots never damage teammates. FFA: everyone (players AND bots) is fair game.
##
## v0.2.2 perception (Design #3):
## - the bot scores several nearby enemies and prefers a VISIBLE threat over a closer
##   one hiding behind cover; the cached line-of-sight is thrown away whenever the
##   active target changes, so a fresh target is never "seen" through a wall
## - active smoke clouds (nodes in the "smoke_volume" group) block line of sight
## - difficulty mainly sharpens tactics (reaction, burst discipline, positioning);
##   HP only grows gently above Normal so bots never become bullet sponges
##
## v0.2.2 boss identity (Design #8): the T-900 Juggernaut plays an entry telegraph
## when it spawns and OVERCLOCKS below 50% HP (orange glow, faster, longer bursts).

const CharacterRigScript := preload("res://scripts/character_rig.gd")
const FxManagerScript := preload("res://scripts/fx_manager.gd")

## Emitted immediately on death when no_respawn is true (used by WaveDirector).
signal bot_eliminated(bot: Node3D)
signal disrupted

const Splicer := preload("res://scripts/splicer.gd")
var repair: Splicer
var arc_immunity := 0.0
## v0.2.1: emitted on the host right before a no_respawn bot's corpse is freed, so
## WaveDirector can replicate the despawn to every client.
signal despawning(bot: Node3D)
## v0.2.2: emitted on the host when a boss changes behaviour phase ("overclocked").
signal phase_shifted(bot: Node3D, phase: String)

## The four AI states. Only one is active at a time.
enum State { PATROL, CHASE, ATTACK, STUNNED }

@export var bot_name: String = "T-800 UNIT"
## Team ID for Team Deathmatch ("resistance" or "biomech"). Empty string = FFA mode.
@export var team_id: String = ""
## Co-op Wave Survival: when true, emit bot_eliminated on death and free after CORPSE_TIME.
@export var no_respawn: bool = false
## Combat & visual tier: "standard" (T-800), "enforcer" (T-850), or "juggernaut" (T-900 Boss).
@export var bot_tier: String = "standard"
## Legacy fallback patrol: walk between spawn point and spawn + this offset.
## Only used when patrol_waypoints is empty.
@export var patrol_offset: Vector3 = Vector3(8, 0, 0)
## World-space waypoints the bot loops through while patrolling.
@export var patrol_waypoints: Array[Vector3] = []
## Cosmetic only: "Man" or "Woman" silhouette. Leave empty to auto-alternate per bot.
@export var gender: String = ""
## v0.2.1: true for bots the host spawns at runtime and replicates by RPC (Co-op wave bots).
## Such a bot only sends state to peers that confirmed the node exists on their side
## (see add_replica_peer), so clients never receive RPCs for a node they don't have yet.
## Arena bots (spawned identically on every peer when the scene loads) leave this false.
var replicated_spawn: bool = false
var _replica_peers: Array[int] = []

# --- Movement ---------------------------------------------------------------
const PATROL_SPEED: float = 3.0
const CHASE_SPEED: float = 4.6
const STRAFE_SPEED: float = 3.4
const TURN_SPEED: float = 8.0        # how fast the body yaws toward its goal
const WAYPOINT_REACHED: float = 0.6  # metres (horizontal) to count a waypoint as reached
const STUCK_TIME: float = 1.6        # seconds without progress before skipping a waypoint

# --- Senses -----------------------------------------------------------------
const DETECT_RANGE: float = 32.0
const ATTACK_RANGE: float = 20.0
const EYE_HEIGHT: float = 1.5        # bot AND player eye height used for line-of-sight
const MEMORY_TIME: float = 4.0       # how long the bot remembers where it last saw you
const SIGHT_INTERVAL: float = 0.1    # perception refreshes per second = 10 (cheap & responsive)
## v0.2.2 target selection: at most this many nearby enemies get an LOS raycast per refresh.
const MAX_TARGET_CANDIDATES: int = 4
## Any visible enemy beats any occluded one (score penalty, in "metres").
const OCCLUDED_PENALTY: float = 1000.0
## The current target gets this much distance credit so bots don't flip-flop.
const TARGET_STICKINESS: float = 4.0
## An occluded target we are still hunting (memory) beats other occluded candidates.
const HUNT_PRIORITY: float = 500.0
## Whoever shot us recently counts as this many metres closer.
const THREAT_BONUS: float = 6.0
const THREAT_MEMORY: float = 3.0
const SMOKE_GROUP: String = "smoke_volume"

# --- Combat -----------------------------------------------------------------
const BURST_SIZE: int = 3
const SHOT_INTERVAL: float = 0.14
const BURST_COOLDOWN: float = 1.1
const SHOT_DAMAGE: float = 9.0
const SPREAD_DEG: float = 4.0
const REACTION_DELAY: float = 0.45   # pause after first spotting you before opening fire
const STRAFE_SWITCH_TIME: float = 1.8
const PREFERRED_MIN_DIST: float = 8.0   # back off if closer than this while attacking
const PREFERRED_MAX_DIST: float = 16.0  # creep closer if farther than this while attacking
## v0.2.2 telegraph: visible wind-up before every burst (never shorter than WINDUP_MIN).
const WINDUP_MIN: float = 0.22
const RECOVERY_TIME: float = 0.38       # post-burst recovery pose (visual)
## Above Normal difficulty, only this fraction of the extra HP multiplier is applied.
const HP_SCALE_DAMPING: float = 0.3
const LOW_HP_RETREAT: float = 0.35      # skilled bots back off below this HP fraction

# --- Juggernaut boss identity ------------------------------------------------
const ENTRY_TELEGRAPH_TIME: float = 1.8
const OVERCLOCK_HP_FRACTION: float = 0.5
const OVERCLOCK_ROAR_TIME: float = 0.75
const OVERCLOCK_COLOR := Color(1.0, 0.55, 0.08)

## Visual combat cues streamed host -> clients so telegraphs read the same everywhere.
enum Cue { AIM_ON, AIM_OFF, WINDUP, RECOVER, FLINCH, FLINCH_HEAD }

# --- Life cycle -------------------------------------------------------------
const STUN_TIME: float = 3.0
const HEAD_HEIGHT: float = 1.62   # default head-hitbox centre (matches the rig's head)
const RESPAWN_DELAY: float = 5.0
const CORPSE_TIME: float = 1.6    # how long the collapsed body stays visible
const BOT_SYNC_INTERVAL: float = 1.0 / 15.0  # ~15 Hz state sync from host to clients
const Combat := preload("res://scripts/combat_authority.gd")

const PLASMA_COLOR := Color(1.0, 0.08, 0.06)
const RESISTANCE_PLASMA_COLOR := Color(0.25, 0.78, 1.0)

static var _spawn_counter: int = 0  # used to alternate Man / Woman bots

var hp: float = 100.0
var armor: float = 50.0
var _max_hp: float = 100.0
var _max_armor: float = 50.0
var _step_distance: float = 0.0
var _tier_scale: float = 1.0
var _patrol_speed: float = PATROL_SPEED
var _chase_speed: float = CHASE_SPEED
var _strafe_speed: float = STRAFE_SPEED
var _burst_size: int = BURST_SIZE
var _shot_damage: float = SHOT_DAMAGE
var _spread_deg: float = SPREAD_DEG
var _reaction_delay: float = REACTION_DELAY
var _burst_cooldown_duration: float = BURST_COOLDOWN
var _shot_interval: float = SHOT_INTERVAL
var _windup_duration: float = 0.35
## 0 = Recruit-level tactics, 1 = Elite-level tactics (derived from the difficulty profile).
var _skill: float = 0.5
var _turn_speed: float = TURN_SPEED
var _strafe_switch_base: float = STRAFE_SWITCH_TIME
var _first_shot_spread_mult: float = 1.0
var _burst_bloom: float = 0.25          # extra spread per follow-up shot in a burst
var _aim_tolerance_deg: float = 25.0    # must face the target this well before winding up
var _flank_angle: float = 0.0           # radians: skilled bots approach at an angle
var _flank_sign: float = 1.0
var _chase_anchor := Vector3.ZERO
var _chase_elapsed := 0.0
var _escape_time := 0.0
var _escape_dir := Vector3.ZERO
var state: State = State.PATROL
var last_known_player_pos: Vector3 = Vector3.ZERO

var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
var objective: Node = null
var _start_pos: Vector3
var _route: Array[Vector3] = []   # resolved patrol loop (waypoints or legacy fallback)
var _route_index: int = 0
var _stuck_timer: float = 0.0
var _last_route_dist: float = INF

var _stun_timer: float = 0.0
var _memory_timer: float = 0.0     # > 0 while the bot still "remembers" the player
var _sight_timer: float = 0.0
var _has_los: bool = false         # cached result of the last line-of-sight check
var _player: Node3D = null
var _echo: Node3D

var _burst_shots_left: int = 0
var _shot_timer: float = 0.0
var _burst_cooldown: float = 0.0
var _windup_timer: float = 0.0
var _burst_shot_index: int = 0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0
var _threat_node: Node3D = null    # last enemy that hurt us
var _threat_timer: float = 0.0
var _overclocked: bool = false
var _entry_timer: float = 0.0      # boss entry telegraph: stand still, no firing
var _phase_shift_timer: float = 0.0  # overclock roar: stand still, no firing
var _boss_light: OmniLight3D
var _aura_mat: StandardMaterial3D
var _aura_ring: MeshInstance3D

var _dead: bool = false

# Multiplayer sync & client interpolation state (Milestone 5B)
var _net_sync_timer: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_move_speed: float = 0.0
var _net_stunned: bool = false

var rig: CharacterRigScript  # typed via preload so it works before the class cache exists
var _body_shape: CollisionShape3D
var _head_area: Area3D
var _head_shape: CollisionShape3D


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _is_host() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_host"):
		return nm.is_host()
	return true


func is_dead() -> bool:
	return _dead


func get_team_id() -> String:
	return team_id


func _get_plasma_color() -> Color:
	return RESISTANCE_PLASMA_COLOR if team_id == "resistance" else PLASMA_COLOR


func _get_node_team(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if node.has_method("get_team_id"):
		return String(node.call("get_team_id"))
	if "team_id" in node:
		return String(node.get("team_id"))
	return ""


func _is_same_team(other: Node) -> bool:
	if team_id == "" or other == null:
		return false
	var other_team: String = _get_node_team(other)
	return other_team != "" and other_team == team_id


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("biomech_bot")
	_start_pos = global_position
	_net_target_pos = global_position
	_net_target_yaw = rotation.y
	if gender == "":
		gender = "Man" if _spawn_counter % 2 == 0 else "Woman"
		_spawn_counter += 1
	_apply_tier_config()
	_build_bot_nodes()
	if bot_tier == "splicer" and GameConfig.splicer_enabled():
		repair = Splicer.new()
		add_child(repair)
	_build_route()
	# Desync bots so they don't all strafe / fire in lock-step.
	_strafe_dir = 1.0 if randf() < 0.5 else -1.0
	_flank_sign = 1.0 if randf() < 0.5 else -1.0
	_strafe_timer = randf_range(0.6, _strafe_switch_base)
	_sight_timer = randf_range(0.0, SIGHT_INTERVAL)
	if _is_juggernaut():
		_begin_entry_telegraph()

	# Shared MatchManager contract: register this bot as a combatant (scoreboard).
	# v0.2.1: keyed by a stable entity id built from the deterministic node name, so
	# several bots sharing a callsign ("T-850 ENFORCER") keep separate rows.
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("register_entity"):
		mm.call("register_entity", get_entity_id(), bot_name, team_id, 0)
	elif mm != null and mm.has_method("register_combatant"):
		mm.call("register_combatant", bot_name, team_id)


## v0.2.1: stable scoreboard id ("bot:<node name>"), identical on host and clients.
func get_entity_id() -> String:
	return "bot:%s" % String(name)


## v0.2.1 (host): a peer confirmed this replicated bot exists on its side. From now on it
## receives this bot's state; send a full snapshot right away so it starts in sync.
func add_replica_peer(pid: int) -> void:
	if pid <= 1 or _replica_peers.has(pid):
		return
	_replica_peers.append(pid)
	_rpc_sync_bot.rpc_id(pid, global_position, rotation.y, 0.0, state == State.STUNNED, _dead)
	if _dead:
		_rpc_bot_died.rpc_id(pid)
	elif _overclocked:
		_rpc_boss_phase.rpc_id(pid, true)


## Peers that should receive this bot's RPCs right now (empty = broadcast to everyone).
func _uses_replica_list() -> bool:
	return replicated_spawn


func _live_replica_peers() -> Array[int]:
	var live: Array[int] = []
	var connected: PackedInt32Array = multiplayer.get_peers()
	for pid: int in _replica_peers:
		if connected.has(pid):
			live.append(pid)
	return live


func _send_sync(pos: Vector3, yaw: float, speed: float, stunned: bool, dead_state: bool) -> void:
	if _uses_replica_list():
		for pid: int in _live_replica_peers():
			_rpc_sync_bot.rpc_id(pid, pos, yaw, speed, stunned, dead_state)
	else:
		_rpc_sync_bot.rpc(pos, yaw, speed, stunned, dead_state)


func _get_difficulty_profile() -> Dictionary:
	var fallback: Dictionary = {
		"hp_mult": 1.0,
		"damage_mult": 1.0,
		"spread_mult": 1.0,
		"reaction_mult": 1.0,
		"cooldown_mult": 1.0,
		"speed_mult": 1.0,
	}
	if GameConfig != null and GameConfig.has_method("get_difficulty_profile"):
		var raw: Variant = GameConfig.call("get_difficulty_profile")
		if raw is Dictionary:
			var prof: Dictionary = raw as Dictionary
			for key: String in fallback.keys():
				var val: Variant = prof.get(key, 1.0)
				if val is float or val is int:
					fallback[key] = float(val)
	return fallback


func _apply_tier_config() -> void:
	match bot_tier.to_lower():
		"enforcer":
			_max_hp = 175.0
			_max_armor = 90.0
			_tier_scale = 1.18
			_chase_speed = 5.25
			_burst_size = 4
			_shot_damage = SHOT_DAMAGE
		"juggernaut":
			_max_hp = 380.0
			_max_armor = 180.0
			_tier_scale = 1.42
			_chase_speed = CHASE_SPEED
			_burst_size = 5
			_shot_damage = 12.0
		_:
			_max_hp = 100.0
			_max_armor = 50.0
			_tier_scale = 1.0
			_chase_speed = CHASE_SPEED
			_burst_size = BURST_SIZE
			_shot_damage = SHOT_DAMAGE

	# Stack global Bot AI difficulty multipliers cleanly on top of base/tier stats.
	var diff: Dictionary = _get_difficulty_profile()
	var hp_mult: float = maxf(0.25, float(diff.get("hp_mult", 1.0)))
	var damage_mult: float = maxf(0.25, float(diff.get("damage_mult", 1.0)))
	var spread_mult: float = maxf(0.2, float(diff.get("spread_mult", 1.0)))
	var reaction_mult: float = maxf(0.2, float(diff.get("reaction_mult", 1.0)))
	var cooldown_mult: float = maxf(0.25, float(diff.get("cooldown_mult", 1.0)))
	var speed_mult: float = maxf(0.4, float(diff.get("speed_mult", 1.0)))

	# v0.2.2 rebalance: higher difficulties should feel SMARTER, not spongier. HP can
	# drop on easier presets, but above Normal only a damped share of the bonus applies
	# (Elite 1.25x -> ~1.08x). The rest of the challenge comes from tactics below.
	var eff_hp_mult: float = hp_mult if hp_mult <= 1.0 else 1.0 + (hp_mult - 1.0) * HP_SCALE_DAMPING
	_max_hp *= eff_hp_mult
	_max_armor *= eff_hp_mult
	_shot_damage *= damage_mult
	_spread_deg = SPREAD_DEG * spread_mult
	_reaction_delay = REACTION_DELAY * reaction_mult
	_burst_cooldown_duration = BURST_COOLDOWN * cooldown_mult
	_shot_interval = SHOT_INTERVAL
	_patrol_speed = PATROL_SPEED * speed_mult
	_chase_speed *= speed_mult
	_strafe_speed = STRAFE_SPEED * speed_mult

	# Tactical skill 0..1 from the reaction multiplier (Recruit 1.45 -> 0, Elite 0.65 -> 1).
	_skill = clampf(inverse_lerp(1.45, 0.65, reaction_mult), 0.0, 1.0)
	_turn_speed = lerpf(6.5, 10.0, _skill)
	# Burst discipline: skilled bots land a tight first shot and control their bloom.
	_first_shot_spread_mult = lerpf(1.0, 0.6, _skill)
	_burst_bloom = lerpf(0.45, 0.08, _skill)
	_aim_tolerance_deg = lerpf(32.0, 14.0, _skill)
	# Positioning: skilled bots strafe less predictably and flank while closing in.
	_strafe_switch_base = lerpf(2.2, 1.2, _skill)
	_flank_angle = deg_to_rad(lerpf(0.0, 28.0, _skill))
	# Telegraph: always readable, a little snappier on harder presets; bosses wind up longer.
	_windup_duration = maxf(WINDUP_MIN, lerpf(0.42, 0.28, _skill))
	if _is_juggernaut():
		_windup_duration += 0.15

	hp = _max_hp
	armor = _max_armor


func _is_juggernaut() -> bool:
	return bot_tier.to_lower() == "juggernaut"


func _build_bot_nodes() -> void:
	# Main body capsule collider (scaled by bot_tier for Co-op Enforcer / Juggernaut Boss).
	_body_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42 * _tier_scale
	cap.height = 1.8 * _tier_scale
	_body_shape.shape = cap
	_body_shape.position = Vector3(0.0, 0.9 * _tier_scale, 0.0)
	add_child(_body_shape)

	# Articulated visual rig (Human Resistance in TDM for Resistance allies; Biomech otherwise).
	rig = CharacterRigScript.new()
	rig.name = "CharacterRig"
	rig.scale = Vector3.ONE * _tier_scale
	add_child(rig)
	var bot_skin: String = "Human Resistance" if team_id == "resistance" else "Biomech Infiltrator"
	rig.setup(gender, bot_skin)

	# Boss crimson glow accent for T-900 Juggernaut.
	if _is_juggernaut():
		rig.set_heavy_gait(true)  # heavier stride / weight transfer (visual only)
		var boss_light := OmniLight3D.new()
		boss_light.name = "JuggernautGlow"
		boss_light.light_color = Color(1.0, 0.14, 0.10)
		boss_light.light_energy = 2.8
		boss_light.omni_range = 6.5
		boss_light.position = Vector3(0.0, 1.35 * _tier_scale, 0.0)
		add_child(boss_light)
		_boss_light = boss_light

		var aura_ring := MeshInstance3D.new()
		aura_ring.name = "JuggernautAuraRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.58 * _tier_scale
		torus.outer_radius = 0.68 * _tier_scale
		aura_ring.mesh = torus
		var aura_mat := StandardMaterial3D.new()
		aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		aura_mat.albedo_color = Color(1.0, 0.165, 0.122)
		aura_mat.emission_enabled = true
		aura_mat.emission = Color(1.0, 0.165, 0.122)
		aura_mat.emission_energy_multiplier = 4.5
		aura_ring.material_override = aura_mat
		aura_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_ring.position = Vector3(0.0, 0.08, 0.0)
		add_child(aura_ring)
		_aura_ring = aura_ring
		_aura_mat = aura_mat

	# Dedicated headshot Area3D (2x damage, bypasses vest armor).
	# Must stay a DIRECT child of the bot: weapon_manager calls get_parent().apply_damage().
	# Lives on the dedicated hitbox layer 5 (WeaponManager.HITBOX_LAYER) so hitscan can query
	# it separately from the body capsule that overlaps it; also kept on layer 1 so plasma
	# bolts (which sweep layer 1) still register headshots. It never monitors.
	_head_area = Area3D.new()
	_head_area.name = "HeadHitbox"
	_head_area.add_to_group("head_hitbox")
	_head_area.collision_layer = (1 << 0) | (1 << 4)
	_head_area.collision_mask = 0
	_head_area.monitoring = false
	_head_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.26 * _tier_scale
	_head_shape.shape = sphere
	_head_area.position = Vector3(0.0, HEAD_HEIGHT * _tier_scale, 0.0)
	_head_area.add_child(_head_shape)
	add_child(_head_area)


## Builds the patrol loop. Uses patrol_waypoints if the map provided them,
## otherwise falls back to the classic spawn <-> spawn + patrol_offset walk.
func _build_route() -> void:
	_route.clear()
	if patrol_waypoints.size() > 0:
		_route.assign(patrol_waypoints)
	else:
		_route.append(_start_pos + patrol_offset)
		_route.append(_start_pos)
	_route_index = 0
	_last_route_dist = INF
	_stuck_timer = 0.0


# =========================================================================
#  MAIN LOOP
# =========================================================================

func _physics_process(delta: float) -> void:
	# Multiplayer clients interpolate synced state from the Host rather than running AI locally.
	if _is_multiplayer() and not _is_host():
		if not _dead:
			var blend: float = clampf(delta * 15.0, 0.0, 1.0)
			if global_position.distance_to(_net_target_pos) > 8.0:
				global_position = _net_target_pos
			else:
				global_position = global_position.lerp(_net_target_pos, blend)
			rotation.y = lerp_angle(rotation.y, _net_target_yaw, blend)
			rig.update_locomotion(delta, _net_move_speed, _net_stunned)
			_tick_footsteps(delta, _net_move_speed, _net_stunned)
			_sync_head_hitbox()
			_tick_boss_visuals(delta)
		return

	if _dead:
		# Wave bots already sent their final snapshot and reliable death.
		if not no_respawn:
			_tick_host_sync(delta, 0.0)
		return

	if arc_immunity > 0.0:
		arc_immunity = maxf(0.0, arc_immunity - delta)
		if arc_immunity == 0.0:
			_set_boss_glow(_overclocked)
	# Gravity keeps bots grounded on ramps, the overpass deck, and after respawn.
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	# Match over? Freeze in place (still fall / animate idle) and stop firing.
	if not _match_running():
		if repair != null and repair.cable.visible:
			repair.cancel()
		velocity.x = 0.0
		velocity.z = 0.0
		_burst_shots_left = 0
		move_and_slide()
		rig.update_locomotion(delta, 0.0, state == State.STUNNED)
		_sync_head_hitbox()
		_tick_host_sync(delta, 0.0)
		return

	_tick_boss_visuals(delta)

	# Boss entry telegraph / overclock roar: plant the feet, hold fire, let players react.
	if _entry_timer > 0.0 or _phase_shift_timer > 0.0 or (repair != null and repair.tick(delta)):
		_entry_timer = maxf(0.0, _entry_timer - delta)
		_phase_shift_timer = maxf(0.0, _phase_shift_timer - delta)
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		rig.update_locomotion(delta, 0.0, false)
		_sync_head_hitbox()
		_tick_host_sync(delta, 0.0)
		return

	_update_senses(delta)
	_update_state(delta)

	var desired := Vector3.ZERO  # horizontal velocity this frame
	# A real sighting or stun ends the investigation, even if the puck keeps playing.
	if is_instance_valid(_echo) and (_has_los or state == State.STUNNED or _echo.is_queued_for_deletion()):
		_echo = null
	match state:
		State.PATROL, State.CHASE when is_instance_valid(_echo):
			desired = _tick_echo(delta)
		State.PATROL:
			if objective == null:
				desired = _tick_patrol(delta)
		State.CHASE:
			desired = _tick_chase(delta)
		State.ATTACK:
			desired = _tick_attack(delta)
		State.STUNNED:
			desired = Vector3.ZERO

	# Keep normal target sensing, smoke checks, firing and stuns. Only steer feet.
	if objective != null and state != State.STUNNED:
		var direction: Vector3 = objective.routes.direction(self, objective.SITES[objective.site])
		desired = direction * _chase_speed
		if state == State.PATROL and not direction.is_zero_approx():
			_face_direction(direction, delta)
	velocity.x = desired.x
	velocity.z = desired.z
	move_and_slide()

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	rig.update_locomotion(delta, horiz_speed, state == State.STUNNED)
	_tick_footsteps(delta, horiz_speed, state == State.STUNNED or not is_on_floor())
	_sync_head_hitbox()
	_tick_host_sync(delta, horiz_speed)


# Replicas already receive locomotion speed, so steps need no extra packets.
func _tick_footsteps(delta: float, speed: float, stopped: bool) -> void:
	if stopped or speed < 0.2:
		_step_distance = 0.0
		return
	_step_distance += speed * delta
	var stride := 1.5 * _tier_scale
	if _step_distance >= stride:
		_step_distance = fmod(_step_distance, stride)
		# v0.4.0: tier stomp plus the floor's "audio_surface" tag (concrete / metal / rubble).
		AudioManager.play_footstep_3d(global_position, bot_tier, AudioManager.resolve_footstep_surface(self))


func _tick_host_sync(delta: float, horiz_speed: float) -> void:
	if not _is_multiplayer() or not _is_host():
		return
	_net_sync_timer += delta
	if _net_sync_timer >= BOT_SYNC_INTERVAL:
		_net_sync_timer = 0.0
		_send_sync(global_position, rotation.y, horiz_speed, state == State.STUNNED, _dead)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_bot(pos: Vector3, yaw: float, speed: float, stunned: bool, dead_state: bool) -> void:
	if _is_host():
		return
	_net_target_pos = pos
	_net_target_yaw = yaw
	_net_move_speed = speed
	_net_stunned = stunned

	if dead_state and not _dead:
		_apply_remote_death()
	elif not dead_state and _dead and not no_respawn:
		_apply_remote_respawn(pos, yaw)


## Host -> clients (reliable): this bot died. The unreliable sync above may be dropped,
## so death (and the corpse cleanup it triggers) is also sent reliably.
@rpc("authority", "call_remote", "reliable")
func _rpc_bot_died() -> void:
	if _is_host():
		return
	_apply_remote_death()


## Host -> clients (reliable): an arena bot respawned at `pos`.
@rpc("authority", "call_remote", "reliable")
func _rpc_bot_respawned(pos: Vector3, yaw: float) -> void:
	if _is_host():
		return
	_net_target_pos = pos
	_net_target_yaw = yaw
	_apply_remote_respawn(pos, yaw)


func _apply_remote_death() -> void:
	if _dead:
		return
	_dead = true
	_body_shape.set_deferred("disabled", true)
	_head_shape.set_deferred("disabled", true)
	rig.play_death_collapse()
	# A snapshot can beat the reliable death RPC by more than CORPSE_TIME.
	# Hide the body on time, but keep the RPC target until the host despawns it.
	_schedule_hide_corpse()


func _apply_remote_respawn(pos: Vector3, yaw: float) -> void:
	if not _dead:
		return
	_dead = false
	global_position = pos
	rotation.y = yaw
	rig.reset_pose()
	if _overclocked:
		_overclocked = false
		_apply_overclock_visuals(false)
	_head_area.position = Vector3(0.0, HEAD_HEIGHT * _tier_scale, 0.0)
	_body_shape.set_deferred("disabled", false)
	_head_shape.set_deferred("disabled", false)
	visible = true


## Returns false only when a MatchManager exists AND says the match has ended.
func _match_running() -> bool:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("is_match_active"):
		return bool(mm.is_match_active())
	return true


# =========================================================================
#  SENSES (find the player + line-of-sight)
# =========================================================================

## Refreshes the active target and its cached line-of-sight result.
## `_player` is kept as the field name for the active target (it may be a bot in FFA/TDM).
func _update_senses(delta: float) -> void:
	_memory_timer = max(0.0, _memory_timer - delta)
	_threat_timer = max(0.0, _threat_timer - delta)
	# A target that died or vanished between perception ticks is dropped right away.
	if _player != null and not _is_valid_target(_player):
		_set_target(null, false)
		_sight_timer = 0.0

	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = SIGHT_INTERVAL
		_refresh_target()

	if _player == null:
		_has_los = false
		_memory_timer = 0.0
		return

	if _has_los:
		last_known_player_pos = _player.global_position
		_memory_timer = MEMORY_TIME


## Is `node` someone this bot may fight? Players and bots only, never teammates (TDM/Co-op).
## In FFA (team_id == "") every other combatant — human OR bot — is hostile.
func _is_hostile(node: Node) -> bool:
	if node == null or node == self or not is_instance_valid(node):
		return false
	if not (node.is_in_group("player") or node.is_in_group("biomech_bot")):
		return false
	return not _is_same_team(node)


func _is_valid_target(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if not node.visible or not _is_hostile(node):
		return false
	if node.has_method("is_dead") and bool(node.call("is_dead")):
		return false
	if "_dead" in node and bool(node.get("_dead")):
		return false
	return true


## Every living hostile combatant, nearest first: [{"node": Node3D, "dist": float}, ...]
func _gather_candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group("damageable"):
		if not (node is Node3D):
			continue
		var n3: Node3D = node as Node3D
		if not _is_valid_target(n3):
			continue
		out.append({"node": n3, "dist": global_position.distance_to(n3.global_position)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist"]) < float(b["dist"]))
	return out


## Scores the nearest few enemies and picks one. Lower score wins:
##   distance - stickiness (current target) - threat bonus (recent attacker)
##   + OCCLUDED_PENALTY when there is no clear line of sight (so ANY visible enemy
##     beats a closer one behind cover), minus HUNT_PRIORITY for an occluded target
##     we are still hunting from memory (so we don't drop a chase for a random unseen bot).
func _refresh_target() -> void:
	var best: Node3D = null
	var best_los: bool = false
	var best_score: float = INF
	var evaluated: int = 0
	for c: Dictionary in _gather_candidates():
		var node: Node3D = c["node"]
		var d: float = float(c["dist"])
		var los: bool = false
		if d <= DETECT_RANGE and evaluated < MAX_TARGET_CANDIDATES:
			evaluated += 1
			los = _check_line_of_sight(node)
		var score: float = d
		if node == _player:
			score -= TARGET_STICKINESS
		if node == _threat_node and _threat_timer > 0.0:
			score -= THREAT_BONUS
		if not los:
			score += OCCLUDED_PENALTY
			if node == _player and _memory_timer > 0.0:
				score -= HUNT_PRIORITY
		if score < best_score:
			best_score = score
			best = node
			best_los = los
	_set_target(best, best_los)


## Switches the active target. The LOS cache always takes the value measured for the
## NEW target this tick (never the old target's), and switching mid-fight cancels the
## current burst and costs a short re-acquire beat.
func _set_target(node: Node3D, los: bool) -> void:
	if node == _player:
		_has_los = los
		return
	var had_target: bool = _player != null
	_player = node
	_has_los = los
	if node == null:
		return
	if los:
		last_known_player_pos = node.global_position
		_memory_timer = MEMORY_TIME
	else:
		_memory_timer = 0.0  # we have no idea where this one is yet
	if had_target and state == State.ATTACK:
		_burst_shots_left = 0
		_windup_timer = 0.0
		_burst_cooldown = maxf(_burst_cooldown, _reaction_delay * 0.6)
		rig.clear_combat_pose()
		rig.set_aiming(true)
		_send_cue(Cue.AIM_ON)


## Legacy helper kept for compatibility: nearest valid hostile, ignoring visibility.
func _find_live_player() -> Node3D:
	var list: Array[Dictionary] = _gather_candidates()
	return null if list.is_empty() else list[0]["node"] as Node3D


## Test / debug hooks.
func refresh_target_now() -> Node3D:
	_refresh_target()
	return _player


func get_current_target() -> Node3D:
	return _player


func has_target_line_of_sight() -> bool:
	return _has_los


func _distance_to_player() -> float:
	if _player == null:
		return INF
	return global_position.distance_to(_player.global_position)


## Raycast from the bot's eyes (1.5m) to the target's eyes (1.5m).
## True if nothing solid is in between (the first thing hit is the target) AND the
## sight line does not cross an active smoke cloud.
func _check_line_of_sight(target: Node3D) -> bool:
	var from := global_position + Vector3.UP * EYE_HEIGHT
	var to := target.global_position + Vector3.UP * EYE_HEIGHT
	if _is_sight_blocked_by_smoke(from, to):
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collide_with_areas = false  # ignore pickups & head hitboxes
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true  # nothing in the way at all
	return hit.get("collider") == target


## Smoke grenades: any node in the "smoke_volume" group that exposes is_smoke_active()
## and get_smoke_radius() is treated as an opaque sphere while active.
func _is_sight_blocked_by_smoke(from: Vector3, to: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group(SMOKE_GROUP):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		if not node.has_method("is_smoke_active") or not node.has_method("get_smoke_radius"):
			continue
		if not bool(node.call("is_smoke_active")):
			continue
		var radius: float = float(node.call("get_smoke_radius"))
		if radius <= 0.0:
			continue
		if segment_hits_sphere(from, to, (node as Node3D).global_position, radius):
			return true
	return false


## True when the segment a->b passes within `radius` of `center`.
static func segment_hits_sphere(a: Vector3, b: Vector3, center: Vector3, radius: float) -> bool:
	var ab: Vector3 = b - a
	var len_sq: float = ab.length_squared()
	var t: float = 0.0
	if len_sq > 0.000001:
		t = clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
	return (a + ab * t).distance_squared_to(center) <= radius * radius


# =========================================================================
#  STATE MACHINE
# =========================================================================

## Picks the active state from what the bot currently knows.
func _update_state(delta: float) -> void:
	if state == State.STUNNED:
		_stun_timer -= delta
		if _stun_timer > 0.0:
			return
		_stun_timer = 0.0
		# Shake it off: resume hunting if we still remember the player.
		_set_state(State.CHASE if _memory_timer > 0.0 else State.PATROL)
		return

	if _player != null and _has_los and _distance_to_player() <= ATTACK_RANGE:
		_set_state(State.ATTACK)
	elif _player != null and _memory_timer > 0.0:
		_set_state(State.CHASE)
	else:
		_set_state(State.PATROL)


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	var previous := state
	state = new_state
	if previous == State.ATTACK:
		# Leaving the fight: drop any burst / wind-up and lower the rifle.
		_burst_shots_left = 0
		_windup_timer = 0.0
		rig.clear_combat_pose()
		_send_cue(Cue.AIM_OFF)
	match new_state:
		State.CHASE:
			_chase_anchor = global_position
			_chase_elapsed = 0.0
			_escape_time = 0.0
		State.ATTACK:
			# A beat to "acquire" the target before the first burst (fairness).
			# Shorter if the bot was already hunting you (it was expecting you).
			# The wind-up telegraph overlaps this beat, so the first shot comes after
			# max(reaction, wind-up) — always readable, never a surprise.
			var reaction: float = _reaction_delay if previous == State.PATROL else _reaction_delay * 0.5
			_burst_cooldown = maxf(_burst_cooldown, reaction)
			_burst_shots_left = 0
			_windup_timer = 0.0
			rig.set_aiming(true)  # acquisition stance: shoulders square, head sights in
			_send_cue(Cue.AIM_ON)
		State.PATROL:
			_burst_shots_left = 0
			_last_route_dist = INF
			_stuck_timer = 0.0
		State.STUNNED:
			_burst_shots_left = 0
		_:
			pass


# --- PATROL -----------------------------------------------------------------

func investigate_echo(puck: Node3D) -> void:
	if not _dead and not _has_los and state != State.STUNNED:
		_echo = puck


func _tick_echo(delta: float) -> Vector3:
	var flat := _flat(_echo.global_position - global_position)
	if flat.length() <= WAYPOINT_REACHED:
		_echo = null
		return Vector3.ZERO
	var dir := _steer_chase(flat.normalized(), flat.length(), delta)
	_face_direction(dir, delta)
	return dir * _chase_speed


func _tick_patrol(delta: float) -> Vector3:
	if _route.is_empty():
		return Vector3.ZERO
	var target := _route[_route_index]
	var flat := _flat(target - global_position)
	var dist := flat.length()

	if dist < WAYPOINT_REACHED:
		_advance_waypoint()
		return Vector3.ZERO

	# Stuck detection: if we stop making progress (blocked by cover / another bot),
	# skip ahead so patrols never jam forever.
	if dist < _last_route_dist - 0.05:
		_last_route_dist = dist
		_stuck_timer = 0.0
	else:
		_stuck_timer += delta
		if _stuck_timer > STUCK_TIME:
			_advance_waypoint()
			return Vector3.ZERO

	var dir := flat / dist
	_face_direction(dir, delta)
	return dir * _patrol_speed


func _advance_waypoint() -> void:
	_route_index = (_route_index + 1) % _route.size()
	_last_route_dist = INF
	_stuck_timer = 0.0


# --- CHASE ------------------------------------------------------------------

func _tick_chase(delta: float) -> Vector3:
	# Live target if visible, otherwise the remembered position.
	var goal := _player.global_position if (_player != null and _has_los) else last_known_player_pos
	var flat := _flat(goal - global_position)
	var dist := flat.length()
	if dist < WAYPOINT_REACHED:
		# Reached the last known spot and still can't see them: look around.
		_face_direction(_flat(-global_transform.basis.z).rotated(Vector3.UP, delta * 2.5), delta)
		return Vector3.ZERO
	var dir := flat / dist
	dir = _steer_chase(dir, dist, delta)
	_face_direction(dir, delta)
	return dir * _chase_speed


# Probe with the whole capsule so a clear centre ray cannot snag a shoulder.
# Commit to one side around cover. If pinned, back out before trying the other side.
func _steer_chase(forward: Vector3, distance: float, delta: float) -> Vector3:
	_chase_elapsed += delta
	if _chase_elapsed >= 0.55:
		if _flat(global_position - _chase_anchor).length() < 0.25:
			_flank_sign *= -1.0
			_escape_time = 0.4
			_escape_dir = forward.rotated(Vector3.UP, _flank_sign * deg_to_rad(125.0))
		_chase_elapsed = 0.0
		_chase_anchor = global_position
	if _escape_time > 0.0:
		_escape_time -= delta
		if not test_move(global_transform, _escape_dir * 0.5):
			return _escape_dir
		return -forward
	var reach := minf(distance, 1.6)
	var preferred := forward.rotated(Vector3.UP, _flank_angle * _flank_sign) if distance > 6.0 else forward
	if not test_move(global_transform, preferred * reach):
		return preferred
	for side in [_flank_sign, -_flank_sign]:
		for angle in [0.0, 35.0, 65.0, 90.0, 115.0]:
			var probe := forward.rotated(Vector3.UP, deg_to_rad(angle) * side)
			if not test_move(global_transform, probe * reach):
				_flank_sign = side
				return probe
	return -forward


# --- ATTACK -----------------------------------------------------------------

func _tick_attack(delta: float) -> Vector3:
	if _player == null:
		return Vector3.ZERO

	var to_player := _flat(_player.global_position - global_position)
	var dist := to_player.length()
	var forward := to_player / dist if dist > 0.01 else _flat(-global_transform.basis.z)
	_face_direction(forward, delta)

	# Strafe: alternate left/right every ~1.8s, flipping early if a wall is close.
	# Skilled bots switch direction sooner and less predictably.
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_dir *= -1.0
		var jitter: float = lerpf(0.25, 0.6, _skill)
		_strafe_timer = _strafe_switch_base + randf_range(-jitter, jitter)
	var right := forward.cross(Vector3.UP).normalized()
	if _is_blocked(right * _strafe_dir, 1.4):
		_strafe_dir *= -1.0
		_strafe_timer = _strafe_switch_base
	var move: Vector3 = right * _strafe_dir * _strafe_speed

	# Keep a comfortable fighting distance. Skilled, badly hurt bots (not the boss)
	# give ground and fight from the edge of their range instead of trading up close.
	var min_dist: float = PREFERRED_MIN_DIST
	var max_dist: float = PREFERRED_MAX_DIST
	if _skill >= 0.5 and not _is_juggernaut() and hp < _max_hp * LOW_HP_RETREAT:
		min_dist = PREFERRED_MAX_DIST
		max_dist = ATTACK_RANGE - 1.0
	if _overclocked:
		min_dist = 4.0  # the enraged boss presses forward
		max_dist = 10.0
	if dist > max_dist:
		move += forward * _strafe_speed * 0.6
	elif dist < min_dist and not _is_blocked(-forward, 1.2):
		move -= forward * _strafe_speed * 0.6

	_tick_weapon(delta)
	return move


## Short horizontal raycast at waist height used for wall/edge-of-cover avoidance.
func _is_blocked(dir: Vector3, distance: float) -> bool:
	if dir.length_squared() < 0.0001:
		return false
	var from := global_position + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * distance)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Burst-fire timing (v0.2.2):
##   cooldown -> WIND-UP telegraph (rifle up, muzzle charging) -> burst -> recovery pose
## The wind-up always plays for its full duration, and only starts once the bot is
## actually facing its target (tighter on harder difficulties = burst discipline).
func _tick_weapon(delta: float) -> void:
	if _burst_shots_left > 0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_fire_plasma_shot()
			rig.mark_shot()
			_burst_shot_index += 1
			_burst_shots_left -= 1
			_shot_timer = _shot_interval
			if _burst_shots_left <= 0:
				_burst_cooldown = _burst_cooldown_duration
				var rec: float = minf(RECOVERY_TIME, _burst_cooldown_duration * 0.45)
				rig.start_recovery(rec)
				_send_cue(Cue.RECOVER, rec)
		return

	_burst_cooldown -= delta
	if _windup_timer > 0.0:
		_windup_timer -= delta
		if _windup_timer <= 0.0:
			_windup_timer = 0.0
			_burst_shots_left = _burst_size
			_burst_shot_index = 0
			_shot_timer = 0.0
		return

	if _burst_cooldown <= _windup_duration and _is_aim_aligned():
		_windup_timer = _windup_duration
		rig.start_windup(_windup_duration)
		_send_cue(Cue.WINDUP, _windup_duration)


func _is_aim_aligned() -> bool:
	if _player == null:
		return false
	var to_target: Vector3 = _flat(_player.global_position - global_position)
	if to_target.length_squared() < 0.01:
		return true
	var fwd: Vector3 = _flat(-global_transform.basis.z)
	return rad_to_deg(fwd.angle_to(to_target)) <= _aim_tolerance_deg


## Fires one crimson plasma bolt at the player with slight random spread.
func _fire_plasma_shot() -> void:
	if _player == null or not is_instance_valid(_player):
		return

	var muzzle := _get_muzzle_position()
	# Aim at the target's chest, then nudge the direction inside a ~4 degree cone.
	# Burst discipline: the first shot is tighter, follow-ups bloom (less on harder presets).
	var aim_point := _player.global_position + Vector3.UP * 1.1
	var dir := (aim_point - muzzle).normalized()
	var spread: float = _spread_deg * _first_shot_spread_mult
	if _burst_shot_index > 0:
		spread = _spread_deg * (1.0 + _burst_bloom * float(_burst_shot_index))
	dir = _apply_spread(dir, deg_to_rad(spread))
	var max_dist := muzzle.distance_to(aim_point) + 6.0

	var query := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * max_dist)
	query.exclude = [get_rid(), _head_area.get_rid()]
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)

	var end_point: Vector3 = muzzle + dir * max_dist
	if not hit.is_empty():
		end_point = hit["position"] as Vector3
		var collider: Object = hit.get("collider")
		var category := FxManagerScript.impact_category(collider)
		var hit_target: bool = false
		if collider is Node3D:
			var hit_node: Node3D = collider as Node3D
			if hit_node == _player:
				hit_target = true
			elif hit_node.is_in_group("damageable") and _is_hostile(hit_node):
				hit_target = true  # stray bolt into another enemy (FFA: anyone; TDM: other team)
			if hit_target and hit_node.has_method("apply_damage"):
				# Re-check target is still alive right before dealing damage.
				var target_dead: bool = (
					(hit_node.has_method("is_dead") and bool(hit_node.call("is_dead")))
					or ("_dead" in hit_node and bool(hit_node.get("_dead")))
				)
				if not target_dead:
					hit_node.apply_damage(_shot_damage, false, false, self)
		var scene := get_tree().current_scene
		if scene != null:
			var hit_normal: Vector3 = hit.get("normal", Vector3.UP) as Vector3
			AudioManager.broadcast_impacts([{"position": end_point, "normal": hit_normal, "category": category}])

	_spawn_plasma_tracer(muzzle, end_point)
	if _is_multiplayer() and _is_host():
		if _uses_replica_list():
			for pid: int in _live_replica_peers():
				_rpc_spawn_plasma_tracer.rpc_id(pid, muzzle, end_point)
		else:
			_rpc_spawn_plasma_tracer.rpc(muzzle, end_point)


@rpc("authority", "call_remote", "unreliable")
func _rpc_spawn_plasma_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	_spawn_plasma_tracer(from_pos, to_pos)
	if rig != null:
		rig.mark_shot()


# =========================================================================
#  v0.2.2 VISUAL COMBAT CUES (host -> clients) & BOSS PHASES
# =========================================================================

## Host: stream a visual cue so clients see the same telegraphs / flinches.
func _send_cue(cue: int, value: float = 0.0, dir: Vector3 = Vector3.ZERO) -> void:
	if not _is_multiplayer() or not _is_host():
		return
	if _uses_replica_list():
		for pid: int in _live_replica_peers():
			_rpc_combat_cue.rpc_id(pid, cue, value, dir)
	else:
		_rpc_combat_cue.rpc(cue, value, dir)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_combat_cue(cue: int, value: float, dir: Vector3) -> void:
	if _is_host() or _dead or rig == null:
		return
	match cue:
		Cue.AIM_ON:
			rig.clear_combat_pose()
			rig.set_aiming(true)
		Cue.AIM_OFF:
			rig.clear_combat_pose()
		Cue.WINDUP:
			rig.start_windup(clampf(value, 0.05, 1.5))
		Cue.RECOVER:
			rig.start_recovery(clampf(value, 0.05, 1.0))
		Cue.FLINCH, Cue.FLINCH_HEAD:
			rig.flash_damage(cue == Cue.FLINCH_HEAD)
			rig.play_hit_flinch(dir, clampf(value, 0.0, 1.5), cue == Cue.FLINCH_HEAD)


## Boss entry: hold position, crouch-and-rise power-up, glow surge, ground shockwave.
## Runs locally on every peer from _ready() (clients build the same tier), so no RPC.
func _begin_entry_telegraph() -> void:
	_entry_timer = ENTRY_TELEGRAPH_TIME
	rig.play_entry_telegraph(ENTRY_TELEGRAPH_TIME)
	rig.flash_color(Color(1.0, 0.2, 0.1), 0.6)
	_spawn_shockwave(Color(1.0, 0.165, 0.122), ENTRY_TELEGRAPH_TIME * 0.7, 7.0)
	if _boss_light != null:
		_boss_light.light_energy = 9.0


## Expanding emissive ground ring (visual only, freed with the bot).
func _spawn_shockwave(color: Color, duration: float, radius: float) -> void:
	if not is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	ring.name = "BossShockwave"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 6.0
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0.0, 0.06, 0.0)
	ring.scale = Vector3.ONE * 0.4
	add_child(ring)
	var tw := ring.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "scale", Vector3(radius, 1.0, radius), duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)


## Host: Juggernaut drops below 50% HP -> OVERCLOCKED phase.
## Shorter cooldown, longer & faster bursts, faster movement, presses forward.
## A short roar (no firing) telegraphs the shift first.
func _enter_overclock() -> void:
	if _overclocked or _dead:
		return
	_overclocked = true
	_burst_cooldown_duration *= 0.55
	_shot_interval *= 0.8
	_burst_size += 2
	_chase_speed *= 1.15
	_strafe_speed *= 1.2
	_windup_duration = maxf(WINDUP_MIN, _windup_duration * 0.8)
	_burst_shots_left = 0
	_windup_timer = 0.0
	_burst_cooldown = maxf(_burst_cooldown, OVERCLOCK_ROAR_TIME * 0.5)
	_phase_shift_timer = OVERCLOCK_ROAR_TIME
	_apply_overclock_visuals(true)
	phase_shifted.emit(self, "overclocked")
	if _is_multiplayer() and _is_host():
		if _uses_replica_list():
			for pid: int in _live_replica_peers():
				_rpc_boss_phase.rpc_id(pid, true)
		else:
			_rpc_boss_phase.rpc(true)


@rpc("authority", "call_remote", "reliable")
func _rpc_boss_phase(overclocked: bool) -> void:
	if _is_host():
		return
	_overclocked = overclocked
	_apply_overclock_visuals(overclocked)


func _apply_overclock_visuals(on: bool) -> void:
	if rig == null:
		return
	rig.set_overclock(on)
	if on:
		rig.play_entry_telegraph(OVERCLOCK_ROAR_TIME)  # roar pose
		rig.flash_color(OVERCLOCK_COLOR, 0.5)
		_spawn_shockwave(OVERCLOCK_COLOR, 0.6, 5.0)
	_set_boss_glow(on)


func _set_boss_glow(on: bool) -> void:
	var immune := arc_immunity > 0.0
	var cyan := Color(0.1, 0.85, 1.0)
	if _boss_light != null:
		_boss_light.light_color = cyan if immune else (OVERCLOCK_COLOR if on else Color(1.0, 0.14, 0.10))
		_boss_light.light_energy = 6.0 if on else 2.8
	if _aura_mat != null:
		var col: Color = cyan if immune else (OVERCLOCK_COLOR if on else Color(1.0, 0.165, 0.122))
		_aura_mat.albedo_color = col
		_aura_mat.emission = col
		_aura_mat.emission_energy_multiplier = 7.0 if on else 4.5


## Per-frame boss glow: entry flare fades out, overclocked aura spins and throbs.
func _tick_boss_visuals(delta: float) -> void:
	if _boss_light == null:
		return
	var base_energy: float = 6.0 if _overclocked else 2.8
	_boss_light.light_energy = move_toward(_boss_light.light_energy, base_energy, delta * 4.0)
	if _aura_ring != null:
		var spin: float = 4.0 if _overclocked else 0.8
		_aura_ring.rotation.y += delta * spin
		var throb: float = 1.0 + (0.12 if _overclocked else 0.04) * sin(Time.get_ticks_msec() * 0.008)
		_aura_ring.scale = Vector3(throb, 1.0, throb)


## Rotates `dir` by a random angle (up to max_angle radians) around a random axis
## perpendicular to it -> uniform-ish cone spread.
func _apply_spread(dir: Vector3, max_angle: float) -> Vector3:
	var perp := dir.cross(Vector3.UP)
	if perp.length_squared() < 0.0001:
		perp = dir.cross(Vector3.RIGHT)
	perp = perp.normalized().rotated(dir, randf() * TAU)
	return dir.rotated(perp, randf() * max_angle).normalized()


## Approximate gun position: chest height, slightly right and forward of the bot.
func _get_muzzle_position() -> Vector3:
	var b := global_transform.basis
	return global_position + Vector3.UP * (1.35 * _tier_scale) - b.z * (0.55 * _tier_scale) + b.x * (0.22 * _tier_scale)


## Glowing team-colored plasma beam + tiny muzzle flash light, both auto-freed.
func _spawn_plasma_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	# This runs once per shot on the host and each receiving replica.
	AudioManager.play_3d("gun_plasma", from_pos, 2.0, 1.0, 85.0)
	var scene := get_tree().current_scene
	if scene == null:
		return
	var bolt_color: Color = _get_plasma_color()
	var dist := from_pos.distance_to(to_pos)
	if dist > 0.2:
		var beam := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.035, dist)
		beam.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = bolt_color
		mat.emission_enabled = true
		mat.emission = bolt_color
		mat.emission_energy_multiplier = 6.0
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(beam)
		beam.global_position = from_pos.lerp(to_pos, 0.5)
		if absf(from_pos.direction_to(to_pos).dot(Vector3.UP)) < 0.99:
			beam.look_at(to_pos, Vector3.UP)
		get_tree().create_timer(0.07).timeout.connect(beam.queue_free)

	var flash := OmniLight3D.new()
	flash.light_color = bolt_color
	flash.light_energy = 2.5
	flash.omni_range = 3.0
	scene.add_child(flash)
	flash.global_position = from_pos
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)


# =========================================================================
#  HELPERS
# =========================================================================

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Smoothly yaws the bot toward a horizontal direction (model forward is -Z).
func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * _turn_speed, 0.0, 1.0))


## Keeps the head hitbox centred on the rig's animated head (lean / stagger),
## clamped so it never drifts more than a few cm from the standard position.
func _sync_head_hitbox() -> void:
	var local_head := to_local(rig.get_head_world_position())
	var standard := Vector3(0.0, HEAD_HEIGHT * _tier_scale, 0.0)
	var offset := local_head - standard
	if offset.length() > 0.15 * _tier_scale:
		offset = offset.normalized() * (0.15 * _tier_scale)
	_head_area.position = standard + offset


# =========================================================================
#  DAMAGE / STUN / DEATH
# =========================================================================

## Returns true when the damage was accepted (drives the shooter's hitmarker), false when
## rejected (already dead, or TDM friendly fire with friendly fire disabled).
func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> bool:
	if not Combat.accepts(self, attacker, amount):
		return false
	if _is_multiplayer() and not _is_host():
		return false

	var attacker_name: String = "YOU"
	var weapon_name: String = "AR-15"
	if attacker != null:
		if "display_name" in attacker and String(attacker.get("display_name")) != "":
			attacker_name = String(attacker.get("display_name"))
		elif "bot_name" in attacker and String(attacker.get("bot_name")) != "":
			attacker_name = String(attacker.get("bot_name"))
		if "_last_attack_weapon" in attacker and String(attacker.get("_last_attack_weapon")) != "":
			weapon_name = String(attacker.get("_last_attack_weapon"))
		elif attacker.is_in_group("biomech_bot"):
			weapon_name = "Plasma Burst"
	if is_explosive and weapon_name == "AR-15":
		weapon_name = "EXPLOSIVE"

	_apply_local_bot_damage(amount, is_headshot, is_explosive, attacker, attacker_name, weapon_name)
	return true


## Retired v0.4.0 endpoint. Only host-simulated attacks can damage bots.
@rpc("any_peer", "call_remote", "reliable")
func rpc_bot_damage(_amount: float, _head: bool, _explosive: bool, _name: String, _weapon: String) -> void:
	if multiplayer.is_server():
		MatchManager.note_rejected_net_hit(multiplayer.get_remote_sender_id(), "legacy_damage")


## Stable scoreboard id for whoever dealt the killing blow ("" if unknown).
func _entity_id_of(attacker: Node3D) -> String:
	if attacker == null or not is_instance_valid(attacker):
		return ""
	if attacker.has_method("get_entity_id"):
		return String(attacker.call("get_entity_id"))
	return ""


func _apply_local_bot_damage(
	amount: float,
	is_headshot: bool,
	is_explosive: bool,
	attacker: Node3D,
	attacker_name: String,
	weapon_name: String
) -> void:
	disrupted.emit()
	var dmg: float = amount * (2.0 if is_headshot else 1.0)
	if not is_headshot and armor > 0.0:
		var absorb_ratio: float = 0.40 if is_explosive else 0.65
		var absorbed: float = minf(armor, dmg * absorb_ratio)
		armor -= absorbed
		dmg -= absorbed

	hp -= dmg
	rig.flash_damage(is_headshot)

	if hp <= 0.0:
		_die(attacker, attacker_name, weapon_name, is_headshot)
		return

	# Host-confirmed hit: directional flinch (with a tiny VISUAL-only hitstop on the rig).
	var strength: float = clampf(amount / 25.0, 0.3, 1.3)
	var local_dir: Vector3 = Vector3(randf_range(-1.0, 1.0), 0.0, -1.0)
	if attacker != null and is_instance_valid(attacker) and attacker != self:
		local_dir = to_local(attacker.global_position)
	rig.play_hit_flinch(local_dir, strength, is_headshot)
	_send_cue(Cue.FLINCH_HEAD if is_headshot else Cue.FLINCH, strength, local_dir)

	if _is_juggernaut() and not _overclocked and hp <= _max_hp * OVERCLOCK_HP_FRACTION:
		_enter_overclock()

	# Getting shot reveals the shooter: flag them as a threat, and if we aren't
	# already fighting someone we can see, turn and hunt them down (unless dazed).
	if attacker != null and is_instance_valid(attacker) and attacker != self and _is_hostile(attacker):
		_threat_node = attacker
		_threat_timer = THREAT_MEMORY
		if _player == null or not _has_los or _player == attacker:
			_set_target(attacker, _player == attacker and _has_los)
			last_known_player_pos = attacker.global_position
			_memory_timer = MEMORY_TIME


## Arc only cancels a telegraphed attack or repair, never a boss phase.
func can_clamp() -> bool:
	return no_respawn and not _dead and arc_immunity <= 0.0 and _match_running() \
		and GameConfig.support_enabled(GameConfig.SupportTrial.ARC) \
		and (_windup_timer > 0.0 or (repair != null and repair.cable.visible))


func apply_clamp() -> void:
	if not can_clamp():
		return
	disrupted.emit()
	_windup_timer = 0.0
	_burst_shots_left = 0
	_burst_cooldown = _burst_cooldown_duration
	rig.start_recovery(RECOVERY_TIME)
	if _is_juggernaut():
		arc_immunity = 4.0
		_set_boss_glow(_overclocked)
	rig.flash_color(Color(0.2, 0.85, 1.0), 0.45)


func apply_flashbang(_origin: Vector3, _intensity: float) -> void:
	if _dead or not _is_host():
		return
	disrupted.emit()
	_stun_timer = STUN_TIME
	_set_state(State.STUNNED)
	rig.flash_stun()


func _die(
	attacker: Node3D,
	attacker_name: String = "",
	weapon_name: String = "",
	was_headshot: bool = false
) -> void:
	_echo = null
	_dead = true
	if repair != null:
		repair.cancel()
	_stun_timer = 0.0
	_burst_shots_left = 0
	velocity = Vector3.ZERO
	# Corpse no longer blocks shots or movement while it collapses.
	_body_shape.set_deferred("disabled", true)
	_head_shape.set_deferred("disabled", true)
	rig.play_death_collapse()

	var killer_id: String = _entity_id_of(attacker)
	if _is_multiplayer():
		if _is_host():
			# Unreliable snapshot for smoothness + reliable death so no client misses it.
			_send_sync(global_position, rotation.y, 0.0, false, true)
			if _uses_replica_list():
				for pid: int in _live_replica_peers():
					_rpc_bot_died.rpc_id(pid)
			else:
				_rpc_bot_died.rpc()
			var killer: String = attacker_name if attacker_name != "" else "PLAYER"
			var used_weapon: String = weapon_name if weapon_name != "" else "ELIMINATION"
			var mm := get_node_or_null("/root/MatchManager")
			if mm != null:
				if killer_id != "" and mm.has_method("record_kill_by_id"):
					mm.record_kill_by_id(killer_id, get_entity_id(), used_weapon, was_headshot)
				else:
					mm.record_kill(killer, get_entity_id(), used_weapon, was_headshot)
	else:
		if attacker != null and attacker.has_method("notify_kill"):
			attacker.notify_kill(bot_name, "", false, get_entity_id())
		elif attacker != null and attacker.is_in_group("biomech_bot"):
			var mm: Node = get_node_or_null("/root/MatchManager")
			if mm != null and mm.has_method("record_kill_by_id"):
				var used_weapon: String = weapon_name if weapon_name != "" else "Plasma Burst"
				mm.record_kill_by_id(killer_id, get_entity_id(), used_weapon, was_headshot)

	if no_respawn:
		bot_eliminated.emit(self)
		_schedule_free_corpse()
		return

	_schedule_hide_corpse()
	var respawn_timer := Timer.new()
	respawn_timer.one_shot = true
	respawn_timer.wait_time = RESPAWN_DELAY
	respawn_timer.autostart = true
	respawn_timer.timeout.connect(_on_respawn_timer.bind(respawn_timer))
	add_child(respawn_timer)


func _schedule_free_corpse() -> void:
	var free_timer := Timer.new()
	free_timer.one_shot = true
	free_timer.wait_time = CORPSE_TIME
	free_timer.autostart = true
	free_timer.timeout.connect(_on_free_corpse.bind(free_timer))
	add_child(free_timer)


func _on_free_corpse(t: Timer) -> void:
	if is_instance_valid(t):
		t.queue_free()
	if is_instance_valid(self):
		if _is_host():
			despawning.emit(self)
		queue_free()


func _schedule_hide_corpse() -> void:
	var hide_timer := Timer.new()
	hide_timer.one_shot = true
	hide_timer.wait_time = CORPSE_TIME
	hide_timer.autostart = true
	hide_timer.timeout.connect(_on_hide_corpse.bind(hide_timer))
	add_child(hide_timer)


func _on_hide_corpse(t: Timer) -> void:
	t.queue_free()
	if _dead:
		visible = false


func _on_respawn_timer(t: Timer) -> void:
	t.queue_free()
	_respawn()


func _respawn() -> void:
	if not is_instance_valid(self):
		return
	hp = _max_hp
	armor = _max_armor
	velocity = Vector3.ZERO
	global_position = _start_pos
	if objective != null:
		objective.routes.respawn(self)
	state = State.PATROL
	_memory_timer = 0.0
	_has_los = false
	_burst_shots_left = 0
	_burst_cooldown = 0.0
	_windup_timer = 0.0
	_player = null
	_threat_node = null
	_threat_timer = 0.0
	_entry_timer = 0.0
	_phase_shift_timer = 0.0
	if _overclocked:
		_overclocked = false
		_apply_tier_config()  # restores base stats (hp / armor are reset just below anyway)
		_apply_overclock_visuals(false)
	_route_index = 0
	_last_route_dist = INF
	_stuck_timer = 0.0
	rig.reset_pose()
	_head_area.position = Vector3(0.0, HEAD_HEIGHT * _tier_scale, 0.0)
	_body_shape.set_deferred("disabled", false)
	_head_shape.set_deferred("disabled", false)
	_dead = false
	visible = true
	if _is_multiplayer() and _is_host():
		_send_sync(global_position, rotation.y, 0.0, false, false)
		if _uses_replica_list():
			for pid: int in _live_replica_peers():
				_rpc_bot_respawned.rpc_id(pid, global_position, rotation.y)
		else:
			_rpc_bot_respawned.rpc(global_position, rotation.y)
