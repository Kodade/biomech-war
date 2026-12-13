extends Node3D
## Sub-Level Bio-Vault (Underground Lab) — v0.1.4A arena map for BioMech War.
##
## A claustrophobic ~48m x 48m underground cybernetics research bunker:
## - Low concrete ceiling (4.5m), dark server racks and cold blue strip lights
## - Glowing cyan cryogenic tubes (#8CD9FF) in the south Cryo Lab
## - Flickering crimson emergency lights (#FF2A1F)
## - West & east maintenance corridors flanking the whole vault
## - A central containment chamber holding the RPG and both Vest spawns
##
## Room layout (top-down, +Z = north):
##
##   +----+-------------------------------+----+
##   | W  |   NORTH SERVER LAB (racks)     | E  |
##   | C  +----D----------D----------D----+ C  |
##   | O  D        +----D----+            D O  |
##   | R  |  HALL  D CHAMBER D   HALL     | R  |
##   | R  D        +----D----+            D R  |
##   |    +----D----------D----------D----+    |
##   |    |   SOUTH CRYO LAB (tubes)      |    |
##   +----+-------------------------------+----+     D = 3.2m doorway
##
## Gameplay contract (identical to scripts/sector7_ruins.gd):
## - MatchManager.start_match() is called BEFORE bots and players spawn
## - Deterministic node names: "Pickup_0".."Pickup_5", "Bot_0".."Bot_4", "Player_<peer_id>"
## - Bots spawn in solo, or in multiplayer only when GameConfig.include_bots_in_mp is true
## - get_player_spawn_points() returns 10 safe ground-level respawn spots

const PlayerScene := preload("res://scenes/player.tscn")
const BotScene := preload("res://scenes/biomech_bot.tscn")
const PickupScript := preload("res://scripts/pickup.gd")
const WaveDirectorScript := preload("res://scripts/wave_director.gd")

const HALF_SIZE: float = 24.0
const CEILING_Y: float = 4.5
const WALL_THICKNESS: float = 0.6
const DOOR_WIDTH: float = 3.2
const DOOR_HEIGHT: float = 3.0
## X position of the walls separating the maintenance corridors from the labs.
const CORRIDOR_WALL_X: float = 18.0
## Z position of the walls separating the hall from the north/south labs.
const DIVIDER_Z: float = 9.0
## Half-size of the central containment chamber.
const CHAMBER_HALF: float = 6.0
const FALL_RESCUE_Y: float = -10.0

const CYAN := Color(0.549, 0.851, 1.0)     # #8CD9FF cryo glow
const CRIMSON := Color(1.0, 0.165, 0.12)   # #FF2A1F emergency red
const COLD_BLUE := Color(0.549, 0.722, 1.0) # #8CB8FF strip lights

# --- Materials ---
var _floor_mat: StandardMaterial3D
var _concrete_mat: StandardMaterial3D
var _steel_mat: StandardMaterial3D
var _rack_mat: StandardMaterial3D
var _pipe_mat: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _cyan_glow_mat: StandardMaterial3D
var _strip_mat: StandardMaterial3D
var _red_trim_mat: StandardMaterial3D
var _led_mat: StandardMaterial3D

## Flickering emergency lights: each entry is [OmniLight3D, StandardMaterial3D, phase, base_energy].
var _emergency_lights: Array = []
## Slowly pulsing cryo tube lights: each entry is [OmniLight3D, phase].
var _cryo_lights: Array = []
var _time: float = 0.0

## Safe, ground-level player spawn spots (10 distinct points clear of racks, cryo tubes,
## debris and bot patrol choke points so full 8-player matches never overlap initial spawns).
var _player_spawn_points: Array[Vector3] = [
	Vector3(0, 0.5, 22),        # north server lab, back wall (solo spawn)
	Vector3(0, 0.5, -22),       # south cryo lab, back wall
	Vector3(-21, 0.5, 21.5),    # west corridor, north end
	Vector3(21, 0.5, -21.5),    # east corridor, south end
	Vector3(14.5, 0.5, 21.5),   # north lab, north-east corner
	Vector3(-14.5, 0.5, -21.5), # south lab, south-west corner
	Vector3(-14.5, 0.5, 21.5),  # north lab, north-west corner
	Vector3(14.5, 0.5, -21.5),  # south lab, south-east corner
	Vector3(-21, 0.5, -9),      # west corridor, mid-south
	Vector3(21, 0.5, 9),        # east corridor, mid-north
]


