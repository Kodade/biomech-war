extends "res://scripts/vault/kit.gd"
## West carries the brine return. East carries the switchgear for backup power.
var side := 1


func build() -> void:
	rng.seed = 700 + side
	# Longitudinal coordinates along the outer wall, +Z points into the corridor.
	place(Vector3(23.56 * side, 0, 0), -side * PI / 2)
	_trunk()
	for x in [-18, -9, 0, 9, 18]:
		var anchor := frame
		frame = frame.translated_local(Vector3(x, 0, 0))
		if side < 0:
			_pump(x)
		else:
			_switchboard(x)
		frame = anchor
	for z in [-14, 0, 14]:
		place(Vector3(side * 18.32, 0, z), side * PI / 2)
		threshold("SERVERS" if z > 0 else ("CRYO LAB" if z < 0 else "TRANSFER"), BLUE)
	for i in range(-5, 6):
		place(Vector3(side * 20.95, 0, i * 4.38))
		_frame(i)
	_routes()
	for end in [-1, 1]:
		place(Vector3(side * 20.95, 0, end * 23.56), PI if end > 0 else 0.0)
		_end_wall(end)
	finish()


func _trunk() -> void:
	for j in 4:
		var p := Vector3(-23.55, 3.19 + j * 0.307, 0.29)
		pipe(p, p + Vector3.RIGHT * 47.1, 0.124, BRASS if j == 1 else IRON)
		for k in 12:
			var start := p + Vector3.RIGHT * (1.21 + 4.0 * k)
			pipe(start, start + Vector3.RIGHT * 0.13, 0.153, RIM)
		var run := Vector3(-23.55, 4.15, 3.78 + 0.21 * j)
		pipe(run, run + Vector3.RIGHT * 47.1, 0.08, OXIDE if j == 1 else INK)
	for x in [-15, -12, -6, -3, 3, 6, 12, 15]:
		var p := Vector3(x, 1.46, 0.03)
		box(p, Vector3(2.03, 2.52, 0.08), IRON)
		grille(p + Vector3(0, 0.38, 0.082), 1.87, 1.52, 19)
		box(p + Vector3(0, -0.79, 0.07), Vector3(1.79, 0.64, 0.07), OXIDE if side > 0 else RIM)
	# Keep the inner-wall supports between openings.
	for x in [-19.48, -7, 7, 19.48]:
		var p := Vector3(x, 2.22, 5.19)
		box(p, Vector3(0.22, 4.43, 0.067), IRON)
		var tip := Vector3(x, 3.74, 4.6)
		cable(tip, tip + Vector3(1.89, 0.42, -0.48), Vector3(0, -0.58, 0), 0.045)
		box(tip + Vector3.BACK * 0.29, Vector3(0.17, 0.23, 0.64), IRON)


