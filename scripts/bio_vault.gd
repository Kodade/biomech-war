extends Node3D
## Sub-Level Bio-Vault (Underground Lab) — v0.1.4A arena map for BioMech War.
##
## A claustrophobic ~48m x 48m underground cybernetics research bunker:
## - Low service ceiling (4.5m), chilled server racks and suspended lighting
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

const VaultLight := preload("res://scripts/realism/vault_light.gd")
const Details := preload("res://scripts/realism/vault_details.gd")
const Lab = preload("res://scripts/server_lab/room.gd")
const LabLayout = preload("res://scripts/server_lab/layout.gd")
const Kit = preload("res://scripts/vault/kit.gd")
const Chamber = preload("res://scripts/vault/containment.gd")
const Cryo = preload("res://scripts/vault/cryo.gd")
const Transfer = preload("res://scripts/vault/hall.gd")
const Service = preload("res://scripts/vault/service.gd")
const PBR = preload("res://scripts/pbr_materials.gd")

const ArenaSessionScript := preload("res://scripts/arena_session.gd")
const PickupScript := preload("res://scripts/pickup.gd")

var _session: ArenaSessionScript = null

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

const CRIMSON := Color(1.0, 0.165, 0.12)
var _floor_mat: Material
var _concrete_mat: Material
var _ceiling_mat: Material
var _chamber: Kit


## Flickering emergency lights: each entry is [OmniLight3D, StandardMaterial3D, phase, base_energy].
var _emergency_lights: Array = []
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
	_build_vault()
	_session.start_session(_get_pickup_defs(), _get_bot_spawns())


## Last Signal shares the room builders but supplies its own combatants.
func _build_vault() -> void:
	_session = ArenaSessionScript.attach(self, _player_spawn_points)
	# Share the same collision builders on all peers, with visuals only on clients.
	if DisplayServer.get_name() != "headless" and not OS.has_feature("dedicated_server"):
		_chamber = Chamber.new()
		_floor_mat = _chamber.surface(Kit.FLOOR)
		_concrete_mat = _chamber.surface(Kit.PLASTER)
		_ceiling_mat = _chamber.surface(Kit.STEEL)
	_build_atmosphere()
	_build_shell()
	_build_interior_walls()
	_build_server_lab()
	_build_tubes_and_cover()
	if _chamber != null:
		_build_interiors()
		_build_emergency_lights()


## Public API for player.gd: safe respawn positions around the Bio-Vault.
func get_player_spawn_points() -> Array[Vector3]:
	return ArenaSessionScript.copy_spawn_points(_player_spawn_points)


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


## Safety net: if a player or bot ever ends up below the floor, put it back on a spawn point.
func _physics_process(_delta: float) -> void:
	if _session != null:
		_session.rescue_fallen_bodies(FALL_RESCUE_Y)


# =========================================================================
#  ATMOSPHERE
# =========================================================================

func _build_atmosphere() -> void:
	var quality: String = _session.get_atmosphere_quality()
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
	PBR.grade(world_env, quality)
	add_child(world_env)

	# Underground ceiling-bounce key light (shadowless so the bunker roof does not occlude the lab).
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(0.60, 0.80, 1.0)
	key_light.light_energy = 1.4
	key_light.shadow_enabled = false
	key_light.light_cull_mask &= ~(LabLayout.NORTH_LAYER | Kit.VAULT_LAYER)
	key_light.rotation_degrees = Vector3(-60, 25, 0)
	add_child(key_light)

	# Opposite rim/fill light to separate silhouettes in server racks, cryo tubes and corridors.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.45, 0.72, 0.94)
	rim.light_energy = 0.36
	rim.shadow_enabled = false
	rim.light_cull_mask &= ~(LabLayout.NORTH_LAYER | Kit.VAULT_LAYER)
	rim.rotation_degrees = Vector3(-30, -155, 0)
	add_child(rim)


# =========================================================================
#  SHELL: floor, ceiling, outer walls
# =========================================================================

func _build_shell() -> void:
	var size: float = HALF_SIZE * 2.0
	_add_block(Vector3(0, -0.5, 0), Vector3(size, 1, size), _floor_mat)
	_add_block(Vector3(0, CEILING_Y + 0.25, 0), Vector3(size, 0.5, size), _ceiling_mat)

	var h: float = CEILING_Y
	_add_block(Vector3(0, h * 0.5, -HALF_SIZE), Vector3(size, h, 0.8), _concrete_mat)
	_add_block(Vector3(0, h * 0.5, HALF_SIZE), Vector3(size, h, 0.8), _concrete_mat)
	_add_block(Vector3(-HALF_SIZE, h * 0.5, 0), Vector3(0.8, h, size), _concrete_mat)
	_add_block(Vector3(HALF_SIZE, h * 0.5, 0), Vector3(0.8, h, size), _concrete_mat)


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


