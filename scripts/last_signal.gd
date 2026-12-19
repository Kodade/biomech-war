extends "res://scripts/bio_vault.gd"
## Offline, two-room operation. Only the shell is shared with the arena session.
const Station = preload("res://scripts/last_signal_station.gd")
const Overlay = preload("res://scripts/last_signal_overlay.gd")
const Player = preload("res://scripts/player.gd")
const Bot = preload("res://scripts/biomech_bot.gd")
const START := Vector3(0, 0.2, 4)
const RELAY := Vector3(0, 0, -20)
const RANGE := 1.8
const HOLD_RADIUS := 3.2
enum Stage { COPY, CHOOSE, COLLECT, CARRY, DEFEND, END }

var stage := Stage.COPY
var player: Player
var overlay: Overlay
var iris: Station
var repairs: Station
var press: Station
var core: Station
var relay: Station
var gate: StaticBody3D
var shortcut := false
var route := "Iris data pending"
var revives := 2
var away := 0.0
var boss: Bot
var escort: Bot
var _dead := false
var _guard_sent := false
var _next_point: Vector3
var _repair_tag: Label3D
var _dropped := false
# Keep the actual bends through the doors for the trip back after a death.
var _trail: Array[Vector3] = [Vector3.ZERO]
var _recovery_index := 0
var _previous: Dictionary
var _kit: Dictionary
var _slot: int


func _ready() -> void:
	if not GameConfig.begin_last_signal():
		get_tree().call_deferred("change_scene_to_file", "res://scenes/main.tscn")
		return
	_previous = {
		"kills": GameConfig.kills, "deaths": GameConfig.deaths,
		"clock": MatchManager.is_processing(),
	}
	# Use solo combat bookkeeping without a survival director or a match timeout.
	_build_vault()
	_seal_routes()
	_session.apply_arena_acoustics()
	MatchManager.start_match()
	MatchManager.set_process(false)
	player = Player.new()
	player.name = "Player_1"
	player.position = START
	add_child(player)
	player.hud._ffa_match_bar.hide()
	overlay = Overlay.new()
	add_child(overlay)
	overlay.use_requested.connect(_use)
	iris = _station("01   /   COPY IRIS", Vector3.ZERO)
	repairs = _station("REPAIRS   /   NO HEALER", Vector3(-4, 0, -3))
	press = _station("PRESS   /   SHORTCUT", Vector3(4, 0, -3), Station.GOLD)
	core = _station("SIGNAL CORE", Vector3(0, 0, -4), Station.GOLD)
	relay = _station("02   /   CRYO RELAY", RELAY, Station.ICE, HOLD_RADIUS)
	_refresh()


func _exit_tree() -> void:
	if _previous.is_empty():
		return
	MatchManager.stop_match()
	MatchManager.set_process(_previous.clock)
	GameConfig.clear_solo_session()
	GameConfig.kills = _previous.kills
	GameConfig.deaths = _previous.deaths
	Player.clear_recent_deaths()
	get_tree().paused = false


func _seal_routes() -> void:
	# Leave the west loop open. The central cryo shutter is the press bypass.
	for point in [Vector3(0, 1.5, 6), Vector3(-11, 1.5, 9), Vector3(11, 1.5, 9),
			Vector3(11, 1.5, -9), Vector3(0, 1.5, -9)]:
		_add_block(point, Vector3(3.2, 3, 0.35), _ceiling_mat, "metal")
	gate = get_child(-1)
	var warning := Label3D.new()
	warning.text = "///   PRESS INTERLOCK   ///"
	warning.modulate = Station.GOLD
	warning.position.z = 0.19
	warning.pixel_size = 0.005
	gate.add_child(warning)
	for x in [-18, 18]:
		for z in [0, -14]:
			_add_block(Vector3(x, 1.5, z), Vector3(0.35, 3, 3.2), _ceiling_mat, "metal")


func _station(title: String, point: Vector3, tint := Station.ICE, radius := 0.65) -> Station:
	var station := Station.new()
	station.position = point
	station.setup(title, tint, radius)
	add_child(station)
	return station


func get_player_spawn_points() -> Array[Vector3]:
	if stage == Stage.DEFEND:
		return [Vector3(0, 0.2, -22)]
	return [START]


