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

const PlayerScene := preload("res://scenes/player.tscn")
const BotScene := preload("res://scenes/biomech_bot.tscn")
const PickupScript := preload("res://scripts/pickup.gd")
const WaveDirectorScript := preload("res://scripts/wave_director.gd")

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

# --- Materials (DESIGN.md Section 8 night palette: dark steel, cold blue, crimson, cyan) ---
var _floor_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _grate_mat: StandardMaterial3D
var _rust_mat: StandardMaterial3D
var _skylight_mat: StandardMaterial3D
var _molten_mat: StandardMaterial3D
var _amber_trim_mat: StandardMaterial3D
var _belt_mat: StandardMaterial3D
var _crate_mat: StandardMaterial3D

## Pulsing warning beacons: each entry is [OmniLight3D, StandardMaterial3D, phase, min_energy, max_energy].
var _beacons: Array = []
## Flickering molten vat lights: each entry is [OmniLight3D, base_energy, phase].
var _vat_lights: Array = []
## Chassis parts riding the conveyors (visual only): each entry is [MeshInstance3D, direction].
var _conveyor_parts: Array = []
var _time: float = 0.0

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
	_init_materials()
	_build_atmosphere()
	_build_shell()
	_build_catwalks_and_pedestal()
	_build_vats()
	_build_conveyors()
	_build_floor_cover()
	_build_overhead_gantries()
	_build_beacons()
	_build_steam_vents()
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


## Public API for player.gd: safe respawn positions around Foundry 09.
func get_player_spawn_points() -> Array[Vector3]:
	# Return a copy so callers can't accidentally edit the map's list.
	var points: Array[Vector3] = []
	points.assign(_player_spawn_points)
	return points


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

	# Molten metal light flickers like heat shimmer (two mixed sine waves).
	for entry in _vat_lights:
		var vat_light: OmniLight3D = entry[0]
		var t: float = _time * 5.0 + float(entry[2])
		vat_light.light_energy = float(entry[1]) * (0.82 + 0.12 * sin(t) + 0.06 * sin(t * 2.3))

	# Chassis parts slide along the conveyor belts and wrap around at the ends.
	for entry in _conveyor_parts:
		var part: MeshInstance3D = entry[0]
		var dir: float = float(entry[1])
		var z: float = part.position.z + dir * delta * 1.2
		if z > 5.4:
			z = -5.4
		elif z < -5.4:
			z = 5.4
		part.position.z = z


