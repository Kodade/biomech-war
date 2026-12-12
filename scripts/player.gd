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
const RESPAWN_DELAY: float = 3.0
## Weapon viewmodel hip position (mirrors weapon_manager.gd _hip_pos). The first-person
## sleeves are authored relative to this so they ride along with ADS / recoil / reload.
const FP_HIP_POS: Vector3 = Vector3(0.26, -0.22, -0.45)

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
var _fp_sleeves: Node3D  # cosmetic first-person forearms (Milestone 3B)
var _dead: bool = false
var _respawn_timer: float = 0.0
var _last_killer_name: String = "BIOMECH"
var _paused: bool = false
var _match_ended: bool = false


func is_dead() -> bool:
	return _dead


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("player")
	spawn_position = global_position
	_build_player_nodes()
	_connect_match_manager()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.disconnect(_on_match_ended)


func _connect_match_manager() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm == null:
		return
	if not mm.is_match_active():
		mm.start_match()
	mm.register_combatant("YOU")
	if not mm.match_ended.is_connected(_on_match_ended):
		mm.match_ended.connect(_on_match_ended)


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
	hud.resume_requested.connect(_on_resume_requested)
	weapon_manager.setup(camera, self)
	_last_attack_weapon = weapon_manager.get_current_weapon_name()
	hud.update_vitals(hp, armor)

	_build_fp_sleeves()


# ---------------------------------------------------------------------------
# First-person forearm sleeves (Milestone 3B) — COSMETIC ONLY.
# Two forearms sit at the lower-left / lower-right of the screen, below the weapon
# viewmodel, styled from GameConfig.character_gender / character_skin. They have no
# collision and never touch the fair-PvP capsule above.
# ---------------------------------------------------------------------------
func _build_fp_sleeves() -> void:
	_fp_sleeves = Node3D.new()
	_fp_sleeves.name = "FPSleeves"
	camera.add_child(_fp_sleeves)

	var is_woman := GameConfig.character_gender == "Woman"
	var is_biomech := GameConfig.character_skin == "Biomech Infiltrator"
	var radius: float = 0.042 if is_woman else 0.05  # slimmer forearm silhouette for Woman

	var sleeve_mat: StandardMaterial3D
	var cuff_mat: StandardMaterial3D
	var hand_mat: StandardMaterial3D
	var led_mat: StandardMaterial3D = null
	if is_biomech:
		sleeve_mat = _fp_mat(Color(0.74, 0.76, 0.8), 1.0, 0.18)   # chrome cybernetic forearm
		cuff_mat = _fp_mat(Color(0.1, 0.1, 0.11), 0.45, 0.55)    # dark synthetic plating
		hand_mat = _fp_mat(Color(0.6, 0.62, 0.66), 1.0, 0.25)    # chrome fingers
		led_mat = _fp_mat(Color(1.0, 0.08, 0.06), 0.0, 0.5)
		led_mat.emission_enabled = true
		led_mat.emission = Color(1.0, 0.08, 0.06)
		led_mat.emission_energy_multiplier = 3.5
	else:
		sleeve_mat = _fp_mat(Color(0.24, 0.27, 0.2), 0.0, 0.9)    # tactical olive sleeve
		cuff_mat = _fp_mat(Color(0.2, 0.23, 0.27), 0.0, 0.85)    # slate cuff
		hand_mat = _fp_mat(Color(0.07, 0.07, 0.07), 0.0, 0.8)    # black tactical glove

	# Right hand on the pistol grip, elbow dropping to the lower-right corner.
	_add_fp_forearm(Vector3(0.26, -0.28, -0.36), Vector3(0.38, -0.44, -0.1),
		radius, sleeve_mat, cuff_mat, hand_mat, led_mat, is_biomech)
	# Left hand under the handguard, elbow dropping to the lower-left.
	_add_fp_forearm(Vector3(0.24, -0.27, -0.62), Vector3(0.0, -0.46, -0.4),
		radius, sleeve_mat, cuff_mat, hand_mat, led_mat, is_biomech)


