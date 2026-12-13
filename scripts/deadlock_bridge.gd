extends Node3D
## Deadlock Bridge (Collapsed Highway Span) — v0.1.4A arena map for BioMech War.
##
## A night-time 2029 ruined suspension highway bridge, ~76m long (Z) x 38m wide (X):
## - Cold blue moonlight and a sweeping searchlight mounted on the north tower
## - An 18m-wide highway deck (Y = 0) with long AR-15 sightlines down both lanes
## - A burnt-out military convoy mid-span (the RPG sits between the two trucks)
## - Two lower under-bridge flank catwalks (Y = -5) that run partly beneath the deck,
##   joined to the end plazas by four ~24 degree walkable ramps
## - Glowing red warning flares and smouldering wreck embers
##
## Top-down (+Z = north):
##
##        [ NORTH PLAZA  z 30..38  (spawns, tower) ]
##     ramp |                                 | ramp
##   +------+---+-----------------------+---+------+
##   | W CATWALK |    HIGHWAY DECK       | E CATWALK|   catwalks: Y = -5, z -19..19
##   | (x 6..15) |  convoy + RPG at 0,0  | (x 6..15)|   deck:     Y =  0, x -9..9
##   +------+---+-----------------------+---+------+
##     ramp |                                 | ramp
##        [ SOUTH PLAZA  z -38..-30 (spawns, tower) ]
##
## There is a river bed far below. Anything that falls in is put back on the
## nearest spawn point by _physics_process (authoritative peer only).
##
## Gameplay contract (identical to scripts/sector7_ruins.gd):
## - MatchManager.start_match() is called BEFORE bots and players spawn
## - Deterministic node names: "Pickup_0".."Pickup_5", "Bot_0".."Bot_4", "Player_<peer_id>"
## - Bots spawn in solo, or in multiplayer only when GameConfig.include_bots_in_mp is true
## - get_player_spawn_points() returns 10 safe respawn spots

const PlayerScene := preload("res://scenes/player.tscn")
const BotScene := preload("res://scenes/biomech_bot.tscn")
const PickupScript := preload("res://scripts/pickup.gd")
const WaveDirectorScript := preload("res://scripts/wave_director.gd")

const ARENA_HALF_WIDTH: float = 19.0   # X extent of the plazas (-19..19)
const ARENA_HALF_LENGTH: float = 38.0  # Z extent of the whole map (-38..38)
const DECK_HALF_WIDTH: float = 9.0     # highway deck runs X -9..9
const DECK_HALF_LENGTH: float = 30.0   # highway deck runs Z -30..30, plazas beyond
const CATWALK_Y: float = -5.0
const CATWALK_INNER_X: float = 6.0     # catwalks run X 6..15 (and mirrored)
const CATWALK_OUTER_X: float = 15.0
const CATWALK_HALF_LENGTH: float = 19.0
const RAMP_CENTER_X: float = 12.5      # ramps occupy X 10..15 so they stay clear of the deck
const RAMP_WIDTH: float = 5.0
const RAMP_ANGLE_DEG: float = 24.0
const RIVER_Y: float = -16.0
const FALL_RESCUE_Y: float = -9.0

const CRIMSON := Color(1.0, 0.165, 0.12)   # #FF2A1F
const MOON_BLUE := Color(0.549, 0.722, 1.0) # #8CB8FF

var _searchlight: SpotLight3D
var _time: float = 0.0

# --- Materials ---
var _asphalt_mat: StandardMaterial3D
var _concrete_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _grate_mat: StandardMaterial3D
var _scorched_mat: StandardMaterial3D
var _river_mat: StandardMaterial3D
var _ember_mat: StandardMaterial3D
var _flare_mat: StandardMaterial3D
var _crack_mat: StandardMaterial3D

## Flickering lights (flares & embers): each entry is [OmniLight3D, base_energy, phase].
var _flicker_lights: Array = []

## Safe player spawn spots: 6 on the end plazas, 2 on the open highway deck flanks, and
## 2 on the under-bridge catwalks (10 distinct spots so 8-player matches never overlap).
var _player_spawn_points: Array[Vector3] = [
	Vector3(0, 0.5, 35),                  # north plaza centre (solo spawn)
	Vector3(0, 0.5, -35),                 # south plaza centre
	Vector3(-12, 0.5, 35),                # north plaza west
	Vector3(12, 0.5, -35),                # south plaza east
	Vector3(12, 0.5, 35),                 # north plaza east
	Vector3(-12, 0.5, -35),               # south plaza west
	Vector3(-6, 0.5, 24),                 # north highway deck, west lane
	Vector3(6, 0.5, -24),                 # south highway deck, east lane
	Vector3(-10.5, CATWALK_Y + 0.5, 0),   # west under-bridge catwalk centre
	Vector3(10.5, CATWALK_Y + 0.5, 0),    # east under-bridge catwalk centre
]


func _ready() -> void:
	_init_materials()
	_build_atmosphere()
	_build_deck_and_plazas()
	_build_catwalks_and_ramps()
	_build_bridge_structure()
	_build_convoy_and_cover()
	_build_flares()
	_build_landmark_cues()
	# Start the match before spawning bots/players so their register_combatant() calls persist on the scoreboard.
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("start_match"):
		mm.start_match()

	_spawn_pickups()
	_spawn_bots()
	_spawn_player()
	_connect_network_signals()


