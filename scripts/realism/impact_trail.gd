extends RefCounted
## One clock per pooled emitter. Reusing a slot cancels its pending burst,
## haze and stamp together. No timers survive a scene or a stolen contact.
const BURST := 0.025
const HAZE := 0.095
const STAMP := 0.23
const END := 0.94

const Emitter := preload("res://scripts/realism/impact_emitter.gd")
var emitter: Emitter
var age := END
var category: String
var blast: bool
var surface: Vector3
var normal: Vector3
var plane: Basis
var stamp: bool
var wisps: Array[MeshInstance3D] = []
var mist: StandardMaterial3D
var core: MeshInstance3D
var heat: StandardMaterial3D


static func dust_card() -> QuadMesh:
	var falloff := GradientTexture2D.new()
	falloff.width = 64
	falloff.height = 64
	falloff.gradient = Gradient.new()
	falloff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(.5, .5)
	falloff.fill_to = Vector2(1, .5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = falloff
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var card := QuadMesh.new()
	card.material = mat
	return card


# Bake once on first use. An uneven carbon edge breaks up the circle
# without an extra shader pass or any random draws from combat's stream.
static func soot() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = .16
	for y in 64:
		for x in 64:
			var radius := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var grain := noise.get_noise_2d(x, y)
			var opacity := 1.0 - smoothstep(.13, .97, radius + grain * .27)
			image.set_pixel(x, y, Color(.043, .028, .018, opacity * (1 - absf(grain) * .5)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.hide()
	emitter.add_child(part)
	return part


func begin(kind: String, point: Vector3, up: Vector3, explosion: bool, grounded: bool,
		card: QuadMesh) -> void:
	category = kind
	surface = point
	normal = up
	plane = Basis(Quaternion(Vector3.UP, normal))
	blast = explosion
	stamp = grounded and (blast or kind in ["rubble", "concrete"])
	age = 0.0
	# Kill any remaining particles before repositioning a stolen slot.
	emitter.stop()
	for wisp in wisps:
		wisp.hide()
	if core:
		core.hide()
	if blast:
		if not core:
			heat = card.material.duplicate()
			heat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			heat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			heat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			core = _part(card, heat)
			# Short, uneven tongues around a soft white-hot center.
			for offset in [Vector3(-.4, .13, .19), Vector3(.36, .05, -.16), Vector3(.12, .38, .12)]:
				var tongue := MeshInstance3D.new()
				tongue.mesh = card
				tongue.material_override = heat
				tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tongue.position = offset
				tongue.scale = Vector3(.48, .68, .48)
				core.add_child(tongue)
		heat.albedo_color = Color(3.4, 1.3, .27, .8)
		core.scale = Vector3.ONE * .65
		core.show()
	if blast or kind in ["rubble", "concrete"]:
		if not mist:
			mist = card.material.duplicate()
			for i in 3:
				wisps.append(_part(card, mist))
		mist.albedo_color = Color("c4a584") if kind == "rubble" else Color("b9b9b5")


# Return true exactly once when the mark becomes visible.
func advance(delta: float) -> bool:
	var before := age
	age += delta
	if blast and core.visible:
		var t := minf(age / .145, 1.0)
		core.scale = Vector3.ONE * (.65 + .96 * t)
		heat.albedo_color.a = .8 * (1.0 - t) * (1.0 - t)
		core.visible = t < 1.0
	if before < BURST and age >= BURST and age < emitter.lifetime:
		emitter.restart()
	if age >= HAZE and (blast or category in ["concrete", "rubble"]):
		# A short lift and slow outward curl. Keep the bottom above the plane.
		var t := minf((age - HAZE) / (END - HAZE), 1.0)
		var size := 2.7 if blast else (1.2 if category == "rubble" else .85)
		var lift := .045 + .17 * sin(t * PI)
		mist.albedo_color.a = .32 * minf(1, t * 8) * (1 - t) * (1 - t)
		for i in wisps.size():
			var wisp := wisps[i]
			wisp.visible = t < 1.0
			var offset := Vector3((i - 1) * (.06 + t * .36), lift, .09 if i == 1 else -.05)
			wisp.global_position = surface + plane * offset * size
			wisp.scale = Vector3.ONE * size * (.23 + .86 * t + .04 * i)
	return stamp and before < STAMP and age >= STAMP and age < END