func _ready() -> void:
	_init_materials()
	_build_atmosphere()
	_build_shell()
	_build_interior_walls()
	_build_server_lab()
	_build_cryo_lab()
	_build_containment_chamber()
	_build_corridor_details()
	_build_emergency_lights()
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


## Public API for player.gd: safe respawn positions around the Bio-Vault.
func get_player_spawn_points() -> Array[Vector3]:
	# Return a copy so callers can't accidentally edit the map's list.
	var points: Array[Vector3] = []
	points.assign(_player_spawn_points)
	return points


# =========================================================================
#  PER-FRAME ANIMATION (visual only)
# =========================================================================

func _process(delta: float) -> void:
	_time += delta

	# Emergency lights: a slow pulse with occasional hard "brown-out" flickers.
	for entry in _emergency_lights:
		var light: OmniLight3D = entry[0]
		var mat: StandardMaterial3D = entry[1]
		var phase: float = float(entry[2])
		var base: float = float(entry[3])
		var pulse: float = 0.55 + 0.45 * sin(_time * 2.2 + phase)
		# Deterministic flicker: when this fast wave peaks the light briefly cuts out.
		var cut: float = 0.15 if sin(_time * 13.0 + phase * 3.7) > 0.93 else 1.0
		light.light_energy = base * pulse * cut
		mat.emission_energy_multiplier = lerpf(0.6, 5.0, pulse) * cut

	# Cryo tubes breathe gently.
	for entry in _cryo_lights:
		var cryo: OmniLight3D = entry[0]
		cryo.light_energy = 1.3 + 0.35 * sin(_time * 1.3 + float(entry[1]))


## Safety net: if a player or bot ever ends up below the floor, put it back on a spawn point.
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
	# Slightly lifted floor/wall/rack values so dark character silhouettes read crisply underground.
	_floor_mat = _make_mat(Color(0.13, 0.15, 0.18), 0.18, 0.88)
	_concrete_mat = _make_mat(Color(0.22, 0.25, 0.29), 0.0, 0.90)
	_steel_mat = _make_mat(Color(0.21, 0.24, 0.29), 0.78, 0.36)     # #353D4A
	_rack_mat = _make_mat(Color(0.11, 0.125, 0.155), 0.65, 0.42)    # charcoal server racks (readable silhouette contrast)
	_pipe_mat = _make_mat(Color(0.17, 0.20, 0.24), 0.82, 0.40)

	_glass_mat = StandardMaterial3D.new()
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.albedo_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.22)
	_glass_mat.emission_enabled = true
	_glass_mat.emission = CYAN
	_glass_mat.emission_energy_multiplier = 0.9
	_glass_mat.roughness = 0.05
	_glass_mat.metallic = 0.2

	_cyan_glow_mat = _make_emissive(CYAN, 3.5)
	_strip_mat = _make_emissive(COLD_BLUE, 2.2)
	_red_trim_mat = _make_emissive(CRIMSON, 2.5)
	_led_mat = _make_emissive(Color(0.4, 0.95, 0.85), 2.8)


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
	# Underground: cold blue void with tuned haze so dark silhouettes read crisply across labs.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.045, 0.075)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.26, 0.37, 0.54)
	env.ambient_light_energy = 1.06 if quality == "low" else 0.98

	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.17, 0.27)
	if quality == "low":
		env.fog_density = 0.0055
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
	elif quality == "high":
		env.fog_density = 0.0102
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0082
		env.volumetric_fog_albedo = Color(0.52, 0.66, 0.86)
		env.glow_enabled = true
		env.glow_intensity = 0.56
		env.glow_bloom = 0.12
		env.glow_hdr_threshold = 1.15
	else:
		# Medium (default): ~58% lighter fog & ~60% lighter volumetric scatter than v0.2.1.
		env.fog_density = 0.0088
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0055
		env.volumetric_fog_albedo = Color(0.50, 0.64, 0.84)
		env.glow_enabled = true
		env.glow_intensity = 0.45
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.18

	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Underground ceiling-bounce key light (shadowless so the bunker roof does not occlude the lab).
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(0.60, 0.80, 1.0)
	key_light.light_energy = 1.52
	key_light.shadow_enabled = false
	key_light.rotation_degrees = Vector3(-60, 25, 0)
	add_child(key_light)

	# Opposite rim/fill light to separate silhouettes in server racks, cryo tubes and corridors.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.45, 0.72, 0.94)
	rim.light_energy = 0.64
	rim.shadow_enabled = false
	rim.rotation_degrees = Vector3(-30, -155, 0)
	add_child(rim)


