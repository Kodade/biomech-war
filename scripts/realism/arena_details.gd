extends Node3D
## Static, original procedural dressing. Coordinates follow the arena builders.
## Cosmetic draws use a private stream so deploying a map never rerolls a spawn.
const Light := preload("res://scripts/realism/rollout.gd")
const PBR := preload("res://scripts/pbr_materials.gd")
const DARK := Color("232326")
const EDGE := Color("a6aca9")
const PAINT := Color("cd9948")
enum { MATTE, WET, STONE, BEACON }
var rng := RandomNumberGenerator.new()
var batches := {}


# Shape just the road's copy of the noise tile, after uploading the sky.
# The existing road shader samples at 0.027 repeats/m and breaks the
# waterline against cracks, gravel and chips in the painted markings.
static func drainage(noise: Image, original: Texture2D) -> Texture2D:
	if not Light.enabled() or OS.has_feature("dedicated_server"):
		return original
	var scale := noise.get_width() * 0.027
	for x in [-14, -5, 5, 14]:
		for side in [-1, 1]:
			for row in 28:
				var taper := 1.0 - row / 28.0
				for col in range(-15, 16):
					var u := posmod(roundi(x * scale) + col, noise.get_width())
					var v := posmod(side * (roundi(4.32 * scale) + row), noise.get_height())
					var slope := absf(col + 2.5 * sin(row * 0.36)) / 15.0
					var level := noise.get_pixel(u, v).r
					var pool := 0.82 - 0.7 * slope + (level - 0.5) * 0.6
					noise.set_pixel(u, v, Color.WHITE * lerpf(level, pool, taper * (1.0 - slope)))
	return ImageTexture.create_from_image(noise)


static func install(arena: Node3D, layout: String) -> void:
	if Light.enabled() and DisplayServer.get_name() != "headless" and not OS.has_feature("dedicated_server"):
		var details := new()
		details.name = "ArenaDetails"
		arena.add_child(details)
		details.build(layout)


func build(layout: String) -> void:
	rng.seed = 71209
	match layout:
		"sector7_ruins": _ruins()
		"foundry_09": _foundry()
		"deadlock_bridge": _bridge()
		"switchyard_12": _yard()
	for finish in batches:
		_flush(finish, batches[finish])
	batches.clear()


func _part(pos: Vector3, size: Vector3, color: Color, finish := MATTE, basis := Basis.IDENTITY) -> void:
	if not batches.has(finish):
		batches[finish] = []
	batches[finish].append([Transform3D(basis.scaled_local(size), pos), color])


# One opaque draw per finish. Stones use a tapered, five-sided fragment.
func _flush(finish: int, parts: Array) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.21 if finish == WET else 0.87
	mat.metallic = 0.48 if finish == WET else 0.0
	if finish == BEACON:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh: PrimitiveMesh = BoxMesh.new()
	if finish == STONE:
		var shard := CylinderMesh.new()
		shard.radial_segments = 5
		shard.rings = 0
		shard.top_radius = 0.28
		shard.height = 1
		mesh = shard
	mesh.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = parts.size()
	for i in parts.size():
		batch.set_instance_transform(i, parts[i][0])
		batch.set_instance_color(i, parts[i][1])
	var item := MultiMeshInstance3D.new()
	item.multimesh = batch
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)


func _chip(p: Vector3, radius: float) -> void:
	var tint := Color("484342").lerp(Color("aca294"), rng.randf())
	var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4))
	_part(p, Vector3(1, 0.56, 0.74) * radius, tint, STONE, tilt)


func _ruins() -> void:
	for side in [-1, 1]:
		# Follow the exact 26 degree slab frame. The narrow wet runnels
		# continue downhill along each shoulder, between broken paint.
		var slope := Basis(Vector3.BACK, deg_to_rad(-26 * side))
		var ramp := Transform3D(slope, Vector3(21.5 * side, 2, 0))
		for joint in [-3, -1, 1, 3]:
			_part(ramp * Vector3(joint, 0.303, 0), Vector3(0.038, 0.005, 5.46), DARK, WET, slope)
		for edge in [-1, 1]:
			for j in 36:
				var x := j * 0.25 - 4.375
				var width := rng.randf_range(0.08, 0.23)
				_part(ramp * Vector3(x, 0.304, 2.55 * edge), Vector3(0.25, 0.007, width), Color("434953"), WET, slope)
				if rng.randf() > 0.19:
					_part(ramp * Vector3(x, 0.303, 2.18 * edge),
						Vector3(width, 0.006, 0.16), PAINT, MATTE, slope)
			for column in [5, 14]:
				var drain := Vector3(side * column, 0, edge * 4.32)
				_part(drain, Vector3(1.32, 0.026, 0.44), DARK)
				for bar in range(-8, 9):
					_part(drain + Vector3(bar * 0.073, 0.016, 0), Vector3(0.035, 0.013, 0.38), EDGE, WET)
				for j in 24:
					_chip(drain + Vector3(rng.randf_range(-0.85, 0.85), 0, -edge * rng.randf_range(0.26, 0.5)), rng.randf_range(0.06, 0.23))
				# Rust streaks beneath the fascia joints at x = 6 and 14.
				for j in 8:
					var h := rng.randf_range(0.1, 0.58)
					_part(Vector3(side * (maxi(column, 6) + j * 0.019 - 0.12), 4.24 - h / 2, edge * 3.873),
						Vector3(0.018, h, 0.005), Color("563826"), WET)


