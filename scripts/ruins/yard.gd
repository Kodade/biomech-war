extends "res://scripts/ruins/kit.gd"
## Salvaged bulkheads on the original cover footprints. Small fragments settle
## against the walls, leaving the centre of each lane free for silhouettes.


func build() -> void:
	for side in [1, -1]:
		var angle := 0.0 if side == 1 else PI
		place(Vector3(0, 0, 15 * side), angle)
		_checkpoint(side)
		place(Vector3(12 * side, 0, 13 * side), angle)
		_cargo()
		place(Vector3(-12 * side, 0, 13 * side), angle)
		_breach()
		place(Vector3(18 * side, 0, 10 * side), angle)
		_tower()
		finish()
	place()
	for i in 150:
		# Flakes, blown paperwork and charcoal along the gutter.
		var p := Vector3(rng.randf_range(-27, 27), 0, rng.randf_range(-26, 26))
		var size := rng.randf_range(0.04, 0.29)
		box(
			p + Vector3.UP * 0.007,
			Vector3(size, 0.016, size * 0.77),
			CHALK if i % 7 == 0 else CHAR,
			RUBBER,
			Vector3(0, i, 0)
		)
	finish()


func _checkpoint(side: int) -> void:
	var tint := TEAL if side == 1 else RUST
	for d in [-1, 1]:
		box(Vector3(0, 1.28, d * 0.61), Vector3(3.97, 2.15, 0.046), tint)
		box(Vector3(0, 0.23, d * 0.62), Vector3(4.02, 0.46, 0.15), STONE, PLASTER)
		for x in [-1.83, 1.83]:
			box(Vector3(x, 1.26, d * 0.66), Vector3(0.23, 2.27, 0.097), CHAR)
			for j in 6:
				box(
					Vector3(x, j * 0.32 + 0.53, d * 0.72),
					Vector3(0.21, 0.124, 0.025),
					OCHRE,
					STEEL,
					Vector3(0, 0, 0.43)
				)
		box(Vector3(0, 2.19, d * 0.68), Vector3(3.45, 0.12, 0.14), IRON)
		box(Vector3(0, 0.7, d * 0.65), Vector3(3.4, 0.064, 0.08), OCHRE)
		for j in 8:
			box(Vector3(-1.54 + j * 0.44, 0.52, d * 0.66), Vector3(0.25, 0.06, 0.06), CHAR)
		stencil(
			Vector3(0, 1.42, d * 0.648), "N  /  07" if side == 1 else "S  /  07", 0.87, CHALK, PI if d < 0 else 0.0
		)
	box(Vector3(0, 2.425, 0), Vector3(4.09, 0.11, 1.34), IRON)
	box(Vector3(0.58, 2.35, 0.73), Vector3(2.03, 0.18, 0.28), CHAR)
	box(Vector3(0.58, 2.27, 0.82), Vector3(1.79, 0.062, 0.096), ICE if side == 1 else FIRE, LAMP)
	lamp(Vector3(0.58, 2.17, 1.04), ICE if side == 1 else FIRE, 1.27, 4.2)
	cable(Vector3(-1.93, 2.34, 0.79), Vector3(-0.34, 2.35, 0.8), 0.61, 0.034)
	_scree(Vector3(-1.52, 0, 0.72), 1.24)
	_scree(Vector3(1.81, 0, -0.67), 0.82)


func _scree(pos: Vector3, span: float) -> void:
	for i in 31:
		var s := rng.randf_range(0.05, 0.44)
		var scatter := Vector3(rng.randfn(0, span * 0.55), s * 0.12, rng.randfn(0, 0.36))
		var angle := Vector3(rng.randf_range(-0.5, 0.5), i * 0.78, rng.randf_range(-0.37, 0.37))
		box(pos + scatter, Vector3(s, 0.53 * s, s * 1.4), STONE if i % 3 else RUST, PLASTER, angle)


