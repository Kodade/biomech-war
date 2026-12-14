extends "res://scripts/foundry/kit.gd"
## The moving carriers and the four press crowns are cosmetic, as in the original arena.
const Kit = preload("res://scripts/foundry/kit.gd")
var _carriers: Array[Node3D] = []


func build() -> void:
	var sample := _pallet()
	for side in [-1, 1]:
		place(Vector3(side * 10, 0, 0))
		_line()
		for i in 4:
			# Each moving copy shares the same two MultiMeshes.
			var part: Node3D = sample.duplicate() if not _carriers.is_empty() else sample
			part.position = Vector3(side * 10, 1.035, -5.4 + i * 2.7)
			add_child(part)
			_carriers.append(part)
		for end in [-1, 1]:
			var yaw := PI if end > 0 else 0.0
			place(Vector3(side * 16, 0, end * 21), yaw)
			_press(1 + (1 if side > 0 else 0) + (2 if end < 0 else 0), BLUE if end > 0 else OXIDE)
			place(Vector3(side * 5, 0, end * 21.5), yaw)
			_case(1.5, 1.5, 0.75, BLUE if end > 0 else OXIDE)
			place(Vector3(side * 5 + 0.1, 0, end * 21.5 + 0.05), yaw + deg_to_rad(17))
			_case(1.0, 0.7, 1.85, IRON)
	place()
	_vents()
	_service_stop()
	finish()


func _pallet() -> Node3D:
	var builder := Kit.new()
	# Pallets move, so exclude them from the static reflection capture.
	builder.render_layer = 1
	builder.box(Vector3(0, 0.06, 0), Vector3(1.09, 0.105, 0.91), IRON)
	builder.box(Vector3(0, 0.18, 0), Vector3(0.28, 0.26, 0.72), BLACK)
	for s in [-1, 1]:
		builder.pipe(Vector3(0.16 * s, 0.3, -0.31), Vector3(0.16 * s, 0.3, 0.31), 0.049, PAINT)
		builder.pipe(Vector3(0, 0.31, -0.24), Vector3(0.43 * s, 0.31, -0.24), 0.101, IRON)
		builder.pipe(Vector3(0.28 * s, 0.31, -0.24), Vector3(0.44 * s, 0.31, -0.24), 0.163, SILVER)
		for j in 4:
			builder.box(
				Vector3(0.202 * s, 0.33, 0.11 * j - 0.035),
				Vector3(0.32 - j * 0.027, 0.075, 0.076),
				SILVER,
				STEEL,
				Vector3(0.0, 0.0, 0.35 * s)
			)
	builder.finish()
	return builder


func _process(delta: float) -> void:
	for part in _carriers:
		# Both lanes run at 1.2 m/s in opposite directions.
		part.position.z = wrapf(part.position.z - signf(part.position.x) * delta * 1.2, -5.4, 5.4)


func _line() -> void:
	for i in range(-24, 25):
		pipe(Vector3(-0.69, 0.957, i * 0.244), Vector3(0.69, 0.957, i * 0.244), 0.078, IRON)
	for s in [-1, 1]:
		var x: float = 0.788 * s
		box(Vector3(x, 0.95, 0), Vector3(0.13, 0.23, 12.05), PAINT)
		for i in range(-5, 6):
			var p := Vector3(x, 0.48, i)
			box(p, Vector3(0.14, 0.93, 0.117), IRON)
			box(p + Vector3(0, 0.582, 0), Vector3(0.095, 0.044, 0.63), HEAT, INDICATOR)
			for y in [0.18, 0.78]:
				pipe(Vector3(x, y, i), Vector3(x + 0.106 * s, y, i), 0.049, SILVER)
		for y in [0.29, 0.45]:
			pipe(Vector3(0.83 * s, y, -5.88), Vector3(0.83 * s, y, 5.88), 0.044, OXIDE)
		for z in [-4, 0, 4]:
			box(Vector3(0.868 * s, 0.64, z), Vector3(0.106, 0.37, 0.7), BLACK)
			for i in 6:
				box(
					Vector3(0.93 * s, 0.63, z - 0.24 + 0.094 * i),
					Vector3(0.021, 0.24, 0.057),
					ICE if i == 1 else IRON,
					INDICATOR
				)
		var foot := Vector3(0, 0.49, 6.01 * s)
		box(foot, Vector3(1.53, 0.83, 0.06), IRON)
		for i in range(-3, 4):
			box(
				foot + Vector3(0.19 * i, 0.26, 0.045 * s),
				Vector3(0.092, 0.22, 0.021),
				PAINT,
				STEEL,
				Vector3(0, 0, 0.49)
			)
	for z in [-3.8, 0, 3.8]:
		batten(Vector3(0, 6.04, z), WHITE, 2.4)
		for x in [-1, 1]:
			pipe(Vector3(x, 6.1, z), Vector3(x, 11.97, z), 0.021, IRON)
		spot(Vector3(0, 5.88, z), Vector3(0, 0, z + 0.16), WHITE, 11.5, 8, 43)


