extends Node3D
## Manages all 6 weapon & tactical slots for BioMech War:
## [1] AR-15, [2] MP5, [3] 1911 .45, [4] RPG, [5] Frag Grenade, [6] Flashbang.

const RocketScript := preload("res://scripts/projectile_rocket.gd")
const GrenadeScript := preload("res://scripts/projectile_grenade.gd")
const FxManagerScript := preload("res://scripts/fx_manager.gd")
const WeaponModelsScript := preload("res://scripts/weapon_models.gd")

signal weapon_updated(weapon_name: String, mag: int, reserve: int, is_reloading: bool)
signal hit_confirmed(is_headshot: bool)
signal weapon_fired(recoil_amount: float)

var camera: Camera3D
var owner_player: CharacterBody3D

# Weapon definitions matching docs/DESIGN.md
var weapons: Dictionary = {
	1: {
		"name": "AR-15",
		"type": "hitscan",
		"auto": true,
		"damage": 28.0,
		"fire_rate": 60.0 / 650.0,
		"mag_size": 30,
		"mag": 30,
		"reserve": 120,
		"reload_time": 1.9,
		"recoil": 0.018,
		"unlocked": true,
		"model_id": "ar15",
		"hip_pos": Vector3(0.24, -0.20, -0.44),
		"ads_pos": Vector3(0.0, -0.082, -0.28),
	},
	2: {
		"name": "MP5",
		"type": "hitscan",
		"auto": true,
		"damage": 20.0,
		"fire_rate": 60.0 / 850.0,
		"mag_size": 30,
		"mag": 30,
		"reserve": 150,
		"reload_time": 1.6,
		"recoil": 0.012,
		"unlocked": true,
		"model_id": "mp5",
		"hip_pos": Vector3(0.23, -0.19, -0.40),
		"ads_pos": Vector3(0.0, -0.058, -0.26),
	},
	3: {
		"name": "1911 .45",
		"type": "hitscan",
		"auto": false,
		"damage": 38.0,
		"fire_rate": 60.0 / 320.0,
		"mag_size": 8,
		"mag": 8,
		"reserve": 40,
		"reload_time": 1.3,
		"recoil": 0.024,
		"unlocked": true,
		"model_id": "pistol_1911",
		"hip_pos": Vector3(0.22, -0.18, -0.38),
		"ads_pos": Vector3(0.0, -0.052, -0.32),
	},
	4: {
		"name": "RPG-7",
		"type": "rocket",
		"auto": false,
		"damage": 125.0,
		"fire_rate": 1.4,
		"mag_size": 1,
		"mag": 0,
		"reserve": 0,
		"reload_time": 2.4,
		"recoil": 0.06,
		"unlocked": false,
		"model_id": "rpg7",
		"hip_pos": Vector3(0.28, -0.21, -0.44),
		"ads_pos": Vector3(0.058, -0.068, -0.26),
	},
	5: {
		"name": "FRAG GRENADE",
		"type": "frag",
		"auto": false,
		"damage": 105.0,
		"fire_rate": 0.9,
		"mag_size": 1,
		"mag": 1,
		"reserve": 0,
		"reload_time": 0.4,
		"recoil": 0.01,
		"unlocked": true,
		"model_id": "frag",
		"hip_pos": Vector3(0.24, -0.22, -0.40),
		"ads_pos": Vector3(0.14, -0.16, -0.34),
	},
	6: {
		"name": "FLASHBANG",
		"type": "flash",
		"auto": false,
		"damage": 0.0,
		"fire_rate": 0.9,
		"mag_size": 1,
		"mag": 1,
		"reserve": 0,
		"reload_time": 0.4,
		"recoil": 0.01,
		"unlocked": true,
		"model_id": "flashbang",
		"hip_pos": Vector3(0.24, -0.22, -0.40),
		"ads_pos": Vector3(0.14, -0.16, -0.34),
	},
}

var current_slot: int = 1
var _cooldown: float = 0.0
var _reloading: bool = false
var _viewmodel_root: Node3D
var _active_muzzle: Node3D = null
var _muzzle_light: OmniLight3D
var _muzzle_flash_timer: float = 0.0
var _hip_pos: Vector3 = Vector3(0.24, -0.20, -0.44)
var _ads_pos: Vector3 = Vector3(0.0, -0.082, -0.28)
var _base_pos: Vector3 = Vector3(0.24, -0.20, -0.44)
var _recoil_offset: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _reload_blend: float = 0.0


