extends "res://scripts/foundry/kit.gd"
## Twin bottom-pour ladles. Slag drifts on the bath below the open gate.
const Melt = preload("res://shaders/foundry_melt.gdshader")
var _fires: Array[OmniLight3D] = []
var _random := RandomNumberGenerator.new()
var _time := 0.0


func build() -> void:
	_random.seed = 907
	for side in [-1, 1]:
		place(Vector3(side * 21, 0, 0), -side * PI / 2)
		_bath()
		_ladle(side)
		_crane(side)
		_pour(side)
		_scale(side)
		if side > 0:
			_quench()
	finish()


func set_bath_shadows(enabled: bool) -> void:
	for fire in _fires:
		fire.shadow_enabled = enabled and quality != "low"


func _bath() -> void:
	band(Vector3.UP * 0.14, 2.41, 0.16, 0.24, BLACK)
	band(Vector3.UP * 1.43, 2.37, 0.24, 0.19, IRON)
	band(Vector3.UP * 1.605, 2.33, 0.33, 0.16, SILVER)
	for j in 32:
		var a := TAU * j / 32.0
		var dir := Vector3.BACK.rotated(Vector3.UP, a)
		box(
			dir * 2.405 + Vector3.UP * 0.78,
			Vector3(0.41, 1.06, 0.058),
			OXIDE if j % 2 else IRON,
			STEEL,
			Vector3(0, a, 0)
		)
		box(dir * 2.427 + Vector3.UP * 1.2, Vector3(0.38, 0.084, 0.06), HEAT, INDICATOR, Vector3(0, a, 0))
		pipe(dir * 2.32 + Vector3.UP * 1.66, dir * 2.32 + Vector3.UP * 1.73, 0.053, BLACK)
		if j % 4 == 0:
			box(dir * 2.45 + Vector3.UP * 0.9, Vector3(0.13, 1.27, 0.1), PAINT, STEEL, Vector3(0, a, 0))
	for side in [-1, 1]:
		var p := Vector3(side * 1.9, 0.1, 1.5)
		pipe(p, p + Vector3.UP * 1.33, 0.084, SILVER)
		for y in [0.12, 0.92, 1.18]:
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.11), 0.132, BLACK)
	for j in 3:
		band(Vector3.UP * 0.011, 2.62 + j * 0.106, 0.067, 0.019, BLACK, 48, RUBBER)


func _ladle(side: int) -> void:
	pipe(Vector3.UP * 4.2, Vector3.UP * 6.02, 1.13, OXIDE)
	for y in [4.19, 4.48, 5.68, 6.03]:
		band(Vector3.UP * y, 1.145, 0.152, 0.138, IRON)
	for j in 18:
		var a := j * TAU / 18
		var d := Vector3.BACK.rotated(Vector3.UP, a)
		box(d * 1.127 + Vector3.UP * 5.09, Vector3(0.096, 1.12, 0.12), BLACK, STEEL, Vector3(0, a, 0))
		pipe(d * 1.15 + Vector3.UP * 4.45, d * 1.24 + Vector3.UP * 4.45, 0.046, SILVER)
	pipe(Vector3.UP * 3.94, Vector3.UP * 4.18, 0.63, BLACK)
	pipe(Vector3.UP * 3.81, Vector3.UP * 4, 0.28, SILVER)
	pipe(Vector3.UP * 3.76, Vector3.UP * 3.86, 0.205, HEAT if side < 0 else IRON, LAMP if side < 0 else STEEL)
	for s in [-1, 1]:
		var pivot := Vector3(s * 1.39, 5.12, 0)
		pipe(pivot + Vector3.LEFT * 0.49, pivot + Vector3.RIGHT * 0.49, 0.31, BLACK)
		pipe(pivot, pivot + Vector3.RIGHT * s * 0.55, 0.176, PAINT)
		box(pivot + Vector3.UP * 1.39, Vector3(0.245, 3.48, 0.4), PAINT)
		for z in [-0.18, 0.18]:
			var point := Vector3(1.39 * s, 6.83, z)
			pipe(point, point + Vector3.UP * 1.73, 0.049, BLACK, RUBBER)
		cable(Vector3(1.51 * s, 7.64, 0.2), Vector3(1.52 * s, 5.21, 0.22), 0.65)
	box(Vector3(0, 6.82, 0), Vector3(3.12, 0.29, 0.48), PAINT)
	box(Vector3(0, 5.09, 1.154), Vector3(1.16, 0.85, 0.084), BLACK)
	stencil(Vector3(0, 5.09, 1.206), "01" if side < 0 else "02", 0.65, WHITE)


func _crane(side: int) -> void:
	for s in [-1, 1]:
		box(Vector3(0, 9.24, s * 1.4), Vector3(54.4, 0.87, 0.32), PAINT)
		for y in [8.78, 9.7]:
			box(Vector3(0, y, s * 1.4), Vector3(54.4, 0.11, 0.58), IRON)
		for i in range(-13, 14):
			box(Vector3(i * 2, 9.24, s * 1.4), Vector3(0.092, 0.82, 0.42), IRON)
		for x in [-6, 6]:
			cable(Vector3(x, 8.79, 1.54 * s), Vector3(1.8 * signf(x), 8.39, 1.43 * s), 1.17)
		batten(Vector3(3.6 * s, 8.68, 1.54), WHITE, 1.13)
	box(Vector3(0, 8.63, 0), Vector3(4.3, 0.62, 3.72), IRON)
	for i in range(-6, 7):
		box(Vector3(i * 0.3, 8.64, 1.88), Vector3(0.17, 0.53, 0.038), PAINT, STEEL, Vector3(0, 0, -0.55))
	stencil(Vector3(0, 9.25, 1.69), "CASTING   /   0%d" % (1 if side < 0 else 2), 0.53, BLACK)
	spot(Vector3(2.5, 7.72, 2.23), Vector3(0, 4, 0), WHITE, 11, 9)


