extends "res://scripts/foundry/kit.gd"
## North and south receive material. Furnaces occupy the walls at either end of the crane rail.


func build() -> void:
	for side in [-1, 1]:
		place(Vector3(0, 0, 27.25 * side), PI if side == 1 else 0.0)
		_wall()
		_loading(side)
		place(Vector3(27.25 * side, 0, 0), -PI / 2 * side)
		_wall()
		_stoves(side)
	place()
	_roof()
	finish()
	if quality != "low" and RenderingServer.get_current_rendering_method() == "forward_plus":
		# Capture static architecture only. Exclude players, pickups and moving pallets.
		var probe := ReflectionProbe.new()
		probe.position = Vector3(0, 4.9, 0)
		probe.size = Vector3(55, 11, 55)
		probe.interior = true
		probe.box_projection = true
		probe.enable_shadows = true
		probe.intensity = 1.1
		probe.cull_mask = MILL_LAYER
		add_child(probe)


func _wall() -> void:
	for x in [-26, -18, -10, -6, 6, 10, 18, 26]:
		box(Vector3(x, 6, 0.16), Vector3(0.31, 12, 0.33), IRON)
		box(Vector3(x, 6, 0.34), Vector3(0.57, 12, 0.06), BLACK)
		box(Vector3(x, 1.12, 0.21), Vector3(0.75, 2.24, 0.44), IRON)
		for i in 5:
			box(Vector3(x, 0.28 + i * 0.33, 0.44), Vector3(0.62, 0.17, 0.025), PAINT, STEEL, Vector3(0, 0, 0.38))
	for side in [-1, 1]:
		for i in 3:
			var y := 5.84 + i * 0.31
			pipe(Vector3(side * 6.3, y, 0.42), Vector3(side * 27, y, 0.42), 0.118, OXIDE if i == 1 else IRON)
		for x in [8, 14, 22]:
			var p := Vector3(x * side, 8.83, 0.06)
			var width := 3.3 if x == 8 else 7.2
			box(p, Vector3(width, 3.92, 0.14), BLACK)
			# Broken panes and a few amber lights break up the clerestory.
			var count := 4 if x == 8 else 9
			var pitch := width / count
			for j in count:
				for row in 4:
					var key: int = (j * 31 + row * 17 + x * 7 + side * 13) % 23
					if key < 3:
						continue
					var shade := Color("314452").lerp(Color("99c6e2"), 0.022 * key + 0.12)
					if x == 14 and side == 1:
						shade = Color("ca8449") * (0.4 + 0.014 * key)
					var cell := p + Vector3((j - (count - 1) * 0.5) * pitch, 0.94 * (row - 1.5), 0.094)
					box(cell, Vector3(pitch - 0.065, 0.875, 0.025), shade, INDICATOR)
			box(p + Vector3(0, -2, 0.18), Vector3(width + 0.2, 0.14, 0.46), SILVER)
			spot(p + Vector3(0, 0, 0.7), p + Vector3(0, -7.7, 4.2), ICE, 9, 14, 39)
		for j in 2:
			cable(Vector3(6 * side, 7.0, 0.72), Vector3(25 * side, 7.85, 0.9), 1.0 + 0.44 * j)
		for x in [14, 22]:
			var pos := Vector3(x * side, 2.34, 0.083)
			box(pos, Vector3(5.65, 2.2, 0.14), BLACK)
			for j in 11:
				box(
					pos + Vector3(0, j * 0.184 - 0.94, 0.12),
					Vector3(5.5, 0.073, 0.11),
					IRON,
					STEEL,
					Vector3(-0.5, 0, 0)
				)
			for j in [-1, 0, 1]:
				box(pos + Vector3(j * 1.79, 0, 0.2), Vector3(0.064, 2.14, 0.055), SILVER)
		var riser := Vector3(8.4 * side, 0, 0.22)
		pipe(riser, riser + Vector3.UP * 5.88, 0.2, OXIDE)
		for y in [0.45, 2.9, 5.6]:
			pipe(riser + Vector3.UP * y, riser + Vector3.UP * (y + 0.16), 0.255, IRON)


