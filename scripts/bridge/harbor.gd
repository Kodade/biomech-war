extends "res://scripts/ruins/kit.gd"
## Three depths of shoreline. The gaps by the east docks frame the ship and
## leave water visible all the way through to the far bank.

var weather: Texture2D


func build() -> void:
	rng.seed = 8459
	for side in 4:
		var angle := side * PI / 2.0
		place(Vector3.ZERO, angle)
		box(Vector3(0, -13, -73), Vector3(145, 13, 27), CHAR, PLASTER)
		for i in range(-7, 8):
			var h := rng.randf_range(15, 64)
			var offset := Vector3(i * 14, -12, -rng.randf_range(89, 122))
			box(offset + Vector3.UP * h * 0.5, Vector3(rng.randf_range(9, 18), h, 14), CHAR)
			for j in range(4, int(h) - 4, 5):
				if rng.randf() < 0.49:
					continue
				box(
					offset + Vector3(0, j, 7.08),
					Vector3(6.7, 0.58, 0.19),
					Color("588a9f") if j % 2 else Color("eb9955"),
					INDICATOR
				)
			if i % 3 == 0:
				box(offset + Vector3.UP * h, Vector3(6, 7, 7), CHAR)
				box(offset + Vector3.UP * (h + 6), Vector3(0.19, 9, 0.19), CHAR)
				box(offset + Vector3.UP * (h + 10.5), Vector3.ONE * 0.68, DANGER, LAMP)
		for i in range(-4, 5):
			if side == 3 and abs(i) < 1:
				continue
			var h := rng.randi_range(4, 13)
			if side == 0 and abs(i) < 2:
				h = 4
			if side == 3 and i == 2:
				h = 6
			var pos := Vector3(i * 16.5, -7, -rng.randf_range(65, 79))
			place(Basis(Vector3.UP, angle) * pos, angle + rng.randf_range(-0.16, 0.16))
			_highrise(h, (i + side * 2) % 4 == 1 or (side == 1 and i == 0))
		finish()
	# Structural shadows from the far shore would sweep across the whole map.
	for batch in get_children():
		if batch is GeometryInstance3D:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1, 1]:
		place(Vector3(54 * side, -16, 0), -side * PI / 2)
		_quay(side)
		finish()
	place(Vector3(33, -15.4, 0), -1.41)
	_freighter()
	finish()


func _highrise(floors: int, burning: bool) -> void:
	var h := floors * 3.4
	var paint := IRON if rng.randf() < 0.5 else CHAR
	var glow := ICE if rng.randf() < 0.4 else Color("ffb863")
	box(Vector3(0, h / 2, -5.6), Vector3(13.6, h, 10.4), paint)
	for i in 7:
		box(Vector3(i * 2.16 - 6.48, h / 2, 0), Vector3(0.33, h, 1), IRON if i % 3 else STONE, PLASTER)
	for j in floors:
		var y := j * 3.4 + 0.3
		box(Vector3(0, y, 0), Vector3(13.9, 0.67, 0.82), IRON)
		if burning and j > floors - 4:
			box(Vector3(0, y + 1.1, 0.04), Vector3(10.5, 1.47, 0.12), Color("b13b0a"), INDICATOR)
		for k in 6:
			if rng.randf() > 0.21:
				continue
			box(
				Vector3(k * 2.16 - 5.4, y + 1.67, 0.06),
				Vector3(1.82, rng.randf_range(0.5, 1.72), 0.11),
				glow if not burning else FIRE,
				INDICATOR
			)
	box(Vector3(0, h, -4.1), Vector3(14.4, 0.77, 10.4), IRON)
	box(Vector3(-2, h + 1.3, -6), Vector3(6, 3.4, 6), IRON)
	if burning:
		for j in 5:
			box(
				Vector3(j * 2.65 - 5.3, h + 0.3, 1.18),
				Vector3(2.58, 0.56, 3.61),
				STONE,
				PLASTER,
				Vector3(0.28 * j, 0, j * 0.12)
			)
			beam(Vector3(j * 2.65 - 5.3, h, 1.18), Vector3(j * 2.65 - 5.8, h + 3 + j % 2, 1.18), 0.16, IRON)
		for i in range(-2, 3):
			plume(Vector3(i * 2.45, h - rng.randf_range(3, 9), 1.45), rng.randf_range(22, 39), weather, 1.41)
			beam(Vector3(i * 2.5, h, 0), Vector3(i * 2.7, h + rng.randf_range(1, 5), 2), 0.24)
	else:
		beam(Vector3(0, h, -5), Vector3(0, h + 9, -5), 0.21)
		box(Vector3(0, h + 9, -5), Vector3.ONE * 0.44, DANGER, LAMP)