func setup(p_camera: Camera3D, p_player: CharacterBody3D) -> void:
	camera = p_camera
	owner_player = p_player

	# Equip the player's chosen starting primary
	if GameConfig.starting_primary == "MP5":
		current_slot = 2
	else:
		current_slot = 1

	# Container node that holds the active multi-part weapon model (or .glb override)
	_viewmodel_root = Node3D.new()
	_viewmodel_root.name = "ViewmodelRoot"
	add_child(_viewmodel_root)

	# Muzzle flash light attached to the weapon rig (flashes briefly on hitscan fire)
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.78, 0.35)
	_muzzle_light.light_energy = 6.5
	_muzzle_light.omni_range = 7.0
	_muzzle_light.position = Vector3(0.0, 0.04, -0.45)
	_muzzle_light.visible = false
	add_child(_muzzle_light)

	_refresh_viewmodel()
	_base_pos = _hip_pos
	position = _hip_pos
	_emit_state()


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta

	# Turn off muzzle flash light after its ~0.05s burst
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0 and _muzzle_light:
			_muzzle_light.visible = false

	# Smooth ADS interpolation, recoil recovery, and reload tilt animation
	var is_ads := Input.is_action_pressed("ads") and not _reloading
	var target_pos := _ads_pos if is_ads else _hip_pos
	_base_pos = _base_pos.lerp(target_pos, delta * 14.0)

	_recoil_offset = _recoil_offset.lerp(Vector3.ZERO, delta * 16.0)
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, delta * 14.0)

	var target_reload := 1.0 if _reloading else 0.0
	_reload_blend = lerp(_reload_blend, target_reload, delta * 10.0)

	# Reload tilts the weapon down-left smoothly while swapping magazines
	var reload_pos := Vector3(-0.08, -0.11, 0.05) * _reload_blend
	var reload_rot := Vector3(deg_to_rad(-22.0), deg_to_rad(18.0), deg_to_rad(28.0)) * _reload_blend

	position = _base_pos + reload_pos + _recoil_offset
	rotation = reload_rot + _recoil_rot

	_handle_slot_keys()
	_handle_quick_throws()
	_handle_reload()
	_handle_firing()


func _handle_slot_keys() -> void:
	for slot in range(1, 7):
		if Input.is_action_just_pressed("slot_%d" % slot):
			switch_slot(slot)


func switch_slot(slot: int) -> void:
	if not weapons.has(slot):
		return
	var w: Dictionary = weapons[slot]
	if not w["unlocked"]:
		return
	if slot == current_slot:
		return
	_reloading = false
	current_slot = slot
	_refresh_viewmodel()
	_emit_state()


func _handle_quick_throws() -> void:
	if Input.is_action_just_pressed("quick_frag") and weapons[5]["mag"] > 0:
		_throw_grenade(false)
		weapons[5]["mag"] -= 1
		if current_slot == 5:
			_emit_state()
	elif Input.is_action_just_pressed("quick_flash") and weapons[6]["mag"] > 0:
		_throw_grenade(true)
		weapons[6]["mag"] -= 1
		if current_slot == 6:
			_emit_state()


func _handle_reload() -> void:
	if not Input.is_action_just_pressed("reload") or _reloading:
		return
	var w: Dictionary = weapons[current_slot]
	if w["type"] in ["frag", "flash"]:
		return
	if w["mag"] >= w["mag_size"] or w["reserve"] <= 0:
		return
	_reloading = true
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_reload()
	_emit_state()
	var slot_at_start: int = current_slot
	var reload_timer := Timer.new()
	reload_timer.one_shot = true
	reload_timer.wait_time = float(w["reload_time"])
	reload_timer.autostart = true
	reload_timer.timeout.connect(_finish_reload.bind(slot_at_start, reload_timer))
	add_child(reload_timer)


