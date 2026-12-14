extends "res://scripts/server_lab/parts.gd"
## Local +Z faces the viewer. Use place() for a new anchor before assembling fixtures.
const VAULT_LAYER := 8
const IRON := Color("47545b")
const INK := Color("1a252b")
const RIM := Color("adb5ad")
const ENAMEL := Color("e0dbba")
const BRASS := Color("d38935")
const OXIDE := Color("a9472e")
const BLUE := Color("73dfed")
const GOLD := Color("ffb454")
const MINT := Color("7df4bb")
const ALERT := Color("ff4420")
var quality := "medium"
var rng := RandomNumberGenerator.new()


func _init() -> void:
	super()
	render_layer = VAULT_LAYER
	for mat in _materials:
		if mat is ShaderMaterial:
			mat.set_shader_parameter("vault", true)
			mat.set_shader_parameter("bounce", preload("res://assets/textures/vault_bounce.png"))


func build() -> void:
	finish()


func place(pos := Vector3.ZERO, yaw := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP, yaw), pos)


func surface(kind: int) -> Material:
	return _materials[kind]


# Ring made from straight chord segments, with optional alternating open slots.
func rim(center: Vector3, radius: float, width: float, height: float, tint: Color,
		kind := STEEL, steps := 40, skip := 0) -> void:
	for j in steps:
		if skip > 0 and j % skip == 0:
			continue
		var angle := j * TAU / steps
		var p := center + Vector3.BACK.rotated(Vector3.UP, angle) * radius
		box(p, Vector3(2.0 * radius * tan(PI / steps) + 0.002, height, width),
			tint, kind, Vector3(0, angle, 0))


func cable(a: Vector3, b: Vector3, sag: Vector3, radius := 0.026, tint := INK) -> void:
	var prev := a
	for i in range(1, 11):
		var t := i / 10.0
		var pt := a.lerp(b, t) + sag * (4.0 * t * (1.0 - t))
		pipe(prev, pt, radius, tint, RUBBER)
		prev = pt


func grille(pos: Vector3, width: float, height: float, count: int) -> void:
	box(pos, Vector3(width, height, 0.06), INK, GRILLE)
	for j in count:
		var y := height * ((j + 0.5) / count - 0.5)
		box(pos + Vector3(0, y, 0.041), Vector3(width * 0.96, height * 0.37 / count, 0.042),
			IRON, STEEL, Vector3(-0.28, 0, 0))


func threshold(caption: String, tint: Color) -> void:
	# No parts project inside the existing 3.2 m clear width.
	for side in [-1, 1]:
		var post := Vector3(1.78 * side, 1.51, 0.047)
		box(post, Vector3(0.35, 3.02, 0.135), IRON)
		box(post + Vector3(0.13 * side, 0, 0.068), Vector3(0.048, 3.0, 0.08), RIM)
		box(post + Vector3(-0.078 * side, 0.31, 0.076), Vector3(0.035, 1.64, 0.04), tint, LAMP)
		for j in 3:
			box(post + Vector3(0, -1.22 + j * 0.23, 0.08), Vector3(0.24, 0.084, 0.024),
				BRASS, STEEL, Vector3(0, 0, side * 0.49))
	box(Vector3(0, 3.34, 0.08), Vector3(3.94, 0.66, 0.19), IRON)
	box(Vector3(0, 3.34, 0.19), Vector3(3.62, 0.49, 0.04), INK)
	box(Vector3(0, 3.04, 0.19), Vector3(3.17, 0.043, 0.05), tint, LAMP)
	stencil(Vector3(0, 3.35, 0.224), caption, 0.27, ENAMEL)
	box(Vector3(0, 0.012, 0), Vector3(3.2, 0.019, 0.24), IRON, GRILLE)


func fixture(pos: Vector3, tint: Color, width := 1.36) -> void:
	box(pos + Vector3.UP * 0.14, Vector3(width, 0.17, 0.43), INK)
	for side in [-1, 1]:
		box(pos + Vector3(0, 0.04, side * 0.092), Vector3(width - 0.13, 0.046, 0.108), tint, LAMP)
		var hook := pos + Vector3(side * width * 0.37, 0.19, 0)
		pipe(hook, Vector3(hook.x, 4.50, hook.z), 0.023, RIM)


func spot(pos: Vector3, target: Vector3, tint: Color, power: float,
		reach: float, cone: float, shadows := false) -> void:
	var lamp := SpotLight3D.new()
	lamp.position = frame * pos
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.spot_range = reach
	lamp.spot_angle = cone
	lamp.spot_angle_attenuation = 1.55
	lamp.shadow_enabled = shadows and quality != "low"
	lamp.shadow_bias = 0.036
	lamp.light_volumetric_fog_energy = 1.5
	lamp.light_cull_mask = VAULT_LAYER | 1
	add_child(lamp)
	lamp.look_at(frame * target)


func fill(pos: Vector3, tint: Color, power: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = frame * pos
	lamp.light_color = tint
	lamp.light_energy = power
	lamp.omni_range = reach
	lamp.light_cull_mask = VAULT_LAYER | 1
	add_child(lamp)
	return lamp


func mist(pos: Vector3, size: Vector3, density: float) -> void:
	if quality == "low" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var vapor := FogVolume.new()
	vapor.transform = frame * Transform3D(Basis.IDENTITY, pos)
	vapor.size = size
	vapor.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var gas := FogMaterial.new()
	gas.density = density
	gas.edge_fade = 1.4
	vapor.material = gas
	add_child(vapor)
