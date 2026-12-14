extends "res://scripts/vault/kit.gd"
## Six sealed culture vessels. C-05 has lost pressure and is thawing.
const GLASS = preload("res://shaders/vault_glass.gdshader")
const VESSELS := [
	Vector3(-12, 0, -13), Vector3(-12, 0, -19),
	Vector3(12, 0, -13), Vector3(12, 0, -19),
	Vector3(-5, 0, -16), Vector3(5, 0, -16),
]
var lamps: Array[OmniLight3D] = []
var elapsed := 0.0


func build() -> void:
	rng.seed = 1705
	for i in VESSELS.size():
		place(VESSELS[i])
		_vessel(i)
		place(VESSELS[i], PI)
		_console(i)
	place()
	_service_wall()
	_manifold()
	_walkway()
	_spill()
	for x in [-11, 0, 11]:
		place(Vector3(x, 0, -9.32), PI)
		threshold("07   /   CONTAINMENT" if x == 0 else "TRANSFER", GOLD)
	place()
	finish()


func _process(delta: float) -> void:
	elapsed += delta
	for i in lamps.size():
		lamps[i].light_energy = 1.94 + 0.28 * sin(elapsed * 1.3 + i * 1.1)


func _vessel(index: int) -> void:
	var failed := index == 4
	var hue := GOLD if failed else BLUE
	# A textured steel foot and a separate insulated cap.
	for y in [0.0, 3.34]:
		pipe(Vector3.UP * y, Vector3.UP * (y + 0.36), 0.87, IRON)
		for offset in [0.04, 0.31]:
			rim(Vector3.UP * (y + offset), 0.85, 0.095, 0.055, RIM, STEEL, 24)
		for j in 16:
			var yaw := j * TAU / 16
			box(Vector3.BACK.rotated(Vector3.UP, yaw) * 0.86 + Vector3.UP * (y + 0.17),
				Vector3(0.117, 0.23, 0.069), OXIDE if failed else ENAMEL, STEEL, Vector3(0, yaw, 0))
	for y in [0.69, 2.89]:
		rim(Vector3.UP * y, 0.761, 0.064, 0.058, IRON, STEEL, 32)
		for j in 8:
			var p := Vector3.BACK.rotated(Vector3.UP, j * PI / 4) * 0.772
			box(p + Vector3.UP * y, Vector3(0.093, 0.14, 0.081), RIM, STEEL, Vector3(0, j * PI / 4, 0))
	for y in [0.42, 3.28]:
		rim(Vector3.UP * y, 0.76, 0.076, 0.1, hue, LAMP, 32)
	pipe(Vector3.UP * 3.7, Vector3.UP * 4.48, 0.31, IRON)
	for side in [-1, 1]:
		var x: float = 0.743 * side
		var rail := Vector3(x * 0.69, 0.31, 0.587)
		pipe(rail, rail + Vector3.UP * 3.15, 0.029, IRON)
		pipe(Vector3(x, 0.32, 0), Vector3(x, 3.37, 0), 0.1, RIM)
		for y in [0.62, 2.99, 3.77]:
			pipe(Vector3(x, y, 0), Vector3(x, y + 0.14, 0), 0.133, BRASS)
		pipe(Vector3(x, 3.63, 0), Vector3(x, 4.02, 0), 0.084, OXIDE)
		pipe(Vector3(x, 4.02, 0), Vector3(0, 4.02, 0), 0.084, OXIDE)
		for j in 7:
			var spacing := j * 0.17
			box(Vector3(side * 0.59, 1.04 + spacing, 0.45),
				Vector3(0.014, 0.022, 0.075 if j % 3 else 0.15), ENAMEL, INDICATOR, Vector3(0, -side * 0.65, 0))
	# A curved glass wall leaves the mechanical culture inside readable in silhouette.
	var glass := CylinderMesh.new()
	glass.top_radius = 0.744
	glass.bottom_radius = 0.744
	glass.height = 3.02
	glass.radial_segments = 48
	glass.cap_top = false
	glass.cap_bottom = false
	var coat := ShaderMaterial.new()
	coat.shader = GLASS
	coat.set_shader_parameter("liquid", Color("f27625") if failed else Color("32cddf"))
	coat.set_shader_parameter("deposits", preload("res://assets/textures/worn_plaster_wall_rough_1k.jpg"))
	glass.material = coat
	var tank := MeshInstance3D.new()
	tank.mesh = glass
	tank.position = frame * Vector3(0, 1.85, 0)
	tank.layers = VAULT_LAYER
	tank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tank)
	_culture(index)
	_console(index)
	lamps.append(fill(Vector3.UP * 1.84, hue, 1.94, 6.67))
	if failed:
		mist(Vector3(0.5, 0.54, 0.92), Vector3(4.42, 1.95, 3.81), 0.18)
		for j in 3:
			cable(Vector3(-0.68, 0.15, 0.03), Vector3(-2.57, 0.046, 1.55 + 0.11 * j),
				Vector3(-0.43, -0.027, -0.29), 0.029, OXIDE if j == 0 else INK)


