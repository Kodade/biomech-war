extends "res://scripts/vault/kit.gd"
## The transfer loop connects all four doors of the pressure chamber.
const CRATES := [Vector3(-14, 0, 5), Vector3(14, 0, -5), Vector3(-14, 0, -5), Vector3(14, 0, 5)]


func build() -> void:
	rng.seed = 318
	for i in CRATES.size():
		_crate(CRATES[i], i)
	for side: int in [-1, 1]:
		# Chamber exterior. The portal facing north belongs to the server lab.
		place(Vector3(0, 0, 6.32 * side), 0.0 if side > 0 else PI)
		if side < 0:
			threshold("07   /   CONTAINMENT", BLUE)
		_return_lines()
		place(Vector3(side * 6.32, 0, 0), side * PI / 2)
		threshold("07   /   CONTAINMENT", BLUE)
		_observation(side)
		place(Vector3(0, 0, 8.68 * side), PI if side > 0 else 0.0)
		_divider(side)
		place(Vector3(side * 17.67, 0, 0), -side * PI / 2)
		threshold("WEST   /   PUMPS" if side < 0 else "EAST   /   POWER", GOLD)
		_loading_bay(side)
	place()
	finish()


func _crate(origin: Vector3, index: int) -> void:
	# Pressed panels and corner rails sit inside the original 1.2 m box.
	place(origin)
	box(Vector3.UP * 0.6, Vector3(1.13, 1.15, 1.13), IRON)
	for j in 4:
		place(origin, j * PI / 2)
		box(Vector3(0.54, 0.6, 0.54), Vector3(0.12, 1.2, 0.12), INK)
		for y in [0.095, 1.105]:
			box(Vector3(0, y, 0.56), Vector3(1.08, 0.15, 0.08), BRASS if index == 0 else RIM)
		for x in [-0.36, 0.36]:
			box(Vector3(x, 0.6, 0.58), Vector3(0.077, 1.15, 0.036), INK)
		box(Vector3(0, 0.91, 0.58), Vector3(0.33, 0.084, 0.032), INK)
		grille(Vector3(0, 0.39, 0.55), 0.55, 0.25, 4)
		if j == 0 or j == 2:
			stencil(Vector3(0, 0.7, 0.582), "CV   /   0%d" % (index + 1), 0.11, ENAMEL)
	for k in 5:
		box(Vector3(0, 1.18, (k - 2) * 0.21), Vector3(1.014, 0.035, 0.066), IRON)


func _return_lines() -> void:
	for side in [-1, 1]:
		for k in 3:
			var y := 0.33 + k * 0.245
			pipe(Vector3(side * 2.24, y, 0.084), Vector3(side * 6.19, y, 0.084), 0.074, BRASS if k == 1 else RIM)
		for x in [2.44, 4.08, 5.84]:
			box(Vector3(x * side, 2.25, 0.06), Vector3(0.13, 4.49, 0.135), IRON)
		for x in [3.21, 4.95]:
			grille(Vector3(side * x, 2.36, 0.061), 1.31, 1.71, 14)


func _observation(side: int) -> void:
	# Recessed instrument windows set into the solid containment wall.
	for j in [-1, 1]:
		var p := Vector3(j * 3.99, 1.96, 0.048)
		box(p, Vector3(3.67, 2.36, 0.08), RIM)
		box(p + Vector3.BACK * 0.054, Vector3(3.44, 2.11, 0.08), INK, GRILLE)
		for k in 10:
			var x := -1.49 + k * 0.33
			var color := BLUE if side > 0 else MINT
			box(p + Vector3(x, 0.0, 0.115), Vector3(0.046, 1.96, 0.04), IRON)
			for line in 3:
				var y := -0.56 + line * 0.43 + rng.randf_range(-0.11, 0.11)
				box(p + Vector3(x + 0.14, y, 0.097), Vector3(0.159, 0.034, 0.018), color, INDICATOR)
		for y in [-0.83, 0.82]:
			box(p + Vector3(0, y, 0.15), Vector3(3.61, 0.078, 0.067), BRASS)
		stencil(p + Vector3(0, 1.49, 0.091), "07    /    PRESSURE LOG", 0.184, ENAMEL)
		var lamp := p + Vector3(0, 1.89, 1.09)
		fixture(lamp, BLUE)
		spot(lamp, p, BLUE, 7.3, 4.89, 60)