func _quay(side: int) -> void:
	box(Vector3(0, 0, -5), Vector3(116, 9, 14), STONE, PLASTER)
	box(Vector3(0, 4.45, 1.7), Vector3(115, 0.67, 1.53), CHAR)
	for j in range(-8, 9):
		var x := j * 6.7
		box(Vector3(x, 2, 2.18), Vector3(1.54, 6.4, 1.65), CHAR)
		box(Vector3(x, 4.51, 3.03), Vector3(1.58, 0.55, 0.12), OCHRE)
		box(Vector3(x, 5.72, 2.28), Vector3(0.31, 0.27, 0.28), FIRE if side < 0 else ICE, LAMP)
		if j % 2 == 1:
			for row in rng.randi_range(1, 3):
				box(Vector3(x, 6.4 + row * 3.3, -3), Vector3(11.8, 3.15, 4.7), RUST if row % 2 else TEAL)
	for x in [-29, 15]:
		var quay := frame
		frame = quay * Transform3D(Basis(Vector3.UP, 0.45 * side), Vector3(x, 4.3, 0))
		_crane()
		frame = quay
	if side < 0:
		for x in [-21, -14, -8, 19, 23]:
			plume(Vector3(x, 4.3, 1.6), rng.randf_range(22, 37), weather, 1.62)
			lamp(Vector3(x, 6, 3.4), FIRE, 14, 14)


func _crane() -> void:
	for d in [-1, 1]:
		for k in [-1, 1]:
			beam(Vector3(d * 5.2, 0, k * 4.3), Vector3(d * 2.8, 15, k * 1.3), 0.86, RUST)
			beam(Vector3(d * 5.2, 0, k * 4.3), Vector3(-d * 2.8, 15, k * 1.3), 0.35, OCHRE)
		beam(Vector3(d * 1.7, 15, -10), Vector3(d * 1.7, 15, 20), 0.57, RUST)
		beam(Vector3(d * 1.7, 15, -8), Vector3(d * 1.7, 23, -3), 0.48, OCHRE)
		beam(Vector3(d * 1.7, 23, -3), Vector3(d * 1.7, 15, 2), 0.48, OCHRE)
		beam(Vector3(d * 1.7, 23, -3), Vector3(d * 1.7, 15, 20), 0.16, CHAR)
		beam(Vector3(d * 1.7, 15, 14), Vector3(d * 1.7, 6, 14), 0.11, CHAR)
		box(Vector3(d * 1.7, 23, -3), Vector3.ONE * 0.54, DANGER, LAMP)
	for i in 15:
		box(Vector3(0, 15, 2 * i - 9), Vector3(4.2, 0.35, 0.52), RUST)
	box(Vector3(0, 15.4, -7.4), Vector3(5.4, 3, 4.4), OCHRE)
	box(Vector3(0, 14.5, 5), Vector3(3.6, 3, 3.8), OCHRE)
	box(Vector3(0, 15, 6.95), Vector3(3, 1.54, 0.1), ICE, INDICATOR)
	box(Vector3(0, 6, 14), Vector3(4.5, 0.64, 0.83), OCHRE)


func _freighter() -> void:
	# Bow tapers in four sections. Port-side floodlights hit the containers.
	box(Vector3(-2, 1, 0), Vector3(26, 6, 8), Color("692f23"))
	for i in 4:
		box(Vector3(12 + i * 1.9, 1.25 + i * 0.21, 0), Vector3(2.1, 6, 7.8 - i * 1.8), RUST)
	box(Vector3(-2, 3.45, 0), Vector3(26.3, 2, 8.2), CHAR)
	box(Vector3(-2, 4.43, 0), Vector3(26.5, 0.24, 8.31), CHALK)
	for x in [-4, 4]:
		for i in 2:
			box(Vector3(x, 5.8 + i * 2.7, 0), Vector3(7.81, 2.66, 6), TEAL if x * i > 0 else RUST)
			for k in 16:
				box(Vector3(x - 3.8 + k * 0.49, 5.8 + i * 2.7, 3.04), Vector3(0.11, 2.55, 0.18), IRON)
	box(Vector3(-11, 8.2, 0), Vector3(5, 8, 5.6), CHALK, PLASTER)
	box(Vector3(-11, 11, 0), Vector3(6, 2.25, 7), CHALK)
	for i in 5:
		box(
			Vector3(-13.15 + i * 1.08, 11.14, 3.57),
			Vector3(0.8, 1, 0.22),
			ICE if i % 2 else CHAR,
			INDICATOR if i % 2 else RUBBER
		)
	pipe(Vector3(-11, 12, 0), Vector3(-11, 17, 0), 0.11, IRON)
	box(Vector3(-11, 17, 0), Vector3.ONE * 0.4, DANGER, LAMP)
	stencil(Vector3(-10, 3.58, 4.13), "ORPHEUS", 0.78, CHALK)
	lamp(Vector3(-8, 10, 4.8), ICE, 8, 13)