func _press(index: int, paint: Color) -> void:
	# The 4 x 4 m plinth is solid. Leave the opening around the ram visible from above.
	for y in [0.21, 2.8]:
		box(Vector3(0, y, 0), Vector3(4.09, 0.37, 4.09), paint)
	box(Vector3(0, 4.98, 0), Vector3(3.65, 1.04, 3.41), paint)
	box(Vector3(0, 5.53, 0), Vector3(3.77, 0.15, 3.61), IRON)
	box(Vector3(0, 4.38, 0), Vector3(3.6, 0.15, 3.27), BLACK)
	pipe(Vector3(0, 3.73, 0), Vector3(0, 4.41, 0), 0.59, SILVER)
	box(Vector3(0, 3.66, 0), Vector3(2.57, 0.31, 2.32), IRON)
	for j in range(-5, 6):
		box(Vector3(0.198 * j, 3.65, 1.17), Vector3(0.094, 0.296, 0.025), PAINT, STEEL, Vector3(0, 0, 0.44))
	for x in [-1.52, 1.52]:
		for z in [-1.36, 1.36]:
			pipe(Vector3(x, 3, z), Vector3(x, 5.82, z), 0.144, SILVER)
			for y in [3.0, 4.2, 5.61]:
				pipe(Vector3(x, y, z), Vector3(x, y + 0.19, z), 0.221, BLACK)
		cable(Vector3(x, 5.71, -1.15), Vector3(x, 4.62, 1.77), 0.64, 0.066)
	for i in 4:
		var old := frame
		frame = old.rotated_local(Vector3.UP, PI / 2 * i)
		box(Vector3(0, 1.53, 2.014), Vector3(3.63, 1.94, 0.048), BLACK)
		for j in range(-1, 2):
			box(Vector3(1.17 * j, 1.56, 2.06), Vector3(1.09, 1.78, 0.057), IRON)
			for row in 6:
				box(Vector3(1.17 * j, 1.73 + row * 0.095, 2.104), Vector3(0.79, 0.05, 0.034), BLACK)
			box(Vector3(1.17 * j + 0.37, 1.38, 2.12), Vector3(0.043, 0.32, 0.055), SILVER)
		box(Vector3(0, 4.97, 1.723), Vector3(2.86, 0.71, 0.06), BLACK)
		stencil(Vector3(0, 4.97, 1.77), "PRESS   /   0%d" % index, 0.38, WHITE)
		frame = old
	batten(Vector3(0, 4.29, 1.43), HEAT, 2.57)
	spot(Vector3(0, 4.01, 1.53), Vector3(0, 3, 0), HEAT, 5, 4, 69)
	spot(Vector3(0, 6.7, 4.9), Vector3(0, 2.2, 1.8), WHITE, 20, 10, 43)
	spot(Vector3(-4.1, 5.8, 3.76), Vector3(-1.95, 1.8, 0), ICE, 9, 9, 57)
	spot(Vector3(3.92, 5.2, -3.9), Vector3(0, 1.3, -1.9), ICE, 10, 9, 60)


