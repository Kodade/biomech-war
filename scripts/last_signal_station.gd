extends Node3D
## A holographic beacon. Its rings don't block bullets or trap returning carriers.
const ICE := Color("84e3ff")
const GOLD := Color("ffb753")
var caption := Label3D.new()
var crystal := MeshInstance3D.new()
var elapsed := 0.0


func setup(title: String, tint: Color, radius := 0.65) -> void:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = tint
	glow.emission_enabled = true
	glow.emission = tint
	glow.emission_energy_multiplier = 1.4
	for r in [radius, 0.34]:
		var ring := TorusMesh.new()
		ring.outer_radius = r
		ring.inner_radius = r - 0.035
		var rim := MeshInstance3D.new()
		rim.mesh = ring
		rim.material_override = glow
		rim.position.y = 0.075
		add_child(rim)
	var gem := BoxMesh.new()
	gem.size = Vector3.ONE * 0.27
	crystal.mesh = gem
	crystal.material_override = glow
	crystal.rotation.z = PI / 4
	add_child(crystal)
	caption.text = title
	caption.position.y = 2.15
	caption.modulate = tint
	caption.font_size = 32
	caption.outline_size = 10
	caption.pixel_size = 0.0011
	caption.fixed_size = true
	caption.no_depth_test = true
	caption.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(caption)


func _process(delta: float) -> void:
	elapsed += delta
	crystal.position.y = 1.05 + 0.09 * sin(elapsed * 3)
	crystal.rotation.y = elapsed * 1.6