func _cargo() -> void:
	for d in [-1, 1]:
		for i in range(-13, 14):
			box(Vector3(i * 0.195, 1.4, d * 0.507), Vector3(0.12, 2.66, 0.09), RUST)
		for y in [0.12, 2.68]:
			box(Vector3(0, y, d * 0.53), Vector3(5.56, 0.23, 0.14), IRON)
		for x in [-2.64, -1.13, 1.13, 2.64]:
			box(Vector3(x, 1.42, d * 0.56), Vector3(0.19, 2.74, 0.14), CHAR)
	for x in [-2.2, -0.83, 0.83, 2.2]:
		pipe(Vector3(x, 0.18, 0.63), Vector3(x, 2.62, 0.63), 0.045, CHALK)
		for y in [0.33, 1.75, 2.57]:
			box(Vector3(x, y, 0.63), Vector3(0.22, 0.16, 0.14), IRON)
		box(Vector3(x + 0.14, 0.84, 0.69), Vector3(0.42, 0.082, 0.08), OCHRE)
	box(Vector3(0, 1.88, 0.57), Vector3(1.45, 0.67, 0.06), CHAR)
	stencil(Vector3(0, 1.88, 0.612), "COLD  36", 0.30, CHALK)
	_scree(Vector3(1.7, 0, 0.63), 1.4)


func _breach() -> void:
	for d in [-1, 1]:
		for i in 5:
			var x := i * 1.09 - 2.18
			box(Vector3(x, 0.68, d * 0.51), Vector3(1.06, 1.32, 0.05), TEAL, PLASTER)
			box(Vector3(x, 1.56, d * 0.51), Vector3(1.06, 0.1, 0.05), OCHRE, PLASTER)
			box(
				Vector3(x, 2.79, d * 0.19),
				Vector3(1.09, rng.randf_range(0.08, 0.43), 0.62),
				STONE,
				PLASTER,
				Vector3(0.09, 0, -0.13)
			)
		for x in [-2.66, 2.66]:
			box(Vector3(x, 1.37, d * 0.524), Vector3(0.175, 2.75, 0.08), RUST)
	for x in [-2.25, -1.94, 1.34, 1.58, 1.8, 2.1]:
		var tip := Vector3(x + 0.13, rng.randf_range(3.05, 3.64), 0.16)
		pipe(Vector3(x, 2.7, 0.12), tip, 0.031, RUST)
		pipe(tip, tip + Vector3(-0.26, 0.17, -0.06), 0.031, RUST)
	_scree(Vector3(1.4, 0, 0.74), 1.6)


func _tower() -> void:
	for d in [-1, 1]:
		for x in [-1.04, 1.04]:
			box(Vector3(x, 2, 1.04 * d), Vector3(0.25, 4.15, 0.25), IRON)
		for y in [0.38, 2.17, 3.72]:
			box(Vector3(0, y, d * 1.11), Vector3(2.35, 0.15, 0.125), RUST)
			box(Vector3(d * 1.11, y, 0), Vector3(0.125, 0.15, 2.36), RUST)
	for y in [0.73, 1.9, 3.08]:
		box(Vector3(1.116, y, 0), Vector3(0.09, 0.85, 1.83), TEAL)
	stencil(Vector3(0, 2.98, 1.13), "HV", 0.84, CHAR)
	pipe(Vector3(11.52, 7, 15), Vector3(11.52, 9.3, 15), 0.16, IRON)
	box(Vector3(11.52, 9, 15), Vector3(0.22, 0.19, 3.08), IRON)
	for i in 6:
		var p := Vector3(i * 0.33 - 0.85, 4, 0)
		pipe(p, p + Vector3(0, 0.45, 0.04), 0.097, CHAR)
		cable(p + Vector3(0, 0.45, 0.04), Vector3(11.52, 9, 13.87 + i * 0.42), 0.54 + i * 0.22)
	_scree(Vector3(0, 0, -1.17), 1.6)
