extends Node3D
## Sector 7 Ruins (2029 Future-War Night) — First Arena Map for BioMech War.
## Builds a playable atmospheric blockout:
## - Cold blue night sky, volumetric fog, directional moonlight, sweeping searchlight
## - Scorched concrete courtyard & ruined cover walls
## - Elevated Broken Overpass with walkable ramps & central RPG spawn
## - Underground Bunker Tunnel with crimson emergency lights
## - Bulletproof Vest & Ammo crates
##
## Milestone 4A additions:
## - Burned-out machine wreckage piles with smouldering red embers
## - Concrete rubble chunks around the overpass/courtyard pillars
## - Pulsing crimson bunker warning lights
## - 5 smart T-800 bots with multi-point patrol routes (courtyard, overpass, tunnel)
## - get_player_spawn_points() for safe player respawns
## - Starts the match through the shared MatchManager autoload (if present)

const PBR = preload("res://scripts/pbr_materials.gd")

const ArenaSessionScript := preload("res://scripts/arena_session.gd")
const PickupScript := preload("res://scripts/pickup.gd")

var _session: ArenaSessionScript = null

var _searchlight: SpotLight3D
var _search_time: float = 0.0

var _concrete_mat: StandardMaterial3D
var _dark_metal_mat: StandardMaterial3D
var _asphalt_mat: StandardMaterial3D
var _scorched_metal_mat: StandardMaterial3D
var _rubble_mat: StandardMaterial3D
var _ember_mat: StandardMaterial3D

## Pulsing crimson warning lights: each entry is [OmniLight3D, StandardMaterial3D, phase].
var _warning_lights: Array = []
var _pulse_time: float = 0.0
## Flickering ember point-lights inside the wreckage piles: [OmniLight3D, base_energy, phase].
var _ember_lights: Array = []

## Safe, ground-level player spawn spots (10 distinct points clear of cover, props and
## bot patrol choke points so full 8-player matches never overlap initial spawns).
var _player_spawn_points: Array[Vector3] = [
	Vector3(0, 0.5, 22),     # north courtyard (classic solo spawn)
	Vector3(-17, 0.5, 25),   # north-west corner
	Vector3(17, 0.5, 25),    # north-east corner
	Vector3(-26, 0.5, -6),   # west lane beside the ramp
	Vector3(26, 0.5, -15),   # east lane south
	Vector3(-10, 0.5, -26),  # south-west wall
	Vector3(10, 0.5, -26),   # south-east wall
	Vector3(26, 0.5, 10),    # east lane north
	Vector3(-26, 0.5, -17),  # south-west flank
	Vector3(0, 0.5, -22),    # south courtyard centre
]


func _ready() -> void:
	_session = ArenaSessionScript.attach(self, _player_spawn_points)
	_init_materials()
	_build_atmosphere()
	_build_arena_geometry()
	_build_wreckage_props()
	_build_industrial_details()
	_build_warning_lights()
	_build_landmark_cues()
	_session.start_session(_get_pickup_defs(), _get_bot_spawns())


## Public API for player.gd: safe respawn positions around Sector 7 Ruins.
func get_player_spawn_points() -> Array[Vector3]:
	return ArenaSessionScript.copy_spawn_points(_player_spawn_points)


func _process(delta: float) -> void:
	if _searchlight:
		_search_time += delta
		_searchlight.rotation_degrees.y = sin(_search_time * 0.55) * 48.0

	# Pulse the bunker warning lights (slow ominous "breathing" glow).
	_pulse_time += delta
	for entry in _warning_lights:
		var light: OmniLight3D = entry[0]
		var mat: StandardMaterial3D = entry[1]
		var pulse := 0.5 + 0.5 * sin(_pulse_time * 3.2 + float(entry[2]))
		light.light_energy = lerpf(0.4, 3.4, pulse)
		mat.emission_energy_multiplier = lerpf(0.8, 6.0, pulse)

	# Embers flicker irregularly (two mixed sine waves look like fire).
	for entry in _ember_lights:
		var ember: OmniLight3D = entry[0]
		var t := _pulse_time * 7.0 + float(entry[2])
		ember.light_energy = float(entry[1]) * (0.75 + 0.18 * sin(t) + 0.07 * sin(t * 2.7))


