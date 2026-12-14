extends "res://scripts/vault/kit.gd"
## The ceiling iris and the matching seal frame the pickup from all four doors.
const EXITS := ["SOUTH   /   CRYO", "WEST   /   PUMPS", "NORTH   /   SERVERS", "EAST   /   POWER"]


func build() -> void:
	_iris()
	_seal()
	for i in 4:
		var yaw := i * PI * 0.5
		place(Vector3.FORWARD.rotated(Vector3.UP, yaw) * 5.69, yaw)
		threshold(EXITS[i], BLUE if i % 2 == 0 else GOLD)
		_bulkhead(i)
	place()
	fill(Vector3(0, 2.86, 0), BLUE, 4.6, 7.8)
	mist(Vector3(0, 2.22, 0), Vector3(4.4, 4.2, 4.4), 0.024)
	finish()


func _iris() -> void:
	pipe(Vector3(0, 3.91, 0), Vector3(0, 4.5, 0), 2.15, INK)
	pipe(Vector3(0, 3.84, 0), Vector3(0, 3.92, 0), 1.07, BLUE, LAMP)
	rim(Vector3.UP * 3.68, 1.05, 0.12, 0.37, RIM)
	rim(Vector3.UP * 3.51, 1.15, 0.08, 0.065, BLUE, LAMP, 48, 4)
	rim(Vector3.UP * 3.77, 1.96, 0.28, 0.29, IRON)
	rim(Vector3.UP * 3.61, 1.97, 0.065, 0.043, GOLD, LAMP, 48, 3)
	rim(Vector3.UP * 4.01, 2.82, 0.12, 0.27, BRASS)
	for j in 24:
		place(Vector3.ZERO, j * TAU / 24)
		box(Vector3(0, 3.677, 1.48), Vector3(0.36, 0.10, 0.87),
			RIM if j % 3 else BRASS, STEEL, Vector3(0.05, 0.36, 0))
		pipe(Vector3(0, 3.54, 1.76), Vector3(0, 3.66, 1.76), 0.046, INK)
		box(Vector3(0, 4.01, 2.41), Vector3(0.15, 0.16, 0.91), IRON)
		if j % 3 == 0:
			var end := 7.73 if j % 6 else 5.67
			box(Vector3(0, 4.28, (end + 2.06) / 2), Vector3(0.59, 0.36, end - 2.06), IRON)
			for side in [-1, 1]:
				var x: float = 0.21 * side
				pipe(Vector3(x, 4.03, 2.19), Vector3(x, 4.03, end), 0.071, BRASS)
			cable(Vector3(0, 3.92, 2.82), Vector3(0, 4.16, end),
				Vector3(0.26, -0.52, 0), 0.055)
	place()


func _seal() -> void:
	rim(Vector3.UP * 0.022, 2.17, 0.73, 0.034, IRON, GRILLE, 64)
	rim(Vector3.UP * 0.047, 1.78, 0.13, 0.037, RIM, STEEL, 64)
	rim(Vector3.UP * 0.049, 1.68, 0.055, 0.028, BLUE, LAMP, 64, 8)
	rim(Vector3.UP * 0.042, 2.52, 0.078, 0.04, BRASS, STEEL, 64)
	for i in 64:
		place(Vector3.ZERO, i * TAU / 64)
		box(Vector3(0, 0.041, 2.17), Vector3(0.039, 0.017, 0.65), RIM)
		if i % 4 == 0:
			box(Vector3(0, 0.056, 2.16), Vector3(0.14, 0.022, 0.39), INK)
			box(Vector3(0, 0.07, 2.16), Vector3(0.06, 0.015, 0.19), GOLD, INDICATOR)


func _bulkhead(index: int) -> void:
	# Locking pins, rails and return-air grilles either side of the opening.
	for side in [-1, 1]:
		var x: float = 2.41 * side
		pipe(Vector3(x, 0.21, 0.16), Vector3(x, 3.92, 0.16), 0.126, RIM)
		for y in [0.57, 2.94, 3.69]:
			pipe(Vector3(x, y - 0.28, 0.16), Vector3(x, y + 0.28, 0.16), 0.196, OXIDE)
			for k in [-1, 1]:
				var start := Vector3(x, y + 0.23 * k, 0.16)
				pipe(start, start + Vector3.UP * 0.068, 0.226, IRON)
		box(Vector3(3.99 * side, 0.59, 0.051), Vector3(2.24, 1.04, 0.10), IRON)
		grille(Vector3(3.99 * side, 0.58, 0.127), 1.96, 0.78, 11)
		for y in [1.29, 3.41]:
			box(Vector3(4.15 * side, y, 0.048), Vector3(2.89, 0.085, 0.102), BRASS)
		box(Vector3(5.41 * side, 2.24, 0.12), Vector3(0.29, 4.47, 0.29), IRON)
		for j in 3:
			var h := 3.73 + j * 0.20
			pipe(Vector3(side * 2.19, h, 0.12), Vector3(side * 5.69, h, 0.12), 0.077, IRON)
	stencil(Vector3(-3.95, 2.43, 0.016), "07", 1.47, INK)
	stencil(Vector3(-3.94, 1.68, 0.016), "ISOLATION    /    " + "ABCD"[index], 0.18, INK)
	box(Vector3(3.96, 2.36, 0.041), Vector3(2.21, 1.66, 0.10), IRON)
	box(Vector3(3.96, 2.36, 0.098), Vector3(2.03, 1.48, 0.02), INK, GRILLE)
	for j in 7:
		var dx := 3.18 + j * 0.26
		var h := 0.18 + 0.53 * absf(sin(index + 1.27 * j))
		box(Vector3(dx, 1.88 + h * 0.5, 0.126), Vector3(0.105, h, 0.018), BLUE if j < 5 else GOLD, INDICATOR)
	stencil(Vector3(3.96, 2.85, 0.132), "SEAL   /   PRESSURE", 0.148, ENAMEL)
	fixture(Vector3(-3.61, 3.87, 1.12), GOLD)
	spot(Vector3(-3.61, 3.87, 1.12), Vector3(-4, 1.31, 0), GOLD, 9.5, 5.7, 53)
	fixture(Vector3(2.7, 3.79, 2.36), BLUE)
	spot(Vector3(2.7, 3.79, 2.36), Vector3(0.6, 0.1, 1.57), BLUE, 11.0, 7.6, 45, index == 0)
