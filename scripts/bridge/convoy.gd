extends "res://scripts/ruins/kit.gd"
## The original box bodies remain at their exact poses. Model the vehicles
## around those volumes, facing local +Z so the mirrored convoy shares a kit.
const GLASS := Color("101921")
const TIRE := Color("100f11")
const ENAMEL := Color("c8b596")


func _init() -> void:
	super()
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://shaders/bridge_enamel.gdshader")
	enamel.set_shader_parameter("wear", preload("res://assets/textures/worn_plaster_wall_diff_1k.jpg"))
	enamel.set_shader_parameter("pitting", preload("res://assets/textures/worn_plaster_wall_nor_gl_1k.jpg"))
	_materials[STEEL] = enamel


func _wheel(x: float, z: float, r: float) -> void:
	var hub := Vector3(x, r, z)
	var axis := Vector3.RIGHT * signf(x)
	pipe(hub - axis * r * 0.63, hub + axis * r * 0.23, r, TIRE, RUBBER)
	pipe(hub + axis * r * 0.22, hub + axis * r * 0.26, r * 0.69, IRON)
	pipe(hub + axis * r * 0.26, hub + axis * r * 0.33, r * 0.49, CHAR)
	pipe(hub + axis * r * 0.33, hub + axis * r * 0.41, r * 0.21, RUST)
	for i in 6:
		var offset := Vector3(0, cos(i * TAU / 6), sin(i * TAU / 6)) * r * 0.38
		box(hub + offset + axis * r * 0.35, Vector3.ONE * r * 0.112, CHALK)
	box(hub + Vector3.UP * (r + 0.035), Vector3(r * 0.81, 0.091, 2.32 * r), CHAR)