func _culture(index: int) -> void:
	# A segmented suspension spine and paired ceramic heat exchangers.
	pipe(Vector3.UP * 0.35, Vector3.UP * 3.41, 0.081, INK)
	for j in 14:
		var y := 0.85 + j * 0.144
		var r := 0.11 + 0.22 * sin((j + 1) * PI / 15.0)
		var spin := j * 0.23 + index
		pipe(Vector3.UP * y, Vector3.UP * (y + 0.087), r * 0.61, IRON)
		for side in [-1, 1]:
			var p := Vector3(0, y, 0)
			var q := Vector3(side * r, y + 0.07, 0).rotated(Vector3.UP, spin)
			var end := Vector3(side * r * 1.22, y - 0.10, 0.16).rotated(Vector3.UP, spin)
			pipe(p, q, 0.043, INK)
			pipe(q, end, 0.031, RIM)
	for j in 4:
		var a := Vector3.BACK.rotated(Vector3.UP, j * PI / 2) * 0.47
		cable(a + Vector3.UP * 3.38, Vector3.UP * 2.58, a * 0.38 + Vector3.DOWN * 0.32, 0.038)


func _console(index: int) -> void:
	box(Vector3(0, 3.53, 0.855), Vector3(0.74, 0.34, 0.09), INK)
	stencil(Vector3(0, 3.54, 0.908), "C–0%d" % (index + 1), 0.223, ENAMEL)
	box(Vector3(0, 0.47, 0.774), Vector3(0.52, 0.48, 0.15), IRON)
	box(Vector3(0, 0.54, 0.858), Vector3(0.45, 0.24, 0.024), INK)
	for j in 6:
		var p := Vector3(j * 0.062 - 0.154, 0.545, 0.88)
		box(p, Vector3(0.037, rng.randf_range(0.044, 0.18), 0.018), ALERT if index == 4 else MINT, INDICATOR)


func _service_wall() -> void:
	stencil(Vector3(0, 2.94, -23.55), "SOUTH   /   CRYO LAB", 0.71, INK)
	stencil(Vector3(0, 2.21, -23.55), "COLD STORAGE     •     ARRAY   01 – 06", 0.235, IRON)
	for side in [-1, 1]:
		place(Vector3(0, 0, -23.54))
		for j in 3:
			var y := 0.26 + j * 0.27
			pipe(Vector3(0, y, 0.11), Vector3(side * 17.67, y, 0.11), 0.094, BRASS if j == 2 else IRON)
		for x in [5.4, 8.53, 11.66, 14.79]:
			var p := Vector3(side * x, 2.36, 0)
			box(p, Vector3(2.77, 2.24, 0.23), ENAMEL)
			grille(p + Vector3(0, 0.22, 0.13), 2.38, 1.41, 14)
			for j in 6:
				box(p + Vector3(j * 0.18 - 0.99, -0.8, 0.13), Vector3(0.131, 0.089, 0.045), BLUE, INDICATOR)
		place(Vector3(side * 17.66, 0, -14), -side * PI / 2)
		threshold("WEST   /   PUMPS" if side < 0 else "EAST   /   POWER", GOLD)
		for z in [-7.3, -4.3, 3.06]:
			box(Vector3(side * z, 2.24, 0), Vector3(0.24, 4.46, 0.23), IRON)
	place()
	fixture(Vector3(0, 3.86, -21.25), BLUE, 3.1)
	spot(Vector3(0, 3.86, -21.25), Vector3(0, 1.8, -23.59), BLUE, 15.0, 7.6, 63)


func _manifold() -> void:
	for side in [-1, 1]:
		for x in [5.0, 12.0]:
			for j in 3:
				var start := Vector3(side * x + j * 0.32 - 0.32, 4.09, -23.59)
				pipe(start, start + Vector3.BACK * 14.28, 0.123, BRASS if j == 1 else RIM)
				for k in 5:
					var clip := start + Vector3.BACK * (1.39 + k * 2.81)
					pipe(clip, clip + Vector3.BACK * 0.11, 0.158, IRON)
		for z in [-21.8, -16.0, -10.8]:
			box(Vector3(side * 8.85, 4.35, z), Vector3(17.7, 0.27, 0.36), IRON)
			for j in 2:
				var y := 3.79 + j * 0.17
				pipe(Vector3(0, y, z), Vector3(side * 17.65, y, z), 0.079, RIM)
			for x in [2.26, 8.44, 15.22]:
				box(Vector3(side * x, 4.01, z), Vector3(0.094, 0.83, 0.34), IRON)
		var lamp := Vector3(side * 8.31, 3.89, -14.31)
		fixture(lamp, BLUE)
		spot(lamp, Vector3(side * 10.2, 0.62, -17), BLUE, 15.0, 9.2, 59)
		cable(Vector3(side * 8.44, 3.88, -16), Vector3(side * 8.44, 3.88, -21.8),
			Vector3(-0.46, -0.71, 0), 0.052)
		var entry := Vector3(side * 2.87, 3.92, -11.87)
		fixture(entry, GOLD if side < 0 else BLUE)
		spot(entry, Vector3(side * 4.34, 1.04, -16.73), GOLD if side < 0 else BLUE, 26.0, 10.6, 49, true)
		for k in 8:
			box(entry + Vector3(0, -0.71, -0.27 - k * 0.19), Vector3(1.97, 0.063, 0.069), IRON)
		for dx in [-0.96, 0.96]:
			box(entry + Vector3(dx, -0.71, -0.93), Vector3(0.072, 0.095, 1.5), RIM)
			pipe(entry + Vector3(dx, -0.71, -0.93), entry + Vector3(dx, 0.57, -0.93), 0.031, RIM)
	mist(Vector3(-3.65, 1.89, -14.12), Vector3(4.9, 4.1, 5.5), 0.028)


