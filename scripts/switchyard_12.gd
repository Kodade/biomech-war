extends Node3D
## Private rail yard. X runs from Mail (-7) to Service (+10.5).
## Both ends have the same distances to the three central objectives.
const Session := preload("res://scripts/arena_session.gd")
const Pickup := preload("res://scripts/pickup.gd").PickupType
const PBR := preload("res://scripts/pbr_materials.gd")
const STEEL := Color("637487")
const MAIL := Color("ee5934")
const ICE := Color("68dcff")
const GOLD := Color("ffc046")
const CONCRETE := Color("8792a3")

var _session: Session
var _spawns: Array[Vector3] = []
var _next_alert := 60.0


func _ready() -> void:
	if not GameConfig.is_switchyard() or NetworkManager.is_join_pending():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	var side := -1 if GameConfig.reverse_yard else 1
	for end in [side, -side]:
		for x in [-2, 3]:
			_spawns.append(Vector3(x, 0.2, 14 * end))
	_session = Session.attach(self, _spawns)
	_build_yard()
	_build_mail()
	_build_signals()
	_build_service()
	_build_dispatch()
	_light_yard()
	_session.start_session(_pickups(), _bots(side))
	if GameConfig.private_yard:
		# The multiplayer load barrier creates the local HUD later.
		_next_alert = 0.0
		return
	if side < 0:
		$Player.rotation.y = PI
	if GameConfig.split_power:
		_announce()


func get_player_spawn_points() -> Array[Vector3]:
	return _spawns.duplicate()


func _physics_process(delta: float) -> void:
	if not _session:
		return
	_session.rescue_fallen_bodies(-6.0)
	if GameConfig.split_power and MatchManager.is_match_active():
		_next_alert -= delta
		if _next_alert <= 0.0:
			_next_alert += 60.0
			_announce()


func _announce() -> void:
	var local := get_node_or_null("Player_%d" % multiplayer.get_unique_id()) if GameConfig.private_yard else $Player
	if local == null:
		return
	local.hud.show_toast("SPLIT POWER    /    MAIL CAR • RPG-7     |     SERVICE TRENCH • PHASE-40", 4.0)


func _pickups() -> Array:
	var split := GameConfig.split_power
	return [
		[Vector3.ZERO, Pickup.AMMO if split else Pickup.RPG],
		[Vector3(-7, 0, 0), Pickup.ROCKET_ONLY if split else Pickup.AMMO],
		[Vector3(10.5, -2, 0), Pickup.PLASMA_ONLY if split else Pickup.AMMO],
		[Vector3(-12, 0, 8), Pickup.VEST],
		[Vector3(-12, 0, -8), Pickup.VEST],
		[Vector3(15.5, 0, 0), Pickup.AMMO],
	]


## ArenaSession balances solo TDM as enemy, enemy, ally. Start the
## two wings on opposite approaches to the trench. Return via Dispatch.
func _bots(side: int) -> Array:
	var bots := [["RAIL-12", _spawns[2], _route(-side, false)]]
	if GameConfig.is_tdm():
		bots.append(["EAST-12", _spawns[3], _route(-side, true)])
		bots.append(["WEST-12", _spawns[1], _route(side, true)])
	return bots


func _route(end: int, service: bool) -> Array[Vector3]:
	var x := 10.5 if service else -7.0
	var turn := 5.0 if service else -4.35
	var path: Array[Vector3] = []
	if service:
		path.append_array([Vector3(x, 0, 14 * end), Vector3(x, 0, -14 * end)])
	else:
		# Pass the outer face of the buffer before cutting into the car.
		for s in [end, -end]:
			var gate := [Vector3(-10.5, 0, 14 * s), Vector3(-10.5, 0, 7.6 * s), Vector3(x, 0, 7.6 * s)]
			if s != end:
				gate.reverse()
			path.append_array(gate)
	path.append_array([
		Vector3(turn, 0, -14 * end), Vector3(turn, 0, -6 * end),
		Vector3(end, 0, -5 * end), Vector3(end, 0, -1.4 * end),
		Vector3(-end, 0, 1.4 * end), Vector3(-end, 0, 5 * end),
		Vector3(turn, 0, 6 * end), Vector3(turn, 0, 14 * end),
	])
	return path


