extends Area3D
## Physical Phase-40 Plasma Rifle energy bolt projectile.
## Travels rapidly along `direction`, emits a bright cyan glow, supports headshot
## detection via `head_hitbox` Area3D, and cleans up via a node-owned Timer.

const FxManagerScript = preload("res://scripts/fx_manager.gd")

const MAX_LIFETIME: float = 3.0
const PLASMA_CYAN: Color = Color(0.55, 0.85, 1.0)  # #8CD9FF

var direction: Vector3 = Vector3.FORWARD
var speed: float = 72.0
var damage: float = 46.0
var shooter: Node3D = null
var weapon_name: String = "PHASE-40 PLASMA"

var _impacted: bool = false


func _ready() -> void:
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()
	else:
		direction = Vector3.FORWARD

	monitoring = true
	monitorable = false

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	_build_visuals()
	_orient_to_direction()

	# Node-owned lifetime timer so cleanup cancels automatically if the scene changes
	var lifetime_timer := Timer.new()
	lifetime_timer.name = "LifetimeTimer"
	lifetime_timer.one_shot = true
	lifetime_timer.wait_time = MAX_LIFETIME
	lifetime_timer.autostart = true
	lifetime_timer.timeout.connect(queue_free)
	add_child(lifetime_timer)


func _physics_process(delta: float) -> void:
	if _impacted:
		return

	var prev_pos: Vector3 = global_position
	var step: Vector3 = direction * speed * delta
	var next_pos: Vector3 = prev_pos + step

	# Short swept raycast prevents tunneling thin walls or head hitboxes at 72 m/s
	var world: World3D = get_world_3d()
	if world != null:
		var space: PhysicsDirectSpaceState3D = world.direct_space_state
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(prev_pos, next_pos)
		query.collide_with_bodies = true
		query.collide_with_areas = true
		if shooter != null and is_instance_valid(shooter) and shooter is CollisionObject3D:
			query.exclude = [(shooter as CollisionObject3D).get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var collider: Object = hit.get("collider", null)
			var hit_pos: Vector3 = hit.get("position", next_pos)
			var hit_normal: Vector3 = hit.get("normal", -direction)
			if _try_process_collider(collider, hit_pos, hit_normal):
				return

	global_position = next_pos


func _build_visuals() -> void:
	# Compact spherical collider for overlap detection
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.14
	shape.shape = sphere
	add_child(shape)

	# Outer elongated glowing cyan plasma bolt aligned along local -Z
	var bolt_mesh_inst := MeshInstance3D.new()
	bolt_mesh_inst.name = "PlasmaBoltMesh"
	var bolt_cyl := CylinderMesh.new()
	bolt_cyl.top_radius = 0.032
	bolt_cyl.bottom_radius = 0.032
	bolt_cyl.height = 0.78
	bolt_cyl.radial_segments = 12
	bolt_mesh_inst.mesh = bolt_cyl
	bolt_mesh_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	bolt_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var bolt_mat := StandardMaterial3D.new()
	bolt_mat.albedo_color = PLASMA_CYAN
	bolt_mat.emission_enabled = true
	bolt_mat.emission = PLASMA_CYAN
	bolt_mat.emission_energy_multiplier = 5.0
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mesh_inst.material_override = bolt_mat
	add_child(bolt_mesh_inst)

	# Bright white-cyan core streak inside the bolt
	var core_inst := MeshInstance3D.new()
	core_inst.name = "PlasmaCoreMesh"
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 0.014
	core_cyl.bottom_radius = 0.014
	core_cyl.height = 0.64
	core_cyl.radial_segments = 10
	core_inst.mesh = core_cyl
	core_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	core_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.90, 0.98, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.90, 0.98, 1.0)
	core_mat.emission_energy_multiplier = 6.0
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_inst.material_override = core_mat
	add_child(core_inst)

	# Dynamic cyan point light illuminating nearby ruins as the bolt flies past
	var light := OmniLight3D.new()
	light.name = "PlasmaLight"
	light.light_color = PLASMA_CYAN
	light.light_energy = 3.2
	light.omni_range = 5.0
	add_child(light)


func _orient_to_direction() -> void:
	if direction.length_squared() <= 0.0001:
		return
	var up_ref: Vector3 = Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	global_basis = Basis.looking_at(direction, up_ref)


func _on_body_entered(body: Node3D) -> void:
	if _impacted or body == null:
		return
	_try_process_collider(body, global_position, -direction)


