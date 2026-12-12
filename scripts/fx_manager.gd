class_name FxManager
extends RefCounted
## Stateless visual FX helper for BioMech War (Godot 4.3+).
## Spawns self-cleaning bullet impact sparks, concrete dust puffs, and explosions.


## Spawns bullet impact sparks (metal/bots) or dust puffs (concrete/walls)
## plus a brief point-light flash that auto-frees cleanly.
static func spawn_impact_sparks(parent: Node, pos: Vector3, normal: Vector3, is_metal: bool) -> void:
	if parent == null or not is_instance_valid(parent) or parent.get_tree() == null:
		return

	var dir := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos + dir * 0.02

	# GPU particle burst oriented along the hit surface normal
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = 18 if is_metal else 10
	particles.lifetime = 0.28 if is_metal else 0.42

	var proc := ParticleProcessMaterial.new()
	proc.direction = dir
	proc.spread = 58.0 if is_metal else 46.0
	proc.initial_velocity_min = 4.5 if is_metal else 1.2
	proc.initial_velocity_max = 10.5 if is_metal else 3.2
	proc.gravity = Vector3(0.0, -14.0, 0.0) if is_metal else Vector3(0.0, -2.5, 0.0)
	proc.damping_min = 1.0
	proc.damping_max = 3.0
	proc.scale_min = 0.65
	proc.scale_max = 1.25
	particles.process_material = proc

	var mat := StandardMaterial3D.new()
	if is_metal:
		# Glowing orange/yellow hot sparks on Biomech armor & metal surfaces
		var spark_mesh := BoxMesh.new()
		spark_mesh.size = Vector3(0.028, 0.028, 0.09)
		particles.draw_pass_1 = spark_mesh

		mat.albedo_color = Color(1.0, 0.85, 0.35)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.58, 0.12)
		mat.emission_energy_multiplier = 4.5
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		# Concrete / rubble dust puffs
		var dust_mesh := SphereMesh.new()
		dust_mesh.radius = 0.065
		dust_mesh.height = 0.13
		particles.draw_pass_1 = dust_mesh

		mat.albedo_color = Color(0.72, 0.70, 0.65, 0.72)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 1.0

	particles.material_override = mat
	root.add_child(particles)
	particles.emitting = true

	# Brief impact flash light
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.25) if is_metal else Color(0.95, 0.88, 0.76)
	light.light_energy = 4.5 if is_metal else 1.6
	light.omni_range = 3.6 if is_metal else 2.2
	root.add_child(light)

	var light_tween := light.create_tween()
	light_tween.tween_property(light, "light_energy", 0.0, 0.09 if is_metal else 0.06)

	# Auto-free container using a child Timer so it cancels cleanly if the scene changes
	var cleanup_delay: float = particles.lifetime + 0.18
	var cleanup_timer := Timer.new()
	cleanup_timer.one_shot = true
	cleanup_timer.wait_time = cleanup_delay
	cleanup_timer.autostart = true
	cleanup_timer.timeout.connect(root.queue_free)
	root.add_child(cleanup_timer)


## Spawns a layered explosion effect: expanding shockwave sphere, bright flash light,
## and radial spark burst, all auto-freed cleanly.
static func spawn_explosion_fx(parent: Node, pos: Vector3, radius: float) -> void:
	if parent == null or not is_instance_valid(parent) or parent.get_tree() == null:
		return

	var safe_radius: float = max(radius, 1.5)

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	# 1. Expanding fiery shockwave sphere
	var sphere_mesh_instance := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 1.0
	sphere_mesh.height = 2.0
	sphere_mesh_instance.mesh = sphere_mesh
	sphere_mesh_instance.scale = Vector3.ONE * 0.25

	var sphere_mat := StandardMaterial3D.new()
	sphere_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.88)
	sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere_mat.emission_enabled = true
	sphere_mat.emission = Color(1.0, 0.42, 0.06)
	sphere_mat.emission_energy_multiplier = 5.0
	sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere_mesh_instance.material_override = sphere_mat
	root.add_child(sphere_mesh_instance)

	var shock_tween := sphere_mesh_instance.create_tween()
	shock_tween.set_parallel(true)
	shock_tween.tween_property(
		sphere_mesh_instance,
		"scale",
		Vector3.ONE * (safe_radius * 0.82),
		0.30
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	shock_tween.tween_property(sphere_mat, "albedo_color:a", 0.0, 0.30)
	shock_tween.tween_property(sphere_mat, "emission_energy_multiplier", 0.0, 0.30)

	# 2. Bright omnidirectional flash light
	var flash_light := OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.58, 0.18)
	flash_light.light_energy = 14.0
	flash_light.omni_range = max(14.0, safe_radius * 3.0)
	root.add_child(flash_light)

	var flash_tween := flash_light.create_tween()
	flash_tween.tween_property(flash_light, "light_energy", 0.0, 0.28).set_ease(Tween.EASE_OUT)

	# 3. Radial glowing spark burst
	var sparks := GPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 36
	sparks.lifetime = 0.55

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3.UP
	proc.spread = 180.0
	proc.initial_velocity_min = 6.0
	proc.initial_velocity_max = 15.0
	proc.gravity = Vector3(0.0, -14.0, 0.0)
	proc.damping_min = 1.5
	proc.damping_max = 3.5
	proc.scale_min = 0.8
	proc.scale_max = 1.6
	sparks.process_material = proc

	var spark_box := BoxMesh.new()
	spark_box.size = Vector3(0.05, 0.05, 0.14)
	sparks.draw_pass_1 = spark_box

	var spark_mat := StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.82, 0.3)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.52, 0.1)
	spark_mat.emission_energy_multiplier = 5.0
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sparks.material_override = spark_mat

	root.add_child(sparks)
	sparks.emitting = true

	# Auto-free container using a child Timer so it cancels cleanly if the scene changes
	var cleanup_timer := Timer.new()
	cleanup_timer.one_shot = true
	cleanup_timer.wait_time = 0.75
	cleanup_timer.autostart = true
	cleanup_timer.timeout.connect(root.queue_free)
	root.add_child(cleanup_timer)