func _exit_tree() -> void:
	if multiplayer != null and multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("server_disconnected"):
		if nm.is_connected("server_disconnected", _on_server_disconnected):
			nm.disconnect("server_disconnected", _on_server_disconnected)


# =========================================================================
#  NETWORKING (mirrors sector7_ruins.gd)
# =========================================================================

func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _connect_network_signals() -> void:
	if not _is_multiplayer():
		return
	if multiplayer != null and not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("server_disconnected"):
		if not nm.is_connected("server_disconnected", _on_server_disconnected):
			nm.connect("server_disconnected", _on_server_disconnected)


func _on_peer_disconnected(id: int) -> void:
	var remote_player := get_node_or_null("Player_%d" % id)
	if remote_player != null:
		remote_player.queue_free()


func _on_server_disconnected() -> void:
	var mm := get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("stop_match"):
		mm.stop_match()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main.tscn")


## Public API for player.gd: safe respawn positions on Deadlock Bridge.
func get_player_spawn_points() -> Array[Vector3]:
	# Return a copy so callers can't accidentally edit the map's list.
	var points: Array[Vector3] = []
	points.assign(_player_spawn_points)
	return points


# =========================================================================
#  PER-FRAME ANIMATION (visual only) & FALL RESCUE
# =========================================================================

func _process(delta: float) -> void:
	_time += delta
	if _searchlight:
		# Slow sweep across the whole span.
		_searchlight.rotation_degrees.y = sin(_time * 0.45) * 38.0

	# Flares and embers sputter (two mixed sine waves look like fire).
	for entry in _flicker_lights:
		var light: OmniLight3D = entry[0]
		var t: float = _time * 8.0 + float(entry[2])
		light.light_energy = float(entry[1]) * (0.72 + 0.2 * sin(t) + 0.08 * sin(t * 3.1))


## Anyone who falls off the bridge into the river bed is returned to the nearest spawn.
## Only the authoritative peer moves a body, so multiplayer stays consistent.
func _physics_process(_delta: float) -> void:
	for child in get_children():
		if not (child is CharacterBody3D):
			continue
		var body: CharacterBody3D = child
		if body.global_position.y > FALL_RESCUE_Y:
			continue
		if _is_multiplayer() and not body.is_multiplayer_authority():
			continue
		body.global_position = _nearest_spawn_point(body.global_position)
		body.velocity = Vector3.ZERO


func _nearest_spawn_point(from: Vector3) -> Vector3:
	var best: Vector3 = _player_spawn_points[0]
	var best_dist: float = INF
	for p in _player_spawn_points:
		var d: float = Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_dist:
			best_dist = d
			best = p
	return best


# =========================================================================
#  MATERIALS & ATMOSPHERE
# =========================================================================

func _init_materials() -> void:
	_asphalt_mat = _make_mat(Color(0.1, 0.11, 0.13), 0.0, 0.93)
	_concrete_mat = _make_mat(Color(0.21, 0.23, 0.26), 0.0, 0.88)
	_steel_mat = _make_mat(Color(0.18, 0.21, 0.25), 0.8, 0.35)     # #2E3540
	_grate_mat = _make_mat(Color(0.11, 0.13, 0.17), 0.85, 0.45)    # #1C222C
	_scorched_mat = _make_mat(Color(0.07, 0.065, 0.06), 0.65, 0.7)
	_river_mat = _make_mat(Color(0.02, 0.035, 0.06), 0.3, 0.15)
	_crack_mat = _make_mat(Color(0.03, 0.03, 0.035), 0.0, 1.0)
	_ember_mat = _make_emissive(Color(1.0, 0.22, 0.05), 4.0)
	_flare_mat = _make_emissive(CRIMSON, 6.0)


func _make_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Reads the atmospheric quality preset ("low", "medium", "high") from GameConfig,
## defaulting safely to "medium" if not configured.
func _get_atmosphere_quality() -> String:
	var cfg: Node = get_node_or_null("/root/GameConfig")
	if cfg != null:
		if cfg.has_method("get_atmosphere_quality"):
			var raw_q: Variant = cfg.call("get_atmosphere_quality")
			if raw_q is String and String(raw_q).strip_edges() != "":
				return _normalize_atmosphere_quality(String(raw_q))
		for prop_name: String in ["atmosphere_quality", "atmospheric_quality", "graphics_quality"]:
			var raw_val: Variant = cfg.get(prop_name)
			if raw_val is String and String(raw_val).strip_edges() != "":
				return _normalize_atmosphere_quality(String(raw_val))
	return "medium"


func _normalize_atmosphere_quality(value: String) -> String:
	var q: String = value.strip_edges().to_lower()
	if q == "low" or q == "medium" or q == "high":
		return q
	return "medium"


