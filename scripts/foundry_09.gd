extends Node3D
## Foundry 09 (Cybernetics Assembly Plant) — v0.1.4A arena map for BioMech War.
##
## A ~56m x 56m enclosed/semi-open machine factory at night:
## - Cold blue moonlight falling through roof skylights into volumetric haze
## - Two long steel catwalks (Y = 4.0) reached by four gently sloped ramps (~24 degrees)
## - A central elevated RPG pedestal joined to both catwalks by narrow bridges
## - Glowing crimson/amber molten assembly vats, conveyor belts carrying chassis parts,
##   steam vents and pulsing amber/crimson warning beacons
##
## Gameplay contract (identical to scripts/sector7_ruins.gd):
## - MatchManager.start_match() is called BEFORE bots and players spawn
## - Deterministic node names: "Pickup_0".."Pickup_5", "Bot_0".."Bot_4", "Player_<peer_id>"
## - Bots spawn in solo, or in multiplayer only when GameConfig.include_bots_in_mp is true
## - get_player_spawn_points() returns 10 safe ground-level respawn spots
##
## All geometry is built in code (like Sector 7) so the .tscn stays tiny and easy to read.

const Kit = preload("res://scripts/foundry/kit.gd")
const Mill = preload("res://scripts/foundry/mill.gd")
const Casting = preload("res://scripts/foundry/casting.gd")
const Galleries = preload("res://scripts/foundry/galleries.gd")
const Machinery = preload("res://scripts/foundry/machinery.gd")
const PBR = preload("res://scripts/pbr_materials.gd")

const ArenaSessionScript := preload("res://scripts/arena_session.gd")
const PickupScript := preload("res://scripts/pickup.gd")

var _session: ArenaSessionScript = null

## Half of the arena size (the floor runs from -28 to +28 on X and Z).
const HALF_SIZE: float = 28.0
const WALL_HEIGHT: float = 12.0
## Height of the catwalk / pedestal walking surface.
const CATWALK_Y: float = 4.0
## Slope used for every ramp. 24 degrees is gentle enough for CharacterBody3D
## (default floor_max_angle is 45 degrees) and never snags.
const RAMP_ANGLE_DEG: float = 24.0
## Anything that somehow falls below this height is teleported back to a spawn point.
const FALL_RESCUE_Y: float = -10.0

var _floor_mat: Material
var _wall_mat: Material
var _steel_mat: Material
var _grate_mat: Material
var _beacons: Array = []
var _time := 0.0
var _mill: Kit
var _casting: Casting
var benchmark_only := false
var _quality := ArenaSessionScript.DEFAULT_ATMOSPHERE_QUALITY


## Safe, ground-level player spawn spots (10 distinct points clear of vats, presses,
## crates, ramps and bot routes so full 8-player matches never overlap initial spawns).
var _player_spawn_points: Array[Vector3] = [
	Vector3(0, 0.5, 24),     # north loading bay (solo spawn)
	Vector3(0, 0.5, -24),    # south loading bay
	Vector3(-24, 0.5, 24),   # north-west corner
	Vector3(24, 0.5, -24),   # south-east corner
	Vector3(24, 0.5, 24),    # north-east corner
	Vector3(-24, 0.5, -24),  # south-west corner
	Vector3(-25, 0.5, 7),    # west aisle north of molten vat
	Vector3(25, 0.5, -7),    # east aisle south of molten vat
	Vector3(-10, 0.5, 24),   # north loading bay west
	Vector3(10, 0.5, -24),   # south loading bay east
]


func _ready() -> void:
	# A benchmark builds the same scenery in a separate world without a match.
	if not benchmark_only:
		_session = ArenaSessionScript.attach(self, _player_spawn_points)
		_quality = _session.get_atmosphere_quality()
	# A dedicated server builds exactly the same shapes without the dressing.
	if DisplayServer.get_name() != "headless" and not OS.has_feature("dedicated_server"):
		_mill = Mill.new()
		_floor_mat = _mill.surface(Kit.FLOOR)
		_wall_mat = _mill.surface(Kit.PLASTER)
		_steel_mat = PBR.surface("trim", Color("818988"), 0.51, 0.51)
		_grate_mat = PBR.surface("grate", Color("abb3b7"), 0.65, 0.48)
		_build_atmosphere()
	_build_shell()
	_build_catwalks_and_pedestal()
	_build_floor_cover()
	if _mill != null:
		_add_section(_mill, "Mill")
		_casting = Casting.new()
		_add_section(_casting, "Casting")
		if not benchmark_only:
			_refresh_shadows()
			GameConfig.graphics.visuals_changed.connect(_refresh_shadows)
		_add_section(Galleries.new(), "Galleries")
		_add_section(Machinery.new(), "Machinery")
		_build_beacons()
		preload("res://scripts/realism/arena_details.gd").install(self, "foundry_09")
	if not benchmark_only:
		_session.start_session(_get_pickup_defs(), _get_bot_spawns())