func _divider(side: int) -> void:
	for x in [-11, 0, 11]:
		var anchor := frame
		frame = frame.translated_local(Vector3(x, 0, 0))
		threshold("NORTH   /   SERVERS" if side > 0 else "SOUTH   /   CRYO", MINT if side > 0 else BLUE)
		frame = anchor
	for sign_x in [-1, 1]:
		var x: float = sign_x * 5.74
		stencil(Vector3(x, 2.26, 0.024), "N" if side > 0 else "S", 1.41, INK)
		for k in 4:
			var pos := Vector3(x + sign_x * (0.98 + k * 0.39), 2.19, 0.022)
			for up in [-1, 1]:
				box(pos + Vector3(0, up * 0.163, 0), Vector3(0.102, 0.45, 0.024),
					BRASS, STEEL, Vector3(0, 0, up * sign_x * 0.65))
		for dx in [2.42, 4.46, 8.31, 13.23, 16.36]:
			box(Vector3(sign_x * dx, 2.25, 0.057), Vector3(0.205, 4.49, 0.12), IRON)
		for k in 3:
			var p := Vector3(0, 4.06, 0.68 + k * 0.29)
			pipe(p, p + Vector3(sign_x * 17.67, 0, 0), 0.093, OXIDE if k == 1 else IRON)
		for j in 8:
			box(Vector3(sign_x * (0.67 + 2.28 * j), 4.23, 0.93), Vector3(0.095, 0.49, 1.14), RIM)
		var lamp := Vector3(sign_x * 4.73, 3.82, 1.68)
		fixture(lamp, GOLD)
		spot(lamp, Vector3(sign_x * 6.42, 0.48, 0.05), GOLD, 12.4, 6.98, 52)
	fill(Vector3(0, 2.75, 1.12), BLUE if side < 0 else GOLD, 1.8, 5.57)


func _loading_bay(side: int) -> void:
	# A paused overhead trolley leaves the floor clear under its twin rails.
	for x in [-1.1, 1.1]:
		box(Vector3(x, 4.13, 5.6), Vector3(0.12, 0.63, 11.23), IRON)
		box(Vector3(x, 3.87, 5.6), Vector3(0.39, 0.10, 11.23), BRASS)
	fill(Vector3(0, 2.73, 5.43), BLUE, 2.3, 7.97)
	var rail := 4.28 if side < 0 else 7.31
	box(Vector3(0, 3.68, rail), Vector3(2.91, 0.35, 1.08), BRASS)
	for k in 7:
		box(Vector3((k - 3) * 0.39, 3.68, rail + 0.55), Vector3(0.16, 0.336, 0.02),
			INK, STEEL, Vector3(0, 0, -0.58))
	pipe(Vector3(-0.85, 3.37, rail), Vector3(0.85, 3.37, rail), 0.22, IRON)
	for j in [-1, 1]:
		for k in 5:
			var p := Vector3(j * (2.85 + k * 1.05), 1.39, 0.049)
			box(p, Vector3(1.03, 2.78, 0.09), IRON)
			box(p + Vector3.BACK * 0.073, Vector3(0.96, 2.61, 0.06), RIM if k != 2 else BRASS)
			grille(p + Vector3(0, 0.9, 0.128), 0.65, 0.41, 6)
			box(p + Vector3(0.31, -0.23, 0.146), Vector3(0.062, 0.3, 0.085), INK)
		var lamp := Vector3(j * 3.75, 3.88, 6.55)
		fixture(lamp, GOLD, 2.23)
		spot(lamp, Vector3(j * 5.15, 0.58, 3.49), GOLD, 25.0, 9.69, 51, j == side)
		for k in 9:
			var pos := lamp + Vector3(0, -0.73, -1.49 + k * 0.167)
			box(pos, Vector3(2.33, 0.064, 0.073), IRON, STEEL, Vector3(0, j * 0.14, 0))
		for dx in [-1.14, 1.14]:
			box(lamp + Vector3(dx, -0.73, -0.82), Vector3(0.058, 0.097, 1.8), IRON)
			pipe(lamp + Vector3(dx, -0.73, -0.82), lamp + Vector3(dx, 0.61, -0.82), 0.025, RIM)
		for k in 22:
			var x: float = j * rng.randf_range(2.69, 6.11)
			var pos := Vector3(x, 0.012 + k * 0.0006, rng.randf_range(0.42, 2.67))
			box(pos, Vector3(0.19, 0.008, 0.26), ENAMEL if k % 4 else OXIDE, STEEL,
				Vector3(0, rng.randf_range(-PI, PI), 0))
	cable(Vector3(-1.11, 3.92, 0), Vector3(-1.11, 3.63, rail), Vector3(-0.28, -0.59, 0), 0.04)
	mist(Vector3(3.8 * side, 1.92, 5.8), Vector3(4.18, 4.07, 5.48), 0.027)