func _frame(index: int) -> void:
	# Steel portals stop above the lintel at cross passages.
	box(Vector3(0, 4.23, 0), Vector3(5.28, 0.43, 0.21), IRON)
	box(Vector3(0, 4.01, 0), Vector3(5.28, 0.056, 0.30), RIM)
	for edge in [-1, 1]:
		var head := Vector3(edge * 2.51, 3.54, 0)
		box(head, Vector3(0.18, 1.15, 0.29), IRON)
		box(Vector3(edge * 1.95, 3.61, 0), Vector3(1.54, 0.154, 0.23), IRON,
			STEEL, Vector3(0, 0, edge * -0.67))
		if edge == side or absi(index) not in [0, 3]:
			box(Vector3(edge * 2.51, 1.51, 0), Vector3(0.18, 3.02, 0.205), IRON)
			for y in [0.31, 2.88]:
				box(Vector3(edge * 2.51, y, 0), Vector3(0.24, 0.16, 0.31), BRASS)
	if index % 2 == 0:
		var hue := MINT if side < 0 else GOLD
		var p := Vector3(0.48 * side, 3.66, 0)
		fixture(p, hue, 1.87)
		spot(p, Vector3(side * 1.22, 0.22, 1.46), hue, 13.7, 7.97, 57, index == 0)
		if index == 0:
			mist(Vector3(0.53 * side, 2.04, 1.26), Vector3(3.16, 4.2, 5.3), 0.024)
			for j in 8:
				box(p + Vector3(-0.67 + 0.198 * j, -0.59, 0.22),
					Vector3(0.079, 0.051, 1.39), IRON, STEEL, Vector3(0, 0.27, 0))
			for z in [-0.49, 0.91]:
				box(p + Vector3(0, -0.61, z), Vector3(2.03, 0.084, 0.055), IRON)
				for x in [-0.94, 0.94]:
					pipe(p + Vector3(x, -0.61, z), p + Vector3(x, 0.83, z), 0.022, RIM)
	else:
		box(Vector3(0, 3.61, 0), Vector3(1.72, 0.56, 0.099), INK)
		for d in [-1, 1]:
			var caption := "W    /    BRINE" if side < 0 else "E    /    POWER"
			stencil(Vector3(0, 3.63, d * 0.063), caption, 0.189, ENAMEL, 0.0 if d > 0 else PI)
		for x in [-0.64, 0.64]:
			pipe(Vector3(x, 3.86, 0), Vector3(x, 4.07, 0), 0.023, RIM)
		fill(Vector3(-1.14 * side, 2.76, 0), BLUE, 1.9, 5.78)


func _pump(x: int) -> void:
	# Flanged risers and a gate wheel. One station is bleeding coolant.
	box(Vector3(0, 1.55, 0.039), Vector3(3.45, 2.94, 0.086), IRON)
	for dx in [-1.24, 0.0, 1.24]:
		var p := Vector3(dx, 0, 0.24)
		pipe(p, p + Vector3.UP * 3.25, 0.177, BRASS if dx == 0 else RIM)
		for y in [0.26, 0.91, 2.19, 2.73]:
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.116), 0.218, INK)
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.037), 0.232, BRASS)
	var hub := Vector3(0, 1.55, 0.54)
	pipe(hub + Vector3.FORWARD * 0.37, hub, 0.27, IRON)
	for i in 24:
		var ray := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 24) * 0.59
		pipe(hub + ray, hub + ray.rotated(Vector3.BACK, TAU / 24), 0.049, OXIDE)
		if i % 4 == 0:
			pipe(hub, hub + ray, 0.035, OXIDE)
	pipe(hub, hub + Vector3.BACK * 0.09, 0.14, BRASS)
	box(Vector3(0, 2.67, 0.53), Vector3(1.72, 0.35, 0.11), INK)
	stencil(Vector3(0, 2.68, 0.594), "RETURN    /    %02d" % (3 + x / 9), 0.185, ENAMEL)
	for i in [-1, 1]:
		var p := Vector3(i * 0.76, 2.26, 0.22)
		pipe(p, p + Vector3.BACK * 0.143, 0.202, INK)
		pipe(p + Vector3.BACK * 0.144, p + Vector3.BACK * 0.16, 0.164, ENAMEL)
		box(p + Vector3.BACK * 0.174, Vector3(0.019, 0.246, 0.018), OXIDE, STEEL, Vector3(0, 0, i * 0.67))
		cable(p, p + Vector3(i * 0.48, -1.37, 0.015), Vector3(-i * 0.29, -0.23, 0.19))
	fill(Vector3(-1, 2.35, 1.14), GOLD, 2.07, 4.16)
	if x == 0:
		mist(Vector3(0.11, 0.49, 0.87), Vector3(3.94, 1.87, 2.52), 0.17)