func _refresh_shadows() -> void:
	set_bath_shadows(GameConfig.graphics.bath_shadows)


func set_bath_shadows(enabled: bool) -> void:
	_casting.set_bath_shadows(enabled)


## Public API for player.gd: safe respawn positions around Foundry 09.
func get_player_spawn_points() -> Array[Vector3]:
	return ArenaSessionScript.copy_spawn_points(_player_spawn_points)


# =========================================================================
#  PER-FRAME ANIMATION (visual only — never affects gameplay state)
# =========================================================================

func _process(delta: float) -> void:
	_time += delta

	# Warning beacons "breathe" slowly.
	for entry in _beacons:
		var light: OmniLight3D = entry[0]
		var mat: StandardMaterial3D = entry[1]
		var pulse: float = 0.5 + 0.5 * sin(_time * 2.6 + float(entry[2]))
		light.light_energy = lerpf(float(entry[3]), float(entry[4]), pulse)
		mat.emission_energy_multiplier = lerpf(0.8, 5.5, pulse)


func _add_section(section: Kit, title: String) -> void:
	section.name = title
	section.quality = _quality
	add_child(section)
	section.build()


## Safety net: if a player or bot ever ends up below the floor, put it back on a spawn point.
## Only the authoritative peer moves a body, so multiplayer stays consistent.
func _physics_process(_delta: float) -> void:
	if _session != null:
		_session.rescue_fallen_bodies(FALL_RESCUE_Y)


# =========================================================================
#  MATERIALS & ATMOSPHERE
# =========================================================================

func _build_atmosphere() -> void:
	var quality := _quality
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.055, 0.11)        # night sky visible through skylights
	sky_mat.sky_horizon_color = Color(0.08, 0.13, 0.22)
	sky_mat.ground_bottom_color = Color(0.025, 0.035, 0.06)
	sky_mat.ground_horizon_color = Color(0.06, 0.095, 0.16)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.26, 0.36, 0.54)
	env.ambient_light_energy = 1.04 if quality == "low" else 0.96

	env.fog_enabled = true
	env.fog_light_color = Color(0.19, 0.257, 0.33)
	env.fog_density = 0.004
	env.volumetric_fog_enabled = quality != "low"
	env.volumetric_fog_density = 0.009 if quality == "high" else 0.006
	env.volumetric_fog_albedo = Color(0.74, 0.82, 0.91)
	env.glow_enabled = quality != "low"
	env.glow_intensity = 0.68
	env.glow_bloom = 0.055
	env.glow_hdr_threshold = 1.15
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	PBR.grade(world_env, quality)
	add_child(world_env)

	# Steep cold moonlight: the roof blocks most of it, so it only pours in through the skylights.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.78, 1.0)
	moon.light_energy = 6.2
	moon.light_volumetric_fog_energy = 1.9
	moon.directional_shadow_max_distance = 72.0
	moon.shadow_bias = 0.032
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-49, 63, 0)
	add_child(moon)

	# Opposite shadowless rim/fill light for crisp factory floor & catwalk silhouette separation.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.66, 0.92)
	rim.light_energy = 0.54
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-35, -162, 0)
	add_child(rim)



