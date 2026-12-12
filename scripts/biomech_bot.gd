extends CharacterBody3D
## Biomech Patrol Bot / Target Dummy for Sector 7 Ruins.
## Supports 100 HP + 50 Armor, 2x headshot hitbox, flashbang stun, and respawn.
##
## Milestone 3B: the old plain capsule + visor box is replaced by an articulated
## CharacterRig (chrome endoskeleton, crimson optics, chest power core) that walks,
## staggers when flashbanged, flashes on hits, and collapses on death.
##
## The COLLISION is unchanged on purpose: the same CapsuleShape3D body collider and
## the same "head_hitbox" Area3D sphere, so headshots behave exactly as before.

const CharacterRigScript := preload("res://scripts/character_rig.gd")

@export var bot_name: String = "T-800 UNIT"
@export var patrol_offset: Vector3 = Vector3(8, 0, 0)
## Cosmetic only: "Man" or "Woman" silhouette. Leave empty to auto-alternate per bot.
@export var gender: String = ""

const PATROL_SPEED: float = 3.0
const HEAD_HEIGHT: float = 1.62   # default head-hitbox centre (matches the rig's head)
const RESPAWN_DELAY: float = 5.0
const CORPSE_TIME: float = 1.6    # how long the collapsed body stays visible

static var _spawn_counter: int = 0  # used to alternate Man / Woman bots

var hp: float = 100.0
var armor: float = 50.0
var _start_pos: Vector3
var _patrol_dir: float = 1.0
var _stun_timer: float = 0.0
var _dead: bool = false

var rig: CharacterRigScript  # typed via preload so it works before the class cache exists
var _body_shape: CollisionShape3D
var _head_area: Area3D
var _head_shape: CollisionShape3D


func _ready() -> void:
	add_to_group("damageable")
	_start_pos = global_position
	if gender == "":
		gender = "Man" if _spawn_counter % 2 == 0 else "Woman"
		_spawn_counter += 1
	_build_bot_nodes()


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


func _physics_process(delta: float) -> void:
	if _dead:
		return

	var horiz_speed := 0.0
	if _stun_timer > 0.0:
		_stun_timer -= delta
	else:
		var target := _start_pos + (patrol_offset if _patrol_dir > 0.0 else Vector3.ZERO)
		var diff := target - global_position
		diff.y = 0.0
		if diff.length() < 0.4:
			_patrol_dir *= -1.0
		else:
			var move := diff.normalized() * PATROL_SPEED
			velocity.x = move.x
			velocity.z = move.z
			look_at(global_position + move, Vector3.UP)
			move_and_slide()
			horiz_speed = Vector2(velocity.x, velocity.z).length()

	rig.update_locomotion(delta, horiz_speed, _stun_timer > 0.0)
	_sync_head_hitbox()


## Keeps the head hitbox centred on the rig's animated head (lean / stagger),
## clamped so it never drifts more than a few cm from the standard position.
func _sync_head_hitbox() -> void:
	var local_head := to_local(rig.get_head_world_position())
	var standard := Vector3(0, HEAD_HEIGHT, 0)
	var offset := local_head - standard
	if offset.length() > 0.15:
		offset = offset.normalized() * 0.15
	_head_area.position = standard + offset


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


func apply_flashbang(_origin: Vector3, _intensity: float) -> void:
	if _dead:
		return
	_stun_timer = 3.0
	rig.flash_color(Color(0.6, 0.85, 1.0), 0.4)


func _die(attacker: Node3D) -> void:
	_dead = true
	_stun_timer = 0.0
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
	_patrol_dir = 1.0
	rig.reset_pose()
	_head_area.position = Vector3(0, HEAD_HEIGHT, 0)
	_body_shape.set_deferred("disabled", false)
	_head_shape.set_deferred("disabled", false)
	_dead = false
	visible = true