## Safety net: if a player or bot ever ends up below the floor, put it back on a spawn point.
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
	_floor_mat = _make_mat(Color(0.11, 0.13, 0.17), 0.3, 0.85)      # dark steel #1C222C
	_wall_mat = _make_mat(Color(0.16, 0.19, 0.23), 0.4, 0.7)        # factory wall panels
	_steel_mat = _make_mat(Color(0.18, 0.21, 0.25), 0.8, 0.35)      # #2E3540 steel
	_grate_mat = _make_mat(Color(0.14, 0.16, 0.2), 0.85, 0.45)      # catwalk grating
	_rust_mat = _make_mat(Color(0.12, 0.1, 0.09), 0.6, 0.75)        # scorched vat shells
	_crate_mat = _make_mat(Color(0.13, 0.15, 0.18), 0.5, 0.6)

	_skylight_mat = _make_emissive(Color(0.55, 0.72, 1.0), 1.4)     # #8CB8FF moonlit glass
	_molten_mat = _make_emissive(Color(1.0, 0.33, 0.08), 6.0)       # crimson/amber molten metal
	_amber_trim_mat = _make_emissive(Color(1.0, 0.62, 0.14), 3.0)   # pedestal & hazard trim
	_belt_mat = _make_emissive(Color(1.0, 0.45, 0.1), 1.2)          # conveyor guide lights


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

	# Regular fog works in every renderer; volumetric fog adds skylight shafts in Forward+
	# (silently ignored by Compatibility and disabled on Low quality).
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.19, 0.30)
	if quality == "low":
		env.fog_density = 0.0052
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
	elif quality == "high":
		env.fog_density = 0.0098
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0102
		env.volumetric_fog_albedo = Color(0.55, 0.68, 0.90)
		env.glow_enabled = true
		env.glow_intensity = 0.56
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.15
	else:
		# Medium (default): cleaner haze & bloom so dark silhouettes pop across catwalks and vats.
		env.fog_density = 0.0084
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0072
		env.volumetric_fog_albedo = Color(0.54, 0.66, 0.88)
		env.glow_enabled = true
		env.glow_intensity = 0.46
		env.glow_bloom = 0.09
		env.glow_hdr_threshold = 1.18

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Steep cold moonlight: the roof blocks most of it, so it only pours in through the skylights.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.78, 1.0)
	moon.light_energy = 1.52
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-74, 18, 0)
	add_child(moon)

	# Opposite shadowless rim/fill light for crisp factory floor & catwalk silhouette separation.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.66, 0.92)
	rim.light_energy = 0.62
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-35, -162, 0)
	add_child(rim)

	# Cold blue "skylight" spotlights pointing straight down through each roof gap.
	for z in [-14.0, 0.0, 14.0]:
		for x in [-14.0, 0.0, 14.0]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(x, WALL_HEIGHT - 0.6, z)
			spot.rotation_degrees = Vector3(-90, 0, 0)
			spot.light_color = Color(0.55, 0.72, 1.0)
			spot.light_energy = 3.2
			spot.spot_range = 16.0
			spot.spot_angle = 30.0
			add_child(spot)


# =========================================================================
#  ARENA SHELL: floor, walls, roof with skylight gaps
# =========================================================================

func _build_shell() -> void:
	var size: float = HALF_SIZE * 2.0
	# Factory floor (top surface at Y = 0).
	_add_block(Vector3(0, -0.5, 0), Vector3(size, 1, size), _floor_mat)

	# Perimeter walls.
	_add_block(Vector3(0, WALL_HEIGHT * 0.5, -HALF_SIZE), Vector3(size, WALL_HEIGHT, 1.5), _wall_mat)
	_add_block(Vector3(0, WALL_HEIGHT * 0.5, HALF_SIZE), Vector3(size, WALL_HEIGHT, 1.5), _wall_mat)
	_add_block(Vector3(-HALF_SIZE, WALL_HEIGHT * 0.5, 0), Vector3(1.5, WALL_HEIGHT, size), _wall_mat)
	_add_block(Vector3(HALF_SIZE, WALL_HEIGHT * 0.5, 0), Vector3(1.5, WALL_HEIGHT, size), _wall_mat)

	# Wall buttress columns (visual rhythm on the long walls).
	for i in range(-3, 4):
		var p: float = float(i) * 8.0
		_add_visual_box(Vector3(p, WALL_HEIGHT * 0.5, -HALF_SIZE + 1.0), Vector3(0.8, WALL_HEIGHT, 0.6), _steel_mat)
		_add_visual_box(Vector3(p, WALL_HEIGHT * 0.5, HALF_SIZE - 1.0), Vector3(0.8, WALL_HEIGHT, 0.6), _steel_mat)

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

	# Skylight glass glow + cross mullions (visual only).
	for z in [-14.0, 0.0, 14.0]:
		_add_visual_box(Vector3(0, roof_y + 0.15, z), Vector3(size - 2.0, 0.05, 2.8), _skylight_mat)
		for i in range(-6, 7):
			_add_visual_box(Vector3(float(i) * 4.0, roof_y, z), Vector3(0.18, 0.3, 3.0), _steel_mat)

	# Hazard stripes on the floor around the central pedestal footprint (visual only).
	_add_visual_box(Vector3(0, 0.01, -4.6), Vector3(9.2, 0.02, 0.25), _amber_trim_mat)
	_add_visual_box(Vector3(0, 0.01, 4.6), Vector3(9.2, 0.02, 0.25), _amber_trim_mat)
	_add_visual_box(Vector3(-4.6, 0.01, 0), Vector3(0.25, 0.02, 9.2), _amber_trim_mat)
	_add_visual_box(Vector3(4.6, 0.01, 0), Vector3(0.25, 0.02, 9.2), _amber_trim_mat)