func _build_shell() -> void:
	var size: float = HALF_SIZE * 2.0
	# Factory floor (top surface at Y = 0).
	_add_block(Vector3(0, -0.5, 0), Vector3(size, 1, size), _floor_mat, "concrete")

	# Perimeter walls.
	_add_block(Vector3(0, WALL_HEIGHT * 0.5, -HALF_SIZE), Vector3(size, WALL_HEIGHT, 1.5), _wall_mat)
	_add_block(Vector3(0, WALL_HEIGHT * 0.5, HALF_SIZE), Vector3(size, WALL_HEIGHT, 1.5), _wall_mat)
	_add_block(Vector3(-HALF_SIZE, WALL_HEIGHT * 0.5, 0), Vector3(1.5, WALL_HEIGHT, size), _wall_mat)
	_add_block(Vector3(HALF_SIZE, WALL_HEIGHT * 0.5, 0), Vector3(1.5, WALL_HEIGHT, size), _wall_mat)

	# Roof slabs with three 3m skylight gaps (at Z = -14, 0, +14).
	var roof_y: float = WALL_HEIGHT + 0.25
	var slabs := [
		[-21.75, 12.5],
		[-7.0, 11.0],
		[7.0, 11.0],
		[21.75, 12.5],
	]
	for s in slabs:
		_add_block(Vector3(0, roof_y, float(s[0])), Vector3(size, 0.5, float(s[1])), _wall_mat)



func _build_catwalks_and_pedestal() -> void:
	var deck_center_y: float = CATWALK_Y - 0.2
	for side in [-1.0, 1.0]:
		var z: float = 14.0 * side
		# Long catwalk deck: X -16..16, 3.5m wide.
		_add_block(Vector3(0, deck_center_y, z), Vector3(32, 0.4, 3.5), _grate_mat)
		# Support pillars under the deck.
		for x in [-14.0, -5.0, 5.0, 14.0]:
			_add_block(Vector3(x, (CATWALK_Y - 0.4) * 0.5, z), Vector3(0.6, CATWALK_Y - 0.4, 0.6), _steel_mat)
		# Outer safety railing (wall side) along the whole catwalk.
		_add_block(Vector3(0, CATWALK_Y + 0.55, z + 1.7 * side), Vector3(32, 1.1, 0.12), _steel_mat)
		# Inner railing with a gap at X = 0 where the bridge to the pedestal joins.
		_add_block(Vector3(-8.75, CATWALK_Y + 0.55, z - 1.7 * side), Vector3(14.5, 1.1, 0.12), _steel_mat)
		_add_block(Vector3(8.75, CATWALK_Y + 0.55, z - 1.7 * side), Vector3(14.5, 1.1, 0.12), _steel_mat)

		# Ramps at BOTH ends of each catwalk (4 ramps total), rising toward the deck.
		var run: float = CATWALK_Y / tan(deg_to_rad(RAMP_ANGLE_DEG))   # ~9m horizontal run
		_add_ramp(Vector3(-16.0 - run, 0, z), Vector3(-16.0, CATWALK_Y, z), 3.5, 1.0)
		_add_ramp(Vector3(16.0 + run, 0, z), Vector3(16.0, CATWALK_Y, z), 3.5, 1.0)

		# Narrow bridge from the catwalk to the central pedestal (Z 4..12.25).
		var bridge_z: float = 8.125 * side
		_add_block(Vector3(0, deck_center_y, bridge_z), Vector3(3.0, 0.4, 8.25), _grate_mat)
		_add_block(Vector3(-1.56, CATWALK_Y + 0.55, bridge_z), Vector3(0.12, 1.1, 8.25), _steel_mat)
		_add_block(Vector3(1.56, CATWALK_Y + 0.55, bridge_z), Vector3(0.12, 1.1, 8.25), _steel_mat)

	# Central elevated pedestal (8m x 8m) — open on the east & west sides so players can drop down.
	_add_block(Vector3(0, deck_center_y, 0), Vector3(8, 0.4, 8), _grate_mat)
	for x in [-3.5, 3.5]:
		for z in [-3.5, 3.5]:
			_add_block(Vector3(x, (CATWALK_Y - 0.4) * 0.5, z), Vector3(0.7, CATWALK_Y - 0.4, 0.7), _steel_mat)