## Solid lintel. Each room supplies the visible frame and local signage.
func _add_door_frame(center: Vector3, wall_along_x: bool) -> void:
	var lintel_h: float = CEILING_Y - DOOR_HEIGHT
	var lintel_y: float = DOOR_HEIGHT + lintel_h * 0.5
	if wall_along_x:
		_add_block(Vector3(center.x, lintel_y, center.z), Vector3(DOOR_WIDTH, lintel_h, WALL_THICKNESS), _concrete_mat)
	else:
		_add_block(Vector3(center.x, lintel_y, center.z), Vector3(WALL_THICKNESS, lintel_h, DOOR_WIDTH), _concrete_mat)


# =========================================================================
#  NORTH SERVER LAB
# =========================================================================

func _build_server_lab() -> void:
	# Keep the same six gameplay colliders on clients and headless servers.
	for center: Vector3 in LabLayout.RACKS:
		_add_block(center + Vector3.UP * 1.2, LabLayout.BANK_SIZE, null, "metal")
	if _chamber != null:
		var room := Lab.new()
		room.name = "NorthServerLab"
		add_child(room)
		room.build(_session.get_atmosphere_quality())
		if VaultLight.enabled():
			Details.build(room)


func set_vault_view_light(fill: OmniLight3D, beam: SpotLight3D, active: bool) -> void:
	if _chamber and VaultLight.enabled():
		VaultLight.equip(self, fill, beam, active)


# =========================================================================
#  CRYO VESSELS AND HALL COVER
# =========================================================================

func _build_tubes_and_cover() -> void:
	for base: Vector3 in Cryo.VESSELS:
		var body := StaticBody3D.new()
		body.set_meta("audio_surface", "metal")
		body.position = base + Vector3(0, 1.85, 0)
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.85
		shape.height = 3.7
		col.shape = shape
		body.add_child(col)
		add_child(body)

	for center: Vector3 in Transfer.CRATES:
		_add_block(center + Vector3.UP * 0.6, Vector3(1.2, 1.2, 1.2), null, "metal")

	# Collapsed ceiling debris at the corridor dead-ends (visual + cover, off the patrol line).
	_add_prop_block(Vector3(-22.6, 0.45, -22.4), Vector3(1.6, 0.9, 1.4), Vector3(0, 23, 8), _concrete_mat)
	_add_prop_block(Vector3(22.6, 0.45, 22.4), Vector3(1.6, 0.9, 1.4), Vector3(0, -31, -6), _concrete_mat)


func _build_interiors() -> void:
	_add_room(_chamber, "Containment")
	_add_room(Cryo.new(), "CryoLab")
	_add_room(Transfer.new(), "TransferHall")
	for side in [-1, 1]:
		var run := Service.new()
		run.side = side
		_add_room(run, "WestRun" if side < 0 else "EastRun")


func _add_room(room: Kit, title: String) -> void:
	room.name = title
	room.quality = _session.get_atmosphere_quality()
	add_child(room)
	room.build()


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
#  GEOMETRY HELPERS
# =========================================================================

func _add_block(pos: Vector3, size: Vector3, mat: Material, sound := "concrete") -> void:
	_add_prop_block(pos, size, Vector3.ZERO, mat, sound)


## Solid (optionally rotated) box: StaticBody3D so bullets & players collide with it.
func _add_prop_block(pos: Vector3, size: Vector3, rot_deg: Vector3, mat: Material, sound := "concrete") -> void:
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
		# Headless hosts only need shapes. Banks and crates have batched shells.
		add_child(body)
		return

	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = mat
	mesh.layers = Kit.VAULT_LAYER
	body.add_child(mesh)
	add_child(body)


# =========================================================================
#  PICKUPS, BOTS & PLAYERS (deterministic names — same contract as Sector 7)
# =========================================================================

func _get_pickup_defs() -> Array:
	# Deterministic pickup names ("Pickup_0" .. "Pickup_5") so RPCs match across host & clients.
	return [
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


func _get_bot_spawns() -> Array:
	# Each entry: [name, spawn position, patrol waypoints (world space)].
	# Every straight leg was checked against walls, doorways, racks, tubes and crates.
	return [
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