# =========================================================================
#  SHELL: floor, ceiling, outer walls
# =========================================================================

func _build_shell() -> void:
	var size: float = HALF_SIZE * 2.0
	_add_block(Vector3(0, -0.5, 0), Vector3(size, 1, size), _floor_mat)
	_add_block(Vector3(0, CEILING_Y + 0.25, 0), Vector3(size, 0.5, size), _concrete_mat)

	var h: float = CEILING_Y
	_add_block(Vector3(0, h * 0.5, -HALF_SIZE), Vector3(size, h, 0.8), _concrete_mat)
	_add_block(Vector3(0, h * 0.5, HALF_SIZE), Vector3(size, h, 0.8), _concrete_mat)
	_add_block(Vector3(-HALF_SIZE, h * 0.5, 0), Vector3(0.8, h, size), _concrete_mat)
	_add_block(Vector3(HALF_SIZE, h * 0.5, 0), Vector3(0.8, h, size), _concrete_mat)

	# Cold blue ceiling strip lights (visual) with a few real lights for readability.
	for x in [-21.0, -9.0, 0.0, 9.0, 21.0]:
		_add_visual_box(Vector3(x, CEILING_Y - 0.03, 0), Vector3(0.25, 0.05, 40.0), _strip_mat)
	for p in [Vector3(0, 0, 16), Vector3(0, 0, -16), Vector3(-12, 0, 0), Vector3(12, 0, 0),
			Vector3(-21, 0, 12), Vector3(-21, 0, -12), Vector3(21, 0, 12), Vector3(21, 0, -12)]:
		var lp: Vector3 = p
		var strip_light := OmniLight3D.new()
		strip_light.light_color = COLD_BLUE
		strip_light.light_energy = 0.9
		strip_light.omni_range = 9.0
		strip_light.position = Vector3(lp.x, CEILING_Y - 0.4, lp.z)
		add_child(strip_light)


# =========================================================================
#  INTERIOR WALLS WITH DOORWAYS
# =========================================================================

func _build_interior_walls() -> void:
	# Corridor walls (X = -18 / +18): doorways into the labs and the hall.
	for side in [-1.0, 1.0]:
		var x: float = CORRIDOR_WALL_X * side
		_add_wall_along_z(x, -HALF_SIZE, HALF_SIZE, [-14.0, 0.0, 14.0])
	# Lab dividers (Z = -9 / +9): three doorways each.
	for side in [-1.0, 1.0]:
		var z: float = DIVIDER_Z * side
		_add_wall_along_x(z, -CORRIDOR_WALL_X, CORRIDOR_WALL_X, [-11.0, 0.0, 11.0])
	# Containment chamber: one doorway on every side. Walls are stretched by half their
	# thickness so the corners overlap and leave no see-through cracks.
	var reach: float = CHAMBER_HALF + WALL_THICKNESS * 0.5
	for side in [-1.0, 1.0]:
		_add_wall_along_x(CHAMBER_HALF * side, -reach, reach, [0.0])
		_add_wall_along_z(CHAMBER_HALF * side, -reach, reach, [0.0])


## Builds a wall running along X at a fixed Z, leaving DOOR_WIDTH gaps at each door center.
## door_centers must be sorted from low to high.
func _add_wall_along_x(z: float, x_from: float, x_to: float, door_centers: Array[float]) -> void:
	var cursor: float = x_from
	for c in door_centers:
		var gap_start: float = c - DOOR_WIDTH * 0.5
		if gap_start > cursor:
			_add_block(Vector3((cursor + gap_start) * 0.5, CEILING_Y * 0.5, z),
				Vector3(gap_start - cursor, CEILING_Y, WALL_THICKNESS), _concrete_mat)
		_add_door_frame(Vector3(c, 0, z), true)
		cursor = c + DOOR_WIDTH * 0.5
	if x_to > cursor:
		_add_block(Vector3((cursor + x_to) * 0.5, CEILING_Y * 0.5, z),
			Vector3(x_to - cursor, CEILING_Y, WALL_THICKNESS), _concrete_mat)


