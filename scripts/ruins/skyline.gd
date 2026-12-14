extends "res://scripts/ruins/kit.gd"
## Beyond the blast wall, the south mill is still burning. The north rail depot
## has lost its roof. All of this geometry is outside the walkable district.


func build() -> void:
	# Leave a gap above the central underpass for the moon.
	for site in [
		[Vector3(-25, 0, -38), 0.12, 5, 5, false],
		[Vector3(17, 0, -40), -0.23, 6, 8, true],
		[Vector3(-15, 0, 38), PI - 0.17, 7, 6, false],
		[Vector3(18, 0, 36), PI + 0.22, 5, 4, false],
		[Vector3(37, 0, 5), -PI / 2, 8, 5, true],
		[Vector3(-39, 0, -14), PI / 2, 6, 7, false],
	]:
		place(site[0], site[1])
		_shell(site[2], site[3], site[4])
	for i in 4:
		place(Vector3.ZERO, i * PI / 2)
		for j in 9:
			var h := rng.randf_range(13, 39)
			var p := Vector3(j * 13 - 52, h / 2, -rng.randf_range(62, 95))
			box(p, Vector3(10, h, 10), CHAR)
			box(p + Vector3(1, h / 2, 0), Vector3(5, 5, 7), IRON)
			if j % 3 == 0:
				box(p + Vector3(0, h / 2 + 5, 0), Vector3(0.35, 9, 0.35), IRON)
				box(p + Vector3(0, h / 2 + 9.6, 0), Vector3.ONE * 0.42, DANGER, LAMP)
	place(Vector3(-17, 0, -47), -0.12)
	_crane(22)
	place(Vector3(9, 0, 46), 2.86)
	_crane(19)
	for site in [Vector3(-34, 0, 11), Vector3(40, 0, -21), Vector3(29, 0, 38)]:
		place(site)
		_chimney(33, 1.85)
		place(site + Vector3(-4, 0, 6))
		_chimney(24, 1.45)
	finish()
	# Far scenery must not throw giant shadows over the playable space.
	for batch in get_children():
		if batch is GeometryInstance3D:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _shell(bays: int, floors: int, burning: bool) -> void:
	var width := bays * 4.6
	var height := 3.5
	for i in bays:
		var x := (i + 0.5) * 4.6 - width / 2
		var count := floors - rng.randi_range(0, 2)
		if i == 1:
			count = 2
		var top := count * height
		for depth in [0.0, -6.0]:
			box(Vector3(x - 2.25, top * 0.5, depth), Vector3(0.5, top + 1.9, 0.6), STONE, PLASTER)
		for j in range(1, count + 1):
			var y := j * height
			var p := Vector3(x, y, 0)
			box(p + Vector3(0, 0, -3), Vector3(4.65, 0.42, 7.6), STONE, PLASTER)
			if j == count:
				if i % 3 == 2:
					# A dropped panel hangs on one surviving corner.
					box(
						p + Vector3(0.27, -1.7, 1.12),
						Vector3(4.12, 0.38, 2.65),
						STONE,
						PLASTER,
						Vector3(0.57, 0, 0.84)
					)
					for rod in 5:
						var start := p + Vector3(rod * 0.36 - 0.22, -0.23, 0.69)
						beam(start, start + Vector3(0.3, -rng.randf_range(1.3, 4.6), 0.63), 0.064, RUST)
				# Rebar, a jagged parapet and the last broken section of floor.
				for k in 4:
					box(
						p + Vector3(k - 1.5, 0.38, -0.25),
						Vector3(1.06, rng.randf_range(0.45, 1.9), 1.25),
						STONE,
						PLASTER,
						Vector3(0, 0, rng.randf_range(-0.45, 0.45))
					)
				beam(p + Vector3(-2.25, 0, 0), p + Vector3(-2.6, 3.6, 0), 0.11, RUST)
				continue
			if rng.randf() < 0.26:
				beam(p + Vector3(-2, 3.3, 0), p + Vector3(2, 0, -1), 0.28, IRON)
				continue
			box(p + Vector3(0, 0.62, 0), Vector3(4.58, 1.18, 0.3), STONE, PLASTER)
			box(p + Vector3(0, 2, -4.5), Vector3(4.65, 3.4, 0.3), CHAR)
			for k in 3:
				box(p + Vector3(k * 1.15 - 1.15, 2, 0), Vector3(0.085, 2.6, 0.13), IRON)
			if burning and (i + j) % 3 != 0 and j < 5:
				var heat := FIRE if (i + j) % 2 == 0 else Color("f34815")
				box(p + Vector3(0, 1.47, -2.8), Vector3(4.48, 1.74, 0.1), heat, INDICATOR)
			elif rng.randf() > 0.82:
				box(p + Vector3(0, 2.7, -1.3), Vector3(2.49, 0.12, 0.26), ICE, LAMP)
		if i == 1:
			box(Vector3(x, top + 2.4, -2.6), Vector3(4.9, 0.42, 7), STONE, PLASTER, Vector3(0, 0, 0.96))
			cable(Vector3(x - 2, top + 4, 0), Vector3(x + 3, top + 6, 0), 4.6)


