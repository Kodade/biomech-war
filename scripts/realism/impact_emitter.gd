extends MultiMeshInstance3D
## Particle node constructors draw from combat's global RNG before a fixed
## seed can be set. Even RenderingServer.particles_create does so on Metal.
## Batch each small burst in one draw and sample only a private stream.
var process_material: ParticleProcessMaterial
var lifetime: float
var emitting := false
var _rng := RandomNumberGenerator.new()
var _streak := false
var _age := 0.0
var _delay: float
var _velocity := PackedVector3Array()
var _size := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _down: Vector3
var _drag: float


func _init(count: int, burst: float) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -10, Vector3.ONE * 20)
	_delay = (1.0 - burst) / count
	_velocity.resize(count)
	_size.resize(count)
	_spin.resize(count)


func _ready() -> void:
	set_process(emitting)


func set_geometry(mesh: Mesh, material: Material, streak := false) -> void:
	multimesh.mesh = mesh
	material_override = material
	_streak = streak


func stop() -> void:
	emitting = false
	multimesh.visible_instance_count = 0
	set_process(false)


func restart() -> void:
	var profile := process_material
	_down = global_basis.inverse() * profile.gravity
	_drag = _rng.randf_range(profile.damping_min, profile.damping_max)
	_age = 0
	# Uniform directions inside the outward cone. Keep gravity in world space.
	var limit := cos(deg_to_rad(profile.spread))
	for i in _velocity.size():
		var y := _rng.randf_range(limit, 1.0)
		var radial := sqrt(1.0 - y * y)
		var angle := _rng.randf_range(0, TAU)
		var direction := Vector3(radial * cos(angle), y, radial * sin(angle))
		_velocity[i] = direction * _rng.randf_range(profile.initial_velocity_min, profile.initial_velocity_max)
		_size[i] = _rng.randf_range(profile.scale_min, profile.scale_max)
		_spin[i] = deg_to_rad(_rng.randf_range(profile.angular_velocity_min, profile.angular_velocity_max))
	emitting = true
	set_process(true)
	_process(0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		stop()
		return
	var visible_count := 0
	var size_factor := 1.0
	if process_material.scale_curve:
		size_factor = process_material.scale_curve.curve.sample_baked(_age / lifetime)
	for i in _velocity.size():
		var t := _age - lifetime * _delay * i
		if t < 0:
			break
		var velocity := _velocity[i]
		var acceleration := _down - velocity.normalized() * _drag
		var point := velocity * t + .5 * acceleration * t * t
		var axis := Basis.IDENTITY
		if _streak:
			var tangent := velocity + acceleration * t
			if not tangent.is_zero_approx():
				axis = Basis(Quaternion(Vector3.UP, tangent.normalized()))
		else:
			axis = Basis(Vector3.FORWARD, i + _spin[i] * t)
		var size := _size[i] * size_factor
		multimesh.set_instance_transform(i, Transform3D(axis.scaled(Vector3.ONE * size), point))
		visible_count += 1
	multimesh.visible_instance_count = visible_count