# =========================================================================
#  CATWALKS, RAMPS & CENTRAL RPG PEDESTAL
# =========================================================================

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
		# Amber guide light strip along the deck edge (visual only).
		_add_visual_box(Vector3(0, CATWALK_Y + 0.02, z + 1.55 * side), Vector3(31.0, 0.03, 0.08), _amber_trim_mat)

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
	# Amber pedestal trim + glowing ring around the RPG spawn (visual only).
	_add_visual_box(Vector3(0, CATWALK_Y + 0.02, -3.9), Vector3(8.0, 0.04, 0.12), _amber_trim_mat)
	_add_visual_box(Vector3(0, CATWALK_Y + 0.02, 3.9), Vector3(8.0, 0.04, 0.12), _amber_trim_mat)
	_add_visual_box(Vector3(-3.9, CATWALK_Y + 0.02, 0), Vector3(0.12, 0.04, 8.0), _amber_trim_mat)
	_add_visual_box(Vector3(3.9, CATWALK_Y + 0.02, 0), Vector3(0.12, 0.04, 8.0), _amber_trim_mat)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.1
	torus.outer_radius = 1.3
	ring.mesh = torus
	ring.material_override = _amber_trim_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, CATWALK_Y + 0.05, 0)
	add_child(ring)
	var pedestal_light := OmniLight3D.new()
	pedestal_light.light_color = Color(1.0, 0.6, 0.18)
	pedestal_light.light_energy = 1.6
	pedestal_light.omni_range = 6.0
	pedestal_light.position = Vector3(0, CATWALK_Y + 1.6, 0)
	add_child(pedestal_light)


# =========================================================================
#  MOLTEN ASSEMBLY VATS, CONVEYORS & FLOOR COVER
# =========================================================================

func _build_vats() -> void:
	for x in [-21.0, 21.0]:
		var center := Vector3(x, 0, 0)
		# Solid vat shell (cover) and a thick rim.
		_add_cylinder(center + Vector3(0, 0.8, 0), 2.4, 1.6, _rust_mat)
		_add_visual_cylinder(center + Vector3(0, 1.62, 0), 2.5, 0.12, _steel_mat)
		# Glowing molten surface (visual only, slightly below the rim).
		_add_visual_cylinder(center + Vector3(0, 1.58, 0), 2.2, 0.05, _molten_mat)
		# Pouring ladle hanging above the vat (visual only).
		_add_visual_box(center + Vector3(0, 7.5, 0), Vector3(0.3, 6.0, 0.3), _steel_mat)
		_add_visual_cylinder(center + Vector3(0, 4.3, 0), 1.0, 1.0, _rust_mat)

		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.38, 0.1)
		glow.light_energy = 3.4
		glow.omni_range = 10.0
		glow.position = center + Vector3(0, 2.6, 0)
		add_child(glow)
		_vat_lights.append([glow, 3.4, x * 0.37])


func _build_conveyors() -> void:
	var part_mat: StandardMaterial3D = _make_mat(Color(0.2, 0.22, 0.26), 0.85, 0.3)
	for side in [-1.0, 1.0]:
		var x: float = 10.0 * side
		# Conveyor body (solid waist-high cover, Z -6..6).
		_add_block(Vector3(x, 0.5, 0), Vector3(1.6, 1.0, 12.0), _steel_mat)
		# Guide light strips along both belt edges (visual only).
		_add_visual_box(Vector3(x - 0.75, 1.02, 0), Vector3(0.06, 0.03, 11.8), _belt_mat)
		_add_visual_box(Vector3(x + 0.75, 1.02, 0), Vector3(0.06, 0.03, 11.8), _belt_mat)
		# Endoskeleton torsos riding the belt (visual only, animated in _process).
		for i in range(4):
			var part := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.9, 0.5, 0.7)
			part.mesh = box
			part.material_override = part_mat
			part.position = Vector3(x, 1.25, -5.4 + float(i) * 2.7)
			add_child(part)
			# West belt runs north (+Z), east belt runs south (-Z).
			_conveyor_parts.append([part, -side])


