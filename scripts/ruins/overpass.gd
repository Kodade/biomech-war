extends "res://scripts/ruins/kit.gd"
## Low-clearance service underpass with insulated trunk lines and repair plates.


func build() -> void:
	for side in [1, -1]:
		place(Vector3.ZERO, PI if side < 0 else 0.0)
		_lip()
		_columns()
		_walkway()
		_pump_room()
		finish()


func _lip() -> void:
	# Split the road fascia into replacement panels with staggered cable drops.
	for i in range(-4, 5):
		var x := i * 4.0
		box(Vector3(x, 3.95, 3.79), Vector3(3.94, 0.64, 0.16), TEAL if i % 3 else IRON)
		box(Vector3(x, 4.29, 3.85), Vector3(3.99, 0.08, 0.18), RUST)
		for j in [-1, 1]:
			box(Vector3(x + 1.85 * j, 3.93, 3.89), Vector3(0.18, 0.69, 0.062), CHAR)
		if i % 2 != 0:
			box(Vector3(x, 3.77, 3.91), Vector3(1.6, 0.091, 0.082), ICE, INDICATOR)
		if i in [-3, 2, 3]:
			cable(Vector3(x - 1.79, 3.8, 4.02), Vector3(x + 1.85, 3.8, 4.02), 0.44 + 0.12 * i)
	for i in 3:
		var y := 3.08 + i * 0.194
		pipe(Vector3(-17.95, y, 3.49), Vector3(17.95, y, 3.49), 0.086, IRON if i == 0 else RUST)
		for x in range(-16, 17, 4):
			pipe(Vector3(x - 0.06, y, 3.49), Vector3(x + 0.06, y, 3.49), 0.106, CHAR)
	box(Vector3(0, 3.985, 3.96), Vector3(5.37, 0.69, 0.12), CHAR)
	stencil(Vector3(0, 3.985, 4.035), "07     /     UNDERPASS", 0.42, CHALK)
	for x in [-8, 8]:
		# Flood the lower route without placing a light in the player's path.
		box(Vector3(x, 3.55, 4.07), Vector3(1.36, 0.25, 0.45), CHAR)
		box(Vector3(x, 3.46, 4.22), Vector3(1.12, 0.14, 0.22), ICE, LAMP)
		lamp(Vector3(x, 3.21, 4.52), ICE, 4.4, 7.1)


func _columns() -> void:
	for x in [-14, -5, 5, 14]:
		var p := Vector3(x, 0, 3)
		for y in [0.26, 2.94, 3.48]:
			box(p + Vector3.UP * y, Vector3(1.56, 0.23, 1.56), IRON)
		for d in [-1, 1]:
			for back in [-1, 1]:
				box(p + Vector3(0.68 * d, 1.8, 0.68 * back), Vector3(0.14, 3.6, 0.14), RUST)
			box(p + Vector3(0, 1.38, 0.71 * d), Vector3(1.25, 1.97, 0.039), TEAL)
			box(p + Vector3(0.71 * d, 1.38, 0), Vector3(0.039, 1.97, 1.25), IRON)
		for i in 4:
			box(
				p + Vector3(i * 0.285 - 0.43, 0.74, 0.75),
				Vector3(0.145, 0.52, 0.041),
				OCHRE,
				STEEL,
				Vector3(0, 0, 0.47)
			)
		stencil(p + Vector3(0, 1.78, 0.755), "B" if abs(x) == 5 else "C", 0.89, CHALK)
		for h in [0.25, 2.9]:
			for k in [-1, 1]:
				box(p + Vector3(k * 0.51, h, 0.79), Vector3.ONE * 0.089, CHAR)


func _walkway() -> void:
	# Interlocking plates and flush expansion strips on the bridge and ramp.
	for i in range(-8, 9):
		var x := i * 2.05
		box(Vector3(x, 4.408, 1.86), Vector3(2.025, 0.026, 3.7), IRON if i % 3 else CHAR)
		box(Vector3(x, 4.429, 0.18), Vector3(1.47, 0.014, 0.064), OCHRE)
		box(Vector3(x, 4.429, 3.04), Vector3(2.01, 0.014, 0.11), OCHRE)
		if abs(i) > 1:
			box(Vector3(x, 4.43, 3.51), Vector3(1.98, 0.026, 0.26), CHAR)
	for i in 12:
		box(Vector3(-8.74 + i * 0.497, 5.13, 3.56), Vector3(0.225, 0.53, 0.03), OCHRE, STEEL, Vector3(0, 0, -0.49))
	box(Vector3(-6, 5.61, 3.3), Vector3(6.04, 0.12, 0.58), IRON)
	box(Vector3(-6, 5.0, 3.02), Vector3(5.92, 1.13, 0.096), TEAL)
	for x in [-8.83, -7.5, -4.5, -3.17]:
		box(Vector3(x, 5, 2.95), Vector3(0.16, 1.19, 0.075), IRON)
	stencil(Vector3(-6, 5.04, 2.95), "07   //   LINK", 0.43, CHALK, PI)
	var slope := Transform3D(Basis(Vector3.BACK, deg_to_rad(26)), Vector3(-21.5, 2, 0))
	frame = frame * slope
	# ArenaDetails replaces these strips with chipped paint on the bare slab.
	if not preload("res://scripts/realism/vault_light.gd").enabled():
		for d in [-1, 1]:
			box(Vector3(0, 0.312, 2.18 * d), Vector3(8.91, 0.035, 0.16), OCHRE)
	for i in range(-9, 10):
		box(Vector3(i * 0.44, 0.314, 0), Vector3(0.069, 0.031, 4.21), IRON)
	frame = frame * slope.affine_inverse()


func _pump_room() -> void:
	for z in [-2.8, -1.5, 0, 1.5, 2.8]:
		box(Vector3(4.25, 3.53, z), Vector3(8.5, 0.12, 0.18), IRON)
	for i in 5:
		var x := 1.45 + i * 0.36
		pipe(Vector3(x, 3.35, -3.6), Vector3(x, 3.35, 3.6), 0.14, RUST if i % 2 else IRON)
	for z in [-2, 2]:
		box(Vector3(3.6, 3.39, z), Vector3(1.45, 0.18, 0.43), CHAR)
		box(Vector3(3.6, 3.27, z), Vector3(1.27, 0.082, 0.23), ICE, LAMP)
	lamp(Vector3(3.58, 2.97, 0.5), ICE, 3.1, 5.1)
	box(Vector3(8.56, 1.63, 0), Vector3(0.12, 3.26, 7.31), TEAL)
	for z in [-3.22, -2.78, 1.76, 2.13, 2.51, 2.89]:
		pipe(Vector3(8.37, 0, z), Vector3(8.37, 3.5, z), 0.107, RUST)
		for y in [0.31, 2.55]:
			pipe(Vector3(8.37, y, z), Vector3(8.37, y + 0.12, z), 0.147, IRON)
	box(Vector3(8.47, 1.61, -0.34), Vector3(0.098, 2.95, 3.74), IRON)
	box(Vector3(8.39, 2.22, -0.28), Vector3(0.11, 0.67, 3.42), CHAR)
	stencil(Vector3(8.314, 2.21, -0.28), "PUMP  /  07", 0.41, CHALK, -PI / 2)
	for j in 6:
		box(Vector3(8.35, 0.56 + j * 0.172, -0.34), Vector3(0.21, 0.096, 3.24), CHAR)