func truck(pose: Transform3D, weather: Texture2D) -> void:
	frame = pose
	var paint := Color("758074") if pose.origin.x < 0 else Color("a4532b")
	box(Vector3(0, 0.64, 0), Vector3(2.23, 0.85, 6.91), CHAR)
	box(Vector3(0, 1.22, 0), Vector3(2.59, 0.55, 6.97), paint)
	box(Vector3(0, 1.23, 2.54), Vector3(2.43, 0.91, 1.81), paint)
	# Split windshield and a buckled roof, offset to match the tilted cab.
	var base := frame
	frame = pose * Transform3D(Basis(Vector3.BACK, deg_to_rad(4)), Vector3(0, 2.1, 2.3))
	box(Vector3(0, -0.32, 0), Vector3(2.41, 0.55, 2.2), paint)
	box(Vector3(0, 0.21, -0.05), Vector3(2.34, 0.59, 2.13), GLASS, RUBBER)
	box(Vector3(-0.045, 0.575, -0.02), Vector3(2.54, 0.14, 2.24), paint, STEEL, Vector3(-0.021, 0, 0.028))
	for x in [-1.16, 0, 1.16]:
		beam(Vector3(x, -0.09, 1.14), Vector3(x, 0.54, 1.01), 0.104, IRON)
	for d in [-1, 1]:
		box(Vector3(d * 0.56, 0.03, 1.112), Vector3(0.77, 0.031, 0.045), CHAR, STEEL, Vector3(0, 0, 0.13 * d))
		box(Vector3(d * 1.19, 0.23, -0.58), Vector3(0.092, 0.58, 0.08), IRON)
		box(Vector3(d * 1.196, -0.48, 0.12), Vector3(0.065, 0.77, 1.31), paint)
		box(Vector3(d * 1.24, -0.23, -0.3), Vector3(0.058, 0.064, 0.24), CHALK)
		box(Vector3(d * 1.25, -0.56, 0.12), Vector3(0.04, 0.138, 1.17), OCHRE)
		beam(Vector3(d * 1.18, 0, 0.64), Vector3(d * 1.44, 0.25, 0.72), 0.047)
		box(Vector3(d * 1.44, 0.26, 0.75), Vector3(0.18, 0.34, 0.12), CHAR)
	frame = base
	for x in [-1.25, 1.25]:
		pipe(Vector3(x, 1.5, 0.87), Vector3(x, 2.88, 0.87), 0.083, CHAR)
		pipe(Vector3(x, 2.88, 0.87), Vector3(x, 2.98, 0.72), 0.085, CHAR)
	box(Vector3(0, 0.644, 3.69), Vector3(0.56, 0.18, 0.044), OCHRE)
	for i in 6:
		box(Vector3(-0.21 + i * 0.065, 0.64, 3.723), Vector3(0.026, 0.107, 0.021), CHAR)
	box(Vector3(0, 1.21, 3.52), Vector3(1.38, 0.93, 0.12), GLASS, RUBBER)
	for j in 8:
		box(Vector3(0, 0.84 + j * 0.103, 3.59), Vector3(1.33, 0.043, 0.08), IRON)
	for d in [-1, 1]:
		for z in [-2.65, -1.41, 2.44]:
			_wheel(1.18 * d, z, 0.555)
		box(Vector3(d * 1.14, 0.67, 0.5), Vector3(0.43, 0.62, 1.84), IRON)
		for z in [-0.11, 1.1]:
			box(Vector3(d * 1.15, 0.65, z), Vector3(0.49, 0.67, 0.11), CHAR)
		box(Vector3(d * 1.29, 1.34, -1.22), Vector3(0.095, 0.22, 4.45), RUST)
		for j in 5:
			box(Vector3(d * 1.35, 1.34, -3.11 + j * 0.89), Vector3(0.032, 0.116, 0.42), CHALK if j % 2 else OCHRE)
		for j in 3:
			var z: float = -3.21 + j * 1.81
			beam(Vector3(d * 1.2, 1.42, z), Vector3(d * (1.14 + j * 0.07), 2.56 - j * 0.21, z + 0.23), 0.083)
		box(Vector3(d * 0.95, 1.21, 3.54), Vector3(0.45, 0.4, 0.12), CHAR)
		pipe(
			Vector3(d * 0.95, 1.21, 3.56),
			Vector3(d * 0.95, 1.21, 3.63),
			0.14,
			FIRE if d == 1 else STONE,
			INDICATOR if d == 1 else STEEL
		)
		box(Vector3(d * 1.02, 1.14, -3.51), Vector3(0.38, 0.16, 0.086), DANGER, INDICATOR)
		box(Vector3(0, 0.68, 3.55 * d), Vector3(2.66, 0.31, 0.23), IRON, STEEL, Vector3(0, 0, d * 0.05))
	box(Vector3(0, 2.55, -2.98), Vector3(2.42, 0.1, 0.09), RUST)
	cable(Vector3(-1.14, 2.51, -2.98), Vector3(1.14, 2.5, -2.98), 0.53)
	for i in 12:
		box(
			Vector3(rng.randf_range(-0.8, 0.8), 1.55, rng.randf_range(-3, 0.71)),
			Vector3(0.41, 0.145, 0.58),
			CHAR,
			STEEL,
			Vector3(0.14, i, 0.23)
		)
	stencil(Vector3(0, 1.18, -3.505), "L  /  12" if pose.origin.x < 0 else "L  /  14", 0.42, CHALK, PI)
	plume(Vector3(0.54, 1.47, -1.88), 5.73, weather, 1.31)
	plume(Vector3(-0.87, 1.51, 0.48), 3.31, weather, 1.57)
	lamp(Vector3(0.52, 2.1, -1.85), FIRE, 4.6, 5)
	_scrap(1.56, 3.5)
	finish()