func _build_floor_cover() -> void:
	# Hydraulic assembly presses in the four outer quadrants (big hard cover).
	for p in [Vector3(-16, 0, -21), Vector3(16, 0, -21), Vector3(-16, 0, 21), Vector3(16, 0, 21)]:
		var base: Vector3 = p
		_add_block(base + Vector3(0, 1.5, 0), Vector3(4.0, 3.0, 4.0), _steel_mat)
		_add_visual_box(base + Vector3(0, 4.5, 0), Vector3(3.0, 3.0, 3.0), _rust_mat)
		_add_visual_box(base + Vector3(0, 3.02, 2.01), Vector3(3.6, 0.15, 0.03), _amber_trim_mat)

	# Parts crates near the loading bays.
	for p in [Vector3(-5, 0, 21.5), Vector3(5, 0, 21.5), Vector3(-5, 0, -21.5), Vector3(5, 0, -21.5)]:
		var c: Vector3 = p
		_add_block(c + Vector3(0, 0.75, 0), Vector3(1.5, 1.5, 1.5), _crate_mat)
		_add_prop_block(c + Vector3(0.1, 1.85, 0.05), Vector3(1.0, 0.7, 1.0), Vector3(0, 17, 0), _crate_mat)


func _build_overhead_gantries() -> void:
	# Heavy crane rails and cross beams high above the floor (visual only, out of reach).
	for z in [-21.0, -7.0, 7.0, 21.0]:
		_add_visual_box(Vector3(0, 10.0, z), Vector3(HALF_SIZE * 2.0 - 2.0, 0.6, 0.5), _steel_mat)
	for x in [-21.0, 0.0, 21.0]:
		_add_visual_box(Vector3(x, 10.4, 0), Vector3(0.5, 0.4, HALF_SIZE * 2.0 - 2.0), _steel_mat)
	# Hanging crane hooks.
	for p in [Vector3(-8, 0, -7), Vector3(8, 0, 7)]:
		var h: Vector3 = p
		_add_visual_box(Vector3(h.x, 8.6, h.z), Vector3(0.06, 2.4, 0.06), _steel_mat)
		_add_visual_box(Vector3(h.x, 7.3, h.z), Vector3(0.5, 0.4, 0.5), _rust_mat)


# =========================================================================
#  WARNING BEACONS & STEAM
# =========================================================================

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


func _build_steam_vents() -> void:
	var steam_mat := StandardMaterial3D.new()
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.albedo_color = Color(0.7, 0.8, 0.95, 0.12)
	steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var puff := QuadMesh.new()
	puff.size = Vector2(1.2, 1.2)
	puff.material = steam_mat

	for p in [Vector3(-25, 0, -5), Vector3(25, 0, 5), Vector3(-6, 0, -25), Vector3(6, 0, 25)]:
		var vent_pos: Vector3 = p
		# Floor grate (visual only, flush with the floor so nobody trips on it).
		_add_visual_box(vent_pos + Vector3(0, 0.01, 0), Vector3(1.4, 0.02, 1.4), _steel_mat)
		var steam := CPUParticles3D.new()
		steam.position = vent_pos + Vector3(0, 0.1, 0)
		steam.mesh = puff
		steam.amount = 18
		steam.lifetime = 3.0
		steam.direction = Vector3(0, 1, 0)
		steam.spread = 12.0
		steam.gravity = Vector3(0, 0.4, 0)
		steam.initial_velocity_min = 0.8
		steam.initial_velocity_max = 1.4
		steam.scale_amount_min = 0.6
		steam.scale_amount_max = 1.6
		add_child(steam)