func _switchboard(x: int) -> void:
	for i in range(-1, 2):
		var p := Vector3(i * 1.02, 1.46, 0.093)
		box(p, Vector3(1.01, 2.84, 0.2), INK)
		box(p + Vector3.BACK * 0.128, Vector3(0.938, 2.67, 0.072), BRASS if i == 0 else IRON)
		grille(p + Vector3(0, -0.85, 0.20), 0.78, 0.61, 9)
		box(p + Vector3(0, 0.51, 0.188), Vector3(0.77, 1.32, 0.07), INK)
		for j in 8:
			var slot := p + Vector3(0, 0.038 + j * 0.127, 0.237)
			box(slot, Vector3(0.61, 0.079, 0.036), IRON)
			box(slot + Vector3(-0.19, 0, 0.038), Vector3(0.107, 0.06, 0.048), RIM)
			box(slot + Vector3(0.228, 0, 0.024), Vector3(0.049, 0.033, 0.015),
				ALERT if x == 0 and i == 0 else MINT, INDICATOR)
		stencil(p + Vector3(0, -0.34, 0.173), "DB   /   %02d" % (8 + x / 3 + i), 0.135, ENAMEL)
	if x == 0:
		for j in 7:
			cable(Vector3(-0.28 + j * 0.09, 1.56, 0.28), Vector3(1.14, 0.48 + j * 0.094, 0.26),
				Vector3(-0.22, -0.58, 0.21 + j * 0.02), 0.021, OXIDE if j % 3 else INK)
	fill(Vector3(-1.2, 2.31, 1.36), BLUE, 2.24, 4.37)


func _end_wall(end: int) -> void:
	stencil(Vector3(0, 2.45, 0.013), "WEST   /   PUMPS" if side < 0 else "EAST   /   POWER", 0.44, INK)
	grille(Vector3(0, 1.21, 0.071), 3.78, 1.13, 12)
	fixture(Vector3(0, 3.79, 1.08), GOLD, 2.93)
	spot(Vector3(0, 3.79, 1.08), Vector3(0, 1.74, 0.05), GOLD, 8.6, 5.79, 61)
	if end == side:
		for j in 32:
			var p := Vector3(rng.randf_range(-1.82, 1.76), 0.053, rng.randf_range(0.43, 2.26))
			box(p, Vector3(rng.randf_range(0.06, 0.35), 0.089, 0.19), RIM if j % 4 else INK,
				STEEL, Vector3(0.23, rng.randf_range(-PI, PI), -0.19))


func _routes() -> void:
	# The wall opposite the plant carries a local diagram and distance markers.
	for z in [-19.58, -7.19, 7.19, 19.58]:
		place(Vector3(side * 18.34, 0, z), side * PI / 2)
		var heading := "W   /   RETURN" if side < 0 else "E   /   SUPPLY"
		stencil(Vector3(0, 2.59, 0.01), heading, 0.32, INK)
		box(Vector3(0, 1.94, 0.01), Vector3(2.62, 0.033, 0.028), RIM)
		for j in 4:
			var p := Vector3(-1.23 + j * 0.82, 1.94, 0.037)
			box(p, Vector3(0.114, 0.114, 0.03), GOLD if j == 1 else RIM, INDICATOR)
		stencil(Vector3(0, 1.63, 0.015), "CRYO         •         07         •         SERVER" if side < 0
			else "SERVER         •         07         •         CRYO", 0.122, ENAMEL)
		for k in [-1, 1]:
			box(Vector3(k * 1.53, 2.23, 0.059), Vector3(0.075, 4.43, 0.121), IRON)
			var p := Vector3(k * 0.87, 0.48, 0.04)
			grille(p, 1.36, 0.61, 6)
	# Loose power leads along the east baseboard and a low metal inspection cover.
	if side > 0:
		place(Vector3(23.57, 0, 0), -PI / 2)
		for i in 3:
			cable(Vector3(-1.11, 0.036, 0.43), Vector3(3.71, 0.044, 0.29),
				Vector3(0.23, 0.005, 0.84 + i * 0.114), 0.028, INK if i else BRASS)
		box(Vector3(-1.97, 0.044, 1.12), Vector3(0.74, 0.061, 1.24), IRON, GRILLE, Vector3(0, 0.35, 0))
