extends "res://scripts/ruins/kit.gd"
## The four gates are sealed. North was a passenger terminal, south a freight
## yard, and the ramp ends carry power and water services over the boundary.


func build() -> void:
	for i in 4:
		var angle := i * PI / 2
		place(Basis(Vector3.UP, angle) * Vector3(0, 0, -29.25), angle)
		_wall(i)
		_gate(i)
		_services(i)
		if i == 2:
			_derailment()
		finish()


func _wall(side: int) -> void:
	var paint: Color = [OCHRE, TEAL, TEAL, RUST][side]
	for i in range(-5, 6):
		var x := i * 5.25
		var offset := Vector3(x, 0, 0)
		if abs(i) > 1:
			# Narrow expansion joints and a tide mark at the base of each panel.
			box(offset + Vector3(0, 3.5, 0.012), Vector3(5.19, 6.98, 0.08), STONE, PLASTER)
			box(offset + Vector3(0, 1.04, 0.055), Vector3(5.15, 2.08, 0.04), paint, PLASTER)
			box(offset + Vector3(0, 2.32, 0.055), Vector3(5.15, 0.14, 0.04), paint, PLASTER)
			box(offset + Vector3(0, 0.18, 0.12), Vector3(5.25, 0.36, 0.21), CHAR)
			box(offset + Vector3(-2.54, 3.5, 0.075), Vector3(0.24, 7, 0.18), IRON)
			for y in [0.6, 3.0, 6.6]:
				box(offset + Vector3(-2.54, y, 0.16), Vector3(0.35, 0.52, 0.11), RUST)
			if (side + i) % 3 == 0:
				stencil(offset + Vector3(0, 4.15, 0.11), "0%d" % (abs(i) + side), 2.75, CHAR)
		if (side + i) % 4 != 0:
			box(offset + Vector3(0, 7.05, -0.4), Vector3(5.21, 0.23, 1.04), STONE, PLASTER)
		for post in 2:
			var at := offset + Vector3(post * 2.6 - 2.59, 7, -0.43)
			var lean := rng.randf_range(-0.2, 0.2)
			beam(at, at + Vector3(lean, 1.45, 0), 0.086)
			for y in [0.6, 1.16]:
				beam(at + Vector3(0, y, 0), at + Vector3(2.65, y, 0), 0.041, RUST)
	for sign_x in [-19.5, 19.5]:
		var pos := Vector3(sign_x, 6.1, 0.16)
		beam(pos, pos + Vector3(0, 0.6, 1.3), 0.11)
		box(pos + Vector3(0, 0.55, 1.3), Vector3(1.85, 0.22, 0.55), CHAR)
		var color := ICE if side % 2 else FIRE
		box(pos + Vector3(0, 0.44, 1.3), Vector3(1.59, 0.11, 0.46), color, LAMP)
		lamp(pos + Vector3(0, -0.4, 1.55), color, 6.5, 8.5)


func _gate(side: int) -> void:
	var accent: Color = [FIRE, ICE, ICE, FIRE][side]
	box(Vector3(0, 3.5, 0.04), Vector3(15.9, 7, 0.14), CHAR)
	for i in 2:
		var x := i * 6.8 - 3.4
		box(Vector3(x, 2.15, 0.16), Vector3(6.61, 4.3, 0.15), IRON)
		for k in 16:
			box(Vector3(x, k * 0.257 + 0.15, 0.26), Vector3(6.65, 0.064, 0.09), CHAR)
		for edge in [-1, 1]:
			box(Vector3(x + edge * 3.14, 2.2, 0.29), Vector3(0.18, 4.4, 0.12), RUST)
		box(Vector3(x, 1.42, 0.31), Vector3(6.33, 0.36, 0.044), OCHRE)
		box(Vector3(x, 4.46, 0.48), Vector3(6.82, 0.23, 1.17), IRON)
		box(Vector3(x, 4.32, 0.76), Vector3(3.82, 0.075, 0.17), accent, LAMP)
		lamp(Vector3(x, 3.92, 1.16), accent, 4.5, 6.5)
	for x in [-7.25, 0, 7.25]:
		box(Vector3(x, 2.23, 0.26), Vector3(0.57, 4.46, 0.29), IRON)
		for j in 6:
			box(Vector3(x, j * 0.36 + 0.37, 0.42), Vector3(0.52, 0.16, 0.025), OCHRE, STEEL, Vector3(0, 0, 0.31))
	box(Vector3(0, 5.52, 0.18), Vector3(15.63, 1.85, 0.2), Color("233339"))
	for x in [-7.5, 7.5]:
		box(Vector3(x, 5.53, 0.31), Vector3(0.12, 1.46, 0.06), accent, INDICATOR)
	# Saw-tooth glazing on the north dispatch office.
	if side == 2:
		for i in 14:
			var p := Vector3(-10 + i * 1.48, 8.37, -0.72)
			box(p, Vector3(1.4, 2.84, 0.19), CHAR)
			if i % 4 != 1:
				box(
					p,
					Vector3(1.24, 1.87, 0.22),
					ICE if i in [4, 5, 9] else TEAL,
					INDICATOR if i in [4, 5, 9] else STEEL
				)
			box(p + Vector3(0, 0, 0.18), Vector3(1.52, 0.12, 0.09), IRON)
			box(p + Vector3(0, 1.65, 0), Vector3(1.5, 0.24, 3.0), IRON, STEEL, Vector3(0.22, 0, 0))