func _case(width: float, height: float, y: float, tint: Color) -> void:
	var half := width * 0.5
	for s in [-1, 1]:
		for t in [-1, 1]:
			box(Vector3((half - 0.04) * s, y, (half - 0.04) * t), Vector3(0.125, height + 0.01, 0.125), SILVER)
		for edge in [-1, 1]:
			var h: float = y + (height * 0.5 - 0.074) * edge
			box(Vector3(0, h, half * s), Vector3(width, 0.133, 0.074), tint)
			box(Vector3(half * s, h, 0), Vector3(0.074, 0.133, width), tint)
		for x in [-0.28, 0.28]:
			box(Vector3(x * width, y, half * s), Vector3(0.075, height, 0.058), PAINT)
			box(Vector3(half * s, y, x * width), Vector3(0.058, height, 0.075), PAINT)
	box(Vector3(0, y, half + 0.025), Vector3(width * 0.45, 0.29, 0.04), BLACK)
	stencil(Vector3(0, y, half + 0.05), "F  /  09", 0.12, WHITE)


func _vents() -> void:
	# Radial falloff hides the hard edges of the old square steam billboards.
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color.WHITE, Color.TRANSPARENT])
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(0.99, 0.5)
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color = Color(0.74, 0.82, 0.95, 0.13)
	mist.albedo_texture = fade
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var puff := QuadMesh.new()
	puff.material = mist
	puff.size = Vector2(1.25, 1.25)
	for p: Vector3 in [Vector3(-25, 0, -5), Vector3(25, 0, 5), Vector3(-6, 0, -25), Vector3(6, 0, 25)]:
		box(p + Vector3.UP * 0.012, Vector3(1.4, 0.021, 1.4), BLACK)
		for j in range(-7, 8):
			box(p + Vector3(0, 0.027, j * 0.09), Vector3(1.31, 0.023, 0.046), SILVER)
		if quality == "low":
			continue
		var steam := CPUParticles3D.new()
		steam.position = p + Vector3.UP * 0.1
		steam.mesh = puff
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		steam.amount = 16
		steam.lifetime = 2.6
		steam.preprocess = 2.5
		steam.direction = Vector3.UP
		steam.spread = 12
		steam.gravity = Vector3(0.22, 0.23, 0)
		steam.initial_velocity_min = 0.55
		steam.initial_velocity_max = 1.1
		steam.scale_amount_min = 0.6
		steam.scale_amount_max = 1.55
		add_child(steam)


# The south maintenance crew left a loose lead, two spare filters and the parts tray.
func _service_stop() -> void:
	place(Vector3(5, 0, -21.5))
	var prev := Vector3(0.43, 0.047, 0.78)
	for i in 56:
		var a := i * 0.23
		var p := Vector3(1.14 + 0.85 * sin(a) + a * 0.09, 0.04, 1.76 - 0.95 * cos(a) + 0.28 * sin(a * 1.7))
		pipe(prev, p, 0.029, BLACK, RUBBER)
		prev = p
	pipe(prev, prev + Vector3(0.22, 0, 0.19), 0.053, PAINT)
	for i in 2:
		var p := Vector3(0.89 + 0.415 * i, 0, 0.39 - 0.41 * i)
		pipe(p, p + Vector3.UP * 0.48, 0.18, OXIDE if i else BLUE)
		for y in [0.03, 0.35, 0.48]:
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.027), 0.188, SILVER)
	box(Vector3(-0.61, 0.061, 1.1), Vector3(0.85, 0.112, 0.47), PAINT)
	box(Vector3(-0.61, 0.123, 1.1), Vector3(0.77, 0.018, 0.41), BLACK)
	for i in 6:
		var p := Vector3(-0.87 + i * 0.096, 0.145, 1.09)
		pipe(p, p + Vector3.UP * 0.05, 0.04, SILVER)
	spot(Vector3(1.2, 4.85, 2.2), Vector3(0, 0.1, 0.4), WHITE, 10, 8, 49)