func _pour(side: int) -> void:
	# The solid collider ends at 1.6 m. Only an annular lip extends above the pool.
	for stream in [false, true]:
		if stream and side > 0:
			continue
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.148 if stream else 2.21
		mesh.bottom_radius = 0.094 if stream else 2.21
		mesh.height = 2.2 if stream else 0.022
		mesh.radial_segments = 18 if stream else 64
		mesh.rings = 28 if stream else 0
		var mat := ShaderMaterial.new()
		mat.shader = Melt
		if stream and preload("res://scripts/realism/vault_light.gd").enabled():
			mat.shader = preload("res://scripts/realism/arena_pour.gdshader")
		else:
			mat.set_shader_parameter("cooling", side > 0)
			mat.set_shader_parameter("stream", stream)
		mat.set_shader_parameter("scale_map", preload("res://assets/textures/worn_plaster_wall_diff_1k.jpg"))
		mesh.material = mat
		var item := MeshInstance3D.new()
		item.name = ("Stream" if stream else "Bath") + ("West" if side < 0 else "East")
		item.layers = MILL_LAYER
		item.mesh = mesh
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.position = frame * Vector3(0, 2.7 if stream else 1.62, 0)
		add_child(item)
	var fire := OmniLight3D.new()
	fire.position = frame * Vector3(0, 2.54, 0)
	fire.light_color = Color("ff732b")
	fire.omni_range = 13.5
	fire.light_volumetric_fog_energy = 1.9
	fire.light_energy = 32 if side < 0 else 9
	fire.shadow_enabled = quality != "low"
	add_child(fire)
	_fires.append(fire)
	for s in [-1, 1]:
		spot(Vector3(0, 2.25, 1.85 * s), Vector3(0, 0, 4.1 * s), HEAT, 8 if side < 0 else 3, 8, 69)
	if quality == "low" or side > 0:
		return
	var sparks := CPUParticles3D.new()
	var ember := BoxMesh.new()
	ember.size = Vector3(0.019, 0.066, 0.019)
	ember.material = _materials[LAMP]
	sparks.mesh = ember
	sparks.color = HEAT
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.amount = 95 if quality == "high" else 53
	sparks.lifetime = 0.95
	sparks.preprocess = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 46
	sparks.gravity = Vector3.DOWN * 9.8
	sparks.initial_velocity_min = 2.4
	sparks.initial_velocity_max = 5.3
	sparks.scale_amount_min = 0.42
	sparks.scale_amount_max = 1.12
	sparks.particle_flag_align_y = true
	sparks.position = frame * Vector3(0, 1.675, 0)
	add_child(sparks)


func _process(delta: float) -> void:
	_time += delta
	for i in _fires.size():
		var t := _time * 5.2 + i * 3.1
		_fires[i].light_energy = (32.0 if i == 0 else 9.0) + 2.7 * sin(t) + 1.4 * sin(t * 2.7)


# Scale collects in clusters along the outer lip. The floor remains flat.
func _scale(side: int) -> void:
	for j in 8:
		var angle := _random.randf_range(0, TAU)
		for i in 15:
			var a := angle + _random.randfn(0, 0.107)
			var distance := 2.72 + absf(_random.randfn(0, 0.67))
			var p := Vector3.BACK.rotated(Vector3.UP, a) * distance
			var size := _random.randf_range(0.027, 0.115)
			var hot := side < 0 and i % 9 == 0
			box(
				p + Vector3.UP * 0.017,
				Vector3(size, 0.036, size * 0.67),
				HEAT if hot else BLACK,
				INDICATOR if hot else STEEL,
				Vector3(a, a * 3.84, 0.27)
			)
	for i in 24:
		var a := i * TAU / 24
		var p := Vector3.BACK.rotated(Vector3.UP, a) * 2.31
		pipe(p, p + Vector3.UP * 0.053, 0.05, IRON)


func _quench() -> void:
	# Spray nozzles sit inside the existing outer lip. A blue inspection lamp
	# picks out the vapor and makes the east station readable from the other bay.
	for i in [-1, 1]:
		var p := Vector3(2.19 * i, 1.63, 0)
		pipe(p, p + Vector3.UP * 0.21, 0.128, IRON)
		pipe(p + Vector3.UP * 0.21, p + Vector3(-0.33 * i, 0.23, 0), 0.087, SILVER)
	batten(Vector3(0, 8.13, 2.05), ICE, 3.54)
	for x in [-1.55, 1.55]:
		pipe(Vector3(x, 8.13, 2.05), Vector3(x, 9, 1.38), 0.045, IRON)
	spot(Vector3(0, 7.98, 2.05), Vector3(0, 1.62, 0), ICE, 42, 12, 38)
	if quality == "low" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	for j in 3:
		var plume := FogVolume.new()
		var fog := FogMaterial.new()
		fog.density = 0.13 - j * 0.031
		fog.edge_fade = 1.63
		fog.albedo = Color("c2edff")
		plume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		plume.size = Vector3(3.5 - j * 0.28, 2.6, 2.3)
		plume.position = frame * Vector3(0.47 * j, 2.14 + j * 1.18, 0.61 * j)
		plume.material = fog
		add_child(plume)