func _init_materials() -> void:
	_asphalt_mat = PBR.surface("floor", Color("393c40"), 0.08, 0.94)
	_concrete_mat = PBR.surface("concrete", Color("57534c"), 0.0, 0.95)
	_dark_metal_mat = PBR.surface("trim", Color("535964"), 0.62, 0.54)
	_scorched_metal_mat = PBR.surface("rust", Color("78665b"), 0.55, 0.82)
	_rubble_mat = PBR.surface("concrete", Color("615c55"), 0.0, 0.97)

	_ember_mat = StandardMaterial3D.new()
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_mat.albedo_color = Color(1.0, 0.25, 0.05)
	_ember_mat.emission_enabled = true
	_ember_mat.emission = Color(1.0, 0.2, 0.04)
	_ember_mat.emission_energy_multiplier = 4.0


func _build_atmosphere() -> void:
	var quality: String = _session.get_atmosphere_quality()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.055, 0.115)
	sky_mat.sky_horizon_color = Color(0.14, 0.205, 0.32)
	sky_mat.ground_bottom_color = Color(0.025, 0.035, 0.06)
	sky_mat.ground_horizon_color = Color(0.065, 0.10, 0.175)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.39, 0.56)
	env.ambient_light_energy = 1.02 if quality == "low" else 0.94

	# Tuned fog + glow so dark character silhouettes read crisply against ruined concrete.
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.20, 0.32)
	if quality == "low":
		env.fog_density = 0.0048
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
	elif quality == "high":
		env.fog_density = 0.0082
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0048
		env.volumetric_fog_albedo = Color(0.55, 0.68, 0.88)
		env.glow_enabled = true
		env.glow_intensity = 0.52
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.15
	else:
		# Medium (default): crisp silhouette contrast without heavy volumetric scatter.
		env.fog_density = 0.0072
		env.volumetric_fog_enabled = false
		env.glow_enabled = true
		env.glow_intensity = 0.42
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.18

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	PBR.grade(world_env, quality)
	add_child(world_env)

	# Cold blue 2029 moonlight
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.78, 1.0)
	moon.light_energy = 2.35
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-42, 32, 0)
	add_child(moon)

	# Opposite shadowless rim/fill light so dark silhouettes separate cleanly from cover
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.50, 0.68, 0.94)
	rim.light_energy = 0.36
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-28, -148, 0)
	add_child(rim)

	# Sweeping Hunter-Killer overhead searchlight
	_searchlight = SpotLight3D.new()
	_searchlight.position = Vector3(0, 22, -16)
	_searchlight.rotation_degrees = Vector3(-55, 0, 0)
	_searchlight.light_color = Color(0.7, 0.88, 1.0)
	_searchlight.light_energy = 12.0
	_searchlight.spot_range = 55.0
	_searchlight.spot_angle = 22.0
	add_child(_searchlight)