func _near(target: Node3D) -> bool:
	return player.position.distance_to(target.position) <= RANGE


func _use() -> void:
	if player.is_dead() or stage == Stage.END:
		return
	match stage:
		Stage.COPY:
			if not _near(iris):
				return
			stage = Stage.CHOOSE
			route = "Iris copied   /   Choose one switch"
		Stage.CHOOSE:
			if not _near(repairs) and not _near(press):
				return
			shortcut = _near(press)
			if shortcut:
				gate.queue_free()
			route = "Shortcut open   /   Enforcer removed" if shortcut else "West loop   /   Splicer removed"
			stage = Stage.COLLECT
		Stage.COLLECT:
			if not _near(core):
				return
			_carry()
		Stage.CARRY:
			if not _near(relay):
				return
			_restore_kit()
			_start_defense()
		_:
			return
	AudioManager.play_menu_cue(true)
	_refresh()


func _carry() -> void:
	stage = Stage.CARRY
	_dropped = false
	var guns = player.weapon_manager
	_slot = guns.current_slot
	guns.switch_slot(3)
	# Quick throws read magazine counts independently of normal slot cycling.
	for slot in guns.weapons:
		var w: Dictionary = guns.weapons[slot]
		_kit[slot] = [w.unlocked, w.mag]
		if slot != 3:
			w.unlocked = false
			w.mag = 0
	if not _guard_sent:
		_guard_sent = true
		var guard := _spawn("Sentinel", "standard", Vector3(-7, 0.2, -11))
		guard.patrol_waypoints.assign([Vector3(0, 0, -12), Vector3(-10, 0, -12)])
		guard._build_route()


func _restore_kit() -> void:
	var guns = player.weapon_manager
	for slot in _kit:
		if slot != 3:
			guns.weapons[slot].unlocked = _kit[slot][0]
			guns.weapons[slot].mag = _kit[slot][1]
	_kit.clear()
	guns.switch_slot(_slot)


func _spawn(title: String, tier: String, point: Vector3) -> Bot:
	var bot := Bot.new()
	bot.name = title
	bot.bot_name = title.to_upper()
	bot.position = point
	bot.bot_tier = tier
	bot.team_id = GameConfig.TEAM_BIOMECH
	bot.no_respawn = true
	bot.patrol_waypoints.assign([point, RELAY])
	add_child(bot)
	return bot


func _start_defense() -> void:
	stage = Stage.DEFEND
	player.weapon_manager.resupply_ammo()
	player.heal_between_waves(100, 100)
	# Players normally dock facing the back wall. Face the breach before contact.
	player.look_at(Vector3(0, player.position.y, -11))
	player.head_pivot.rotation.x = 0
	boss = _spawn("Juggernaut", "juggernaut", Vector3(0, 0.2, -11))
	if shortcut:
		escort = _spawn("Splicer", "standard", Vector3(7, 0.2, -12))
		_repair_tag = Label3D.new()
		_repair_tag.text = "+  SPLICER"
		_repair_tag.modulate = Station.GOLD
		_repair_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_repair_tag.position.y = 2.2
		escort.add_child(_repair_tag)
	else:
		escort = _spawn("Enforcer", "enforcer", Vector3(-7, 0.2, -12))


func _alive(bot) -> bool:
	return is_instance_valid(bot) and not bot.is_dead()


func _process(delta: float) -> void:
	super(delta)
	if not is_instance_valid(player) or stage == Stage.END:
		return
	if player.is_dead() and not _dead:
		_dead = true
		if revives == 0:
			_finish(false, "No revives left")
			return
		revives -= 1
		if stage == Stage.CARRY:
			_restore_kit()
			core.position = Vector3(player.position.x, 0, player.position.z)
			_dropped = true
			_recovery_index = 0
			core.caption.text = "RECOVER CORE"
			stage = Stage.COLLECT
	elif _dead and not player.is_dead():
		_dead = false
		player.hud.show_toast("BIO-VAULT   /   LINK RESTORED", 1.5)
	if not _dead and (stage == Stage.CARRY or (stage == Stage.COLLECT and not _dropped)):
		if player.is_on_floor() and player.position.distance_to(_trail[-1]) > 1.0:
			_trail.append(player.position)
	if stage == Stage.DEFEND and not _dead:
		if not _alive(boss) and not _alive(escort):
			_finish(true, "Cryo relay secured")
			return
		if is_instance_valid(_repair_tag):
			_repair_tag.visible = _alive(boss) and _alive(escort)
		if shortcut and _alive(boss) and _alive(escort):
			boss.hp = minf(boss._max_hp, boss.hp + 9 * delta)
		away = away + delta if player.position.distance_to(RELAY) > HOLD_RADIUS else 0.0
		if away >= 10:
			_finish(false, "Relay abandoned")
			return
	_refresh()