## Builds a wall running along Z at a fixed X, leaving DOOR_WIDTH gaps at each door center.
func _add_wall_along_z(x: float, z_from: float, z_to: float, door_centers: Array[float]) -> void:
	var cursor: float = z_from
	for c in door_centers:
		var gap_start: float = c - DOOR_WIDTH * 0.5
		if gap_start > cursor:
			_add_block(Vector3(x, CEILING_Y * 0.5, (cursor + gap_start) * 0.5),
				Vector3(WALL_THICKNESS, CEILING_Y, gap_start - cursor), _concrete_mat)
		_add_door_frame(Vector3(x, 0, c), false)
		cursor = c + DOOR_WIDTH * 0.5
	if z_to > cursor:
		_add_block(Vector3(x, CEILING_Y * 0.5, (cursor + z_to) * 0.5),
			Vector3(WALL_THICKNESS, CEILING_Y, z_to - cursor), _concrete_mat)


## Concrete lintel above a doorway plus a thin crimson warning strip.
func _add_door_frame(center: Vector3, wall_along_x: bool) -> void:
	var lintel_h: float = CEILING_Y - DOOR_HEIGHT
	var lintel_y: float = DOOR_HEIGHT + lintel_h * 0.5
	if wall_along_x:
		_add_block(Vector3(center.x, lintel_y, center.z), Vector3(DOOR_WIDTH, lintel_h, WALL_THICKNESS), _concrete_mat)
		_add_visual_box(Vector3(center.x, DOOR_HEIGHT - 0.05, center.z), Vector3(DOOR_WIDTH, 0.08, WALL_THICKNESS + 0.04), _red_trim_mat)
	else:
		_add_block(Vector3(center.x, lintel_y, center.z), Vector3(WALL_THICKNESS, lintel_h, DOOR_WIDTH), _concrete_mat)
		_add_visual_box(Vector3(center.x, DOOR_HEIGHT - 0.05, center.z), Vector3(WALL_THICKNESS + 0.04, 0.08, DOOR_WIDTH), _red_trim_mat)


# =========================================================================
#  NORTH SERVER LAB
# =========================================================================

func _build_server_lab() -> void:
	# Rack centers (floor level). Each rack is a 4m x 2.4m x 1m block of solid cover.
	var racks := [
		Vector3(-12, 0, 13.5), Vector3(12, 0, 13.5),
		Vector3(-12, 0, 18.5), Vector3(12, 0, 18.5),
		Vector3(-4.5, 0, 16), Vector3(4.5, 0, 16),
	]
	for r in racks:
		var c: Vector3 = r
		_add_block(c + Vector3(0, 1.2, 0), Vector3(4.0, 2.4, 1.0), _rack_mat)
		# Blinking-looking LED rows on both faces (visual only).
		for row in range(5):
			var y: float = 0.4 + float(row) * 0.42
			_add_visual_box(c + Vector3(-0.6 + 0.3 * float(row % 3), y, 0.51), Vector3(1.6, 0.04, 0.02), _led_mat)
			_add_visual_box(c + Vector3(0.6 - 0.3 * float(row % 2), y, -0.51), Vector3(1.4, 0.04, 0.02), _led_mat)
		# Overhead cable trays above each rack.
		_add_visual_box(c + Vector3(0, CEILING_Y - 0.35, 0), Vector3(4.2, 0.12, 0.6), _steel_mat)

	var lab_light := OmniLight3D.new()
	lab_light.light_color = Color(0.4, 0.95, 0.85)
	lab_light.light_energy = 0.7
	lab_light.omni_range = 10.0
	lab_light.position = Vector3(0, 2.6, 16)
	add_child(lab_light)


# =========================================================================
#  SOUTH CRYO LAB
# =========================================================================