func _build_yard() -> void:
	# Leave openings in the pavement for a flush metal deck and the ramps.
	_box(Vector3(-13.5, -0.3, 0), Vector3(9, 0.6, 32), STEEL, "floor")
	_box(Vector3(-7, -0.3, 0), Vector3(4, 0.6, 12), STEEL, "grate")
	_box(Vector3(1.5, -0.3, 0), Vector3(13, 0.6, 32), STEEL, "floor")
	_box(Vector3(15.5, -0.3, 0), Vector3(5, 0.6, 32), STEEL, "floor")
	for s in [-1, 1]:
		_box(Vector3(-7, -0.3, 11 * s), Vector3(4, 0.6, 10), STEEL, "floor")
		_box(Vector3(10.5, -0.3, 14.5 * s), Vector3(5, 0.6, 3), STEEL, "floor")
		_box(Vector3(18.3 * s, 3, 0), Vector3(0.6, 6, 33), CONCRETE)
		_box(Vector3(0, 3, 16.3 * s), Vector3(36, 6, 0.6), CONCRETE)
		# Shelter each pair behind a buffer stop, leaving staggered wing gates.
		_box(Vector3(0, 1.5, 11 * s), Vector3(7, 3, 1), STEEL, "rust")
		_box(Vector3(0, 3.2, 13.5 * s), Vector3(8, 0.4, 5), STEEL, "rust")
		_box(Vector3(0, 2.7, 11 * s), Vector3(7.1, 0.14, 1.05), GOLD, "", true)
		_sign("<  MAIL" if s > 0 else "MAIL  >", Vector3(-2, 1.8, 11.53 * s), s)
		_sign("SERVICE  >" if s > 0 else "<  SERVICE", Vector3(2, 1.8, 11.53 * s), s)
		_box(Vector3(-7, 1.3, 9.6 * s), Vector3(4.6, 2.6, 1), STEEL, "rust")
		_sign("MAIL  /  12", Vector3(-7, 1.7, 10.13 * s), s)
		_sign("END A" if s > 0 else "END B", Vector3(0, 4.5, 15.95 * s), -s)
		for x in [-14, 15.5]:
			_box(Vector3(x, 1.25, s * 5), Vector3(3, 2.5, 2.5), STEEL, "rust")
			_box(Vector3(x, 0.55, s * 10), Vector3(2, 1.1, 2), CONCRETE)
		for z in range(-15, 16, 5):
			_box(Vector3(17.85 * s, 3, z), Vector3(0.3, 6.5, 0.45), STEEL, "rust")
			_box(Vector3(17.65 * s, 5, z), Vector3(0.14, 1, 0.2), ICE, "", true)
		# Twin tracks continue under the open-ended sorting car.
		for x in [-7, -12]:
			_box(Vector3(x + s * 0.8, 0.016, 0), Vector3(0.11, 0.03, 32), CONCRETE, "")
	# A parked freight wagon breaks the long outer sightline.
	_box(Vector3(-11.7, 1.6, 0), Vector3(4.6, 3.2, 6), STEEL, "rust")
	for z in range(-15, 16):
		_box(Vector3(-12, 0.005, z), Vector3(2.6, 0.01, 0.24), Color("453d39"), "")


## Rail signals, overhead power lines and a dispatch tower break the skyline.
## All trim is above the playable space or flush against solid walls.
func _build_signals() -> void:
	var iron := Color("252f40")
	_box(Vector3(0, 5.1, 0), Vector3(3.6, 2.7, 4), STEEL, "rust")
	for s in [-1, 1]:
		for x in [-14, -5]:
			_box(Vector3(x, 4.2, 9.6 * s), Vector3(0.24, 6.3, 0.24), iron, "rust")
		for y in [6.2, 7.1]:
			_box(Vector3(-9, y, 9.6 * s), Vector3(13, 0.18, 0.3), iron, "")
		for x in range(-15, -2, 2):
			_box(Vector3(x, 6.7, 9.6 * s), Vector3(0.12, 0.9, 0.12), iron, "")
		for x in [-12, -7]:
			_box(Vector3(x, 6.8, 0), Vector3(0.05, 0.05, 32), iron, "")
			_box(Vector3(x, 5.4, 9.6 * s), Vector3(0.72, 1.6, 0.4), iron, "")
			for y in [5.0, 5.7]:
				_box(Vector3(x, y, 9.6 * s), Vector3(0.4, 0.36, 0.43), MAIL if y > 5 else GOLD, "", true)
		_sign("12", Vector3(0, 5.25, 2.03 * s), s, 220)
		_box(Vector3(0, 4.1, 2.03 * s), Vector3(3.5, 0.12, 0.1), GOLD, "", true)
	_box(Vector3(0, 6.6, 0), Vector3(4.3, 0.3, 4.5), iron, "")
	_box(Vector3(1, 8, 0), Vector3(0.1, 3, 0.1), iron, "")
	_box(Vector3(1, 9.5, 0), Vector3(0.24, 0.4, 0.24), MAIL, "", true)


