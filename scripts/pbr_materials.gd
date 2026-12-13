extends RefCounted
## Shared texture sets. Moving models use local coordinates so the grain stays
## glued to the mesh. Static scenery shares one continuous world-space projection.
const VIEWMODEL_LAYER := 2

static var _maps := {}
static var _materials := {}


static func surface(kind: String, tint: Color, metal: float, rough: float) -> StandardMaterial3D:
	var key := [kind, tint, metal, rough]
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	_materials[key] = mat
	mat.albedo_color = tint
	mat.metallic = metal
	mat.roughness = rough
	if DisplayServer.get_name() == "headless":
		return mat

	var moving := kind in ["gunmetal", "polymer", "fabric", "glove"]
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = not moving
	mat.uv1_triplanar_sharpness = 6.0
	mat.uv1_scale = Vector3.ONE * (5.0 if moving else 0.22)
	if kind == "gunmetal":
		mat.uv1_scale.y *= 6.0
	if not _maps.has(kind):
		_maps[kind] = _make_maps(kind)
	var maps: Dictionary = _maps[kind]
	mat.albedo_texture = maps.color
	mat.normal_enabled = true
	mat.normal_texture = maps.normal
	mat.roughness_texture = maps.grime
	mat.ao_enabled = true
	mat.ao_texture = maps.grime
	mat.ao_light_affect = 0.12
	return mat


static func _noise(seed_value: int, frequency: float, cellular := false) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 4
	if cellular:
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 14.0
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	return texture


static func _make_maps(kind: String) -> Dictionary:
	var concrete := kind == "concrete"
	var floor_surface := kind == "floor"
	var color := _noise(711, 0.019 if concrete else 0.055, concrete)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.52, 1.0])
	ramp.colors = PackedColorArray([Color("474342"), Color("969697"), Color("cecdca"), Color.WHITE])
	if concrete:
		ramp.offsets = PackedFloat32Array([0.0, 0.018, 0.16, 1.0])
	elif kind == "rust":
		ramp.colors = PackedColorArray([Color("612917"), Color("bb673c"), Color("a09b90"), Color.WHITE])
	color.color_ramp = ramp
	var grime := _noise(927, 0.024)
	var wetness := Gradient.new()
	wetness.colors = PackedColorArray([Color("484848") if floor_surface else Color("909090"), Color.WHITE])
	grime.color_ramp = wetness
	var maps := {"color": color, "grime": grime}
	if kind in ["grate", "rust", "fabric", "glove"]:
		maps.normal = _pattern_normal(kind)
	else:
		var normal := _noise(812, 0.24)
		normal.as_normal_map = true
		normal.bump_strength = 0.72 if concrete or floor_surface else 0.32
		maps.normal = normal
	return maps


## Periodic height fields for grating, corrugation and woven cloth.
static func _pattern_normal(kind: String) -> Texture2D:
	var height := Image.create(128, 128, false, Image.FORMAT_L8)
	for y in 128:
		for x in 128:
			var h := 0.5 + 0.45 * cos(x * TAU / 8.0)
			if kind == "grate":
				h = 1.0 if x % 8 < 2 or y % 16 < 2 else 0.0
			elif kind != "rust":
				h = 0.5 + 0.28 * sin(x * PI / 2) * cos(y * PI / 2)
			height.set_pixel(x, y, Color(h, h, h))
	height.bump_map_to_normal_map(1.6)
	height.generate_mipmaps()
	return ImageTexture.create_from_image(height)


static func grade(env: Environment, quality: String) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 5.0
	env.ambient_light_energy *= 0.72
	if RenderingServer.get_current_rendering_method() == "forward_plus" and quality != "low":
		env.ssao_enabled = true
		env.ssao_radius = 0.85
		env.ssao_intensity = 1.65
