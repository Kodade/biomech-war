extends CharacterBody3D
## First-person Tactical-Arcade Player Controller for BioMech War.
## Equal hitbox & movement speed regardless of Man/Woman or Skin choice.

const WeaponManagerScript := preload("res://scripts/weapon_manager.gd")
const HudScript := preload("res://scripts/hud.gd")

const WALK_SPEED: float = 6.2
const SPRINT_SPEED: float = 9.2
const CROUCH_SPEED: float = 3.6
const JUMP_VELOCITY: float = 5.4
const MOUSE_SENSITIVITY: float = 0.0022

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var hp: float = 100.0
var armor: float = 0.0
var spawn_position: Vector3 = Vector3(0, 2, 18)

var head_pivot: Node3D
var camera: Camera3D
var weapon_manager: Node3D
var hud: CanvasLayer
var _collider: CollisionShape3D
var _footstep_timer: float = 0.0
var _last_attack_weapon: String = "AR-15"
var _last_attack_headshot: bool = false


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("player")
	spawn_position = global_position
	_build_player_nodes()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_player_nodes() -> void:
	# Standardized fair PvP capsule collider
	_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	_collider.shape = cap
	_collider.position = Vector3(0, 0.9, 0)
	add_child(_collider)

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 1.6, 0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.fov = 78.0
	head_pivot.add_child(camera)

	weapon_manager = Node3D.new()
	weapon_manager.set_script(WeaponManagerScript)
	camera.add_child(weapon_manager)

	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	add_child(hud)

	weapon_manager.weapon_updated.connect(hud.update_weapon)
	weapon_manager.hit_confirmed.connect(hud.show_hitmarker)
	weapon_manager.weapon_fired.connect(hud.bloom_crosshair)
	weapon_manager.setup(camera, self)
	_last_attack_weapon = weapon_manager.get_current_weapon_name()
	hud.update_vitals(hp, armor)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head_pivot.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		head_pivot.rotation.x = clamp(head_pivot.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var crouching := Input.is_action_pressed("crouch")
	var is_ads := Input.is_action_pressed("ads")
	var sprinting := Input.is_action_pressed("sprint") and not crouching and not is_ads
	var speed := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)

	# Smooth camera height for crouch & FOV for ADS
	var target_eye_y := 1.05 if crouching else 1.6
	head_pivot.position.y = lerp(head_pivot.position.y, target_eye_y, delta * 12.0)
	var target_fov := 56.0 if is_ads else 78.0
	camera.fov = lerp(camera.fov, target_fov, delta * 12.0)
	hud.set_ads(is_ads)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	if move_dir != Vector3.ZERO:
		velocity.x = move_dir.x * speed
		velocity.z = move_dir.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 10.0 * delta)

	move_and_slide()

	# Footstep cadence while moving on the floor
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.8:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			var am := get_node_or_null("/root/AudioManager")
			if am != null:
				am.play_footstep(sprinting)
			_footstep_timer = 0.32 if sprinting else (0.58 if crouching else 0.45)
	else:
		_footstep_timer = min(_footstep_timer, 0.1)


func apply_recoil(amount: float) -> void:
	head_pivot.rotation.x = clamp(head_pivot.rotation.x + amount, deg_to_rad(-85.0), deg_to_rad(85.0))


func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, _attacker: Node3D) -> void:
	var dmg := amount * (2.0 if is_headshot else 1.0)
	if not is_headshot and armor > 0.0:
		var absorb_ratio := 0.40 if is_explosive else 0.65
		var absorbed: float = min(armor, dmg * absorb_ratio)
		armor -= absorbed
		dmg -= absorbed
		if absorbed > 0.0:
			var broke := armor <= 0.0
			var am := get_node_or_null("/root/AudioManager")
			if am != null:
				am.play_armor_hit(broke)

	hp = max(0.0, hp - dmg)
	hud.update_vitals(hp, armor)
	hud.trigger_damage_flash()

	if hp <= 0.0:
		GameConfig.deaths += 1
		hp = 100.0
		armor = 0.0
		global_position = spawn_position
		hud.update_vitals(hp, armor)
		hud.show_toast("RESPAWNED IN SECTOR 7")


func apply_flashbang(origin: Vector3, intensity: float) -> void:
	var to_flash := (origin - camera.global_position).normalized()
	var look_dot := (-camera.global_transform.basis.z).dot(to_flash)
	var final_intensity := intensity if look_dot > 0.25 else intensity * 0.35
	hud.trigger_flashbang(final_intensity)
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_flashbang(final_intensity)


func collect_pickup(pickup_type: String) -> bool:
	var collected := false
	match pickup_type:
		"vest":
			if armor >= 100.0:
				return false
			armor = 100.0
			hud.update_vitals(hp, armor)
			hud.show_toast("BULLETPROOF VEST EQUIPPED (+100 ARMOR)")
			collected = true
		"rpg":
			weapon_manager.grant_rpg()
			hud.show_toast("RPG-7 ACQUIRED!")
			collected = true
		"ammo":
			weapon_manager.resupply_ammo()
			hud.show_toast("AMMO & TACTICALS RESUPPLIED")
			collected = true
	if collected:
		var am := get_node_or_null("/root/AudioManager")
		if am != null:
			am.play_pickup(pickup_type)
	return collected


## Records the weapon & headshot flag right before dealing damage so notify_kill()
## can populate the HUD Kill Feed even when called with only bot_name.
func set_last_attack_context(weapon_name: String, is_headshot: bool) -> void:
	_last_attack_weapon = weapon_name
	_last_attack_headshot = is_headshot


func notify_kill(bot_name: String, weapon_name: String = "", is_headshot: bool = false) -> void:
	GameConfig.kills += 1
	hud.update_score()
	var used_weapon := weapon_name if weapon_name != "" else _last_attack_weapon
	var was_headshot := is_headshot if weapon_name != "" else _last_attack_headshot
	_last_attack_headshot = false
	hud.add_kill_feed_entry("YOU", used_weapon, bot_name, was_headshot)
	hud.show_toast("ELIMINATED %s" % bot_name, 2.0)