func _build_cryo_lab() -> void:
	var tubes := [
		Vector3(-12, 0, -13), Vector3(-12, 0, -19),
		Vector3(12, 0, -13), Vector3(12, 0, -19),
		Vector3(-5, 0, -16), Vector3(5, 0, -16),
	]
	for i in tubes.size():
		_add_cryo_tube(tubes[i] as Vector3, float(i) * 1.1)


## One cryogenic tube: steel base & cap, glowing cyan glass cylinder, dark specimen silhouette.
func _add_cryo_tube(base: Vector3, phase: float) -> void:
	var tube_h: float = 3.0
	# Solid collision for the whole tube (players and bullets stop at the glass).
	var body := StaticBody3D.new()
	body.position = base + Vector3(0, 1.85, 0)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.85
	shape.height = 3.7
	col.shape = shape
	body.add_child(col)
	add_child(body)

	_add_visual_cylinder(base + Vector3(0, 0.2, 0), 0.95, 0.4, _steel_mat)            # base
	_add_visual_cylinder(base + Vector3(0, 0.4 + tube_h + 0.15, 0), 0.95, 0.3, _steel_mat) # cap
	_add_visual_cylinder(base + Vector3(0, 0.4 + tube_h * 0.5, 0), 0.75, tube_h, _glass_mat)
	_add_visual_cylinder(base + Vector3(0, 0.42, 0), 0.7, 0.04, _cyan_glow_mat)        # glowing floor of the tube

	# Floating specimen (dark endoskeleton silhouette).
	var specimen := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	specimen.mesh = capsule
	specimen.material_override = _rack_mat
	specimen.position = base + Vector3(0, 1.95, 0)
	add_child(specimen)

	var glow := OmniLight3D.new()
	glow.light_color = CYAN
	glow.light_energy = 1.3
	glow.omni_range = 5.5
	glow.position = base + Vector3(0, 2.0, 0)
	add_child(glow)
	_cryo_lights.append([glow, phase])


# =========================================================================
#  CENTRAL CONTAINMENT CHAMBER
# =========================================================================

func _build_containment_chamber() -> void:
	# Glowing floor ring around the RPG spawn.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 1.85
	ring.mesh = torus
	ring.material_override = _cyan_glow_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.03, 0)
	add_child(ring)

	# Containment emitter hanging from the ceiling (visual only, above head height).
	_add_visual_cylinder(Vector3(0, CEILING_Y - 0.45, 0), 1.5, 0.9, _steel_mat)
	_add_visual_cylinder(Vector3(0, CEILING_Y - 0.95, 0), 1.2, 0.1, _cyan_glow_mat)

	# Cyan trim along the chamber's inner wall bases.
	var inner: float = CHAMBER_HALF - WALL_THICKNESS * 0.5 - 0.02
	for side in [-1.0, 1.0]:
		_add_visual_box(Vector3(0, 0.08, inner * side), Vector3(CHAMBER_HALF * 2.0 - 1.0, 0.06, 0.04), _cyan_glow_mat)
		_add_visual_box(Vector3(inner * side, 0.08, 0), Vector3(0.04, 0.06, CHAMBER_HALF * 2.0 - 1.0), _cyan_glow_mat)

	var core_light := OmniLight3D.new()
	core_light.light_color = CYAN
	core_light.light_energy = 2.2
	core_light.omni_range = 8.0
	core_light.position = Vector3(0, 2.6, 0)
	add_child(core_light)


# =========================================================================
#  MAINTENANCE CORRIDORS & HALL DETAILS
# =========================================================================