# =========================================================================
#  DESIGN #7A: VISUAL LANDMARK CUES (NO COLLISION CHANGES)
# =========================================================================

## Instant factory orientation on spawn:
## - North Loading Bay (steel-blue stripe + stencil) vs. South Loading Bay (amber stripe + stencil)
## - West & East Smelter wall stencils beside the molten vats
## - Cyan floor guide bars at the foot of all 4 catwalk ramps
func _build_landmark_cues() -> void:
	var north_blue := Color(0.35, 0.78, 1.0)
	var south_amber := Color(1.0, 0.62, 0.18)
	var ramp_cyan := Color(0.45, 0.90, 1.0)
	var smelter_red := Color(1.0, 0.34, 0.14)

	var north_mat := _make_emissive(north_blue, 2.0)
	var south_mat := _make_emissive(south_amber, 2.0)
	var ramp_mat := _make_emissive(ramp_cyan, 2.0)

	# North vs. South Loading Bay wall stripes & stencils
	_add_visual_box(Vector3(0, 6.4, HALF_SIZE - 0.82), Vector3(20.0, 0.18, 0.06), north_mat)
	_add_landmark_sign(Vector3(0, 7.3, HALF_SIZE - 0.86), Vector3(0, 180, 0), "NORTH BAY // ASSEMBLY A", north_blue)

	_add_visual_box(Vector3(0, 6.4, -HALF_SIZE + 0.82), Vector3(20.0, 0.18, 0.06), south_mat)
	_add_landmark_sign(Vector3(0, 7.3, -HALF_SIZE + 0.86), Vector3(0, 0, 0), "SOUTH BAY // ASSEMBLY B", south_amber)

	# West & East Molten Smelter callout signs
	_add_landmark_sign(Vector3(-HALF_SIZE + 0.86, 6.6, 0.0), Vector3(0, 90, 0), "WEST SMELTER // VAT 01", smelter_red)
	_add_landmark_sign(Vector3(HALF_SIZE - 0.86, 6.6, 0.0), Vector3(0, -90, 0), "EAST SMELTER // VAT 02", smelter_red)

	# Floor guide strips at the foot of all 4 catwalk ramps
	var ramp_foot_x: float = 16.0 + CATWALK_Y / tan(deg_to_rad(RAMP_ANGLE_DEG)) + 0.6
	for zs: float in [-1.0, 1.0]:
		for xs: float in [-1.0, 1.0]:
			_add_visual_box(Vector3(ramp_foot_x * xs, 0.015, 14.0 * zs), Vector3(0.22, 0.025, 3.2), ramp_mat)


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

## Solid axis-aligned box (StaticBody3D so bullets & players collide with it).
func _add_block(pos: Vector3, size: Vector3, mat: Material) -> void:
	_add_prop_block(pos, size, Vector3.ZERO, mat)


## Solid rotated box prop.
func _add_prop_block(pos: Vector3, size: Vector3, rot_deg: Vector3, mat: Material) -> void:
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
	add_child(body)


## Decorative box with no collision.
func _add_visual_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)


## Solid upright cylinder (vats, tanks).
func _add_cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	mesh.mesh = cyl
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)


## Decorative upright cylinder with no collision.
func _add_visual_cylinder(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	mesh.mesh = cyl
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = pos
	add_child(mesh)


## Walkable ramp whose TOP surface runs exactly from `bottom` to `top`.
## The low end is buried slightly into the floor so there is no lip to snag on.
## rail_height > 0 adds solid side railings parallel to the slope.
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
	var pickup_defs: Array = [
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
	var cy: float = CATWALK_Y + 0.2
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Bots walk straight lines between waypoints, so every leg below was checked
	# against vats, conveyors, pillars, presses and ramps.
	var bot_spawns := [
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
		# Solo mode: one local player at the north loading bay.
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