func _add_fp_forearm(hand_pos: Vector3, elbow_pos: Vector3, radius: float,
		sleeve_mat: StandardMaterial3D, cuff_mat: StandardMaterial3D,
		hand_mat: StandardMaterial3D, led_mat: StandardMaterial3D, is_biomech: bool) -> void:
	var arm := Node3D.new()
	# Local -Z points from the hand back toward the elbow.
	arm.transform = Transform3D(Basis.looking_at(elbow_pos - hand_pos, Vector3.UP), hand_pos)
	_fp_sleeves.add_child(arm)
	var length := hand_pos.distance_to(elbow_pos) + 0.08  # runs slightly off-screen

	var fore := CylinderMesh.new()
	fore.top_radius = radius * (0.8 if is_biomech else 1.0)
	fore.bottom_radius = radius * (0.95 if is_biomech else 1.15)
	fore.height = length
	fore.radial_segments = 12
	_fp_part(arm, fore, Vector3(0, 0, -length * 0.5), Vector3(-PI * 0.5, 0, 0), sleeve_mat)

	# Cuff / synthetic plate ring near the wrist.
	var cuff := CylinderMesh.new()
	cuff.top_radius = radius * 1.18
	cuff.bottom_radius = radius * 1.18
	cuff.height = 0.07 if not is_biomech else 0.12
	cuff.radial_segments = 12
	_fp_part(arm, cuff, Vector3(0, 0, -0.07 if not is_biomech else -0.14), Vector3(-PI * 0.5, 0, 0), cuff_mat)

	# Hand / glove block wrapping the grip.
	var hand := BoxMesh.new()
	hand.size = Vector3(radius * 1.9, radius * 1.5, 0.09)
	_fp_part(arm, hand, Vector3(0, 0, 0.01), Vector3.ZERO, hand_mat)

	# Subtle crimson wrist LED for Biomech Infiltrators.
	if led_mat != null:
		var led := BoxMesh.new()
		led.size = Vector3(0.018, 0.008, 0.03)
		_fp_part(arm, led, Vector3(0, radius * 1.2, -0.06), Vector3.ZERO, led_mat)