func _services(side: int) -> void:
	for i in 3:
		var y := 6.55 + i * 0.21
		pipe(Vector3(-28, y, 0.24), Vector3(28, y, 0.24), 0.089, IRON if i else RUST)
	for x in [-14, 14]:
		var pole := Vector3(x, 0, -0.23)
		pipe(pole, pole + Vector3.UP * 11, 0.17, CHAR)
		for y in [9.35, 10.68]:
			box(pole + Vector3(0, y, 0), Vector3(2.75, 0.15, 0.21), IRON)
			for k in [-1, 1]:
				pipe(pole + Vector3(k, y, 0), pole + Vector3(k, y + 0.38, 0), 0.12, STONE)
	for i in 3:
		var h := 11.0 if i != 1 else 9.7
		cable(Vector3(-15 + i, h, -0.2), Vector3(13 + i, h, -0.2), 1.4 + i * 0.32, 0.061)
		cable(Vector3(-15 + i, h, -0.2), Vector3(-25 + i, 10.9, -0.41), 2.6 + i * 0.21, 0.071)
	# Terminate each diagonal cable run on a crossarm at the corner.
	pipe(Vector3(-24, 7, -0.41), Vector3(-24, 11.1, -0.41), 0.17, CHAR)
	box(Vector3(-24, 10.86, -0.41), Vector3(2.87, 0.18, 0.19), IRON)
	# Water mains along the ramp ends.
	if side % 2 == 1:
		for x in [-10.5, 10.5]:
			for i in 3:
				var p := Vector3(x + i * 0.67, 0, 0.43)
				pipe(p, p + Vector3.UP * 8.8, 0.28, RUST if i == 1 else TEAL)
				for y in [0.48, 2.38, 5.64, 7.69]:
					pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.17), 0.347, IRON)
				pipe(p + Vector3.UP * 8.8, p + Vector3(0, 8.8, -7), 0.28, IRON)


## A commuter carriage has dropped nose-first through the elevated track.
## Its weight rests on the eastern end of the remaining platform.
func _derailment() -> void:
	var wall := frame
	for x in [-23, -14]:
		box(Vector3(x, 10.24, -2.86), Vector3(1.1, 6.8, 2.62), STONE, PLASTER)
		beam(Vector3(x - 2.41, 13, -1.74), Vector3(x, 9, -1.74), 0.39, RUST)
	box(Vector3(-18.8, 13.1, -2.85), Vector3(15, 0.7, 4.2), IRON)
	for z in [-1.2, -3.3]:
		beam(Vector3(-16, 13.46, z), Vector3(-3, 10.2, z), 0.25, CHAR)
		beam(Vector3(-7, 11.1, z), Vector3(-3.7, 9.9, z + 1.3), 0.14, RUST)
	for x in range(-26, -12):
		box(Vector3(x, 13.56, -2.57), Vector3(0.22, 0.31, 3.76), RUST)
	cable(Vector3(-11.5, 12.8, -1), Vector3(-4, 10.1, -1), 2.82, 0.078)
	frame = wall * Transform3D(Basis.from_euler(Vector3(0.1, -0.22, -0.29)), Vector3(-9.1, 13.68, -2.62))
	box(Vector3.ZERO, Vector3(16.1, 3.12, 2.94), OCHRE)
	box(Vector3(0, 0.51, 0), Vector3(16.14, 1.53, 2.99), CHAR)
	box(Vector3(0, 1.64, 0), Vector3(15.96, 0.28, 3.14), STONE)
	box(Vector3(0, -1.66, 0), Vector3(15.36, 0.4, 2.74), CHAR)
	box(Vector3(0, -0.48, 1.486), Vector3(16.14, 0.17, 0.064), CHALK)
	for i in 10:
		var x := i * 1.55 - 6.96
		var broken := i in [2, 3, 7]
		box(Vector3(x, 0.54, 1.51), Vector3(1.28, 1.08, 0.061), Color("131e26") if broken else Color("495966"))
		if i in [1, 5, 6]:
			box(Vector3(x, 0.56, 1.56), Vector3(1.17, 0.89, 0.055), Color("ffaf57"), INDICATOR)
		box(Vector3(x, 0.54, 1.61), Vector3(0.064, 1.11, 0.08), IRON)
		if broken:
			beam(Vector3(x - 0.65, 0.04, 1.59), Vector3(x + 0.49, 0.81, 1.84), 0.085, CHAR)
	for x in [-5.42, 4.97]:
		box(Vector3(x, 1.91, 0), Vector3(2.92, 0.34, 1.96), IRON)
		box(Vector3(x, -0.13, 1.61), Vector3(1.48, 2.77, 0.13), RUST)
		for d in [-1, 1]:
			box(Vector3(x + d * 0.35, 0.38, 1.7), Vector3(0.56, 1.22, 0.08), CHAR)
			var p := Vector3(x + d * 0.86, -2, 0.94)
			pipe(p, p + Vector3.BACK * 0.48, 0.51, CHAR)
			pipe(p, p + Vector3.BACK * 0.52, 0.31, IRON)
	stencil(Vector3(-1.5, -0.99, 1.51), "TRANSIT     /     07", 0.49, CHAR)
	for z in [-1.09, 1.09]:
		box(Vector3(8.11, -0.91, z), Vector3(0.13, 0.36, 0.44), ICE, LAMP)
		box(Vector3(8.112, 0.54, z * 0.62), Vector3(0.08, 1.2, 1.23), Color("11222b"))
	lamp(Vector3(8.75, -1.83, 1.37), ICE, 6, 7)
	frame = wall