func _loading(side: int) -> void:
	var tint := ICE if side > 0 else HEAT
	var paint := BLUE if side > 0 else PAINT
	box(Vector3(0, 3.12, 0.09), Vector3(11.2, 6.24, 0.18), BLACK)
	for i in 27:
		box(Vector3(0, 0.12 + i * 0.219, 0.19), Vector3(10.5, 0.19, 0.054), IRON if i > 6 else paint)
	for j in [-1, 1]:
		box(Vector3(5.35 * j, 3, 0.28), Vector3(0.26, 6, 0.26), paint)
		box(Vector3(5.35 * j, 2.7, 0.43), Vector3(0.06, 3.4, 0.06), tint, INDICATOR)
		batten(Vector3(3.1 * j, 6.24, 0.75), tint, 3.2)
		spot(Vector3(3.1 * j, 6.04, 0.83), Vector3(2 * j, 0, 3), tint, 19, 10)
	box(Vector3(0, 6.52, 0.4), Vector3(11, 0.36, 1.0), IRON)
	stencil(Vector3(0, 3.6, 0.25), "09", 2.89, WHITE)
	stencil(
		Vector3(0, 7.85, 0.09), "NORTH   /   ASSEMBLY  A" if side > 0 else "SOUTH   /   ASSEMBLY  B", 0.82, tint
	)
	for x in [-3, 3]:
		spot(Vector3(x, 10, 3.12), Vector3(x, 7.8, 0), WHITE, 9, 7, 65)


func _stoves(side: int) -> void:
	box(Vector3(0, 3.25, 0.072), Vector3(11.32, 6.5, 0.14), BLACK)
	for x in [-4, 0, 4]:
		for j in range(-4, 5):
			box(Vector3(x + 0.32 * j, 3, 0.23), Vector3(0.192, 4.21, 0.13), IRON)
			box(Vector3(x + 0.32 * j, 2.77, 0.16), Vector3(0.28, 3.25, 0.03), OXIDE, INDICATOR)
		for y in [0.8, 2.1, 4.13, 5.14]:
			box(Vector3(x, y, 0.32), Vector3(3.33, 0.15, 0.15), IRON)
		var p := Vector3(x, 5.46, 0.48)
		pipe(p, p + Vector3.UP * 6.54, 0.45, IRON)
		for y in [0.1, 0.52, 3.6, 5.8]:
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.16), 0.52, OXIDE)
	box(Vector3(0, 6.62, 1.02), Vector3(11.9, 1.53, 0.21), BLACK)
	stencil(
		Vector3(0, 6.62, 1.14), "WEST   /   SMELTER  01" if side < 0 else "EAST   /   SMELTER  02", 0.83, WHITE
	)
	spot(Vector3(0, 8.9, 3.78), Vector3(0, 6.6, 1.0), HEAT, 12, 7, 63)


func _roof() -> void:
	for z in [-14, 0, 14]:
		for side in [-1, 1]:
			box(Vector3(0, 11.86, z + 1.49 * side), Vector3(55, 0.33, 0.21), IRON)
		# The luminous panels do not cast shadows. Only the steel sash blocks the key.
		for i in range(-13, 14):
			var x := i * 2.0
			box(Vector3(x - 1, 12.02, z), Vector3(0.083, 0.16, 3.0), BLACK)
			for j in [-1, 0, 1]:
				if (i * 7 + z + j * 3) % 13 != 0:
					box(Vector3(x, 12.25, z + 0.96 * j), Vector3(1.91, 0.04, 0.906), Color("acc9ea"), INDICATOR)
		for dz in [-0.48, 0.48]:
			box(Vector3(0, 12.04, z + dz), Vector3(54, 0.12, 0.062), IRON)
	for z in [-22, -17, -11, -6, 6, 11, 17, 22]:
		for y in [10.42, 11.89]:
			box(Vector3(0, y, z), Vector3(55, 0.19, 0.26), IRON)
		for i in range(-13, 14):
			beam(Vector3(i * 2 - 1, 10.42, z), Vector3(i * 2, 11.89, z), 0.11)
			beam(Vector3(i * 2, 11.89, z), Vector3(i * 2 + 1, 10.42, z), 0.11)
		for x in [-16, 0, 16]:
			pipe(Vector3(x, 10.4, z), Vector3(x, 9.68, z), 0.042, BLACK)
			batten(Vector3(x, 9.64, z), WHITE if z < 0 else ICE)
	for x in [-24, -18, -9, 9, 18, 24]:
		box(Vector3(x, 10, 0), Vector3(0.3, 0.45, 54), IRON)
		for i in range(-2, 2):
			cable(Vector3(x, 9.9, i * 13), Vector3(x, 9.9, (i + 1) * 13), 0.65 + 0.056 * abs(x + i))
