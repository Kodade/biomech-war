extends "res://scripts/server_lab/parts.gd"
## Common fabrication and lighting helpers. A frame's +Z faces into the room.
const MILL_LAYER := 16
const IRON := Color("50606a")
const BLACK := Color("19232c")
const SILVER := Color("b6c5c4")
const PAINT := Color("d89232")
const OXIDE := Color("9e422b")
const BLUE := Color("47879a")
const WHITE := Color("fff2d5")
const ICE := Color("91ddff")
const HEAT := Color("ff8b36")
var quality := "medium"


func _init() -> void:
	super(preload("res://shaders/foundry.gdshader"))
	render_layer = MILL_LAYER
	for index in [LAMP, INDICATOR]:
		var light := ShaderMaterial.new()
		light.shader = preload("res://shaders/foundry_lamps.gdshader")
		light.set_shader_parameter("power", 2.95 if index == LAMP else 0.82)
		light.set_shader_parameter("deposits", preload("res://assets/textures/worn_plaster_wall_diff_1k.jpg"))
		_materials[index] = light


func place(pos := Vector3.ZERO, angle := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP, angle), pos)


func surface(index: int) -> Material:
	return _materials[index]


func beam(a: Vector3, b: Vector3, width: float, tint := IRON) -> void:
	var axis := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	_part(
		STEEL,
		false,
		Transform3D(axis, a.lerp(b, 0.5)).scaled_local(Vector3(width, a.distance_to(b), width)),
		tint
	)


func cable(a: Vector3, b: Vector3, sag: float, radius := 0.034) -> void:
	var prev := a
	for i in range(1, 13):
		var t := i / 12.0
		var p := a.lerp(b, t) + Vector3.DOWN * 4.0 * t * (1.0 - t) * sag
		pipe(prev, p, radius, BLACK, RUBBER)
		prev = p


func band(
	center: Vector3, radius: float, width: float, height: float, tint: Color, count := 36, kind := STEEL
) -> void:
	for i in count:
		var a := TAU * i / count
		var p := center + Vector3.BACK.rotated(Vector3.UP, a) * radius
		box(p, Vector3(2.0 * radius * tan(PI / count), height, width), tint, kind, Vector3(0, a, 0))


func spot(pos: Vector3, target: Vector3, tint: Color, energy: float, reach: float, cone := 45.0) -> void:
	var lamp := SpotLight3D.new()
	lamp.position = frame * pos
	lamp.spot_angle = cone
	lamp.spot_range = reach
	lamp.light_energy = energy
	lamp.light_color = tint
	lamp.light_volumetric_fog_energy = 0.53
	add_child(lamp)
	lamp.look_at(frame * target)


func batten(pos: Vector3, tint: Color, length := 1.85) -> void:
	box(pos, Vector3(length, 0.12, 0.27), BLACK)
	for side in [-1, 1]:
		box(pos + Vector3(0, -0.099, side * 0.06), Vector3(length - 0.1, 0.096, 0.08), tint, LAMP)


func build() -> void:
	finish()