func _build_corridor_details() -> void:
	# Pipes running the full length of both corridors, along the outer walls (visual only).
	for side in [-1.0, 1.0]:
		var x: float = (HALF_SIZE - 0.7) * side
		for k in range(3):
			var pipe := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.12 + 0.04 * float(k)
			cyl.bottom_radius = cyl.top_radius
			cyl.height = HALF_SIZE * 2.0 - 1.0
			pipe.mesh = cyl
			pipe.material_override = _pipe_mat
			pipe.rotation_degrees = Vector3(90, 0, 0)
			pipe.position = Vector3(x, 3.2 + 0.35 * float(k), 0)
			add_child(pipe)

	# Supply crates in the hall corners (cover that stays off every bot route).
	for p in [Vector3(-14, 0, 5), Vector3(14, 0, -5), Vector3(-14, 0, -5), Vector3(14, 0, 5)]:
		var c: Vector3 = p
		_add_block(c + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 1.2), _steel_mat)

	# Collapsed ceiling debris at the corridor dead-ends (visual + cover, off the patrol line).
	_add_prop_block(Vector3(-22.6, 0.45, -22.4), Vector3(1.6, 0.9, 1.4), Vector3(0, 23, 8), _concrete_mat)
	_add_prop_block(Vector3(22.6, 0.45, 22.4), Vector3(1.6, 0.9, 1.4), Vector3(0, -31, -6), _concrete_mat)


func _build_emergency_lights() -> void:
	var spots := [
		Vector3(-21, CEILING_Y - 0.25, -6), Vector3(-21, CEILING_Y - 0.25, 6),
		Vector3(21, CEILING_Y - 0.25, -6), Vector3(21, CEILING_Y - 0.25, 6),
		Vector3(-5.2, CEILING_Y - 0.25, -5.2), Vector3(5.2, CEILING_Y - 0.25, 5.2),
		Vector3(-15, CEILING_Y - 0.25, 22.5), Vector3(15, CEILING_Y - 0.25, -22.5),
		Vector3(-16, CEILING_Y - 0.25, 0), Vector3(16, CEILING_Y - 0.25, 0),
	]
	for i in spots.size():
		_add_emergency_light(spots[i] as Vector3, float(i) * 0.83, 2.4)


func _add_emergency_light(pos: Vector3, phase: float, energy: float) -> void:
	var housing := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.18, 0.4)
	housing.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.03, 0.02)
	mat.emission_enabled = true
	mat.emission = CRIMSON
	mat.emission_energy_multiplier = 3.0
	housing.material_override = mat
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	housing.position = pos
	add_child(housing)

	var light := OmniLight3D.new()
	light.light_color = CRIMSON
	light.light_energy = energy
	light.omni_range = 7.5
	light.position = pos + Vector3(0, -0.3, 0)
	add_child(light)
	_emergency_lights.append([light, mat, phase, energy])


# =========================================================================
#  DESIGN #7A: VISUAL LANDMARK CUES (NO COLLISION CHANGES)
# =========================================================================

## Zone color-coded floor guide lines and wall signage so players immediately
## orient inside the underground bunker:
## - North Server Lab: emerald-teal guide stripe & wall stencil
## - South Cryo Lab: ice-cyan guide stripe & wall stencil
## - West & East Maintenance Corridors: warm amber guide lines & corridor labels
## - Central Containment Chamber: "CONTAINMENT // RPG" markers above all 4 doors
func _build_landmark_cues() -> void:
	var server_teal := Color(0.28, 0.92, 0.74)
	var corridor_amber := Color(1.0, 0.66, 0.18)

	var teal_mat := _make_emissive(server_teal, 2.0)
	var amber_mat := _make_emissive(corridor_amber, 2.0)

	# North Server Lab floor guide stripe + back-wall stencil
	_add_visual_box(Vector3(0, 0.015, 20.5), Vector3(26.0, 0.02, 0.16), teal_mat)
	_add_landmark_sign(Vector3(0, 3.35, HALF_SIZE - 0.45), Vector3(0, 180, 0), "NORTH // SERVER LAB", server_teal)

	# South Cryo Lab floor guide stripe + back-wall stencil
	_add_visual_box(Vector3(0, 0.015, -20.5), Vector3(26.0, 0.02, 0.16), _cyan_glow_mat)
	_add_landmark_sign(Vector3(0, 3.35, -HALF_SIZE + 0.45), Vector3(0, 0, 0), "SOUTH // CRYO LAB", CYAN)

	# West & East Maintenance Corridor amber floor guide strips & wall callouts
	for side: float in [-1.0, 1.0]:
		var cx: float = 21.0 * side
		_add_visual_box(Vector3(cx, 0.015, 0), Vector3(0.16, 0.02, 42.0), amber_mat)
		var lbl: String = "EAST CORRIDOR" if side > 0.0 else "WEST CORRIDOR"
		var yaw: float = -90.0 if side > 0.0 else 90.0
		_add_landmark_sign(Vector3((HALF_SIZE - 0.45) * side, 3.35, 0.0), Vector3(0, yaw, 0), lbl, corridor_amber)

	# Central Containment Chamber doorway headers (outer faces of all 4 entrances)
	var door_face: float = CHAMBER_HALF + WALL_THICKNESS * 0.5 + 0.04
	_add_landmark_sign(Vector3(0, 3.45, door_face), Vector3(0, 0, 0), "CONTAINMENT // RPG", CYAN)
	_add_landmark_sign(Vector3(0, 3.45, -door_face), Vector3(0, 180, 0), "CONTAINMENT // RPG", CYAN)
	_add_landmark_sign(Vector3(door_face, 3.45, 0), Vector3(0, 90, 0), "CONTAINMENT // RPG", CYAN)
	_add_landmark_sign(Vector3(-door_face, 3.45, 0), Vector3(0, -90, 0), "CONTAINMENT // RPG", CYAN)