func _build_atmosphere() -> void:
	var quality: String = _get_atmosphere_quality()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.055, 0.115)       # night sky with readable horizon lift
	sky_mat.sky_horizon_color = Color(0.095, 0.15, 0.25)
	sky_mat.ground_bottom_color = Color(0.02, 0.03, 0.055)
	sky_mat.ground_horizon_color = Color(0.065, 0.10, 0.175)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.39, 0.56)
	env.ambient_light_energy = 1.02 if quality == "low" else 0.94

	# Long-span visibility: crisp fog & controlled bloom so distant deck silhouettes read cleanly.
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.20, 0.32)
	if quality == "low":
		env.fog_density = 0.0040
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
	elif quality == "high":
		env.fog_density = 0.0070
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0042
		env.volumetric_fog_albedo = Color(0.55, 0.68, 0.88)
		env.glow_enabled = true
		env.glow_intensity = 0.54
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.15
	else:
		# Medium (default): clear long-range bridge sightlines without bloom washout.
		env.fog_density = 0.0062
		env.volumetric_fog_enabled = false
		env.glow_enabled = true
		env.glow_intensity = 0.44
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.18

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Cold blue 2029 moonlight raking across the span.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.78, 1.0)
	moon.light_energy = 1.62
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-36, 28, 0)
	add_child(moon)

	# Opposite shadowless rim/fill light so under-bridge catwalks and convoy cover stay readable.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.50, 0.68, 0.94)
	rim.light_energy = 0.60
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-26, -152, 0)
	add_child(rim)

	# Hunter-Killer searchlight on the north tower crossbeam, sweeping south along the deck.
	_searchlight = SpotLight3D.new()
	_searchlight.position = Vector3(0, 23.0, 33.5)
	_searchlight.rotation_degrees = Vector3(-32, 0, 0)
	_searchlight.light_color = Color(0.7, 0.88, 1.0)
	_searchlight.light_energy = 14.0
	_searchlight.spot_range = 75.0
	_searchlight.spot_angle = 16.0
	add_child(_searchlight)


# =========================================================================
#  HIGHWAY DECK, END PLAZAS & RIVER BED
# =========================================================================

func _build_deck_and_plazas() -> void:
	# Main highway deck (top at Y = 0).
	_add_block(Vector3(0, -0.5, 0), Vector3(DECK_HALF_WIDTH * 2.0, 1.0, DECK_HALF_LENGTH * 2.0), _asphalt_mat)
	# Faded lane markings (visual only).
	for x in [-3.0, 3.0]:
		for i in range(-6, 7):
			_add_visual_box(Vector3(x, 0.01, float(i) * 4.6), Vector3(0.15, 0.02, 2.0), _concrete_mat)
	# Cracks across the collapsed mid-span (visual only).
	_add_visual_box(Vector3(-4.0, 0.012, -7.0), Vector3(6.0, 0.02, 0.25), _crack_mat, Vector3(0, 18, 0))
	_add_visual_box(Vector3(4.5, 0.012, 7.5), Vector3(7.0, 0.02, 0.3), _crack_mat, Vector3(0, -24, 0))

	# Low concrete jersey barriers along both deck edges (1m: you can vault them and drop
	# onto the catwalks below — the river rescue covers any miss).
	for side in [-1.0, 1.0]:
		var bx: float = (DECK_HALF_WIDTH - 0.25) * side
		_add_block(Vector3(bx, 0.5, 0), Vector3(0.5, 1.0, DECK_HALF_LENGTH * 2.0), _concrete_mat)

	# End plazas (bridge abutments) spanning the full arena width.
	var plaza_depth: float = ARENA_HALF_LENGTH - DECK_HALF_LENGTH   # 8m
	var plaza_center_z: float = DECK_HALF_LENGTH + plaza_depth * 0.5
	for side in [-1.0, 1.0]:
		var pz: float = plaza_center_z * side
		_add_block(Vector3(0, -0.5, pz), Vector3(ARENA_HALF_WIDTH * 2.0, 1.0, plaza_depth), _asphalt_mat)
		# Far blast wall and side walls.
		_add_block(Vector3(0, 2.0, (ARENA_HALF_LENGTH + 0.5) * side), Vector3(ARENA_HALF_WIDTH * 2.0 + 2.0, 4.0, 1.0), _concrete_mat)
		_add_block(Vector3(-ARENA_HALF_WIDTH - 0.5, 2.0, pz), Vector3(1.0, 4.0, plaza_depth), _concrete_mat)
		_add_block(Vector3(ARENA_HALF_WIDTH + 0.5, 2.0, pz), Vector3(1.0, 4.0, plaza_depth), _concrete_mat)
		# Plaza edge railings over the void (gaps left where the ramps arrive at X 10..15).
		var edge_z: float = (DECK_HALF_LENGTH + 0.15) * side
		for rx in [-17.1, 17.1]:
			_add_block(Vector3(rx, 0.5, edge_z), Vector3(3.8, 1.0, 0.3), _concrete_mat)
		for rx in [-9.45, 9.45]:
			_add_block(Vector3(rx, 0.5, edge_z), Vector3(0.9, 1.0, 0.3), _concrete_mat)

	# River bed far below (collision so nothing falls forever) + dark water sheen.
	_add_block(Vector3(0, RIVER_Y - 0.5, 0), Vector3(160, 1.0, 160), _river_mat)


# =========================================================================
#  UNDER-BRIDGE CATWALKS & RAMPS
# =========================================================================

