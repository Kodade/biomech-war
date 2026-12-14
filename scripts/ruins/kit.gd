extends "res://scripts/server_lab/parts.gd"
## One batch per shape and finish. Each building or vehicle has a local frame
## with +Z facing the viewer. Cosmetic randomness must never alter spawn rolls.

const IRON := Color("485057")
const CHAR := Color("24282c")
const RUST := Color("9b4a2e")
const STONE := Color("948e81")
const CHALK := Color("e1d6b7")
const OCHRE := Color("d99638")
const TEAL := Color("33767a")
const ICE := Color("bce8ff")
const FIRE := Color("ff872e")
const DANGER := Color("ff4020")
const DISTRICT_LAYER := 1 << 5

var rng := RandomNumberGenerator.new()


func _init() -> void:
	super(preload("res://shaders/ruins.gdshader"))
	rng.seed = 709
	render_layer = DISTRICT_LAYER
	_materials[PLASTER].set_shader_parameter(
		"base_map", preload("res://assets/textures/cracked_concrete_diff_1k.jpg")
	)
	_materials[PLASTER].set_shader_parameter(
		"bump_map", preload("res://assets/textures/cracked_concrete_nor_gl_1k.jpg")
	)


func place(pos := Vector3.ZERO, yaw := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP, yaw), pos)


func beam(a: Vector3, b: Vector3, width: float, color := IRON, kind := STEEL) -> void:
	var axis := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	var span := Transform3D(axis, a.lerp(b, 0.5))
	_part(kind, false, span.scaled_local(Vector3(width, a.distance_to(b), width)), color)


func cable(a: Vector3, b: Vector3, sag: float, width := 0.045) -> void:
	var prev := a
	for i in range(1, 11):
		var t := i / 10.0
		var point := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		beam(prev, point, width, CHAR, RUBBER)
		prev = point


func lamp(pos: Vector3, tint: Color, energy: float, reach: float) -> void:
	var bulb := OmniLight3D.new()
	bulb.position = frame * pos
	bulb.light_color = tint
	bulb.light_energy = energy
	bulb.omni_range = reach
	bulb.light_volumetric_fog_energy = 0.55
	add_child(bulb)


func build() -> void:
	finish()


func plume(base: Vector3, height: float, noise: Texture2D, strength: float) -> void:
	var cloud := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(height * 0.67, height)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ruins_smoke.gdshader")
	mat.set_shader_parameter("turbulence", noise)
	mat.set_shader_parameter("phase", rng.randf())
	mat.set_shader_parameter("heat", strength)
	quad.material = mat
	cloud.mesh = quad
	cloud.position = frame * (base + Vector3.UP * height * 0.5)
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.extra_cull_margin = height * 0.35
	add_child(cloud)
