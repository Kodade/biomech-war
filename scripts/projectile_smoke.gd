extends RigidBody3D
## Physical throwable Smoke Grenade canister.
## After `fuse_time`, emits a pressurized hiss and spawns a dense billowing smoke
## cloud (translucent soft grey-blue spheres + GPUParticles3D haze) that drifts
## gently upward and cleans itself up after `cloud_duration` via node-owned Timers.

var fuse_time: float = 1.6
var cloud_radius: float = 5.5
var cloud_duration: float = 10.0
var thrower: Node3D = null

var _detonated: bool = false


func _ready() -> void:
	mass = 0.65
	_build_visuals()

	# Node-owned fuse timer (no SceneTreeTimer lambdas)
	var fuse_timer := Timer.new()
	fuse_timer.name = "FuseTimer"
	fuse_timer.one_shot = true
	fuse_timer.wait_time = maxf(fuse_time, 0.05)
	fuse_timer.autostart = true
	fuse_timer.timeout.connect(_detonate)
	add_child(fuse_timer)


func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	shape.shape = sphere
	add_child(shape)

	# Steel canister body (#2E3540)
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "CanisterBody"
	var body_cyl := CylinderMesh.new()
	body_cyl.top_radius = 0.068
	body_cyl.bottom_radius = 0.068
	body_cyl.height = 0.21
	body_cyl.radial_segments = 16
	body_mesh.mesh = body_cyl

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.18, 0.21, 0.25)  # #2E3540
	steel_mat.metallic = 0.80
	steel_mat.roughness = 0.35
	body_mesh.material_override = steel_mat
	add_child(body_mesh)

	# Glowing amber tactical stripe (#FFC759) so the thrown canister stays readable at night
	var band_mesh := MeshInstance3D.new()
	band_mesh.name = "AmberBand"
	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 0.071
	band_cyl.bottom_radius = 0.071
	band_cyl.height = 0.036
	band_cyl.radial_segments = 16
	band_mesh.mesh = band_cyl
	band_mesh.position = Vector3(0.0, 0.025, 0.0)

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(1.0, 0.78, 0.35)  # #FFC759
	amber_mat.metallic = 0.30
	amber_mat.roughness = 0.35
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(1.0, 0.78, 0.35)
	amber_mat.emission_energy_multiplier = 1.8
	band_mesh.material_override = amber_mat
	add_child(band_mesh)

	# Chrome steel fuse cap (#9EA8B8)
	var cap_mesh := MeshInstance3D.new()
	cap_mesh.name = "FuseCap"
	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = 0.032
	cap_cyl.bottom_radius = 0.036
	cap_cyl.height = 0.045
	cap_cyl.radial_segments = 12
	cap_mesh.mesh = cap_cyl
	cap_mesh.position = Vector3(0.0, 0.125, 0.0)

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.62, 0.66, 0.72)  # #9EA8B8
	chrome_mat.metallic = 0.90
	chrome_mat.roughness = 0.24
	cap_mesh.material_override = chrome_mat
	add_child(cap_mesh)


func _detonate() -> void:
	if _detonated:
		return
	_detonated = true

	var origin: Vector3 = global_position

	# Play 3D pressurized smoke hiss if AudioManager is available
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_smoke_hiss"):
		am.play_smoke_hiss(origin)

	var scene_root: Node = get_tree().current_scene
	if scene_root != null and is_instance_valid(scene_root):
		_spawn_smoke_cloud(scene_root, origin)

	queue_free()