func _build_catwalks_and_ramps() -> void:
	var width: float = CATWALK_OUTER_X - CATWALK_INNER_X
	var center_x: float = (CATWALK_OUTER_X + CATWALK_INNER_X) * 0.5
	var length: float = CATWALK_HALF_LENGTH * 2.0
	var run: float = (0.0 - CATWALK_Y) / tan(deg_to_rad(RAMP_ANGLE_DEG))   # ~11.2m
	for side in [-1.0, 1.0]:
		var cx: float = center_x * side
		# Steel grate deck (top at Y = -5). Its inner 3m runs under the highway deck.
		_add_block(Vector3(cx, CATWALK_Y - 0.2, 0), Vector3(width, 0.4, length), _grate_mat)
		# Safety railings: outer edge, inner edge (over the gap), and the short ends beside the ramps.
		_add_block(Vector3((CATWALK_OUTER_X - 0.15) * side, CATWALK_Y + 0.6, 0), Vector3(0.3, 1.2, length), _steel_mat)
		_add_block(Vector3((CATWALK_INNER_X + 0.15) * side, CATWALK_Y + 0.6, 0), Vector3(0.3, 1.2, length), _steel_mat)
		var end_rail_x: float = ((RAMP_CENTER_X - RAMP_WIDTH * 0.5) + CATWALK_INNER_X) * 0.5 * side
		var end_rail_w: float = (RAMP_CENTER_X - RAMP_WIDTH * 0.5) - CATWALK_INNER_X
		for end_side in [-1.0, 1.0]:
			_add_block(Vector3(end_rail_x, CATWALK_Y + 0.6, (CATWALK_HALF_LENGTH - 0.15) * end_side),
				Vector3(end_rail_w, 1.2, 0.3), _steel_mat)

		# Two ramps per catwalk, climbing from the catwalk ends up to the plazas.
		var rx: float = RAMP_CENTER_X * side
		for end_side in [-1.0, 1.0]:
			var top := Vector3(rx, 0.0, DECK_HALF_LENGTH * end_side)
			var bottom := Vector3(rx, CATWALK_Y, (DECK_HALF_LENGTH - run) * end_side)
			_add_ramp(bottom, top, RAMP_WIDTH, 1.2)

		# Support columns from the catwalk down to the river bed (visual only).
		for z in [-15.0, -5.0, 5.0, 15.0]:
			var col_h: float = CATWALK_Y - RIVER_Y
			_add_visual_box(Vector3((CATWALK_OUTER_X - 0.6) * side, RIVER_Y + col_h * 0.5 - 0.4, z),
				Vector3(0.5, col_h, 0.5), _steel_mat)


# =========================================================================
#  BRIDGE STRUCTURE: piers, girders, towers, cables, dead lamp posts
# =========================================================================

func _build_bridge_structure() -> void:
	# Concrete piers between the catwalks (solid, from river bed to deck underside).
	var pier_h: float = -1.0 - RIVER_Y
	for z in [-20.0, 0.0, 20.0]:
		_add_block(Vector3(0, RIVER_Y + pier_h * 0.5, z), Vector3(8.0, pier_h, 3.0), _concrete_mat)

	# Steel girders under the deck (visual only, above head height on the catwalks).
	for x in [-6.0, -2.0, 2.0, 6.0]:
		_add_visual_box(Vector3(x, -1.6, 0), Vector3(0.6, 1.2, DECK_HALF_LENGTH * 2.0), _steel_mat)

	# Suspension towers on the plazas, crossbeams and hanging cables.
	for zs in [-1.0, 1.0]:
		var tz: float = 33.5 * zs
		for xs in [-1.0, 1.0]:
			_add_block(Vector3(17.0 * xs, 13.0, tz), Vector3(2.5, 26.0, 2.5), _concrete_mat)
			var tower_top := Vector3(17.0 * xs, 24.0, tz)
			for cz in [26.0, 20.0, 14.0, 8.0]:
				_add_visual_beam(tower_top, Vector3(8.9 * xs, 1.0, cz * zs), 0.06, _steel_mat)
		_add_visual_box(Vector3(0, 24.5, tz), Vector3(36.0, 1.2, 1.6), _concrete_mat)
		# Snapped cable dangling over the collapsed section (visual only).
		_add_visual_beam(Vector3(-17.0, 24.0, tz), Vector3(-11.0, 6.0, 4.0 * zs), 0.05, _steel_mat)

	# Dead highway lamp posts along the barriers (visual only).
	for side in [-1.0, 1.0]:
		for z in [-24.0, -12.0, 12.0, 24.0]:
			var lx: float = (DECK_HALF_WIDTH - 0.25) * side
			_add_visual_box(Vector3(lx, 3.5, z), Vector3(0.18, 6.0, 0.18), _steel_mat)
			_add_visual_box(Vector3(lx - 0.8 * side, 6.4, z), Vector3(1.8, 0.15, 0.35), _steel_mat)


# =========================================================================
#  CONVOY WRECKAGE & DECK COVER
# =========================================================================