func _add_landmark_sign(pos: Vector3, rot_deg: Vector3, text: String, color: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation_degrees = rot_deg
	lbl.font_size = 44
	lbl.pixel_size = 0.0095
	lbl.outline_size = 8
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


func _add_visual_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = pos
	add_child(mesh)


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


# =========================================================================
#  PICKUPS, BOTS & PLAYERS (deterministic names — same contract as Sector 7)
# =========================================================================

func _spawn_pickups() -> void:
	# Deterministic pickup names ("Pickup_0" .. "Pickup_5") so RPCs match across host & clients.
	var pickup_defs: Array = [
		# Contested RPG in the middle of the containment chamber.
		[Vector3(0, 0.1, 0), PickupScript.PickupType.RPG],
		# Both Bulletproof Vests in opposite chamber corners.
		[Vector3(-3.8, 0.1, 3.8), PickupScript.PickupType.VEST],
		[Vector3(3.8, 0.1, -3.8), PickupScript.PickupType.VEST],
		# Ammo: both maintenance corridors + the cryo lab.
		[Vector3(-21, 0.1, 7), PickupScript.PickupType.AMMO],
		[Vector3(21, 0.1, -7), PickupScript.PickupType.AMMO],
		[Vector3(0, 0.1, -14), PickupScript.PickupType.AMMO],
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
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Every straight leg was checked against walls, doorways, racks, tubes and crates.
	var bot_spawns := [
		# Ring patrol around the containment chamber (hall between the dividers).
		["T-800 WARDEN", Vector3(-12, 0.1, -7.5), [
			Vector3(-12, 0, -7.5), Vector3(12, 0, -7.5), Vector3(12, 0, 7.5), Vector3(-12, 0, 7.5),
		]],
		# South cryo lab loop around the two centre tubes.
		["T-800 CRYO", Vector3(-8.5, 0.1, -11.5), [
			Vector3(-8.5, 0, -11.5), Vector3(8.5, 0, -11.5), Vector3(8.5, 0, -18), Vector3(-8.5, 0, -18),
		]],
		# North server lab loop between the rack rows.
		["T-800 LAB-01", Vector3(8, 0.1, 11.5), [
			Vector3(8, 0, 11.5), Vector3(8, 0, 18), Vector3(-8, 0, 18), Vector3(-8, 0, 11.5),
		]],
		# East maintenance corridor, peeking into the hall through the east doorway.
		["T-800 LAB-02", Vector3(21, 0.1, 16), [
			Vector3(21, 0, 16), Vector3(21, 0, 0), Vector3(14.5, 0, 0), Vector3(21, 0, 0), Vector3(21, 0, -16),
			Vector3(21, 0, 0),
		]],
		# West maintenance corridor breacher (mirror of LAB-02).
		["T-800 BREACHER", Vector3(-21, 0.1, -16), [
			Vector3(-21, 0, -16), Vector3(-21, 0, 0), Vector3(-14.5, 0, 0), Vector3(-21, 0, 0), Vector3(-21, 0, 16),
			Vector3(-21, 0, 0),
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
		# Solo mode: one local player at the back of the north server lab.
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
