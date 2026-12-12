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
## - bots only ever damage the player (no friendly fire between bots)

const CharacterRigScript := preload("res://scripts/character_rig.gd")
const FxManagerScript := preload("res://scripts/fx_manager.gd")

## The four AI states. Only one is active at a time.
enum State { PATROL, CHASE, ATTACK, STUNNED }

@export var bot_name: String = "T-800 UNIT"
## Legacy fallback patrol: walk between spawn point and spawn + this offset.
## Only used when patrol_waypoints is empty.
@export var patrol_offset: Vector3 = Vector3(8, 0, 0)
## World-space waypoints the bot loops through while patrolling.
@export var patrol_waypoints: Array[Vector3] = []
## Cosmetic only: "Man" or "Woman" silhouette. Leave empty to auto-alternate per bot.
@export var gender: String = ""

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
const SIGHT_INTERVAL: float = 0.1    # LOS raycasts per second = 10 (cheap & responsive)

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

# --- Life cycle -------------------------------------------------------------
const STUN_TIME: float = 3.0
const HEAD_HEIGHT: float = 1.62   # default head-hitbox centre (matches the rig's head)
const RESPAWN_DELAY: float = 5.0
const CORPSE_TIME: float = 1.6    # how long the collapsed body stays visible

const PLASMA_COLOR := Color(1.0, 0.08, 0.06)

static var _spawn_counter: int = 0  # used to alternate Man / Woman bots

var hp: float = 100.0
var armor: float = 50.0
var state: State = State.PATROL
var last_known_player_pos: Vector3 = Vector3.ZERO

var _gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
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

var _burst_shots_left: int = 0
var _shot_timer: float = 0.0
var _burst_cooldown: float = 0.0
var _reaction_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0

var _dead: bool = false

var rig: CharacterRigScript  # typed via preload so it works before the class cache exists
var _body_shape: CollisionShape3D
var _head_area: Area3D
var _head_shape: CollisionShape3D


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("biomech_bot")
	_start_pos = global_position
	if gender == "":
		gender = "Man" if _spawn_counter % 2 == 0 else "Woman"
		_spawn_counter += 1
	_build_bot_nodes()
	_build_route()
	# Desync bots so they don't all strafe / fire in lock-step.
	_strafe_dir = 1.0 if randf() < 0.5 else -1.0
	_strafe_timer = randf_range(0.6, STRAFE_SWITCH_TIME)
	_sight_timer = randf_range(0.0, SIGHT_INTERVAL)

	# Shared MatchManager contract: register this bot as a combatant (scoreboard).
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("register_combatant"):
		mm.register_combatant(bot_name)


func _build_bot_nodes() -> void:
	# Main body capsule collider (unchanged from Milestone 1/2).
	_body_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	_body_shape.shape = cap
	_body_shape.position = Vector3(0, 0.9, 0)
	add_child(_body_shape)

	# Articulated Terminator-style visual rig (visual only, no collision).
	rig = CharacterRigScript.new()
	rig.name = "CharacterRig"
	add_child(rig)
	rig.setup(gender, "Biomech Infiltrator")

	# Dedicated headshot Area3D (2x damage, bypasses vest armor).
	# Must stay a DIRECT child of the bot: weapon_manager calls get_parent().apply_damage().
	_head_area = Area3D.new()
	_head_area.name = "HeadHitbox"
	_head_area.add_to_group("head_hitbox")
	_head_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.26
	_head_shape.shape = sphere
	_head_area.position = Vector3(0, HEAD_HEIGHT, 0)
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
	if _dead:
		return

	# Gravity keeps bots grounded on ramps, the overpass deck, and after respawn.
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = min(velocity.y, 0.0)

	# Match over? Freeze in place (still fall / animate idle) and stop firing.
	if not _match_running():
		velocity.x = 0.0
		velocity.z = 0.0
		_burst_shots_left = 0
		move_and_slide()
		rig.update_locomotion(delta, 0.0, state == State.STUNNED)
		_sync_head_hitbox()
		return

	_update_senses(delta)
	_update_state(delta)

	var desired := Vector3.ZERO  # horizontal velocity this frame
	match state:
		State.PATROL:
			desired = _tick_patrol(delta)
		State.CHASE:
			desired = _tick_chase(delta)
		State.ATTACK:
			desired = _tick_attack(delta)
		State.STUNNED:
			desired = Vector3.ZERO

	velocity.x = desired.x
	velocity.z = desired.z
	move_and_slide()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	rig.update_locomotion(delta, horiz_speed, state == State.STUNNED)
	_sync_head_hitbox()


## Returns false only when a MatchManager exists AND says the match has ended.
func _match_running() -> bool:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("is_match_active"):
		return bool(mm.is_match_active())
	return true


