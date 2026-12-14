extends "res://scripts/foundry/kit.gd"


## Skin the existing solid guard plates on both sides. Preserve the two central openings.
func build() -> void:
	for side in [-1, 1]:
		place(Vector3(0, 4, 14 * side), 0 if side > 0 else PI)
		_gallery(side)
		for end in [-1, 1]:
			_ramp(end)
		place(Vector3(0, 4, 8.125 * side), PI / 2)
		batten(Vector3(0, 4.35, 0), ICE, 2.56)
		spot(Vector3(0, 4.16, 0), Vector3(0, 0, 0.01), ICE, 15, 8, 58)
		for x in [-1, 1]:
			pipe(Vector3(x, 4.39, 0), Vector3(x, 6.32, 0), 0.026, IRON)
		for i in range(-3, 4):
			box(Vector3(1.18 * i, 0.009, 0), Vector3(0.048, 0.016, 2.92), BLACK)
		for edge in [-1, 1]:
			box(Vector3(0, 0.012, edge * 1.316), Vector3(8.23, 0.019, 0.067), PAINT)
			for k in range(-3, 4):
				box(Vector3(k * 1.17, 0.02, edge * 1.428), Vector3(0.36, 0.025, 0.046), ICE, INDICATOR)
			_guard(0, 1.56 * edge, 8.25, 1.1)
	place()
	_hub()
	finish()


func _gallery(side: int) -> void:
	var tint := ICE if side > 0 else HEAT
	var paint := BLUE if side > 0 else PAINT
	_guard(0, 1.7, 32.0, 1.1)
	for x in [-8.75, 8.75]:
		_guard(x, -1.7, 14.5, 1.1)
	for x in [-14, -5, 5, 14]:
		var p := Vector3(x, -4, 0)
		for y in [0.14, 0.44, 2.86, 3.45]:
			box(p + Vector3.UP * y, Vector3(0.82, 0.18, 0.82), paint if y < 1.0 else IRON)
		for s in [-1, 1]:
			box(p + Vector3(0, 1.66, 0.31 * s), Vector3(0.48, 2.23, 0.06), paint)
			for j in 4:
				box(
					p + Vector3(0, 0.78 + 0.226 * j, 0.36 * s),
					Vector3(0.44, 0.108, 0.022),
					BLACK,
					STEEL,
					Vector3(0, 0, 0.38)
				)
			beam(p + Vector3(0, 2.7, 0), p + Vector3(s * 1.55, 3.55, 0), 0.14)
	for x in [-5, 5]:
		spot(Vector3(x, 1.8, 5.65), Vector3(x, -2, 0), WHITE, 11, 11, 57)
		spot(Vector3(x, -0.85, 2.41), Vector3(x, -2.6, 0), tint, 4.5, 5.3, 52)
	for z in [-1.46, 1.46]:
		box(Vector3(0, -0.47, z), Vector3(32, 0.15, 0.19), IRON)
		pipe(Vector3(-15.9, -0.61, z), Vector3(15.9, -0.61, z), 0.071, paint)
		for i in range(-7, 8):
			box(Vector3(i * 2, -0.58, z), Vector3(0.08, 0.26, 0.2), BLACK)
	for x in [-10, 0, 10]:
		batten(Vector3(x, -0.54, 1.21), tint, 2.63)
		spot(Vector3(x, -0.77, 1.21), Vector3(x, -4, 3.3), tint, 10, 8, 61)
		batten(Vector3(x, 4.7, 0), WHITE)
		for d in [-0.72, 0.72]:
			pipe(Vector3(x + d, 4.75, 0), Vector3(x + d, 7.5, 0), 0.021, IRON)
		spot(Vector3(x, 4.42, 0), Vector3(x, 0, 0.3), WHITE, 12, 9, 54)
	for j in [-1, 1]:
		spot(Vector3(j * 9, 2.81, 5.42), Vector3(j * 9, -1.6, 1.73), WHITE, 18, 10, 53)
		box(Vector3(j * 10, 0.57, 1.84), Vector3(3, 0.75, 0.095), paint)
		stencil(Vector3(j * 10, 0.57, 1.91), "N    /    01" if side > 0 else "S    /    02", 0.48, WHITE)
	box(Vector3(0, 0.57, 1.87), Vector3(6.25, 0.98, 0.125), BLACK)
	stencil(Vector3(0, 0.57, 1.95), "‹    SMELTING     /     CASTING    ›", 0.336, WHITE)
	spot(Vector3(0, 3.1, 4.1), Vector3(0, 0.36, 1.65), tint, 8, 7, 62)
	# Catenary drop along the outside, well above the ground route.
	cable(Vector3(-12, -0.35, 1.94), Vector3(-5, -0.35, 1.94), 0.61)
	cable(Vector3(5, -0.35, 1.92), Vector3(13, -0.35, 1.92), 0.77)