func _build_floor_cover() -> void:
	for x in [-21.0, 21.0]:
		_add_cylinder(Vector3(x, 0.8, 0), 2.4, 1.6, _steel_mat)
	for x in [-10.0, 10.0]:
		_add_block(Vector3(x, 0.5, 0), Vector3(1.6, 1.0, 12.0), _steel_mat)
	# Hydraulic assembly presses in the four outer quadrants (big hard cover).
	for p in [Vector3(-16, 0, -21), Vector3(16, 0, -21), Vector3(-16, 0, 21), Vector3(16, 0, 21)]:
		var base: Vector3 = p
		_add_block(base + Vector3(0, 1.5, 0), Vector3(4.0, 3.0, 4.0), _steel_mat)

	# Parts crates near the loading bays.
	for p in [Vector3(-5, 0, 21.5), Vector3(5, 0, 21.5), Vector3(-5, 0, -21.5), Vector3(5, 0, -21.5)]:
		var c: Vector3 = p
		_add_block(c + Vector3(0, 0.75, 0), Vector3(1.5, 1.5, 1.5), _steel_mat)
		_add_prop_block(c + Vector3(0.1, 1.85, 0.05), Vector3(1.0, 0.7, 1.0), Vector3(0, 17, 0), _steel_mat)


func _build_beacons() -> void:
	# Amber beacons on the catwalk pillar tops.
	var amber := Color(1.0, 0.6, 0.12)
	var spots := [
		Vector3(-14, CATWALK_Y - 0.6, 14.4), Vector3(14, CATWALK_Y - 0.6, 14.4),
		Vector3(-14, CATWALK_Y - 0.6, -14.4), Vector3(14, CATWALK_Y - 0.6, -14.4),
	]
	for i in spots.size():
		_add_beacon(spots[i], amber, float(i) * 1.3, 0.3, 2.2)
	# Crimson danger beacons on the walls beside the molten vats.
	var crimson := Color(1.0, 0.165, 0.12)   # #FF2A1F
	_add_beacon(Vector3(-27.0, 3.2, -3.0), crimson, 0.0, 0.4, 3.0)
	_add_beacon(Vector3(-27.0, 3.2, 3.0), crimson, 1.6, 0.4, 3.0)
	_add_beacon(Vector3(27.0, 3.2, -3.0), crimson, 0.8, 0.4, 3.0)
	_add_beacon(Vector3(27.0, 3.2, 3.0), crimson, 2.4, 0.4, 3.0)


func _add_beacon(pos: Vector3, color: Color, phase: float, min_energy: float, max_energy: float) -> void:
	var housing := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.25, 0.35)
	housing.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.6)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	housing.material_override = mat
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	housing.position = pos
	add_child(housing)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = max_energy
	light.omni_range = 7.0
	light.position = pos + Vector3(0, -0.3, 0)
	add_child(light)
	_beacons.append([light, mat, phase, min_energy, max_energy])


func _add_block(pos: Vector3, size: Vector3, mat: Material, sound := "metal") -> void:
	_add_prop_block(pos, size, Vector3.ZERO, mat, sound)


## Solid rotated box prop.
func _add_prop_block(pos: Vector3, size: Vector3, rot_deg: Vector3, mat: Material, sound := "metal") -> void:
	var body := StaticBody3D.new()
	body.set_meta("audio_surface", sound)
	body.position = pos
	body.rotation_degrees = rot_deg
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	body.add_child(col)

	if mat == null:
		add_child(body)
		return
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.layers = Kit.MILL_LAYER
	body.add_child(mesh)
	add_child(body)


func _add_cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.set_meta("audio_surface", "metal")
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	if mat == null:
		add_child(body)
		return
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	mesh.mesh = cyl
	mesh.material_override = mat
	mesh.layers = Kit.MILL_LAYER
	body.add_child(mesh)
	add_child(body)