## Spawns a dense atmospheric smoke cloud made of overlapping soft grey-blue
## translucent spheres + billowing GPUParticles3D haze, cleaned up via child Timers.
func _spawn_smoke_cloud(parent: Node, origin: Vector3) -> void:
	var safe_radius: float = maxf(cloud_radius, 2.0)
	var safe_duration: float = maxf(cloud_duration, 2.0)
	var expand_time: float = minf(1.4, safe_duration * 0.2)
	var fade_time: float = minf(2.2, safe_duration * 0.28)
	var hold_time: float = maxf(safe_duration - expand_time - fade_time, 0.2)

	var cloud_root := Node3D.new()
	cloud_root.name = "SmokeCloud"
	parent.add_child(cloud_root)
	cloud_root.global_position = origin

	# Deterministic offsets for 11 overlapping volumetric smoke puffs forming a dense dome
	var puff_specs: Array[Dictionary] = [
		{"offset": Vector3(0.0, 0.9, 0.0), "scale": 0.56, "alpha": 0.72, "drift": 0.95},
		{"offset": Vector3(0.42, 0.75, 0.18), "scale": 0.46, "alpha": 0.64, "drift": 1.10},
		{"offset": Vector3(-0.44, 0.80, 0.22), "scale": 0.48, "alpha": 0.64, "drift": 1.05},
		{"offset": Vector3(0.20, 0.70, -0.45), "scale": 0.46, "alpha": 0.62, "drift": 1.15},
		{"offset": Vector3(-0.26, 0.85, -0.40), "scale": 0.44, "alpha": 0.62, "drift": 1.00},
		{"offset": Vector3(0.55, 0.45, -0.20), "scale": 0.38, "alpha": 0.56, "drift": 0.85},
		{"offset": Vector3(-0.55, 0.48, -0.15), "scale": 0.40, "alpha": 0.56, "drift": 0.90},
		{"offset": Vector3(0.05, 0.52, 0.52), "scale": 0.40, "alpha": 0.58, "drift": 0.85},
		{"offset": Vector3(-0.08, 1.45, 0.12), "scale": 0.42, "alpha": 0.54, "drift": 1.35},
		{"offset": Vector3(0.28, 1.35, -0.22), "scale": 0.38, "alpha": 0.50, "drift": 1.40},
		{"offset": Vector3(-0.28, 1.30, 0.24), "scale": 0.36, "alpha": 0.50, "drift": 1.30},
	]

	var shared_sphere := SphereMesh.new()
	shared_sphere.radius = 1.0
	shared_sphere.height = 2.0
	shared_sphere.radial_segments = 16
	shared_sphere.rings = 10

	for i: int in range(puff_specs.size()):
		var spec: Dictionary = puff_specs[i]
		var rel_offset: Vector3 = spec["offset"]
		var puff_radius: float = safe_radius * float(spec["scale"])
		var target_alpha: float = float(spec["alpha"])
		var drift_height: float = float(spec["drift"])

		var puff := MeshInstance3D.new()
		puff.name = "SmokePuff_%d" % i
		puff.mesh = shared_sphere
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.position = Vector3(rel_offset.x * safe_radius * 0.2, 0.25, rel_offset.z * safe_radius * 0.2)
		puff.scale = Vector3.ONE * 0.35

		var puff_mat := StandardMaterial3D.new()
		var shade_shift: float = float(i % 3) * 0.03
		puff_mat.albedo_color = Color(0.50 + shade_shift, 0.57 + shade_shift, 0.66 + shade_shift, 0.0)
		puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		puff_mat.roughness = 1.0
		puff_mat.metallic = 0.0
		puff_mat.cull_mode = BaseMaterial3D.CULL_BACK
		puff.material_override = puff_mat
		cloud_root.add_child(puff)

		var target_pos: Vector3 = Vector3(
			rel_offset.x * safe_radius,
			rel_offset.y * (safe_radius * 0.38),
			rel_offset.z * safe_radius
		)
		var end_pos: Vector3 = target_pos + Vector3(0.0, drift_height, 0.0)

		# Smooth billow expansion, gentle upward drift, then fade out
		var expand_tween: Tween = puff.create_tween()
		expand_tween.set_parallel(true)
		expand_tween.tween_property(
			puff, "scale", Vector3.ONE * puff_radius, expand_time
		).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		expand_tween.tween_property(
			puff, "position", target_pos, expand_time
		).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		expand_tween.tween_property(puff_mat, "albedo_color:a", target_alpha, expand_time * 0.85)

		var drift_tween: Tween = puff.create_tween()
		drift_tween.tween_interval(expand_time)
		drift_tween.tween_property(
			puff, "position", end_pos, hold_time + fade_time
		).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)

		var fade_tween: Tween = puff.create_tween()
		fade_tween.set_parallel(true)
		fade_tween.tween_property(
			puff_mat, "albedo_color:a", 0.0, fade_time
		).set_delay(expand_time + hold_time)
		fade_tween.tween_property(
			puff, "scale", Vector3.ONE * (puff_radius * 1.18), fade_time
		).set_delay(expand_time + hold_time)

	# Atmospheric GPUParticles3D haze billowing continuously through the cloud
	var haze := GPUParticles3D.new()
	haze.name = "SmokeHazeParticles"
	haze.amount = 48
	haze.lifetime = 2.6
	haze.preprocess = 0.35
	haze.explosiveness = 0.12
	haze.visibility_aabb = AABB(
		Vector3(-safe_radius * 1.5, -1.0, -safe_radius * 1.5),
		Vector3(safe_radius * 3.0, safe_radius * 2.2, safe_radius * 3.0)
	)

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = safe_radius * 0.55
	proc.direction = Vector3.UP
	proc.spread = 52.0
	proc.initial_velocity_min = 0.45
	proc.initial_velocity_max = 1.35
	proc.gravity = Vector3(0.0, 0.25, 0.0)
	proc.damping_min = 0.3
	proc.damping_max = 0.8
	proc.scale_min = 0.75
	proc.scale_max = 1.65
	haze.process_material = proc

	var haze_sphere := SphereMesh.new()
	haze_sphere.radius = 0.55
	haze_sphere.height = 1.10
	haze_sphere.radial_segments = 10
	haze_sphere.rings = 6
	haze.draw_pass_1 = haze_sphere

	var haze_mat := StandardMaterial3D.new()
	haze_mat.albedo_color = Color(0.56, 0.64, 0.74, 0.32)
	haze_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	haze_mat.roughness = 1.0
	haze.material_override = haze_mat
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.position = Vector3(0.0, 0.65, 0.0)
	cloud_root.add_child(haze)
	haze.emitting = true

	# Stop emitting new haze particles before final cleanup so existing puffs dissipate cleanly
	var stop_emit_delay: float = maxf(safe_duration - 2.4, 0.5)
	var emit_timer := Timer.new()
	emit_timer.name = "StopEmitTimer"
	emit_timer.one_shot = true
	emit_timer.wait_time = stop_emit_delay
	emit_timer.autostart = true
	emit_timer.timeout.connect(haze.set_emitting.bind(false))
	cloud_root.add_child(emit_timer)

	# Cloud self-cleanup via its own child Timer
	var lifetime_timer := Timer.new()
	lifetime_timer.name = "CloudLifetimeTimer"
	lifetime_timer.one_shot = true
	lifetime_timer.wait_time = safe_duration
	lifetime_timer.autostart = true
	lifetime_timer.timeout.connect(cloud_root.queue_free)
	cloud_root.add_child(lifetime_timer)