func _finish_reload(slot_at_start: int, reload_timer: Timer) -> void:
	reload_timer.queue_free()
	if not _reloading or current_slot != slot_at_start:
		return
	var w: Dictionary = weapons[current_slot]
	var needed: int = int(w["mag_size"]) - int(w["mag"])
	var loaded: int = mini(needed, int(w["reserve"]))
	w["mag"] = int(w["mag"]) + loaded
	w["reserve"] = int(w["reserve"]) - loaded
	_reloading = false
	_emit_state()


func _handle_firing() -> void:
	if _reloading or _cooldown > 0.0:
		return
	var w: Dictionary = weapons[current_slot]
	var trigger := Input.is_action_pressed("fire") if w["auto"] else Input.is_action_just_pressed("fire")
	if not trigger:
		return
	if w["mag"] <= 0:
		# Play dry-fire click only on fresh trigger press so automatic weapons don't spam audio
		if Input.is_action_just_pressed("fire"):
			var am_empty := get_node_or_null("/root/AudioManager")
			if am_empty != null:
				am_empty.play_empty_click()
		return

	w["mag"] -= 1
	_cooldown = w["fire_rate"]

	var ads_mult := 0.55 if Input.is_action_pressed("ads") else 1.0
	var recoil_amount: float = w["recoil"] * ads_mult

	# Smooth viewmodel recoil kickback (position + upward pitch kick)
	_recoil_offset.z += 0.055 * (0.7 if Input.is_action_pressed("ads") else 1.0)
	_recoil_offset.y += 0.012
	_recoil_rot.x += clamp(recoil_amount * 7.5, 0.06, 0.28)
	_recoil_rot.z += randf_range(-0.025, 0.025)

	if owner_player and owner_player.has_method("apply_recoil"):
		owner_player.apply_recoil(recoil_amount)

	weapon_fired.emit(recoil_amount)

	var am := get_node_or_null("/root/AudioManager")
	match w["type"]:
		"hitscan":
			_trigger_muzzle_flash()
			if am != null:
				am.play_gunshot(w["name"])
			_fire_hitscan(w["damage"], w["name"])
		"rocket":
			if am != null:
				am.play_gunshot(w["name"])
			_fire_rocket()
		"frag":
			_throw_grenade(false)
		"flash":
			_throw_grenade(true)

	_emit_state()


func _trigger_muzzle_flash() -> void:
	if _muzzle_light == null:
		return
	_sync_muzzle_light_position()
	_muzzle_light.visible = true
	_muzzle_light.light_energy = 6.5
	_muzzle_flash_timer = 0.05


func _get_muzzle_world_position() -> Vector3:
	if _active_muzzle != null and is_instance_valid(_active_muzzle) and _active_muzzle.is_inside_tree():
		return _active_muzzle.global_position
	return global_position


func _sync_muzzle_light_position() -> void:
	if _muzzle_light == null:
		return
	if _active_muzzle != null and is_instance_valid(_active_muzzle):
		if is_inside_tree() and _active_muzzle.is_inside_tree():
			_muzzle_light.position = to_local(_active_muzzle.global_position)
		else:
			_muzzle_light.position = _active_muzzle.position
	else:
		_muzzle_light.position = Vector3(0.0, 0.04, -0.45)


