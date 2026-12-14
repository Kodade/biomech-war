extends Node3D
## Accumulate transforms directly. No per-bolt nodes or per-part mesh resources.
const Layout = preload("res://scripts/server_lab/layout.gd")
const Finish = preload("res://shaders/server_lab.gdshader")
const FontFace = preload("res://assets/fonts/chakra-petch-latin-700-normal.woff2")
enum { STEEL, FLOOR, PLASTER, GRILLE, RUBBER, LAMP, INDICATOR }
var _materials: Array[Material] = []
var _batches := {}
# Place a run of parts relative to one doorway, vessel or machine.
var frame := Transform3D.IDENTITY
var render_layer := Layout.NORTH_LAYER


func _init(finish_shader: Shader = Finish) -> void:
	var scans := ["rusty_painted_metal", "hangar_concrete_floor", "worn_plaster_wall", "rusty_painted_metal"]
	for kind in scans.size():
		var coat := ShaderMaterial.new()
		coat.shader = finish_shader
		coat.set_shader_parameter("surface", kind)
		coat.set_shader_parameter("patina", preload("res://assets/textures/worn_plaster_wall_diff_1k.jpg"))
		if finish_shader == Finish:
			coat.set_shader_parameter("bounce", preload("res://assets/textures/server_lab_bounce.png"))
		var path := "res://assets/textures/%s_" % scans[kind]
		coat.set_shader_parameter("base_map", load(path + "diff_1k.jpg"))
		coat.set_shader_parameter("bump_map", load(path + "nor_gl_1k.jpg"))
		coat.set_shader_parameter("rough_map", load(path + "rough_1k.jpg"))
		_materials.append(coat)
	for kind in [RUBBER, LAMP, INDICATOR]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.63
		if kind != RUBBER:
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission = Color.WHITE
			mat.emission_energy_multiplier = 5.5 if kind == LAMP else 2.3
		_materials.append(mat)


func box(pos: Vector3, size: Vector3, color: Color, kind := STEEL, rotation := Vector3.ZERO) -> void:
	var transform_3d := Transform3D(Basis.from_euler(rotation), pos).scaled_local(size)
	_part(kind, false, transform_3d, color)


func pipe(a: Vector3, b: Vector3, radius: float, color: Color, kind := STEEL) -> void:
	var basis_3d := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	var size := Vector3(radius, a.distance_to(b), radius)
	_part(kind, true, Transform3D(basis_3d, (a + b) * 0.5).scaled_local(size), color)


func _part(kind: int, round_part: bool, placement: Transform3D, color: Color) -> void:
	var key := Vector2i(kind, int(round_part))
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append([frame * placement, color.srgb_to_linear()])


func finish() -> void:
	for key: Vector2i in _batches:
		var unit: PrimitiveMesh = BoxMesh.new()
		if key.y == 1:
			var tube := CylinderMesh.new()
			tube.top_radius = 1.0
			tube.bottom_radius = 1.0
			tube.height = 1.0
			tube.radial_segments = 12
			tube.rings = 0
			unit = tube
		unit.material = _materials[key.x]
		var entries: Array = _batches[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = unit
		batch.instance_count = entries.size()
		for i in entries.size():
			batch.set_instance_transform(i, entries[i][0])
			batch.set_instance_color(i, entries[i][1])
		var group := MultiMeshInstance3D.new()
		group.layers = render_layer
		group.multimesh = batch
		if key.x in [LAMP, INDICATOR, GRILLE]:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
	_batches.clear()


func stencil(pos: Vector3, caption: String, height: float, color: Color, yaw := 0.0) -> void:
	var label := Label3D.new()
	label.font = FontFace
	label.font_size = 96
	label.pixel_size = height / label.font_size
	label.text = caption
	label.outline_size = 0
	label.modulate = color
	label.shaded = true
	label.double_sided = false
	label.layers = render_layer
	label.transform = frame * Transform3D(Basis(Vector3.UP, yaw), pos)
	add_child(label)