func _build_arena_geometry() -> void:
	# Main 60x60 scorched ground floor
	_add_block(Vector3(0, -0.5, 0), Vector3(60, 1, 60), _asphalt_mat)

	# Perimeter blast walls
	_add_block(Vector3(0, 3.5, -30), Vector3(60, 7, 1.5), _concrete_mat)
	_add_block(Vector3(0, 3.5, 30), Vector3(60, 7, 1.5), _concrete_mat)
	_add_block(Vector3(-30, 3.5, 0), Vector3(1.5, 7, 60), _concrete_mat)
	_add_block(Vector3(30, 3.5, 0), Vector3(1.5, 7, 60), _concrete_mat)

	# Broken Highway Overpass bisecting the center (High Ground, Y = 4.0)
	_add_block(Vector3(0, 4.0, 0), Vector3(36, 0.8, 7.5), _concrete_mat)
	# Overpass support pillars
	for x in [-14, -5, 5, 14]:
		_add_block(Vector3(x, 2.0, -3.0), Vector3(1.4, 4.0, 1.4), _dark_metal_mat)
		_add_block(Vector3(x, 2.0, 3.0), Vector3(1.4, 4.0, 1.4), _dark_metal_mat)
	# Overpass low cover barriers
	_add_block(Vector3(-6, 5.0, 3.3), Vector3(6, 1.2, 0.5), _dark_metal_mat)
	_add_block(Vector3(6, 5.0, -3.3), Vector3(6, 1.2, 0.5), _dark_metal_mat)

	# Walkable concrete ramps up to the overpass (West & East ends)
	_add_ramp(Vector3(-21.5, 2.0, 0), Vector3(9.0, 0.6, 5.5), Vector3(0, 0, 26))
	_add_ramp(Vector3(21.5, 2.0, 0), Vector3(9.0, 0.6, 5.5), Vector3(0, 0, -26))

	# Bunker Tunnel walls under the overpass (close-quarters MP5/flashbang zone)
	_add_block(Vector3(-9, 1.8, 0), Vector3(0.8, 3.6, 7.5), _concrete_mat)
	_add_block(Vector3(9, 1.8, 0), Vector3(0.8, 3.6, 7.5), _concrete_mat)
	_add_red_light(Vector3(0, 3.2, 0), 3.2, 12.0)
	_add_red_light(Vector3(-12, 3.2, 0), 2.2, 9.0)
	_add_red_light(Vector3(12, 3.2, 0), 2.2, 9.0)

	# Scorched Courtyard ruined cover walls & pillars (North & South lanes)
	var covers := [
		[Vector3(-12, 1.4, 13), Vector3(5.5, 2.8, 1.0)],
		[Vector3(12, 1.4, 13), Vector3(5.5, 2.8, 1.0)],
		[Vector3(0, 1.2, 15), Vector3(4.0, 2.4, 1.2)],
		[Vector3(-12, 1.4, -13), Vector3(5.5, 2.8, 1.0)],
		[Vector3(12, 1.4, -13), Vector3(5.5, 2.8, 1.0)],
		[Vector3(0, 1.2, -15), Vector3(4.0, 2.4, 1.2)],
		[Vector3(-18, 2.0, -10), Vector3(2.2, 4.0, 2.2)],
		[Vector3(18, 2.0, 10), Vector3(2.2, 4.0, 2.2)],
	]
	for c in covers:
		# Reuse the two opposing wall footprints for salvaged container panels.
		var panel := _is_container(c[0].x, c[0].z)
		_add_block(c[0], c[1], _scorched_metal_mat if panel else _concrete_mat)


func _is_container(x: float, z: float) -> bool:
	return (x == 12 and z == 13) or (x == -12 and z == -13)


func _add_block(pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.set_meta("audio_surface", "concrete" if mat in [_asphalt_mat, _concrete_mat] else "metal")
	body.position = pos
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)


func _add_ramp(pos: Vector3, size: Vector3, rot_deg: Vector3) -> void:
	var body := StaticBody3D.new()
	body.set_meta("audio_surface", "metal")
	body.position = pos
	body.rotation_degrees = rot_deg
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = _dark_metal_mat
	body.add_child(mesh)
	add_child(body)