func car(pose: Transform3D) -> void:
	frame = pose
	var paint := Color("854728") if pose.origin.z < 0 else ENAMEL
	var taxi := pose.origin.z > 30.0
	if taxi:
		paint = Color("eba928")
		box(Vector3(0, 1.703, -0.31), Vector3(0.55, 0.21, 0.44), CHAR)
		stencil(Vector3(0, 1.7, -0.08), "TAXI", 0.154, CHALK)
		stencil(Vector3(0.284, 1.7, -0.31), "TAXI", 0.141, CHALK, PI / 2)
	box(Vector3(0, 0.44, 0), Vector3(1.73, 0.57, 4.26), CHAR)
	box(Vector3(0, 0.82, 0), Vector3(1.97, 0.35, 4.37), paint)
	box(Vector3(0, 1.25, -0.3), Vector3(1.64, 0.55, 1.86), GLASS, RUBBER)
	box(Vector3(0, 1.54, -0.35), Vector3(1.71, 0.124, 1.64), paint, STEEL, Vector3(0.013, 0, -0.054))
	for d in [-1, 1]:
		for e in [-1, 1]:
			_wheel(d * 0.906, e * 1.37, 0.36)
			beam(Vector3(d * 0.94, 1, e * 1.31 - 0.26), Vector3(d * 0.81, 1.56, e * 0.75 - 0.35), 0.089, paint)
			box(Vector3(d * 0.98, 0.62, e * 0.44), Vector3(0.053, 0.58, 0.84), paint)
			box(Vector3(d * 1.023, 0.8, e * 0.44 - 0.19), Vector3(0.026, 0.058, 0.18), CHAR)
			box(
				Vector3(d * 0.69, 0.81, e * 2.2),
				Vector3(0.53, 0.21, 0.08),
				DANGER if e < 0 else STONE,
				INDICATOR if e < 0 else STEEL
			)
		box(Vector3(0, 0.47, d * 2.18), Vector3(2.02, 0.18, 0.134), CHAR)
		box(Vector3(d * 0.846, 1.24, -0.28), Vector3(0.064, 0.55, 0.11), paint)
		box(Vector3(d * 0.865, 1.491, -0.36), Vector3(0.042, 0.063, 1.72), IRON)
		# Window seals, rocker trim and a misaligned bumper.
		box(Vector3(d * 0.97, 0.994, -0.3), Vector3(0.045, 0.036, 2.53), CHAR)
		box(Vector3(d * 0.947, 1.026, -0.28), Vector3(0.047, 0.027, 2.48), CHALK)
		box(Vector3(d * 1.018, 0.376, 0.04), Vector3(0.04, 0.051, 1.91), IRON)
		box(Vector3(d * 0.992, 0.762, -1.84), Vector3(0.035, 0.117, 0.36), RUST)
		box(Vector3(d * 0.991, 0.826, 1.83), Vector3(0.03, 0.091, 0.22), FIRE, INDICATOR)
		box(Vector3(d * 1.01, 0.963, 0.74), Vector3(0.235, 0.134, 0.16), CHAR)
		box(Vector3(d * 1.022, 0.354, 0.0), Vector3(0.058, 0.09, 1.93), CHAR)
		if taxi:
			for i in 18:
				box(
					Vector3(d * 1.013, 0.54 + 0.092 * (i % 2), i * 0.096 - 0.81),
					Vector3(0.024, 0.094, 0.099),
					CHAR,
					RUBBER
				)
		# Reflections in the cracked side glass.
		box(Vector3(d * 0.852, 1.339, 0.16), Vector3(0.026, 0.046, 0.69), IRON, STEEL, Vector3(-0.14, 0, 0))
		box(Vector3(d * 0.851, 1.144, -0.73), Vector3(0.028, 0.037, 0.61), IRON, STEEL, Vector3(0.31, 0, 0))
		box(Vector3(0, 1.25, 1.09 * d - 0.31), Vector3(1.59, 0.071, 0.76), GLASS, RUBBER, Vector3(0.82 * d, 0, 0))
	for i in 3:
		beam(Vector3(0.36, 1.27, 0.78), Vector3(-0.11 + i * 0.5, 1.47, 0.574), 0.013, IRON)
	for d in [-1, 1]:
		box(Vector3(d * 0.415, 1.096, 0.996), Vector3(0.63, 0.021, 0.035), CHAR, STEEL, Vector3(0, 0, d * 0.08))
	box(Vector3(0.07, 1.068, 1.62), Vector3(1.73, 0.095, 1.13), paint, STEEL, Vector3(0.07, -0.055, 0.038))
	box(Vector3(0, 0.77, 2.211), Vector3(0.86, 0.285, 0.065), GLASS, RUBBER)
	for i in 4:
		box(Vector3(0, 0.68 + i * 0.058, 2.25), Vector3(0.83, 0.024, 0.054), IRON)
	_scrap(1.22, 2.2)
	finish()


func _scrap(width: float, length: float) -> void:
	for i in 36:
		var pos := Vector3(rng.randfn(0, width), 0.035, rng.randf_range(-length, length))
		var s := rng.randf_range(0.04, 0.39)
		box(pos, Vector3(s, 0.037, 0.57 * s), RUST if i % 3 else CHAR, STEEL, Vector3(0.14, i, 0.27))