func _on_area_entered(area: Area3D) -> void:
	if _impacted or area == null:
		return
	_try_process_collider(area, global_position, -direction)


func _try_process_collider(collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> bool:
	if _impacted or collider == null:
		return false

	# Ignore our own shooter
	if collider == shooter:
		return false

	# Handle Area3D overlaps: only react to dedicated head_hitbox areas
	if collider is Area3D:
		var area: Area3D = collider as Area3D
		if not area.is_in_group("head_hitbox"):
			return false
		var parent_node: Node = area.get_parent()
		if parent_node == null or parent_node == shooter:
			return false
		_impact(parent_node, true, hit_pos, hit_normal)
		return true

	# Handle physics bodies (players, bots, walls, floors)
	if collider is Node:
		_impact(collider as Node, false, hit_pos, hit_normal)
		return true

	return false


func _impact(target: Node, is_headshot: bool, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if _impacted:
		return
	_impacted = true
	global_position = hit_pos

	var dealt_damage: bool = false
	if target != null and is_instance_valid(target) and target.has_method("apply_damage"):
		var target_alive: bool = not (target.has_method("is_dead") and bool(target.is_dead()))
		if shooter != null and is_instance_valid(shooter) and shooter.has_method("set_last_attack_context"):
			shooter.set_last_attack_context(weapon_name, is_headshot)
		target.apply_damage(damage, is_headshot, false, shooter)
		dealt_damage = target_alive

	if dealt_damage and _is_local_player_shooter():
		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_hitmarker"):
			am.play_hitmarker(is_headshot)
		var hud_node: Variant = shooter.get("hud")
		if hud_node is Object and (hud_node as Object).has_method("show_hitmarker"):
			(hud_node as Object).call("show_hitmarker", is_headshot)

	# Spawn impact sparks + cyan plasma flash burst at the impact point
	var scene_root: Node = get_tree().current_scene
	if scene_root != null and is_instance_valid(scene_root):
		FxManagerScript.spawn_impact_sparks(scene_root, hit_pos, hit_normal, true)
		_spawn_cyan_impact_burst(scene_root, hit_pos, hit_normal)

	queue_free()


func _is_local_player_shooter() -> bool:
	if shooter == null or not is_instance_valid(shooter):
		return false
	if not shooter.is_in_group("player"):
		return false
	if shooter.has_method("is_local_authority"):
		return bool(shooter.is_local_authority())
	return true


## Spawns a brief glowing cyan plasma flash & spark burst at the hit point,
## auto-cleaned via a node-owned Timer (no SceneTreeTimer lambdas).
func _spawn_cyan_impact_burst(parent: Node, pos: Vector3, normal: Vector3) -> void:
	var dir: Vector3 = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP

	var burst_root := Node3D.new()
	burst_root.name = "PlasmaImpactFX"
	parent.add_child(burst_root)
	burst_root.global_position = pos + dir * 0.03

	var sparks := GPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 14
	sparks.lifetime = 0.24

	var proc := ParticleProcessMaterial.new()
	proc.direction = dir
	proc.spread = 65.0
	proc.initial_velocity_min = 3.5
	proc.initial_velocity_max = 8.5
	proc.gravity = Vector3(0.0, -6.0, 0.0)
	proc.damping_min = 1.5
	proc.damping_max = 3.0
	proc.scale_min = 0.6
	proc.scale_max = 1.15
	sparks.process_material = proc

	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.024, 0.024, 0.085)
	sparks.draw_pass_1 = spark_mesh

	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = PLASMA_CYAN
	spark_mat.emission_enabled = true
	spark_mat.emission = PLASMA_CYAN
	spark_mat.emission_energy_multiplier = 5.0
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sparks.material_override = spark_mat
	burst_root.add_child(sparks)
	sparks.emitting = true

	var flash := OmniLight3D.new()
	flash.light_color = PLASMA_CYAN
	flash.light_energy = 5.5
	flash.omni_range = 4.2
	burst_root.add_child(flash)

	var flash_tween: Tween = flash.create_tween()
	flash_tween.tween_property(flash, "light_energy", 0.0, 0.12)

	var cleanup_timer := Timer.new()
	cleanup_timer.name = "CleanupTimer"
	cleanup_timer.one_shot = true
	cleanup_timer.wait_time = 0.40
	cleanup_timer.autostart = true
	cleanup_timer.timeout.connect(burst_root.queue_free)
	burst_root.add_child(cleanup_timer)
