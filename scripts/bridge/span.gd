extends "res://scripts/ruins/kit.gd"
## North uses ice-blue navigation lights, south uses sodium vapor.
## Each anchorage faces toward the road in local +Z.


func build() -> void:
	for side in [-1, 1]:
		place(Vector3(0, 0, 33.5 * side), PI if side > 0 else 0.0)
		_anchorage(side)
		finish()
		place(Vector3.ZERO, PI if side > 0 else 0.0)
		_suspension(side)
		_parapet(side)
		finish()


func _anchorage(side: int) -> void:
	var tint := ICE if side > 0 else FIRE
	var paint := TEAL if side > 0 else Color("b14d20")
	for d in [-1, 1]:
		var x: float = 17.0 * d
		# Steel saddle and cable attachment above the original concrete pier.
		box(Vector3(x, 25.1, 0), Vector3(3.3, 3.9, 3.3), IRON)
		box(Vector3(x, 26.7, 0), Vector3(3.47, 0.54, 3.47), paint)
		pipe(Vector3(x, 26.7, -0.2), Vector3(x, 30.2, -0.2), 0.082, CHAR)
		box(Vector3(x, 30.23, -0.2), Vector3.ONE * 0.4, DANGER, LAMP)
		for level in 6:
			var y := level * 4.0 + 0.5
			box(Vector3(x, y, 0), Vector3(2.89, 0.48, 2.89), paint)
			for k in [-1, 1]:
				box(Vector3(x + k * 1.15, y + 1.99, 1.29), Vector3(0.25, 4, 0.24), IRON)
				beam(Vector3(x + k * 1.1, y, 1.32), Vector3(x - k * 1.1, y + 4, 1.32), 0.21, paint)
			box(Vector3(x, y + 0.31, 1.5), Vector3(1.92, 0.092, 0.14), tint, INDICATOR)
		beam(Vector3(x, 11, 0), Vector3(6.7 * d, 24.2, 0), 1.05, IRON)
		beam(Vector3(x, 14, 0.58), Vector3(8.7 * d, 24.2, 0.58), 0.33, paint)
		beam(Vector3(x, 5.6, 0), Vector3(10 * d, 11.7, 0), 0.61, IRON)
		for k in [-1, 1]:
			beam(Vector3(x + k * 0.43, 25.8, 0), Vector3(x * 1.73, 0, -16), 0.22, CHAR)
		lamp(Vector3(x - d, 6.8, 3), tint, 10, 11)
		# Ramp-side return walls and end floodlights.
		box(Vector3(18.96 * d, 1.4, 0.5), Vector3(0.1, 2.8, 7.87), paint, PLASTER)
		box(Vector3(18.89 * d, 3.77, 0.5), Vector3(0.16, 0.25, 7.9), CHAR)
		for k in range(5):
			box(Vector3(18.77 * d, 2.8, k * 1.5 - 2.5), Vector3(0.33, 0.095, 0.75), tint, INDICATOR)
		box(Vector3(d * 12.5, 2, -4.42), Vector3(8.5, 3.98, 0.13), paint, PLASTER)
		stencil(Vector3(d * 12.5, 2.2, -4.27), "A" if side > 0 else "B", 2.61, CHALK)
		for z in [-3.5, -2.9]:
			pipe(Vector3(17 * d, 0, z), Vector3(17 * d, 6, z), 0.17, IRON)
			pipe(Vector3(17 * d, 6, z), Vector3(17 * d, 6, 0), 0.17, IRON)
	# A shuttered toll building closes each plaza. Keep the old route sign in front.
	box(Vector3(0, 3.92, -7.65), Vector3(35, 8.25, 6.25), STONE, PLASTER)
	for i in range(-7, 8):
		box(Vector3(2.21 * i, 5.84, -4.42), Vector3(2.07, 1.92, 0.16), CHAR, RUBBER)
		if (i + side) % 4 == 0:
			box(Vector3(2.21 * i, 5.84, -4.32), Vector3(1.85, 1.54, 0.08), tint, INDICATOR)
		box(Vector3(2.21 * i, 5.84, -4.18), Vector3(0.08, 1.95, 0.13), IRON)
		box(Vector3(2.21 * i, 5.76, -4.18), Vector3(2.2, 0.12, 0.12), IRON)
	for i in [-1, 1]:
		for j in range(15):
			box(Vector3(i * 4.14, 0.17 + j * 0.126, -4.405), Vector3(7.84, 0.11, 0.14), IRON)
		box(Vector3(i * 6.4, 2.82, -4.37), Vector3(2.15, 1.86, 0.15), paint)
		for k in 8:
			box(Vector3(i * 6.4, 2.08 + k * 0.185, -4.21), Vector3(1.81, 0.11, 0.11), CHAR)
	for i in range(-4, 5):
		box(Vector3(4.2 * i, 2.18, -4.19), Vector3(0.22, 4.35, 0.56), IRON)
		box(Vector3(4.2 * i, 7.8, -4.1), Vector3(0.58, 0.69, 0.85), paint)
	box(Vector3(0, 4.3, -4.12), Vector3(36, 0.59, 1.53), paint)
	box(Vector3(0, 7.82, -4.13), Vector3(36.2, 0.41, 1.34), CHAR)
	for i in [-2, -1, 0, 1, 2]:
		box(Vector3(7.6 * i, 3.94, -3.63), Vector3(2.7, 0.12, 0.24), tint, LAMP)
		lamp(Vector3(7.6 * i, 3.82, -3.19), tint, 3.3, 6)
	# Built-up truss and suspended highway sign with a damaged maintenance rail.
	for y in [9.15, 11.72, 23.65, 25.18]:
		box(Vector3(0, y, 0), Vector3(35, 0.41, 1.41), paint)
	for i in range(-8, 8):
		var x := i * 2.08
		beam(Vector3(x, 9.15, 0.34), Vector3(x + 2.08, 11.72, 0.34), 0.22, IRON)
		beam(Vector3(x, 11.72, 0.25), Vector3(x + 2.08, 9.15, 0.25), 0.22, IRON)
		box(Vector3(x, 12.32, 0), Vector3(0.081, 1.33, 0.083), IRON)
		if abs(i) > 5:
			continue
		box(Vector3(x, 24.47, 0.88), Vector3(0.25, 1.38, 0.26), IRON)
	box(Vector3(0, 12.93, 0), Vector3(34, 0.09, 0.09), IRON)
	box(Vector3(0, 10.45, 0.97), Vector3(14.81, 3.77, 0.32), CHAR)
	box(Vector3(0, 10.45, 1.16), Vector3(14.37, 3.42, 0.09), paint)
	stencil(Vector3(0, 10.66, 1.235), "NORTH   /   A" if side > 0 else "SOUTH   /   B", 1.92, CHALK)
	for i in [-1, 0, 1]:
		box(Vector3(i * 4.4, 12.29, 1.64), Vector3(2.69, 0.14, 0.72), CHAR)
		box(Vector3(i * 4.4, 12.18, 1.81), Vector3(2.24, 0.08, 0.28), tint, LAMP)
		lamp(Vector3(i * 4.4, 11.94, 2.47), tint, 4.4, 5.6)
	cable(Vector3(-15, 9.2, 0.3), Vector3(-3, 9.2, 0.3), 2.09, 0.094)
	cable(Vector3(-14, 9.2, 0.3), Vector3(6, 9.2, 0.3), 3.24, 0.055)