func _build_convoy_and_cover() -> void:
	# Two burnt-out military trucks side by side at mid-span; the RPG sits between them.
	_add_truck_wreck(Vector3(-3.5, 0, 0), 0.0)
	_add_truck_wreck(Vector3(3.5, 0, 0), 180.0)

	# Burnt cars staggered along the deck centre (lanes at X = +-6.5 stay open for sightlines).
	_add_car_wreck(Vector3(-2.5, 0, 13), 8.0)
	_add_car_wreck(Vector3(2.5, 0, -13), 188.0)
	# Burnt cars shielding the plaza spawns.
	_add_car_wreck(Vector3(0, 0, 31.5), 90.0)
	_add_car_wreck(Vector3(0, 0, -31.5), -90.0)

	# Collapsed deck slabs heaved up by the blast (low tilted cover).
	_add_prop_block(Vector3(-2.0, 0.55, -9.0), Vector3(4.5, 0.5, 3.0), Vector3(14, 0, 6), _concrete_mat)
	_add_prop_block(Vector3(2.0, 0.55, 9.0), Vector3(4.5, 0.5, 3.0), Vector3(-14, 0, -6), _concrete_mat)

	# Jersey barriers across the deck centre and on the plazas.
	for z in [-20.0, 20.0]:
		_add_block(Vector3(0, 0.5, z), Vector3(4.0, 1.0, 0.6), _concrete_mat)
	for p in [Vector3(-6, 0, 31.5), Vector3(6, 0, 31.5), Vector3(-6, 0, -31.5), Vector3(6, 0, -31.5)]:
		var bp: Vector3 = p
		_add_block(bp + Vector3(0, 0.5, 0), Vector3(3.0, 1.0, 0.6), _concrete_mat)


## Burnt military truck: chassis, cab, bent cargo ribs, wheels, embers and a glow.
func _add_truck_wreck(center: Vector3, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.position = center
	root.rotation_degrees.y = yaw_deg
	add_child(root)

	# Solid chassis bed (2.6m wide, 7m long) and cab at the front.
	_add_prop_block(Vector3(0, 0.75, 0), Vector3(2.6, 1.5, 7.0), Vector3.ZERO, _scorched_mat, root)
	_add_prop_block(Vector3(0, 2.1, 2.3), Vector3(2.4, 1.2, 2.2), Vector3(0, 0, 4), _scorched_mat, root)
	# Bent cargo-frame ribs (visual only).
	for z in [-3.0, -1.6, -0.2]:
		_add_visual_box(Vector3(-1.2, 2.1, z), Vector3(0.1, 1.2, 0.1), _steel_mat, Vector3(0, 0, 12), root)
		_add_visual_box(Vector3(1.2, 2.1, z), Vector3(0.1, 1.2, 0.1), _steel_mat, Vector3(0, 0, -9), root)
	_add_visual_box(Vector3(0, 2.7, -1.6), Vector3(2.4, 0.08, 0.1), _steel_mat, Vector3(0, 0, 7), root)
	# Wheels (visual only).
	for z in [-2.5, 0.0, 2.5]:
		for x in [-1.35, 1.35]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.5
			cyl.bottom_radius = 0.5
			cyl.height = 0.35
			wheel.mesh = cyl
			wheel.material_override = _scorched_mat
			wheel.rotation_degrees = Vector3(0, 0, 90)
			wheel.position = Vector3(x, 0.5, z)
			root.add_child(wheel)
	# Smouldering embers + flickering glow.
	for e in [Vector3(0.6, 1.52, -1.0), Vector3(-0.7, 1.53, 0.8), Vector3(0.2, 2.72, 2.4)]:
		var ember := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.07
		sphere.height = 0.14
		ember.mesh = sphere
		ember.material_override = _ember_mat
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember.position = e
		root.add_child(ember)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.28, 0.08)
	glow.light_energy = 1.3
	glow.omni_range = 5.0
	glow.position = Vector3(0, 2.0, 0)
	root.add_child(glow)
	_flicker_lights.append([glow, 1.3, center.x])


