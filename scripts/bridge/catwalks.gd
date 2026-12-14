extends "res://scripts/ruins/kit.gd"


## Service gallery under each shoulder. All overhead runs are above head height.
func build() -> void:
	for side in [1, -1]:
		place(Vector3.ZERO, PI if side < 0 else 0.0)
		_service(side)
		_rail(side)
		finish()


func _service(side: int) -> void:
	var tint := Color("ffb458") if side < 0 else ICE
	var paint := OCHRE if side < 0 else TEAL
	# The delivery pipes tuck between the original girders and the deck lip.
	for i in 3:
		var x := 6.74 + i * 0.61
		pipe(Vector3(x, -1.42, -29.9), Vector3(x, -1.42, 29.9), 0.22, paint if i == 1 else IRON)
		for j in range(-7, 8):
			pipe(Vector3(x, -1.42, j * 4 - 0.11), Vector3(x, -1.42, j * 4 + 0.11), 0.27, CHAR)
	for i in range(-6, 7):
		var z := 4.5 * i
		box(Vector3(8.82, -1.74, z), Vector3(0.39, 1.54, 4.47), paint)
		box(Vector3(8.99, -2.4, z), Vector3(0.41, 0.14, 4.52), IRON)
		box(Vector3(8.94, -1.74, z - 2.18), Vector3(0.32, 1.42, 0.2), RUST)
		beam(Vector3(9.07, -1.07, z - 2.08), Vector3(9.07, -2.42, z + 2.09), 0.127, CHAR)
		box(Vector3(6.8, -1.92, z), Vector3(4, 0.19, 0.25), IRON)
		if i % 2 == 0:
			box(Vector3(8.87, -2.57, z), Vector3(0.68, 0.19, 1.73), CHAR)
			box(Vector3(8.87, -2.69, z), Vector3(0.41, 0.08, 1.51), tint, LAMP)
			lamp(Vector3(9.21, -2.82, z), tint, 3.41, 6.8)
		else:
			cable(Vector3(7.1, -1.68, z), Vector3(7.12, -1.68, z + 4.4), 0.92, 0.058)
	for z in [-20, 0, 20]:
		box(Vector3(4.06, -5, z), Vector3(0.18, 6, 2.93), paint, PLASTER)
		stencil(Vector3(4.19, -3.76, z), "E  /  2" if side > 0 else "W  /  1", 0.81, CHALK, PI / 2)
		for x in [4.26, 5.44]:
			pipe(Vector3(x, -14, z), Vector3(x, -1.63, z), 0.19, IRON)
			for y in [-4.97, -2.55]:
				pipe(Vector3(x, y, z), Vector3(x, y + 0.25, z), 0.24, RUST)
		beam(Vector3(4.2, -7, z), Vector3(5.54, -2, z), 0.37, CHAR)
		lamp(Vector3(5.41, -3, z + 1), tint, 1.93, 5)
	# Repeating deck joints and edge lines frame the open walking lane.
	for x in [7.15, 13.96]:
		box(Vector3(x, -4.988, 0), Vector3(0.14, 0.021, 37.55), OCHRE)
	for j in range(-4, 5):
		box(Vector3(10.5, -4.99, j * 4), Vector3(8.4, 0.022, 0.083), CHAR)


func _rail(side: int) -> void:
	var tint := ICE if side > 0 else FIRE
	for edge in [-1, 1]:
		var x: float = 10.5 + 4.35 * edge
		pipe(Vector3(x, -3.765, -19), Vector3(x, -3.765, 19), 0.063, OCHRE)
		for i in range(-9, 10):
			var z := i * 2.0
			box(Vector3(x, -4.39, z), Vector3(0.38, 1.22, 1.93), IRON if i % 3 else TEAL)
			box(Vector3(x, -4.44, z + 0.94), Vector3(0.46, 1.12, 0.08), RUST)
			box(Vector3(x, -4.78, z), Vector3(0.43, 0.32, 1.94), CHAR)
			box(Vector3(x, -3.99, z), Vector3(0.41, 0.053, 1.48), tint, INDICATOR if i % 3 == 0 else STEEL)
			for k in [-1, 1]:
				box(Vector3(x, -4.41, z + k * 0.37), Vector3(0.395, 0.37, 0.59), CHAR)
		if edge > 0:
			for i in range(-2, 3):
				var z := i * 7.0
				var base := Vector3(x + 0.38, -3.81, z)
				pipe(base - Vector3.UP * 2.1, base + Vector3.UP * 1.13, 0.071, IRON)
				box(base + Vector3.UP * 1.13, Vector3(0.26, 0.46, 0.27), tint, LAMP)
				box(base + Vector3.UP * 1.39, Vector3(0.36, 0.13, 0.36), CHAR)
				lamp(base + Vector3(-0.54, 1, 0), tint, 1.37, 5)


func ramp(pose: Transform3D, length: float) -> void:
	frame = pose
	for d in [-1, 1]:
		box(Vector3(d * 2.58, 1.21, 0), Vector3(0.21, 0.085, length), OCHRE)
		box(Vector3(d * 2.17, 0.009, 0), Vector3(0.126, 0.02, length), OCHRE)
		for i in 8:
			var z: float = (i - 3.5) * length / 8
			box(Vector3(d * 2.58, 0.6, z), Vector3(0.19, 1.19, 0.12), RUST)
			box(Vector3(d * 2.58, 0.87, z + 0.31), Vector3(0.17, 0.103, 0.47), ICE, INDICATOR)
			for j in 3:
				box(Vector3(d * 1.74, 0.014, z + j * 0.24 - 0.28), Vector3(0.56, 0.035, 0.084), IRON)
	finish()