# =========================================================================
#  SENSES (find the player + line-of-sight)
# =========================================================================

## Looks up a living player and refreshes the cached line-of-sight result.
func _update_senses(delta: float) -> void:
	_memory_timer = max(0.0, _memory_timer - delta)
	_player = _find_live_player()
	if _player == null:
		_has_los = false
		_memory_timer = 0.0
		return

	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = SIGHT_INTERVAL
		_has_los = _distance_to_player() <= DETECT_RANGE and _check_line_of_sight(_player)

	if _has_los:
		last_known_player_pos = _player.global_position
		_memory_timer = MEMORY_TIME


## Returns the player node, or null if there is none / it is dead / hidden.
func _find_live_player() -> Node3D:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	if not p.visible:
		return null
	if p.has_method("is_dead") and p.is_dead():
		return null
	return p


func _distance_to_player() -> float:
	if _player == null:
		return INF
	return global_position.distance_to(_player.global_position)


## Raycast from the bot's eyes (1.5m) to the player's eyes (1.5m).
## True if nothing solid is in between (the first thing hit is the player).
func _check_line_of_sight(target: Node3D) -> bool:
	var from := global_position + Vector3.UP * EYE_HEIGHT
	var to := target.global_position + Vector3.UP * EYE_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	query.collide_with_areas = false  # ignore pickups & head hitboxes
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true  # nothing in the way at all
	return hit.get("collider") == target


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
	match new_state:
		State.ATTACK:
			# A beat to "acquire" the target before the first burst (fairness).
			# Shorter if the bot was already hunting you (it was expecting you).
			_reaction_timer = REACTION_DELAY if previous == State.PATROL else REACTION_DELAY * 0.5
		State.PATROL:
			_burst_shots_left = 0
			_last_route_dist = INF
			_stuck_timer = 0.0
		State.STUNNED:
			_burst_shots_left = 0
		_:
			pass


# --- PATROL -----------------------------------------------------------------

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
	return dir * PATROL_SPEED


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
	_face_direction(dir, delta)
	return dir * CHASE_SPEED


# --- ATTACK -----------------------------------------------------------------

func _tick_attack(delta: float) -> Vector3:
	if _player == null:
		return Vector3.ZERO

	var to_player := _flat(_player.global_position - global_position)
	var dist := to_player.length()
	var forward := to_player / dist if dist > 0.01 else _flat(-global_transform.basis.z)
	_face_direction(forward, delta)

	# Strafe: alternate left/right every ~1.8s, flipping early if a wall is close.
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_dir *= -1.0
		_strafe_timer = STRAFE_SWITCH_TIME + randf_range(-0.35, 0.35)
	var right := forward.cross(Vector3.UP).normalized()
	if _is_blocked(right * _strafe_dir, 1.4):
		_strafe_dir *= -1.0
		_strafe_timer = STRAFE_SWITCH_TIME
	var move := right * _strafe_dir * STRAFE_SPEED

	# Keep a comfortable fighting distance.
	if dist > PREFERRED_MAX_DIST:
		move += forward * STRAFE_SPEED * 0.6
	elif dist < PREFERRED_MIN_DIST and not _is_blocked(-forward, 1.2):
		move -= forward * STRAFE_SPEED * 0.6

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


## Burst-fire timing: 3 shots, 0.14s apart, then a 1.1s cooldown.
func _tick_weapon(delta: float) -> void:
	if _reaction_timer > 0.0:
		_reaction_timer -= delta
		return
	if _burst_shots_left <= 0:
		_burst_cooldown -= delta
		if _burst_cooldown <= 0.0:
			_burst_shots_left = BURST_SIZE
			_shot_timer = 0.0
		return

	_shot_timer -= delta
	if _shot_timer <= 0.0:
		_fire_plasma_shot()
		_burst_shots_left -= 1
		_shot_timer = SHOT_INTERVAL
		if _burst_shots_left <= 0:
			_burst_cooldown = BURST_COOLDOWN