## Burnt civilian car: low body + cabin (about 1.6m tall — crouch cover).
func _add_car_wreck(center: Vector3, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.position = center
	root.rotation_degrees.y = yaw_deg
	add_child(root)
	_add_prop_block(Vector3(0, 0.55, 0), Vector3(2.0, 0.9, 4.4), Vector3.ZERO, _scorched_mat, root)
	_add_prop_block(Vector3(0, 1.3, -0.3), Vector3(1.7, 0.6, 2.2), Vector3(0, 0, -3), _scorched_mat, root)


# =========================================================================
#  RED WARNING FLARES
# =========================================================================

func _build_flares() -> void:
	var spots := [
		Vector3(-7.6, 0.0, -22), Vector3(7.6, 0.0, 22),
		Vector3(-5.2, 0.0, 4.5), Vector3(5.2, 0.0, -4.5),
		Vector3(-11.0, CATWALK_Y, 9), Vector3(11.0, CATWALK_Y, -9),
		Vector3(-9.0, 0.0, 36), Vector3(9.0, 0.0, -36),
	]
	for i in spots.size():
		_add_flare(spots[i] as Vector3, float(i) * 1.7)


func _add_flare(base: Vector3, phase: float) -> void:
	var stick := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.04
	cyl.height = 0.3
	stick.mesh = cyl
	stick.material_override = _flare_mat
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stick.position = base + Vector3(0, 0.08, 0)
	stick.rotation_degrees = Vector3(0, 0, 80)
	add_child(stick)

	var light := OmniLight3D.new()
	light.light_color = CRIMSON
	light.light_energy = 2.4
	light.omni_range = 6.5
	light.position = base + Vector3(0, 0.5, 0)
	add_child(light)
	_flicker_lights.append([light, 2.4, phase])


# =========================================================================
#  DESIGN #7A: VISUAL LANDMARK CUES (NO COLLISION CHANGES)
# =========================================================================

## Instant bridge orientation from any spawn:
## - North Tower & Plaza: ice-blue beacon strips on tower crossbeam + abutment stencil
## - South Tower & Plaza: warm amber beacon strips on tower crossbeam + abutment stencil
## - Under-bridge ramp entries: cyan threshold bars flanking all 4 catwalk ramp mouths
## - Mid-span convoy RPG pocket: amber floor guide bar between the two burnt trucks
func _build_landmark_cues() -> void:
	var north_blue := Color(0.35, 0.78, 1.0)
	var south_amber := Color(1.0, 0.62, 0.18)
	var ramp_cyan := Color(0.45, 0.90, 1.0)

	var north_mat := _make_emissive(north_blue, 2.2)
	var south_mat := _make_emissive(south_amber, 2.2)
	var ramp_mat := _make_emissive(ramp_cyan, 2.0)

	# Tower crossbeam orientation beacons (visible from the entire highway span)
	_add_visual_box(Vector3(0, 23.8, 32.65), Vector3(26.0, 0.35, 0.12), north_mat)
	_add_visual_box(Vector3(0, 23.8, -32.65), Vector3(26.0, 0.35, 0.12), south_mat)

	# North & South Plaza abutment signage
	_add_visual_box(Vector3(0, 3.2, ARENA_HALF_LENGTH - 0.04), Vector3(16.0, 0.14, 0.06), north_mat)
	_add_landmark_sign(Vector3(0, 2.4, ARENA_HALF_LENGTH - 0.08), Vector3(0, 180, 0), "NORTH PLAZA // TOWER A", north_blue)

	_add_visual_box(Vector3(0, 3.2, -ARENA_HALF_LENGTH + 0.04), Vector3(16.0, 0.14, 0.06), south_mat)
	_add_landmark_sign(Vector3(0, 2.4, -ARENA_HALF_LENGTH + 0.08), Vector3(0, 0, 0), "SOUTH PLAZA // TOWER B", south_amber)

	# Catwalk ramp entry guide strips at all 4 plaza ramp mouths
	for zs: float in [-1.0, 1.0]:
		for xs: float in [-1.0, 1.0]:
			var rx: float = RAMP_CENTER_X * xs
			var rz: float = (DECK_HALF_LENGTH + 0.45) * zs
			_add_visual_box(Vector3(rx, 0.02, rz), Vector3(RAMP_WIDTH - 0.4, 0.03, 0.18), ramp_mat)

	# Mid-span RPG pocket marker between the two burnt trucks
	_add_visual_box(Vector3(0, 0.02, 1.5), Vector3(2.2, 0.025, 0.22), south_mat)
	_add_visual_box(Vector3(0, 0.02, -1.5), Vector3(2.2, 0.025, 0.22), ramp_mat)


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


# =========================================================================
#  GEOMETRY HELPERS
# =========================================================================

func _add_block(pos: Vector3, size: Vector3, mat: Material) -> void:
	_add_prop_block(pos, size, Vector3.ZERO, mat)


## Solid (optionally rotated) box: StaticBody3D so bullets & players collide with it.
func _add_prop_block(pos: Vector3, size: Vector3, rot_deg: Vector3, mat: Material, parent: Node3D = null) -> void:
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
	mesh.material_override = mat
	body.add_child(mesh)
	if parent != null:
		parent.add_child(body)
	else:
		add_child(body)


## Decorative box with no collision.
func _add_visual_box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, parent: Node3D = null) -> void:
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.position = pos
	mesh.rotation_degrees = rot_deg
	if parent != null:
		parent.add_child(mesh)
	else:
		add_child(mesh)