func _saddle(t: float) -> Vector3:
	return Vector3(9.06 + 7.94 * t * t, 6.71 + 19.16 * t * t, 33.5 * t)


func _suspension(side: int) -> void:
	# Twin curved main cables, clamp collars and independently broken hangers.
	for i in range(-16, 17):
		var top := _saddle(i / 16.0)
		if i < 16:
			var end := _saddle((i + 1) / 16.0)
			for x in [-0.23, 0.23]:
				pipe(top + Vector3.RIGHT * x, end + Vector3.RIGHT * x, 0.168, CHAR)
		box(top, Vector3(0.96, 0.54, 0.34), RUST)
		if abs(i) > 14:
			continue
		var foot := Vector3(8.85, 1.01, top.z)
		if i in [-7, -6, 4]:
			var torn := top + Vector3(0.47, -3.8, 0.62)
			pipe(top, torn, 0.083, CHAR)
			for k in 4:
				beam(torn, torn + Vector3(k * 0.12, -0.83, k * 0.32 - 0.6), 0.026, IRON)
			continue
		pipe(top, foot, 0.068, IRON)
		box(foot, Vector3(0.39, 0.81, 0.29), RUST)
		if i % 3 == 0:
			box(top + Vector3.UP * 0.34, Vector3(0.38, 0.14, 0.26), FIRE, INDICATOR)
	for z in [-24, -12, 12, 24]:
		var dead: bool = z == -12
		var arm := Vector3(6.49, 6.29, z)
		pipe(Vector3(8.76, 0.97, z), Vector3(8.76, 6.3, z), 0.106, IRON)
		beam(Vector3(8.76, 5.12, z), arm, 0.105, IRON)
		beam(Vector3(8.76, 6.26, z), arm, 0.14, IRON)
		box(arm, Vector3(1.52, 0.27, 0.55), CHAR)
		if dead:
			cable(arm, arm + Vector3(0.8, 0, 0), 1.66)
		else:
			var tint := ICE if z * side < 0 else Color("ffb96e")
			box(arm + Vector3.DOWN * 0.15, Vector3(1.32, 0.061, 0.45), tint, LAMP)
			lamp(arm + Vector3.DOWN * 0.45, tint, 8.6, 9.4)


func _parapet(side: int) -> void:
	for i in range(-10, 10):
		var z := 3.0 * i + 1.5
		box(Vector3(8.48, 0.44, z), Vector3(0.068, 0.8, 2.95), STONE if i % 3 else OCHRE, PLASTER)
		box(Vector3(8.39, 0.19, z), Vector3(0.14, 0.31, 2.93), CHAR)
		box(Vector3(8.42, 0.75, z), Vector3(0.071, 0.107, 2.88), RUST)
		box(Vector3(8.39, 0.57, z - 0.88), Vector3(0.08, 0.108, 0.34), FIRE if side < 0 else ICE, INDICATOR)
		for k in 5:
			var s := rng.randf_range(0.059, 0.29)
			box(
				Vector3(rng.randf_range(7.49, 8.35), 0.03, z + rng.randf()),
				Vector3(s, s * 0.49, s * 1.6),
				IRON if k % 2 else STONE,
				PLASTER,
				Vector3(0.25, k, 0.34)
			)