func _fp_part(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _fp_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _process(delta: float) -> void:
	# Sleeves ride rigidly with the weapon viewmodel (hip / ADS / recoil / reload tilt)
	# by copying its transform relative to the hip pose. Read-only: weapon_manager is
	# never modified from here.
	if _fp_sleeves != null and weapon_manager != null:
		var hip_offset: Vector3 = weapon_manager.get("_hip_pos") if "_hip_pos" in weapon_manager else FP_HIP_POS
		_fp_sleeves.transform = weapon_manager.transform * Transform3D(Basis.IDENTITY, -hip_offset)

	# 3-second respawn countdown while eliminated
	if _dead and not _match_ended:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn()
		else:
			hud.show_respawn_banner(_last_killer_name, _respawn_timer)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not _dead and not _paused and not _match_ended and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
			head_pivot.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
			head_pivot.rotation.x = clamp(head_pivot.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if not _match_ended:
			_set_paused(not _paused)
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _dead or _paused or _match_ended:
		return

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


func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> void:
	if _dead or _match_ended:
		return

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
		var killer_name := "BIOMECH"
		if attacker != null and "bot_name" in attacker and String(attacker.bot_name) != "":
			killer_name = String(attacker.bot_name)
		_die(killer_name, is_headshot)


func _die(killer_name: String, is_headshot: bool = false) -> void:
	_dead = true
	_respawn_timer = RESPAWN_DELAY
	_last_killer_name = killer_name
	GameConfig.deaths += 1
	velocity = Vector3.ZERO

	if weapon_manager != null:
		weapon_manager.set_process(false)
		weapon_manager.visible = false
	if _fp_sleeves != null:
		_fp_sleeves.visible = false

	hud.show_respawn_banner(_last_killer_name, _respawn_timer)
	hud.add_kill_feed_entry(killer_name, "ELIMINATION", "YOU", is_headshot)

	var mm := get_node_or_null("/root/MatchManager")
	if mm != null:
		mm.record_kill(killer_name, "YOU")


func _respawn() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if _match_ended or (mm != null and not mm.is_match_active()):
		return

	_dead = false
	hp = 100.0
	armor = 0.0
	velocity = Vector3.ZERO
	global_position = _pick_respawn_position()

	if weapon_manager != null:
		weapon_manager.visible = true
		weapon_manager.set_process(not _paused and not _match_ended)
	if _fp_sleeves != null:
		_fp_sleeves.visible = true

	hud.hide_respawn_banner()
	hud.update_vitals(hp, armor)
	hud.show_toast("RESPAWNED IN SECTOR 7", 2.0)


func _pick_respawn_position() -> Vector3:
	var scene := get_tree().current_scene
	if scene == null or not scene.has_method("get_player_spawn_points"):
		return spawn_position

	var points: Array = scene.get_player_spawn_points()
	if points.is_empty():
		return spawn_position

	# Collect active enemy positions so we can pick the safest/farthest spawn point
	var enemy_positions: Array[Vector3] = []
	for node in get_tree().get_nodes_in_group("damageable"):
		if node == self or not (node is Node3D):
			continue
		if node.has_method("is_dead") and node.is_dead():
			continue
		if "_dead" in node and bool(node.get("_dead")):
			continue
		enemy_positions.append((node as Node3D).global_position)

	if enemy_positions.is_empty():
		return points[0] as Vector3

	var best_point: Vector3 = points[0] as Vector3
	var best_min_dist: float = -1.0
	for raw_pt in points:
		var pt: Vector3 = raw_pt as Vector3
		var nearest_enemy_dist: float = INF
		for enemy_pos in enemy_positions:
			nearest_enemy_dist = minf(nearest_enemy_dist, pt.distance_to(enemy_pos))
		if nearest_enemy_dist > best_min_dist:
			best_min_dist = nearest_enemy_dist
			best_point = pt
	return best_point


func _set_paused(paused: bool) -> void:
	if _match_ended:
		return
	_paused = paused
	hud.show_pause_menu(_paused)
	if weapon_manager != null:
		weapon_manager.set_process(not _paused and not _dead and not _match_ended)
	if _paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Pause the scene tree in solo play so bots and match timer freeze while paused
	if multiplayer.get_peers().is_empty():
		get_tree().paused = _paused


func _on_resume_requested() -> void:
	_set_paused(false)


func _on_match_ended(winner_name: String, player_won: bool) -> void:
	_match_ended = true
	_paused = false
	get_tree().paused = false
	velocity = Vector3.ZERO
	if weapon_manager != null:
		weapon_manager.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_pause_menu(false)
	hud.hide_respawn_banner()

	var mm := get_node_or_null("/root/MatchManager")
	var board: Array[Dictionary] = mm.get_scoreboard_sorted() if mm != null else []
	hud.show_end_of_match(winner_name, player_won, board)


func apply_flashbang(origin: Vector3, intensity: float) -> void:
	if _dead or _match_ended:
		return
	var to_flash := (origin - camera.global_position).normalized()
	var look_dot := (-camera.global_transform.basis.z).dot(to_flash)
	var final_intensity := intensity if look_dot > 0.25 else intensity * 0.35
	hud.trigger_flashbang(final_intensity)
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_flashbang(final_intensity)


func collect_pickup(pickup_type: String) -> bool:
	if _dead or _match_ended:
		return false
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

	var mm := get_node_or_null("/root/MatchManager")
	if mm != null:
		mm.record_kill("YOU", bot_name, used_weapon, was_headshot)