func _crane(height: int) -> void:
	var yellow := Color("cd6d21")
	var pivot := Vector3(0, height, 0)
	for side in [-1, 1]:
		for back in [-1, 1]:
			box(Vector3(side * 1.13, height / 2.0, back * 1.13), Vector3(0.24, height, 0.24), yellow)
		for i in range(0, height, 3):
			var a := Vector3(-1.1, i, side * 1.1)
			beam(a, a + Vector3(2.2, 3, 0), 0.15, yellow)
			beam(a + Vector3(0, 3, 0), a + Vector3(2.2, 0, 0), 0.15, yellow)
		var peak := pivot + Vector3(-1, 7, 0)
		beam(pivot + Vector3(side * 1.7, 0, 0), peak, 0.26, yellow)
		beam(peak, pivot + Vector3(22 if side == 1 else -8, 0, 0), 0.095, CHAR)
	box(pivot + Vector3(-1, 7, 0), Vector3.ONE * 0.51, DANGER, LAMP)
	box(pivot + Vector3(-7.6, 0, 0), Vector3(3.9, 3.4, 3.3), IRON)
	box(pivot + Vector3(1.9, -1.0, 0), Vector3(2, 2, 2.4), yellow)
	box(pivot + Vector3(2, -0.72, 1.2), Vector3(1.54, 0.93, 0.1), CHAR)
	for i in range(-4, 12):
		var a := pivot + Vector3(i * 2, 0, 0)
		beam(a, a + Vector3(2, 0, 0), 0.22, yellow)
		beam(a + Vector3(0, 1.4, 0), a + Vector3(2, 1.4, 0), 0.17, yellow)
		var rise := 1.4 if i % 2 == 0 else 0.0
		beam(a + Vector3(0, rise, 0), a + Vector3(2, 1.4 - rise, 0), 0.12, yellow)
	for x in [17.0, 17.48]:
		beam(pivot + Vector3(x, 0, 0), pivot + Vector3(17.24, -7, 0), 0.058, CHAR)
	box(pivot + Vector3(17.24, -7, 0), Vector3(0.7, 1, 0.7), yellow)


func _chimney(h: float, r: float) -> void:
	pipe(Vector3.ZERO, Vector3.UP * h, r, STONE, PLASTER)
	for i in 3:
		var y := h - 2 - i * 3
		pipe(Vector3.UP * y, Vector3.UP * (y + 1.4), r + 0.03, RUST)
		pipe(Vector3.UP * y, Vector3.UP * (y + 0.15), r + 0.35, IRON)
	box(Vector3(0, h + 0.25, 0), Vector3.ONE * 0.5, DANGER, LAMP)