func _spill() -> void:
	# The thawed channel drains into the return grating. The loose coupling,
	# chipped insulation and displaced service hatch cluster at the failed line.
	var center := Vector3(-5, 0, -16)
	place(center)
	for j in 36:
		var angle := rng.randf_range(-1.34, 1.52)
		var p := Vector3.BACK.rotated(Vector3.UP, angle) * rng.randf_range(0.98, 2.49)
		var size := rng.randf_range(0.016, 0.13)
		box(p + Vector3.UP * (size * 0.18), Vector3(size, size * 0.42, size * 1.22),
			RIM if j % 5 else ENAMEL, STEEL, Vector3(angle, 0.35, angle * 4))
	for j in 3:
		var a := Vector3(0.48, 0.21, 0.53)
		var b := Vector3(1.98 + j * 0.13, 0.045, 1.46)
		cable(a, b, Vector3(0.22, -0.062, -0.19), 0.037, INK if j else BRASS)
		pipe(b, b + Vector3(0.053, 0, 0.21), 0.061, RIM)
	place(center + Vector3(0.21, 0, 1.64), -0.43)
	box(Vector3.UP * 0.034, Vector3(1.16, 0.062, 0.63), IRON, GRILLE)
	for z in [-0.28, 0.28]:
		box(Vector3(0, 0.065, z), Vector3(1.16, 0.051, 0.067), RIM)
	for j in 10:
		box(Vector3(-0.49 + j * 0.108, 0.075, 0), Vector3(0.043, 0.047, 0.48), BRASS,
			STEEL, Vector3(0, 0, -0.33))
	place(center)
	cable(Vector3(-0.67, 3.49, 0.03), Vector3(-2.58, 4.18, 0),
		Vector3(-0.77, -1.96, 0.65), 0.061)
	cable(Vector3(-0.55, 3.49, 0.03), Vector3(-2.58, 4.18, 0),
		Vector3(-0.77, -1.83, 0.65), 0.031, OXIDE)
	for j in 5:
		# Narrow ice fins below the top gasket.
		var a := Vector3(-0.41 + 0.057 * j, 3.28, 0.71)
		pipe(a, a + Vector3.DOWN * rng.randf_range(0.13, 0.62), 0.021, ENAMEL)
	place()


func _walkway() -> void:
	for side in [-1, 1]:
		for i in 14:
			var p := Vector3(side * 1.85, 0.013, -23.02 + i)
			box(p, Vector3(0.28, 0.021, 0.98), INK, GRILLE)
			for j in 8:
				box(p + Vector3(0, 0.016, -0.44 + j * 0.125), Vector3(0.289, 0.026, 0.036), IRON)
		for j in 6:
			var origin := Vector3(side * 3.04, 0.025, -11.16 - j * 2.05)
			for k in 5:
				box(origin + Vector3(0.117 * k * side, 0, 0), Vector3(0.067, 0.014, 0.35),
					BRASS, STEEL, Vector3(0, -side * 0.46, 0))
		var x: float = 1.16 * side
		pipe(Vector3(x, 3.91, -23.54), Vector3(x, 3.91, -9.34), 0.086, IRON)
		for k in 6:
			var p := Vector3(x, 3.91, -10.22 - k * 2.47)
			box(p + Vector3.UP * 0.27, Vector3(0.18, 0.58, 0.08), RIM)
			if k < 5:
				cable(p, p + Vector3.FORWARD * 2.47, Vector3(0.12, -0.23, 0), 0.026)
		place(Vector3(side * 5.87, 0, -9.35), PI)
		stencil(Vector3(0, 2.23, 0), "COLD   /   0%d" % (1 if side < 0 else 2), 0.52, INK)
		grille(Vector3(0, 1.06, 0.086), 4.68, 0.84, 8)
		place()
	var light := Vector3(-0.32, 3.76, -18.46)
	fixture(light, BLUE, 1.98)
	spot(light, Vector3(0.92, 0.24, -14.27), BLUE, 14.7, 9.67, 46)
	fill(Vector3(0, 2.49, -11.17), BLUE, 1.6, 5.33)