func _add_ramp(bottom: Vector3, top: Vector3, width: float, rail_height: float) -> void:
	var rise: float = top.y - bottom.y
	var run: float = Vector2(top.x - bottom.x, top.z - bottom.z).length()
	var slope_deg: float = rad_to_deg(atan2(rise, run))
	if slope_deg < 20.0 or slope_deg > 27.0:
		push_warning("Foundry 09 ramp slope %.1f deg is outside the 22-26 deg comfort range" % slope_deg)

	var dir: Vector3 = (top - bottom).normalized()
	var start: Vector3 = bottom - dir * 0.6   # bury the low end under the floor
	var length: float = start.distance_to(top)
	var thickness: float = 0.5
	var ramp_basis: Basis = Basis.looking_at(dir, Vector3.UP)
	var surface_mid: Vector3 = (start + top) * 0.5

	var body := StaticBody3D.new()
	body.set_meta("audio_surface", "metal")
	body.transform = Transform3D(ramp_basis, surface_mid - ramp_basis.y * (thickness * 0.5))
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thickness, length)
	col.shape = shape
	body.add_child(col)
	if _mill != null:
		var mesh := MeshInstance3D.new()
		mesh.layers = Kit.MILL_LAYER
		var box_mesh := BoxMesh.new()
		box_mesh.size = shape.size
		mesh.mesh = box_mesh
		mesh.material_override = _grate_mat
		body.add_child(mesh)
	add_child(body)

	if rail_height <= 0.0:
		return
	for side in [-1.0, 1.0]:
		var rail := StaticBody3D.new()
		rail.set_meta("audio_surface", "metal")
		var offset: Vector3 = ramp_basis.x * (width * 0.5 + 0.08) * float(side) + ramp_basis.y * (rail_height * 0.5)
		rail.transform = Transform3D(ramp_basis, surface_mid + offset)
		var rail_col := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(0.12, rail_height, length)
		rail_col.shape = rail_shape
		rail.add_child(rail_col)
		if _mill != null:
			var rail_mesh := MeshInstance3D.new()
			rail_mesh.layers = Kit.MILL_LAYER
			var rail_box := BoxMesh.new()
			rail_box.size = rail_shape.size
			rail_mesh.mesh = rail_box
			rail_mesh.material_override = _steel_mat
			rail.add_child(rail_mesh)
		add_child(rail)


# =========================================================================
#  PICKUPS, BOTS & PLAYERS (deterministic names — same contract as Sector 7)
# =========================================================================

func _get_pickup_defs() -> Array:
	# Deterministic pickup names ("Pickup_0" .. "Pickup_5") so RPCs match across host & clients.
	return [
		# Contested RPG on the central elevated pedestal.
		[Vector3(0, CATWALK_Y + 0.5, 0), PickupScript.PickupType.RPG],
		# Bulletproof Vests beside the west & east molten vats.
		[Vector3(-21, 0.1, 5), PickupScript.PickupType.VEST],
		[Vector3(21, 0.1, -5), PickupScript.PickupType.VEST],
		# Ammo: both loading bays + directly under the pedestal.
		[Vector3(0, 0.1, 19), PickupScript.PickupType.AMMO],
		[Vector3(0, 0.1, -19), PickupScript.PickupType.AMMO],
		[Vector3(0, 0.1, 0), PickupScript.PickupType.AMMO],
	]


func _get_bot_spawns() -> Array:
	var cy: float = CATWALK_Y + 0.2
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Bots walk straight lines between waypoints, so every leg below was checked
	# against vats, conveyors, pillars, presses and ramps.
	return [
		# West vat floor loop (around the west molten vat and its vest).
		["T-800 FORGE", Vector3(-14, 0.1, -6), [
			Vector3(-14, 0, -6), Vector3(-14, 0, 6), Vector3(-25, 0, 6), Vector3(-25, 0, -6),
		]],
		# East vat floor loop (mirror of FORGE).
		["T-800 SMELTER", Vector3(14, 0.1, 6), [
			Vector3(14, 0, 6), Vector3(14, 0, -6), Vector3(25, 0, -6), Vector3(25, 0, 6),
		]],
		# North floor lane: ducks under the north catwalk between its pillars.
		["T-800 GANTRY", Vector3(-9.5, 0.1, 18), [
			Vector3(-9.5, 0, 18), Vector3(9.5, 0, 18), Vector3(9.5, 0, 9.5), Vector3(-9.5, 0, 9.5),
		]],
		# High ground: walks the south catwalk and crosses the bridge to guard the RPG.
		["T-800 CATWALK", Vector3(-12, cy + 0.4, -14), [
			Vector3(-14, cy, -14), Vector3(14, cy, -14), Vector3(0, cy, -14),
			Vector3(0, cy, -1.5), Vector3(0, cy, -14),
		]],
		# Core hunter: diamond loop under the pedestal between the conveyors.
		["T-800 CORE", Vector3(0, 0.1, -10), [
			Vector3(0, 0, -10), Vector3(-7.5, 0, 0), Vector3(0, 0, 10), Vector3(7.5, 0, 0),
		]],
	]