func _finish(won: bool, reason: String) -> void:
	stage = Stage.END
	overlay.show_panel("SIGNAL SENT" if won else "SIGNAL LOST", reason + "    •    " + route)


func _refresh() -> void:
	iris.visible = stage == Stage.COPY
	repairs.visible = stage == Stage.CHOOSE
	press.visible = repairs.visible
	core.visible = stage == Stage.COLLECT
	relay.visible = stage in [Stage.CARRY, Stage.DEFEND]
	overlay.banner.text = "LAST SIGNAL    //    %s    •    %d REVIVES" % [route, revives]
	var prompt := ""
	_next_point = iris.position
	match stage:
		Stage.COPY:
			prompt = "Copy iris data"
		Stage.CHOOSE:
			overlay.objective.text = overlay.use_hint + "   Repairs: no healer   /   Press: no Enforcer"
			return
		Stage.COLLECT:
			_next_point = core.position
			prompt = "Take core   /   1911 only" if not _dropped else "Recover dropped core"
			if _dropped and not _dead and not _near(core):
				while _recovery_index < _trail.size() and player.position.distance_to(_trail[_recovery_index]) < 1.2:
					_recovery_index += 1
				if _recovery_index < _trail.size():
					_next_point = _trail[_recovery_index]
		Stage.CARRY:
			_next_point = RELAY
			prompt = "Dock at cryo relay   /   1911 only"
			if player.position.z > -9.6:
				if shortcut:
					_next_point = Vector3(0, 0, -11)
					prompt = "1911 only   /   Center shutter"
				elif player.position.x > -6 and player.position.z < -6:
					_next_point = Vector3(-11, 0, -7.5)
					prompt = "1911 only   /   Follow hall west"
				elif player.position.x > -7.1:
					_next_point = Vector3(-7.5, 0, 0)
					prompt = "1911 only   /   West exit"
				else:
					_next_point = Vector3(-11, 0, -11)
					if player.position.x > -9.8 and player.position.z < -7:
						_next_point = Vector3(-11, 0, -7.5)
					prompt = "1911 only   /   West cryo door"
			elif player.position.x < -5 and player.position.z > -13:
				_next_point = Vector3(0, 0, -12)
				prompt = "1911 only   /   Pass between tanks"
		Stage.DEFEND:
			relay.caption.text = ""
			if away > 0:
				overlay.objective.text = "RETURN TO RELAY   /   %d s" % ceili(10 - away)
			elif shortcut and _alive(escort) and _alive(boss):
				overlay.objective.text = "Hold ring   /   Kill Splicer to stop Juggernaut repairs"
			else:
				var threat := "Juggernaut" if _alive(boss) else ""
				if _alive(escort):
					threat += (" + " if threat else "") + String(escort.name)
				overlay.objective.text = "Hold ring   /   Eliminate " + threat
			return
	overlay.objective.text = _bearing(_next_point) + "    " + prompt


## Keep guidance readable even when the world beacon is behind the camera.
func _bearing(point: Vector3) -> String:
	var local := player.to_local(point)
	if local.length() <= RANGE and (stage != Stage.CARRY or point == RELAY) and (not _dropped or point == core.position):
		return overlay.use_hint
	var direction := "AHEAD"
	if local.z > absf(local.x):
		direction = "BEHIND"
	elif absf(local.x) > -local.z * 0.35:
		direction = "LEFT" if local.x < 0 else "RIGHT"
	return "%s   %d m" % [direction, ceili(local.length())]
