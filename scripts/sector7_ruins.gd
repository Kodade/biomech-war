extends Node3D
## Sector 7 Ruins (2029 Future-War Night) — First Arena Map for BioMech War.
## Builds a playable atmospheric blockout:
## - Cold blue night sky, volumetric fog, directional moonlight, sweeping searchlight
## - Scorched concrete courtyard & ruined cover walls
## - Elevated Broken Overpass with walkable ramps & central RPG spawn
## - Underground Bunker Tunnel with crimson emergency lights
## - Bulletproof Vest & Ammo crates + 4 patrolling Biomech bots

const PlayerScene := preload("res://scenes/player.tscn")
const BotScene := preload("res://scenes/biomech_bot.tscn")
const PickupScript := preload("res://scripts/pickup.gd")

var _searchlight: SpotLight3D
var _search_time: float = 0.0

var _concrete_mat: StandardMaterial3D
var _dark_metal_mat: StandardMaterial3D
var _asphalt_mat: StandardMaterial3D


func _ready() -> void:
	_init_materials()
	_build_atmosphere()
	_build_arena_geometry()
	_spawn_pickups()
	_spawn_bots()
	_spawn_player()


func _process(delta: float) -> void:
	if _searchlight:
		_search_time += delta
		_searchlight.rotation_degrees.y = sin(_search_time * 0.55) * 48.0


func _init_materials() -> void:
	_asphalt_mat = StandardMaterial3D.new()
	_asphalt_mat.albedo_color = Color(0.11, 0.12, 0.14)
	_asphalt_mat.roughness = 0.92

	_concrete_mat = StandardMaterial3D.new()
	_concrete_mat.albedo_color = Color(0.24, 0.26, 0.29)
	_concrete_mat.roughness = 0.85

	_dark_metal_mat = StandardMaterial3D.new()
	_dark_metal_mat.albedo_color = Color(0.16, 0.19, 0.23)
	_dark_metal_mat.metallic = 0.78
	_dark_metal_mat.roughness = 0.35


func _build_atmosphere() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.04, 0.09)
	sky_mat.sky_horizon_color = Color(0.07, 0.11, 0.19)
	sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.05)
	sky_mat.ground_horizon_color = Color(0.05, 0.08, 0.14)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.22, 0.38)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.15, 0.25)
	env.fog_density = 0.014
	env.glow_enabled = true
	env.glow_intensity = 0.6

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Cold blue 2029 moonlight
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.72, 1.0)
	moon.light_energy = 1.15
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-42, 32, 0)
	add_child(moon)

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
		_add_block(c[0], c[1], _concrete_mat)


func _add_block(pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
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


func _spawn_pickups() -> void:
	# Contested RPG on top center of the Broken Overpass
	_add_pickup(Vector3(0, 4.5, 0), PickupScript.PickupType.RPG)
	# Bulletproof Vests in West & East courtyard flanks
	_add_pickup(Vector3(-16, 0.1, 14), PickupScript.PickupType.VEST)
	_add_pickup(Vector3(16, 0.1, -14), PickupScript.PickupType.VEST)
	# Ammo & Tactical resupply crates
	_add_pickup(Vector3(0, 0.1, 19), PickupScript.PickupType.AMMO)
	_add_pickup(Vector3(0, 0.1, -19), PickupScript.PickupType.AMMO)
	_add_pickup(Vector3(0, 0.1, 0), PickupScript.PickupType.AMMO)


func _add_pickup(pos: Vector3, p_type: int) -> void:
	var p := Area3D.new()
	p.set_script(PickupScript)
	p.pickup_type = p_type
	p.position = pos
	add_child(p)


func _spawn_bots() -> void:
	var bot_spawns := [
		["T-800 ALPHA", Vector3(-8, 0.1, -18), Vector3(16, 0, 0)],
		["T-800 BRAVO", Vector3(14, 0.1, -8), Vector3(0, 0, 14)],
		["T-800 CHARLIE", Vector3(-14, 0.1, 8), Vector3(0, 0, -14)],
		["T-800 OVERWATCH", Vector3(-8, 4.5, 0), Vector3(16, 0, 0)],
	]
	for info in bot_spawns:
		var bot := BotScene.instantiate()
		bot.bot_name = info[0]
		bot.position = info[1]
		bot.patrol_offset = info[2]
		add_child(bot)


func _spawn_player() -> void:
	var player := PlayerScene.instantiate()
	player.position = Vector3(0, 0.5, 22)
	add_child(player)
