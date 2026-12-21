extends RefCounted
## Dress the two exposed blade banks. All coordinates are lab-local metres.
const Lab := preload("res://scripts/server_lab/room.gd")
const Layout := preload("res://scripts/server_lab/layout.gd")


static func build(room: Lab) -> void:
	var first := room.get_child_count()
	for index in [4, 5]:
		var bank: Vector3 = Layout.RACKS[index]
		for rail in 6:
			for y in [0.26, 1.21, 2.13]:
				var head := bank + Vector3((rail - 2.5) * 0.786, y, 0.489)
				room.pipe(head, head + Vector3.BACK * 0.009, 0.017, Lab.DARK)
				room.box(head + Vector3.BACK * 0.01, Vector3(0.019, 0.004, 0.003), Lab.STEEL_EDGE)
		for bay in [0, 2, 4]:
			_patch(room, bank + Vector3.RIGHT * (bay - 2) * 0.786, bay + index)
		_dust(room, bank)
	room.finish()
	_runoff(room)
	# Tiny details don't need to enter any of the shadow maps.
	for i in range(first, room.get_child_count()):
		room.get_child(i).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# A single opaque mesh just above the 12 mm floor finish. Leave the
# central two metres, painted margins and drain grates clear.
static func _runoff(room: Lab) -> void:
	var film := SurfaceTool.new()
	film.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spot in [Vector3(-1.20, 0.014, 17.12), Vector3(1.19, 0.014, 16.25),
			Vector3(1.15, 0.014, 16.98), Vector3(-1.18, 0.014, 14.82)]:
		var size := Vector3(0.15, 0, room.rng.randf_range(0.23, 0.48))
		var rim := PackedVector3Array()
		for i in 32:
			var radial := Vector3.RIGHT.rotated(Vector3.DOWN, i * TAU / 32)
			rim.append(spot + radial * size * room.rng.randf_range(0.62, 1.0))
		for i in rim.size():
			film.set_normal(Vector3.UP)
			film.add_vertex(spot)
			film.add_vertex(rim[i - 1])
			film.add_vertex(rim[i])
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("484843")
	water.roughness = 0.17
	var patches := MeshInstance3D.new()
	patches.mesh = film.commit()
	patches.material_override = water
	patches.layers = Layout.NORTH_LAYER
	room.add_child(patches)


static func _patch(room: Lab, center: Vector3, index: int) -> void:
	# Stagger the two sockets on adjacent blades. End each cable inside
	# a crimp sleeve, with slack hanging away from the intake grille.
	for j in 2:
		var slot := 7 + index % 4 + j
		var left := center + Vector3(-0.22, 0.298 + slot * 0.136, 0.484)
		var right := left + Vector3(0.35, -0.272, 0)
		for port: Vector3 in [left, right]:
			room.box(port, Vector3(0.084, 0.058, 0.024), Lab.STEEL_EDGE)
			room.pipe(port, port + Vector3.BACK * 0.061, 0.022, Lab.DARK)
			room.pipe(port + Vector3.BACK * 0.039, port + Vector3.BACK * 0.052,
				0.023, Lab.AMBER if j else Lab.PALE)
		room._loop(left + Vector3.BACK * 0.058, right + Vector3.BACK * 0.058,
			Vector3(-0.046, -0.31 + j * 0.06, 0.082 - j * 0.02), 0.012,
			Lab.AMBER if j else Color("397485"))


static func _dust(room: Lab, bank: Vector3) -> void:
	# Irregular deposits on the lower lips of the end vents.
	for side in [-1, 1]:
		for j in 12:
			var length := room.rng.randf_range(0.13, 0.59)
			var z := room.rng.randf_range(-1, 1) * (0.33 - length * 0.5)
			var lip := bank + Vector3(side * 2.014, 0.389 + j * 0.043, z)
			room.box(lip, Vector3(0.004, room.rng.randf_range(0.004, 0.011), length),
				Color("92836d").darkened(room.rng.randf_range(0, 0.4)))