func _build_mail() -> void:
	# A short radius keeps the sorting machinery audible inside the car.
	if DisplayServer.get_name() != "headless":
		var sorter := AudioStreamPlayer3D.new()
		sorter.stream = load("res://assets/audio/detail/conveyor.ogg")
		sorter.bus = &"Ambience"
		sorter.position = Vector3(-7, 2, 0)
		sorter.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		sorter.volume_db = -7
		sorter.max_distance = 8
		add_child(sorter)
		sorter.play()
	_box(Vector3(-7, 3.45, 0), Vector3(4.6, 0.4, 12), STEEL, "rust")
	for s in [-1, 1]:
		_box(Vector3(-7 + 1.95 * s, 1.65, 0), Vector3(0.3, 3.3, 12), MAIL, "rust")
		_box(Vector3(-7 + 1.95 * s, 2.2, 0), Vector3(0.34, 0.2, 12), GOLD, "", true)
		for z in range(-5, 6, 2):
			_box(Vector3(-7 + 2.12 * s, 1.65, z), Vector3(0.12, 3.3, 0.15), STEEL, "")
		_box(Vector3(-7, 2.94, s * 5.85), Vector3(4, 0.64, 0.3), MAIL, "rust")
		_sign("MAIL CAR   /   12", Vector3(-7, 2.94, s * 6.03), s)
		_lamp(Vector3(-7, 2.6, s * 3), GOLD)
		_box(Vector3(-7, 3.2, s * 3), Vector3(2, 0.05, 0.2), GOLD, "", true)


func _build_service() -> void:
	_box(Vector3(10.5, -2.3, 0), Vector3(5, 0.6, 16), STEEL, "grate")
	for s in [-1, 1]:
		# Rotate around the ramp's top face so both seams meet exactly.
		var slope: float = -s * atan2(2.0, 5.0)
		var center := Vector3(10.5, -1, 10.5 * s) + Vector3.DOWN.rotated(Vector3.RIGHT, slope) * 0.2
		_box(center, Vector3(5, 0.4, sqrt(29)), STEEL, "grate", false, slope)
		# Screen both ramps until patrols are below rail level.
		_box(Vector3(6.9, 1.3, 10 * s), Vector3(1.8, 2.6, 5), STEEL, "rust")
		var x: float = 10.5 + s * 2.65
		_box(Vector3(x, -1.5, 0), Vector3(0.3, 3, 26), STEEL)
		_box(Vector3(x, 0.85, 0), Vector3(0.3, 1.7, 19), CONCRETE)
		_box(Vector3(x, 1.72, 0), Vector3(0.32, 0.06, 19), ICE, "", true)
		_box(Vector3(10.5, 1.48, 8 * s), Vector3(5, 0.7, 0.3), STEEL, "rust")
		_sign("SERVICE   /   DOWN", Vector3(10.5, 1.5, 8.18 * s), s)
		_lamp(Vector3(10.5, 0.9, 5 * s), ICE)
	_box(Vector3(10.5, 1.9, 0), Vector3(5.6, 0.4, 16), STEEL, "rust")


func _build_dispatch() -> void:
	_box(Vector3(-4, 1.35, 0), Vector3(2.1, 2.7, 2), STEEL, "rust")
	# Opposing half-walls hide the crate until the last corner.
	for s in [-1, 1]:
		_box(Vector3(1.9 * s, 1.65, 1.5 * s), Vector3(0.5, 3.3, 5), STEEL, "rust")
		_box(Vector3(0, 3, 3.7 * s), Vector3(4, 0.7, 0.4), STEEL, "rust")
		_box(Vector3(0.85 * s, 1.65, 3.1 * s), Vector3(2.1, 3.3, 0.45), STEEL, "rust")
		_sign("DISPATCH", Vector3(0, 3, 3.94 * s), s)
		_box(Vector3(1.9 * s, 2.4, 1.5 * s), Vector3(0.56, 0.1, 5.04), GOLD, "", true)
		_box(Vector3(5, 1.25, 3 * s), Vector3(3, 2.5, 1.2), STEEL, "rust")
	_box(Vector3(0, 3.55, 0), Vector3(4.6, 0.4, 8), STEEL, "rust")
	_lamp(Vector3(0, 2.6, 0), GOLD)


func _light_yard() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("182945")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("afcbff")
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_density = 0.011
	env.fog_light_color = Color("364a69")
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-52, -36, 0)
	moon.light_color = Color("b4d4ff")
	moon.light_energy = 1.4
	moon.shadow_enabled = _session.get_atmosphere_quality() != "low"
	add_child(moon)


func _lamp(pos: Vector3, tint: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = pos
	lamp.light_color = tint
	lamp.light_energy = 2.0
	lamp.omni_range = 7
	add_child(lamp)


func _sign(title: String, pos: Vector3, side: int, font_size := 68) -> void:
	var label := Label3D.new()
	label.position = pos
	label.rotation.y = PI if side < 0 else 0.0
	label.text = title
	label.font_size = font_size
	label.pixel_size = 0.005
	label.outline_size = 12
	add_child(label)


## Empty material kind means purely decorative trim, never a movement obstacle.
func _box(pos: Vector3, size: Vector3, tint: Color, kind := "concrete", glow := false, pitch := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = pos
	visual.rotation.x = pitch
	if kind.is_empty():
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		if glow:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		visual.material_override = mat
	else:
		visual.material_override = PBR.surface(kind, tint, 0.25, 0.72)
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation.x = pitch
		if kind == "grate":
			body.set_meta("audio_surface", "metal")
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		collision.shape = box
		body.add_child(collision)
		add_child(body)
	add_child(visual)