func _add_red_light(pos: Vector3, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(1.0, 0.14, 0.1)
	light.light_energy = energy
	light.omni_range = range_m
	add_child(light)


# =========================================================================
#  MILESTONE 4A: ATMOSPHERIC FUTURE-WAR PROPS
# =========================================================================

## Burned-out machine chassis piles in the corners + rubble around pillars.
## Everything is kept out of bot patrol routes and player spawn points.
func _build_wreckage_props() -> void:
	# Corner wreckage piles (position, yaw in degrees).
	_add_wreckage_pile(Vector3(-23.5, 0, -23.5), 18.0)
	_add_wreckage_pile(Vector3(23.5, 0, 22.5), -32.0)
	_add_wreckage_pile(Vector3(-25.0, 0, 13.5), 74.0)
	_add_wreckage_pile(Vector3(20.5, 0, -23.5), 140.0)

	# Concrete rubble chunks at the base of pillars (outside the walk lanes).
	var rubble := [
		[Vector3(-15.9, 0.25, -4.4), Vector3(0.9, 0.5, 0.7), 23.0],
		[Vector3(-15.4, 0.18, -5.3), Vector3(0.5, 0.36, 0.6), 61.0],
		[Vector3(15.9, 0.25, 4.5), Vector3(0.8, 0.5, 0.9), -18.0],
		[Vector3(16.2, 0.16, 5.4), Vector3(0.45, 0.32, 0.5), 40.0],
		[Vector3(-15.8, 0.22, 4.6), Vector3(0.7, 0.44, 0.6), 12.0],
		[Vector3(15.7, 0.2, -4.6), Vector3(0.6, 0.4, 0.7), -50.0],
		[Vector3(-19.6, 0.3, -11.6), Vector3(1.0, 0.6, 0.8), 35.0],
		[Vector3(-16.5, 0.2, -11.7), Vector3(0.6, 0.4, 0.5), -12.0],
		[Vector3(19.7, 0.3, 11.6), Vector3(0.9, 0.6, 0.9), -28.0],
		[Vector3(16.4, 0.18, 11.5), Vector3(0.5, 0.36, 0.55), 70.0],
	]
	for r in rubble:
		_add_prop_block(r[0], r[1], Vector3(randf_range(-8, 8), r[2], randf_range(-8, 8)), _rubble_mat)

		# Small chips sit partly buried around each solid chunk.
		for i in 3:
			var angle: float = r[2] + i * 2.1
			var chip := Vector3(cos(angle) * 0.57, 0.035, sin(angle) * 0.53)
			_add_visual_box(Vector3(r[0].x, 0, r[0].z) + chip, Vector3(0.18, 0.10, 0.13), _rubble_mat, angle)


## One wreckage pile: a crushed machine chassis, torn armour plates, a fallen
## track/limb strut, and a few glowing embers with a flickering red light.
func _add_wreckage_pile(center: Vector3, yaw_deg: float) -> void:
	var pile := Node3D.new()
	pile.position = center
	pile.rotation_degrees.y = yaw_deg
	add_child(pile)

	# Main crushed chassis hull (solid cover).
	_add_prop_block(Vector3(0, 0.55, 0), Vector3(2.6, 1.1, 1.6), Vector3(0, 0, 6), _scorched_metal_mat, pile)
	# Torn armour plates leaning against it.
	_add_prop_block(Vector3(1.5, 0.5, 0.6), Vector3(1.2, 0.1, 1.0), Vector3(0, 20, 58), _dark_metal_mat, pile)
	_add_prop_block(Vector3(-1.4, 0.35, -0.5), Vector3(1.0, 0.08, 1.3), Vector3(35, -15, -40), _scorched_metal_mat, pile)
	# Broken turret / sensor dome on top.
	_add_prop_block(Vector3(-0.3, 1.25, 0.1), Vector3(0.9, 0.35, 0.9), Vector3(0, 30, -12), _dark_metal_mat, pile)
	# Fallen strut sticking out of the pile (visual only, no collision).
	var strut := MeshInstance3D.new()
	var strut_mesh := CylinderMesh.new()
	strut_mesh.top_radius = 0.07
	strut_mesh.bottom_radius = 0.1
	strut_mesh.height = 2.2
	strut.mesh = strut_mesh
	strut.material_override = _dark_metal_mat
	strut.position = Vector3(0.6, 1.3, -0.4)
	strut.rotation_degrees = Vector3(25, 0, -50)
	pile.add_child(strut)

	# Faint glowing embers (visual only).
	var embers := [Vector3(0.9, 1.12, 0.3), Vector3(-0.8, 1.13, -0.4), Vector3(0.2, 1.14, 0.6),
		Vector3(1.6, 0.08, -0.9), Vector3(-1.7, 0.06, 0.8)]
	for e in embers:
		var ember := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = randf_range(0.04, 0.08)
		sphere.height = sphere.radius * 2.0
		ember.mesh = sphere
		ember.material_override = _ember_mat
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember.position = e
		pile.add_child(ember)

	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.28, 0.08)
	glow.light_energy = 1.1
	glow.omni_range = 4.0
	glow.position = Vector3(0, 1.4, 0)
	pile.add_child(glow)
	_ember_lights.append([glow, 1.1, randf() * TAU])