func _fire_hitscan(damage: float, weapon_name: String) -> void:
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var target_point := origin + forward * 160.0

	var query := PhysicsRayQueryParameters3D.create(origin, target_point)
	query.exclude = [owner_player]
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var hit := space.intersect_ray(query)
	var end_point := target_point
	if hit:
		end_point = hit["position"]
		var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
		var collider: Object = hit["collider"]
		var is_metal := false
		var am := get_node_or_null("/root/AudioManager")

		# Check for dedicated headshot Area3D on bots/players
		if collider is Area3D and collider.is_in_group("head_hitbox"):
			is_metal = true
			var parent_node: Node = (collider as Area3D).get_parent()
			if parent_node and parent_node.has_method("apply_damage"):
				var target_alive: bool = not (parent_node.has_method("is_dead") and parent_node.is_dead())
				if owner_player and owner_player.has_method("set_last_attack_context"):
					owner_player.set_last_attack_context(weapon_name, true)
				parent_node.apply_damage(damage, true, false, owner_player)
				if target_alive:
					hit_confirmed.emit(true)
					if am != null:
						am.play_hitmarker(true)
		elif collider.has_method("apply_damage"):
			is_metal = true
			var target_alive: bool = not (collider.has_method("is_dead") and collider.is_dead())
			if owner_player and owner_player.has_method("set_last_attack_context"):
				owner_player.set_last_attack_context(weapon_name, false)
			collider.apply_damage(damage, false, false, owner_player)
			if target_alive:
				hit_confirmed.emit(false)
				if am != null:
					am.play_hitmarker(false)

		# Spawn glowing metal sparks on bots/targets or concrete dust puffs on world geometry
		FxManagerScript.spawn_impact_sparks(get_tree().current_scene, end_point, hit_normal, is_metal)

	var muzzle_pos: Vector3 = _get_muzzle_world_position()
	_spawn_tracer(muzzle_pos, end_point)
	if owner_player != null and owner_player.has_method("broadcast_tracer"):
		owner_player.broadcast_tracer(muzzle_pos, end_point)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var beam := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.018, 0.018, dist)
	beam.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.25)
	mat.emission_energy_multiplier = 3.0
	beam.material_override = mat
	get_tree().current_scene.add_child(beam)
	beam.global_position = from_pos.lerp(to_pos, 0.5)
	if absf(from_pos.direction_to(to_pos).dot(Vector3.UP)) < 0.99:
		beam.look_at(to_pos, Vector3.UP)
	get_tree().create_timer(0.045).timeout.connect(beam.queue_free)


func _fire_rocket() -> void:
	var rocket := Area3D.new()
	rocket.set_script(RocketScript)
	rocket.direction = -camera.global_transform.basis.z
	rocket.shooter = owner_player
	get_tree().current_scene.add_child(rocket)
	rocket.global_position = camera.global_position + rocket.direction * 1.1


func _throw_grenade(is_flash: bool) -> void:
	var nade := RigidBody3D.new()
	nade.set_script(GrenadeScript)
	nade.is_flashbang = is_flash
	nade.fuse_time = 1.8 if is_flash else 2.5
	nade.thrower = owner_player
	get_tree().current_scene.add_child(nade)
	var forward := -camera.global_transform.basis.z
	nade.global_position = camera.global_position + forward * 0.9
	nade.linear_velocity = forward * 16.0 + Vector3(0, 4.5, 0)


func grant_rpg() -> void:
	weapons[4]["unlocked"] = true
	weapons[4]["mag"] = 1
	weapons[4]["reserve"] = min(2, weapons[4]["reserve"] + 2)
	switch_slot(4)
	_emit_state()


func resupply_ammo() -> void:
	for slot in [1, 2, 3]:
		var w: Dictionary = weapons[slot]
		w["reserve"] = min(w["mag_size"] * 5, w["reserve"] + w["mag_size"] * 2)
	weapons[5]["mag"] = min(2, weapons[5]["mag"] + 1)
	weapons[6]["mag"] = min(2, weapons[6]["mag"] + 1)
	_emit_state()


func _refresh_viewmodel() -> void:
	if _viewmodel_root == null:
		return

	# Remove and free any previously equipped weapon model cleanly
	for child in _viewmodel_root.get_children():
		_viewmodel_root.remove_child(child)
		child.queue_free()

	var w: Dictionary = weapons[current_slot]
	var model_id: String = w["model_id"]
	var model: Node3D = WeaponModelsScript.build_weapon_model(model_id)
	_viewmodel_root.add_child(model)

	# Locate the model's "Muzzle" Marker3D (also accepts Node3D empties from .glb overrides)
	var muzzle_node := model.find_child("Muzzle", true, false)
	_active_muzzle = muzzle_node as Node3D if muzzle_node is Node3D else null

	# Apply per-weapon hip & ADS alignment offsets so optics/sights line up with the crosshair
	_hip_pos = w["hip_pos"]
	_ads_pos = w["ads_pos"]
	_sync_muzzle_light_position()


func get_current_weapon_name() -> String:
	return weapons[current_slot]["name"]


func _emit_state() -> void:
	var w: Dictionary = weapons[current_slot]
	weapon_updated.emit(w["name"], w["mag"], w["reserve"], _reloading)