func _foundry() -> void:
	for side in [-1, 1]:
		# Soot cakes the underside of the suspended carriage above the pour.
		for i in 26:
			var a := i * TAU / 26
			var r := rng.randf_range(0.6, 1.58)
			_part(Vector3(side * 21, 8.315 - 0.0003 * i, 0) + Vector3.RIGHT.rotated(Vector3.UP, a) * r * 0.5,
				Vector3(r, 0.022, 0.23), DARK, MATTE, Basis(Vector3.UP, a))
		for rail in [12.3, 15.7]:
			for j in range(-15, 16):
				if rail < 14 and abs(j) < 2:
					continue
				_part(Vector3(j, 5.162, rail * side), Vector3(rng.randf_range(0.32, 0.98), 0.009, 0.041), EDGE, WET)
		# Short upward bounce reaches only first-person meshes. No world
		# lighting, shadow atlas or volumetric contribution.
		var bounce := OmniLight3D.new()
		bounce.position = Vector3(side * 21, 0.58, 0)
		bounce.light_cull_mask = PBR.VIEWMODEL_LAYER
		bounce.light_color = Color("ff9850")
		bounce.light_energy = 12.0 if side < 0 else 7.0
		bounce.light_volumetric_fog_energy = 0
		bounce.omni_range = 7.4
		add_child(bounce)


func _bridge() -> void:
	for side in [-1, 1]:
		for z in [6, 18, 29]:
			_part(Vector3(0, 0.003, side * z), Vector3(16.98, 0.005, 0.17), DARK)
			for edge in [-1, 1]:
				_part(Vector3(0, 0.007, side * z + edge * 0.071), Vector3(16.98, 0.006, 0.032), EDGE, WET)
			for x in range(-16, 17):
				_part(Vector3(x * 0.5, 0.008, side * z), Vector3(0.09, 0.008, 0.094), Color("696365"), WET)
		# The two trucks face opposite ways. Paired skids end at their axles.
		for tire in [-1, 1]:
			for j in 42:
				var x: float = side * (3.5 + 0.00056 * j * j) + tire * 1.18
				_part(Vector3(x, 0.002, side * (2 + j * 0.34)), Vector3(0.29, 0.003, rng.randf_range(0.22, 0.34)),
					DARK.lightened(rng.randf_range(0, 0.09)), MATTE, Basis(Vector3.UP, j * 0.0033))
		for z in [-22, -10, 3, 16, 25]:
			for j in 16:
				var h := rng.randf_range(0.04, 0.47)
				_part(Vector3(side * 8.496, 0.96 - h / 2, z + j * 0.069), Vector3(0.008, h, 0.07), Color("594639"))
			_part(Vector3(side * 8.75, 1.038, z), Vector3(0.49, 0.009, 1.22), EDGE, WET)
		# Paired navigation lights on the distant quay below catwalk level.
		for j in range(-4, 5):
			var mast := Vector3(side * 51, -11.2, j * 12)
			_part(mast + Vector3.UP * 2.5, Vector3(0.17, 5, 0.17), DARK)
			for y in [4.4, 5.0]:
				_part(mast + Vector3.UP * y, Vector3(0.32, 0.23, 0.32), Color("ffd69a"), BEACON)


func _yard() -> void:
	for side in [-1, 1]:
		for track in [-12, -7]:
			var rail: float = track + 0.8 * side
			for z in range(-15, 16):
				if track == -7 and abs(z) <= 6 or track == -12 and abs(z) <= 3:
					continue
				var foot := Vector3(rail, 0.014, z)
				_part(foot, Vector3(0.39, 0.007, 0.21), DARK)
				for d in [-1, 1]:
					_part(foot + Vector3(d * 0.09, 0.013, 0), Vector3(0.083, 0.029, 0.08), Color("a85a32"))
					_part(foot + Vector3(d * 0.142, 0.011, 0), Vector3(0.043, 0.023, 0.043), EDGE, WET)
				for i in 16:
					_chip(foot + Vector3(side * rng.randf_range(0.09, 0.6), -0.014, rng.randf_range(0.15, 0.87)), rng.randf_range(0.045, 0.12))
			for end in [-1, 1]:
				_part(Vector3(rail - side * 0.09, 0.005, end * 12.5), Vector3(0.068, 0.009, 2.8), DARK, WET)
		# Single versus double inspection bars, clear of Mail/Service arrows.
		for x in [-4.5, 4.5]:
			for stripe in range(1 if side > 0 else 2):
				for i in 6:
					_part(Vector3(x + i * 0.25 - 0.625, 0.004, side * (12.5 + stripe * 0.42)),
						Vector3(0.13, 0.007, 0.34), PAINT, MATTE, Basis(Vector3.UP, 0.53 * side))