## Pulsing crimson bunker warning lights: housings on the tunnel walls and
## the tunnel mouths so players can read "danger: close-quarters zone".
func _build_warning_lights() -> void:
	var spots := [
		Vector3(-8.45, 3.0, -2.4),  # west tunnel wall, inner face
		Vector3(-8.45, 3.0, 2.4),
		Vector3(8.45, 3.0, -2.4),   # east tunnel wall, inner face
		Vector3(8.45, 3.0, 2.4),
		Vector3(0, 3.45, -3.9),     # south tunnel mouth (under the deck edge)
		Vector3(0, 3.45, 3.9),      # north tunnel mouth
	]
	for i in spots.size():
		_add_warning_light(spots[i], float(i) * 0.9)


func _add_warning_light(pos: Vector3, phase: float) -> void:
	var housing := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.22, 0.35)
	housing.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.03, 0.02)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.06, 0.04)
	mat.emission_energy_multiplier = 3.0
	housing.material_override = mat
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	housing.position = pos
	add_child(housing)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.08, 0.05)
	light.light_energy = 2.0
	light.omni_range = 7.0
	light.position = pos + Vector3(0, -0.3, 0)
	add_child(light)
	_warning_lights.append([light, mat, phase])


# =========================================================================
#  DESIGN #7A: VISUAL LANDMARK CUES (NO COLLISION CHANGES)
# =========================================================================

## Strengthens spawn orientation without altering collision geometry:
## - North Courtyard (ice-blue) vs. South Ruins (warm amber) perimeter beacons & stencils
## - Cyan ramp entry guide strips flanking the West & East ramps to the Broken Overpass
## - Overpass edge trim + RPG pad ring so high ground reads cleanly from the floor
## - Crimson threshold strips at the North & South Bunker Tunnel mouths
func _build_landmark_cues() -> void:
	var north_blue := Color(0.35, 0.78, 1.0)
	var south_amber := Color(1.0, 0.62, 0.18)
	var ramp_cyan := Color(0.45, 0.90, 1.0)
	var tunnel_red := Color(1.0, 0.18, 0.14)

	var north_mat := _make_landmark_emissive(north_blue, 2.0)
	var south_mat := _make_landmark_emissive(south_amber, 2.0)
	var ramp_mat := _make_landmark_emissive(ramp_cyan, 2.2)
	var tunnel_mat := _make_landmark_emissive(tunnel_red, 2.0)

	# North vs. South perimeter wall orientation stripes & zone callout stencils
	_add_visual_box(Vector3(0, 4.6, 29.18), Vector3(18.0, 0.16, 0.08), north_mat)
	_add_landmark_sign(Vector3(0, 5.4, 29.12), Vector3(0, 180, 0), "NORTH COURTYARD // SECTOR 07-N", north_blue)

	_add_visual_box(Vector3(0, 4.6, -29.18), Vector3(18.0, 0.16, 0.08), south_mat)
	_add_landmark_sign(Vector3(0, 5.4, -29.12), Vector3(0, 0, 0), "SOUTH RUINS // SECTOR 07-S", south_amber)

	# Overpass silhouette edge strips & central RPG landing pad ring
	_add_visual_box(Vector3(0, 4.42, 3.72), Vector3(35.0, 0.06, 0.08), ramp_mat)
	_add_visual_box(Vector3(0, 4.42, -3.72), Vector3(35.0, 0.06, 0.08), ramp_mat)
	var rpg_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.32
	rpg_ring.mesh = torus
	rpg_ring.material_override = south_mat
	rpg_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rpg_ring.position = Vector3(0, 4.43, 0)
	add_child(rpg_ring)

	# West & East overpass ramp entry floor strips + overhead signage
	for side: float in [-1.0, 1.0]:
		var rx: float = 25.6 * side
		_add_visual_box(Vector3(rx, 0.02, -2.5), Vector3(1.6, 0.03, 0.14), ramp_mat)
		_add_visual_box(Vector3(rx, 0.02, 2.5), Vector3(1.6, 0.03, 0.14), ramp_mat)
		var ramp_lbl: String = "EAST RAMP // OVERPASS" if side > 0.0 else "WEST RAMP // OVERPASS"
		var yaw: float = -90.0 if side > 0.0 else 90.0
		_add_landmark_sign(Vector3(29.12 * side, 4.5, 0.0), Vector3(0, yaw, 0), ramp_lbl, ramp_cyan)

	# Bunker Tunnel threshold strips (North & South tunnel mouths)
	_add_visual_box(Vector3(0, 0.02, 3.85), Vector3(16.0, 0.03, 0.16), tunnel_mat)
	_add_visual_box(Vector3(0, 0.02, -3.85), Vector3(16.0, 0.03, 0.16), tunnel_mat)