## Thin decorative cylinder stretched between two points (cables, snapped stays).
func _add_visual_beam(from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var dir: Vector3 = to - from
	var length: float = dir.length()
	if length < 0.01:
		return
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	mesh.mesh = cyl
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cylinders stand along local Y: aim -Z at the target, then tip Y onto that axis.
	var beam_basis: Basis = Basis.looking_at(dir / length, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	mesh.transform = Transform3D(beam_basis, (from + to) * 0.5)
	add_child(mesh)


## Walkable ramp whose TOP surface runs exactly from `bottom` to `top`.
## The low end is buried slightly into the floor below so there is no lip to snag on.
## rail_height > 0 adds solid side railings parallel to the slope.
func _add_ramp(bottom: Vector3, top: Vector3, width: float, rail_height: float) -> void:
	var rise: float = top.y - bottom.y
	var run: float = Vector2(top.x - bottom.x, top.z - bottom.z).length()
	var slope_deg: float = rad_to_deg(atan2(rise, run))
	if slope_deg < 20.0 or slope_deg > 27.0:
		push_warning("Deadlock Bridge ramp slope %.1f deg is outside the 22-26 deg comfort range" % slope_deg)

	var dir: Vector3 = (top - bottom).normalized()
	var start: Vector3 = bottom - dir * 0.6   # bury the low end under the catwalk surface
	var length: float = start.distance_to(top)
	var thickness: float = 0.5
	var ramp_basis: Basis = Basis.looking_at(dir, Vector3.UP)
	var surface_mid: Vector3 = (start + top) * 0.5

	var body := StaticBody3D.new()
	body.transform = Transform3D(ramp_basis, surface_mid - ramp_basis.y * (thickness * 0.5))
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thickness, length)
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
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
		var offset: Vector3 = ramp_basis.x * (width * 0.5 + 0.08) * float(side) + ramp_basis.y * (rail_height * 0.5)
		rail.transform = Transform3D(ramp_basis, surface_mid + offset)
		var rail_col := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(0.12, rail_height, length)
		rail_col.shape = rail_shape
		rail.add_child(rail_col)
		var rail_mesh := MeshInstance3D.new()
		var rail_box := BoxMesh.new()
		rail_box.size = rail_shape.size
		rail_mesh.mesh = rail_box
		rail_mesh.material_override = _steel_mat
		rail.add_child(rail_mesh)
		add_child(rail)


# =========================================================================
#  PICKUPS, BOTS & PLAYERS (deterministic names — same contract as Sector 7)
# =========================================================================

func _spawn_pickups() -> void:
	# Deterministic pickup names ("Pickup_0" .. "Pickup_5") so RPCs match across host & clients.
	var vest_y: float = CATWALK_Y + 0.1
	var pickup_defs: Array = [
		# Contested RPG in the pocket between the two burnt convoy trucks.
		[Vector3(0, 0.1, 1.5), PickupScript.PickupType.RPG],
		# Bulletproof Vests on the under-bridge flank catwalks (beneath the deck edge).
		[Vector3(-8, vest_y, 0), PickupScript.PickupType.VEST],
		[Vector3(8, vest_y, 0), PickupScript.PickupType.VEST],
		# Ammo: convoy pocket + one on each open deck lane.
		[Vector3(0, 0.1, -1.5), PickupScript.PickupType.AMMO],
		[Vector3(-6.5, 0.1, 14), PickupScript.PickupType.AMMO],
		[Vector3(6.5, 0.1, -14), PickupScript.PickupType.AMMO],
	]
	for idx in range(pickup_defs.size()):
		var entry: Array = pickup_defs[idx]
		_add_pickup(entry[0] as Vector3, int(entry[1]), idx)


func _add_pickup(pos: Vector3, p_type: int, idx: int) -> void:
	var p := Area3D.new()
	p.name = "Pickup_%d" % idx
	p.set_script(PickupScript)
	p.pickup_type = p_type
	p.position = pos
	p.add_to_group("pickup")
	add_child(p)


func _spawn_bots() -> void:
	var cw: float = CATWALK_Y
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Every straight leg was checked against the convoy, cars, slabs, barriers and railings.
	var bot_spawns := [
		# West deck lane: long AR-15 sightline sweeps end to end.
		["T-800 SPAN", Vector3(-6.5, 0.1, -20), [
			Vector3(-6.5, 0, -26), Vector3(-6.5, 0, 26),
		]],
		# Convoy guard: threads the truck pocket and checks both flanks.
		["T-800 CONVOY", Vector3(0, 0.1, -6), [
			Vector3(0, 0, -6), Vector3(0, 0, 6), Vector3(5.6, 0, 6), Vector3(0, 0, 6),
			Vector3(0, 0, -6), Vector3(-5.6, 0, -6),
		]],
		# East deck lane toward the towers (mirror of SPAN).
		["T-800 TOWER", Vector3(6.5, 0.1, 20), [
			Vector3(6.5, 0, 26), Vector3(6.5, 0, -26),
		]],
		# West under-bridge catwalk patrol (past the west vest).
		["T-800 UNDERPASS", Vector3(-10.5, cw + 0.1, -12), [
			Vector3(-10.5, cw, -17), Vector3(-10.5, cw, 17),
		]],
		# East catwalk sniper: climbs the north-east ramp to overwatch the plaza and deck.
		["T-800 SNIPER", Vector3(12.5, cw + 0.1, -10), [
			Vector3(12.5, cw, -14), Vector3(12.5, 0, 29),
		]],
	]

	# Co-op Wave Survival: skip static bots and launch the 10-wave WaveDirector.
	if _is_coop():
		var bot_spawn_points: Array[Vector3] = []
		var patrol_routes: Array = []
		for raw_info in bot_spawns:
			var info_arr: Array = raw_info as Array
			bot_spawn_points.append(info_arr[1] as Vector3)
			patrol_routes.append(info_arr[2])
		var director: Node = WaveDirectorScript.new()
		director.name = "WaveDirector"
		add_child(director)
		director.call("setup", bot_spawn_points, patrol_routes, self)
		return

	# In multiplayer, only spawn Biomech AI bots if include_bots_in_mp is enabled.
	if _is_multiplayer():
		var raw_include: Variant = GameConfig.get("include_bots_in_mp")
		var include_bots: bool = bool(raw_include) if raw_include != null else false
		if not include_bots:
			return
	var is_tdm: bool = _is_tdm()
	var tdm_assignments: Array[Dictionary] = []
	if is_tdm:
		tdm_assignments = _build_tdm_bot_assignments(bot_spawns.size())
	for idx in range(bot_spawns.size()):
		var info: Array = bot_spawns[idx]
		var bot := BotScene.instantiate()
		# Deterministic node name & host authority so RPCs match across host and clients.
		bot.name = "Bot_%d" % idx
		bot.set_multiplayer_authority(1)
		if is_tdm and idx < tdm_assignments.size():
			var assign_entry: Dictionary = tdm_assignments[idx]
			bot.team_id = String(assign_entry.get("team", "biomech"))
			bot.bot_name = String(assign_entry.get("name", String(info[0])))
		else:
			bot.team_id = ""
			bot.bot_name = String(info[0])
		bot.position = info[1] as Vector3
		var waypoints: Array[Vector3] = []
		waypoints.assign(info[2])
		bot.patrol_waypoints = waypoints
		add_child(bot)
		_register_combatant_safe(bot.bot_name, bot.team_id)


func _is_tdm() -> bool:
	return GameConfig.has_method("is_tdm") and bool(GameConfig.call("is_tdm"))


func _is_coop() -> bool:
	return GameConfig.has_method("is_coop") and bool(GameConfig.call("is_coop"))


func _get_local_player_team() -> String:
	var raw_team: Variant = GameConfig.get("player_team")
	if raw_team is String and String(raw_team) != "":
		return String(raw_team)
	return "resistance"


func _register_combatant_safe(combatant_name: String, team_id: String) -> void:
	var mm: Node = get_node_or_null("/root/MatchManager")
	if mm != null and mm.has_method("register_combatant"):
		if mm.has_method("get_team_score"):
			mm.call("register_combatant", combatant_name, team_id)
		else:
			mm.call("register_combatant", combatant_name)


func _build_tdm_bot_assignments(total_bots: int) -> Array[Dictionary]:
	var res_humans: int = 0
	var bio_humans: int = 0
	var prefer_enemy_team: String = "biomech"
	if _is_multiplayer():
		var nm: Node = get_node_or_null("/root/NetworkManager")
		if nm != null:
			var players_dict: Dictionary = nm.players
			var peer_ids: Array[int] = []
			for raw_id in players_dict.keys():
				peer_ids.append(int(raw_id))
			peer_ids.sort()
			for i: int in range(peer_ids.size()):
				var pid: int = peer_ids[i]
				var p_team: String = "resistance" if i % 2 == 0 else "biomech"
				if nm.has_method("get_player_team"):
					var raw_t: Variant = nm.call("get_player_team", pid)
					if raw_t is String and String(raw_t) != "":
						p_team = String(raw_t)
				if p_team == "biomech":
					bio_humans += 1
				else:
					res_humans += 1
	else:
		var local_team: String = _get_local_player_team()
		if local_team == "biomech":
			bio_humans = 1
			prefer_enemy_team = "resistance"
		else:
			res_humans = 1
			prefer_enemy_team = "biomech"

	var res_names: Array[String] = ["RES-01", "RES-02", "RES-03", "RES-04", "RES-05"]
	var bio_names: Array[String] = ["T-800 ALPHA", "T-800 BRAVO", "T-800 CHARLIE", "T-800 DELTA", "T-800 ECHO"]
	var res_total: int = res_humans
	var bio_total: int = bio_humans
	var res_idx: int = 0
	var bio_idx: int = 0
	var assignments: Array[Dictionary] = []

	for _i: int in range(total_bots):
		var chosen_team: String
		if res_total < bio_total:
			chosen_team = "resistance"
		elif bio_total < res_total:
			chosen_team = "biomech"
		else:
			chosen_team = prefer_enemy_team

		var chosen_name: String
		if chosen_team == "resistance":
			chosen_name = res_names[res_idx % res_names.size()]
			res_idx += 1
			res_total += 1
		else:
			chosen_name = bio_names[bio_idx % bio_names.size()]
			bio_idx += 1
			bio_total += 1
		assignments.append({"team": chosen_team, "name": chosen_name})

	return assignments


func _spawn_player() -> void:
	var is_tdm: bool = _is_tdm()
	var is_coop: bool = _is_coop()
	if not _is_multiplayer():
		# Solo mode: one local player on the north plaza.
		var player := PlayerScene.instantiate()
		player.team_id = "resistance" if is_coop else (_get_local_player_team() if is_tdm else "")
		player.position = _player_spawn_points[0]
		add_child(player)
		_register_combatant_safe("YOU", player.team_id)
		return

	# Multiplayer mode: deterministically spawn one PlayerScene per connected peer.
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return

	var players_dict: Dictionary = nm.players
	var peer_ids: Array[int] = []
	for raw_id in players_dict.keys():
		peer_ids.append(int(raw_id))
	peer_ids.sort()

	for idx in range(peer_ids.size()):
		var pid: int = peer_ids[idx]
		var info: Dictionary = players_dict[pid] if players_dict.has(pid) else {}
		var player := PlayerScene.instantiate()
		player.name = "Player_%d" % pid
		player.peer_id = pid
		if nm.has_method("get_player_display_name"):
			player.display_name = String(nm.get_player_display_name(pid))
		else:
			player.display_name = String(info.get("name", "Player %d" % pid))
		player.remote_gender = String(info.get("gender", "Man"))
		player.remote_skin = String(info.get("skin", "Human Resistance"))
		if is_coop:
			player.team_id = "resistance"
		elif is_tdm:
			var p_team: String = "resistance" if idx % 2 == 0 else "biomech"
			if nm.has_method("get_player_team"):
				var raw_t: Variant = nm.call("get_player_team", pid)
				if raw_t is String and String(raw_t) != "":
					p_team = String(raw_t)
			player.team_id = p_team
		else:
			player.team_id = ""
		player.set_multiplayer_authority(pid)
		player.position = _player_spawn_points[idx % _player_spawn_points.size()]
		add_child(player)

		_register_combatant_safe(player.display_name, player.team_id)