## Fires one crimson plasma bolt at the player with slight random spread.
func _fire_plasma_shot() -> void:
	if _player == null or not is_instance_valid(_player):
		return

	var muzzle := _get_muzzle_position()
	# Aim at the player's chest, then nudge the direction inside a ~4 degree cone.
	var aim_point := _player.global_position + Vector3.UP * 1.1
	var dir := (aim_point - muzzle).normalized()
	dir = _apply_spread(dir, deg_to_rad(SPREAD_DEG))
	var max_dist := muzzle.distance_to(aim_point) + 6.0

	var query := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * max_dist)
	query.exclude = [get_rid(), _head_area.get_rid()]
	query.collide_with_areas = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)

	var end_point := muzzle + dir * max_dist
	if not hit.is_empty():
		end_point = hit["position"]
		var collider: Object = hit.get("collider")
		var hit_player := collider == _player
		if hit_player and _player.has_method("apply_damage"):
			# Re-check the player is still alive right before dealing damage.
			if not (_player.has_method("is_dead") and _player.is_dead()):
				_player.apply_damage(SHOT_DAMAGE, false, false, self)
		var scene := get_tree().current_scene
		if scene != null:
			FxManagerScript.spawn_impact_sparks(scene, end_point, hit.get("normal", Vector3.UP), hit_player)

	_spawn_plasma_tracer(muzzle, end_point)

	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_gunshot"):
		am.play_gunshot("MP5")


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
	return global_position + Vector3.UP * 1.35 - b.z * 0.55 + b.x * 0.22


## Glowing crimson plasma beam + tiny muzzle flash light, both auto-freed.
func _spawn_plasma_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var dist := from_pos.distance_to(to_pos)
	if dist > 0.2:
		var beam := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.035, dist)
		beam.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = PLASMA_COLOR
		mat.emission_enabled = true
		mat.emission = PLASMA_COLOR
		mat.emission_energy_multiplier = 6.0
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.add_child(beam)
		beam.global_position = from_pos.lerp(to_pos, 0.5)
		if absf(from_pos.direction_to(to_pos).dot(Vector3.UP)) < 0.99:
			beam.look_at(to_pos, Vector3.UP)
		get_tree().create_timer(0.07).timeout.connect(beam.queue_free)

	var flash := OmniLight3D.new()
	flash.light_color = PLASMA_COLOR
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
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * TURN_SPEED, 0.0, 1.0))


## Keeps the head hitbox centred on the rig's animated head (lean / stagger),
## clamped so it never drifts more than a few cm from the standard position.
func _sync_head_hitbox() -> void:
	var local_head := to_local(rig.get_head_world_position())
	var standard := Vector3(0, HEAD_HEIGHT, 0)
	var offset := local_head - standard
	if offset.length() > 0.15:
		offset = offset.normalized() * 0.15
	_head_area.position = standard + offset


# =========================================================================
#  DAMAGE / STUN / DEATH
# =========================================================================

func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> void:
	if _dead:
		return

	var dmg := amount * (2.0 if is_headshot else 1.0)
	if not is_headshot and armor > 0.0:
		var absorb_ratio := 0.40 if is_explosive else 0.65
		var absorbed: float = min(armor, dmg * absorb_ratio)
		armor -= absorbed
		dmg -= absorbed

	hp -= dmg
	rig.flash_damage(is_headshot)

	if hp <= 0.0:
		_die(attacker)
		return

	# Getting shot reveals the shooter: hunt them down (unless dazed).
	if attacker != null and is_instance_valid(attacker) and attacker.is_in_group("player"):
		last_known_player_pos = attacker.global_position
		_memory_timer = MEMORY_TIME


func apply_flashbang(_origin: Vector3, _intensity: float) -> void:
	if _dead:
		return
	_stun_timer = STUN_TIME
	_set_state(State.STUNNED)
	rig.flash_color(Color(0.6, 0.85, 1.0), 0.4)


func _die(attacker: Node3D) -> void:
	_dead = true
	_stun_timer = 0.0
	_burst_shots_left = 0
	velocity = Vector3.ZERO
	# Corpse no longer blocks shots or movement while it collapses.
	_body_shape.set_deferred("disabled", true)
	_head_shape.set_deferred("disabled", true)
	rig.play_death_collapse()
	if attacker and attacker.has_method("notify_kill"):
		attacker.notify_kill(bot_name)

	get_tree().create_timer(CORPSE_TIME).timeout.connect(func():
		if is_instance_valid(self) and _dead:
			visible = false
	)
	get_tree().create_timer(RESPAWN_DELAY).timeout.connect(_respawn)


func _respawn() -> void:
	if not is_instance_valid(self):
		return
	hp = 100.0
	armor = 50.0
	velocity = Vector3.ZERO
	global_position = _start_pos
	state = State.PATROL
	_memory_timer = 0.0
	_has_los = false
	_burst_shots_left = 0
	_burst_cooldown = 0.0
	_reaction_timer = 0.0
	_route_index = 0
	_last_route_dist = INF
	_stuck_timer = 0.0
	rig.reset_pose()
	_head_area.position = Vector3(0, HEAD_HEIGHT, 0)
	_body_shape.set_deferred("disabled", false)
	_head_shape.set_deferred("disabled", false)
	_dead = false
	visible = true