func _make_landmark_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _add_visual_box(pos: Vector3, size: Vector3, mat: Material, tilt := 0.0) -> void:
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = pos
	mesh.rotation.z = tilt
	add_child(mesh)


func _add_landmark_sign(pos: Vector3, rot_deg: Vector3, text: String, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation_degrees = rot_deg
	lbl.font_size = 56
	lbl.pixel_size = 0.012
	lbl.outline_size = 10
	lbl.modulate = color
	lbl.shaded = false
	lbl.double_sided = false
	add_child(lbl)


## Solid rotated box prop (StaticBody3D so bullets & players collide with it).
func _add_prop_block(pos: Vector3, size: Vector3, rot_deg: Vector3, mat: Material, parent: Node3D = null) -> void:
	var body := StaticBody3D.new()
	body.set_meta("audio_surface", "rubble" if mat == _rubble_mat else "metal")
	body.position = pos
	body.rotation_degrees = rot_deg
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	body.add_child(mesh)
	if parent != null:
		parent.add_child(body)
	else:
		add_child(body)


func _get_pickup_defs() -> Array:
	# Deterministic pickup names ("Pickup_0" .. "Pickup_5") so RPCs match across host & clients.
	return [
		# Contested RPG on top center of the Broken Overpass
		[Vector3(0, 4.5, 0), PickupScript.PickupType.RPG],
		# Bulletproof Vests in West & East courtyard flanks
		[Vector3(-16, 0.1, 14), PickupScript.PickupType.VEST],
		[Vector3(16, 0.1, -14), PickupScript.PickupType.VEST],
		# Ammo & Tactical resupply crates
		[Vector3(0, 0.1, 19), PickupScript.PickupType.AMMO],
		[Vector3(0, 0.1, -19), PickupScript.PickupType.AMMO],
		[Vector3(0, 0.1, 0), PickupScript.PickupType.AMMO],
	]


func _get_bot_spawns() -> Array:
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Routes are hand-checked to stay clear of cover walls, pillars and wreckage
	# (bots also skip a waypoint automatically if they get stuck).
	return [
		# South courtyard loop around the south cover walls.
		["T-800 ALPHA", Vector3(-8, 0.1, -18), [
			Vector3(-8, 0, -18), Vector3(8, 0, -18), Vector3(8, 0, -8), Vector3(-8, 0, -8),
		]],
		# East flank: under the overpass (east tunnel mouth) and along the east wall.
		["T-800 BRAVO", Vector3(12, 0.1, -8), [
			Vector3(12, 0, -8), Vector3(27, 0, -8), Vector3(27, 0, 8), Vector3(12, 0, 8),
		]],
		# North courtyard loop (near the player's side of the map).
		["T-800 CHARLIE", Vector3(-20, 0.1, 8), [
			Vector3(-20, 0, 8), Vector3(-5, 0, 8), Vector3(-5, 0, 20), Vector3(-20, 0, 20),
		]],
		# High ground: sweeps the Broken Overpass deck guarding the RPG.
		["T-800 OVERWATCH", Vector3(-14, 4.6, 0), [
			Vector3(-15, 4.4, 0), Vector3(0, 4.4, 1.5), Vector3(15, 4.4, 0), Vector3(0, 4.4, -1.5),
		]],
		# Bunker tunnel hunter: weaves through the tunnel between the north & south courtyards.
		["T-800 STALKER", Vector3(0, 0.1, -10), [
			Vector3(0, 0, -10), Vector3(0, 0, -5), Vector3(-6, 0, 0), Vector3(0, 0, 5),
			Vector3(0, 0, 10), Vector3(0, 0, 5), Vector3(6, 0, 0), Vector3(0, 0, -5),
		]],
	]


## Cosmetic details only. Keep the original cover and traversal bounds.
func _build_industrial_details() -> void:
	var paint := PBR.surface("trim", Color("db922e"), 0.12, 0.83)
	for side in [-1.0, 1.0]:
		# Steel skirting and recessed hazard placards on the courtyard barriers.
		for x in [-12, 0, 12]:
			var z: float = side * (15.0 if x == 0 else 13.0)
			var width := 4.0 if x == 0 else 5.5
			var depth := 1.2 if x == 0 else 1.0
			_add_visual_box(Vector3(x, 0.18, z), Vector3(width + 0.06, 0.36, depth + 0.08), _dark_metal_mat)
			var face: float = z + side * (depth * 0.5 + 0.02)
			_add_visual_box(Vector3(x, 1.88, face), Vector3(width, 0.36, 0.04), _scorched_metal_mat)
			for i in range(-4, 5):
				_add_visual_box(Vector3(x + i * 0.4, 1.88, face + side * 0.025), Vector3(0.19, 0.29, 0.012), paint, -0.45)
			for edge in [-1, 1]:
				_add_visual_box(Vector3(x + edge * (width * 0.5 - 0.16), 1.05, face), Vector3(0.11, 1.5, 0.06), _dark_metal_mat)
			if _is_container(x, z):
				# Top rail, locking bars and latches on the paired cargo doors.
				_add_visual_box(Vector3(x, 2.70, z), Vector3(width, 0.18, depth + 0.06), _dark_metal_mat)
				for offset in [-1.95, -0.32, 0.32, 1.95]:
					var lock := Vector3(x + offset, 1.48, face + side * 0.065)
					_add_visual_box(lock, Vector3(0.055, 2.30, 0.065), _dark_metal_mat)
					_add_visual_box(lock + Vector3(0.09, -0.6, 0), Vector3(0.26, 0.07, 0.10), paint)
				continue
			for rod in 3:
				_add_visual_box(Vector3(x + 1.0 + rod * 0.23, 2.4 if x == 0 else 2.8, z), Vector3(0.032, 0.55 + rod * 0.18, 0.032), _scorched_metal_mat, 0.3 - rod * 0.24)

		# Service conduits tucked below the overpass lip.
		for y in [3.25, 3.47]:
			var pipe := MeshInstance3D.new()
			var tube := CylinderMesh.new()
			tube.radial_segments = 10
			tube.top_radius = 0.09
			tube.bottom_radius = 0.09
			tube.height = 35.5
			pipe.mesh = tube
			pipe.material_override = _scorched_metal_mat
			pipe.rotation.z = PI / 2.0
			pipe.position = Vector3(0, y, side * 3.72)
			add_child(pipe)
		for x in range(-16, 17, 4):
			_add_visual_box(Vector3(x, 3.42, side * 3.72), Vector3(0.12, 0.56, 0.25), _dark_metal_mat)
		for lane in [-4, 4]:
			for dash in 5:
				_add_visual_box(Vector3(lane, 0.006, side * (8 + 4 * dash)), Vector3(0.11, 0.01, 2.4), paint)

		# Distant broken towers beyond the playable perimeter.
		for i in 9:
			var height := 9.0 + (i * 7) % 13
			var center := Vector3(i * 9 - 36, height * 0.5, side * (43 + (i % 3) * 6))
			_add_visual_box(center, Vector3(7, height, 8), _dark_metal_mat)
			_add_visual_box(center + Vector3(1, height * 0.5, 0), Vector3(3, 3, 5), _scorched_metal_mat)