func _guard(x: float, z: float, length: float, height: float) -> void:
	var p := Vector3(x, 0, z)
	var run := Vector3.RIGHT * (length * 0.5 - 0.04)
	pipe(p - run + Vector3.UP * height, p + run + Vector3.UP * height, 0.064, PAINT)
	box(p + Vector3.UP * 0.14, Vector3(length, 0.21, 0.152), IRON)
	var count := ceili(length / 2.1)
	var pitch := (length - 0.14) / count
	for j in range(count + 1):
		var post := p + Vector3.RIGHT * (pitch * (j - count * 0.5))
		box(post + Vector3.UP * height * 0.5, Vector3(0.112, height, 0.196), SILVER)
		box(post + Vector3.UP * 0.19, Vector3(0.19, 0.34, 0.22), BLACK)
		box(post + Vector3.UP * (height - 0.14), Vector3(0.12, 0.091, 0.216), PAINT, INDICATOR)
		if j == count:
			continue
		var panel := post + Vector3(pitch * 0.5, height * 0.56, 0)
		box(panel, Vector3(pitch - 0.17, height * 0.61, 0.14), IRON if j % 4 else BLUE)
		for y in [-0.19, 0.19]:
			box(panel + Vector3.UP * y, Vector3(pitch - 0.31, 0.042, 0.161), BLACK)
		for d in [-1, 1]:
			for f in [-1, 1]:
				var bolt := panel + Vector3((pitch * 0.5 - 0.16) * d, 0, f * 0.084)
				pipe(bolt, bolt + Vector3.BACK * 0.024 * f, 0.033, SILVER)
		if j % 3 == 0:
			for k in range(-2, 3):
				box(
					panel + Vector3.RIGHT * k * 0.24,
					Vector3(0.112, 0.34, 0.154),
					PAINT,
					STEEL,
					Vector3(0, 0, -0.47)
				)


func _ramp(end: int) -> void:
	var parent := frame
	var angle := deg_to_rad(24.0)
	var run := 4.0 / tan(angle)
	var direction := Vector3(-end * run, 4, 0).normalized()
	var slope := Basis.looking_at(direction)
	var mid := Vector3(end * (16 + run * 0.5), -2, 0)
	# Align local +X with the sloped deck. Rail placement follows the collider basis.
	frame = parent * Transform3D(slope.rotated(slope.y, PI / 2), mid)
	var length := 4.0 / sin(angle)
	for s in [-1, 1]:
		_guard(0, 1.83 * s, length, 1.0)
		box(Vector3(0, 0.008, s * 1.48), Vector3(length, 0.014, 0.074), PAINT)
	for j in range(-11, 12):
		box(Vector3(j * 0.408, 0.012, 0), Vector3(0.037, 0.02, 2.87), IRON)
	frame = parent
	for i in 3:
		box(Vector3((16 + run + 0.28 + i * 0.27) * end, -3.984, 0), Vector3(0.102, 0.026, 3.24), ICE, INDICATOR)
	spot(Vector3(end * 24, 2, 0), Vector3(end * 20, -1.9, 0), ICE, 13, 11, 58)


func _hub() -> void:
	for j in 4:
		place(Vector3.ZERO, PI / 2 * j)
		for x in [-3.5, 3.5]:
			box(Vector3(x, 1.82, 3.86), Vector3(0.57, 3.46, 0.065), OXIDE)
			for y in [0.21, 0.48, 3.18]:
				box(Vector3(x, y, 3.88), Vector3(0.78, 0.18, 0.14), PAINT)
		batten(Vector3(0, 3.47, 3.54), WHITE)
		spot(Vector3(0, 3.23, 3.54), Vector3(0, 0, 4.8), WHITE, 7.6, 7.2, 61)
		box(Vector3(0, 3.8, 4.013), Vector3(7.96, 0.34, 0.063), PAINT)
		for i in range(-10, 11):
			box(Vector3(0.36 * i, 3.8, 4.051), Vector3(0.176, 0.344, 0.023), BLACK, STEEL, Vector3(0, 0, 0.44))
	place()
	band(Vector3.UP * 4.018, 1.5, 0.37, 0.034, BLACK)
	band(Vector3.UP * 4.04, 1.27, 0.075, 0.043, HEAT, 48, INDICATOR)
	for i in 32:
		var a := i * TAU / 32
		box(
			Vector3(0, 4.04, 1.52).rotated(Vector3.UP, a),
			Vector3(0.14, 0.024, 0.26),
			PAINT,
			STEEL,
			Vector3(0, a + 0.32, 0)
		)
	# Take the underside back from the deep shadow underneath the transfer deck.
	for j in [-1, 1]:
		for i in 3:
			var x: float = j * (2.47 + 0.22 * i)
			pipe(Vector3(x, 3.31, -3.97), Vector3(x, 3.31, 3.97), 0.088, OXIDE if i == 1 else SILVER)
		cable(Vector3(3.42 * j, 3.4, 3.48), Vector3(3.42 * j, 3.4, -3.48), 0.54)
		batten(Vector3(j * 1.65, 3.36, 0), ICE)
		spot(Vector3(1.64 * j, 3.2, 0), Vector3(j * 3.44, 0, 0), ICE, 5.8, 6, 64)
	for x in [-1.78, 1.78]:
		batten(Vector3(x, 8.32, 0), HEAT, 1.62)
		spot(Vector3(x, 8.1, 0), Vector3(0, 4, 0), HEAT, 12, 8, 47)
		for d in [-0.66, 0.66]:
			pipe(Vector3(x + d, 8.38, 0), Vector3(x + d, 10.1, 0), 0.027, IRON)
	# A suspended transfer trolley above the open central span.
	for x in [-2.36, 2.36]:
		box(Vector3(x, 10.55, 0), Vector3(0.29, 0.31, 54), IRON)
		box(Vector3(x, 10.76, 0), Vector3(0.55, 0.127, 54), BLACK)
		for z in range(-24, 25, 6):
			pipe(Vector3(x, 10.76, z), Vector3(x, 12.4, z), 0.052, SILVER)
	box(Vector3(0, 10.12, 0), Vector3(5.48, 0.52, 2.01), PAINT)
	for z in [-1, 1]:
		for i in range(-4, 5):
			box(
				Vector3(i * 0.52, 10.12, 1.017 * z), Vector3(0.26, 0.52, 0.047), BLACK, STEEL, Vector3(0, 0, 0.52)
			)
		pipe(Vector3(-0.56, 9.86, z * 0.18), Vector3(-0.18, 8.9, z * 0.18), 0.049, BLACK)
		pipe(Vector3(0.56, 9.86, z * 0.18), Vector3(0.18, 8.9, z * 0.18), 0.049, BLACK)
	pipe(Vector3(0, 8.76, -0.33), Vector3(0, 8.76, 0.33), 0.43, PAINT)
	var prev := Vector3(0, 8.5, 0)
	for i in 17:
		var a := i * 0.28
		var p := Vector3(-0.28 + 0.28 * cos(a), 7.99 - 0.28 * sin(a), 0)
		pipe(prev, p, 0.089, SILVER)
		prev = p
