extends "res://scripts/sector7_guide.gd"
## Timed, unarmed Practice variant. Only the player can advance the route.
const Rules := preload("res://scripts/route_rules.gd")
const RoutePanel := preload("res://scripts/route_panel.gd")
var code: String
var order: Array[int]
var splits: Array[int] = []
var trace := PackedVector2Array()
var _positions: Array[Vector3] = []
var _beacon := MeshInstance3D.new()
var _radius: float
var _ticks := 0
var _leaving := false


func start(player: CharacterBody3D, definitions: Array, route_code: String) -> void:
	_player = player
	_player.weapon_manager.process_mode = Node.PROCESS_MODE_DISABLED
	_player.weapon_manager.hide()
	_player.camera.get_node("FPSleeves").hide()
	# The guide and pause HUD take turns. Keep the lens below both so that
	# projected gates line up and the pause preview still responds to tuning.
	var lens := CanvasLayer.new()
	lens.layer = _player.hud.layer - 1
	add_child(lens)
	_player.hud._filter.reparent(lens, false)
	_player.hud.hide()
	code = route_code
	order = Rules.gates(code)
	for id in order:
		_positions.append(definitions[id][0])
	_radius = 0.9 if code.contains("-X-") else 1.6
	trace.append(_point(player.global_position))
	_build_grid()
	_build_labels()
	_header.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_header.offset_left = -360
	_header.offset_right = 360
	_header.offset_top = 8
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_marker.add_theme_color_override("font_color", RoutePanel.AMBER)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = _radius
	cylinder.bottom_radius = _radius
	cylinder.height = 2.2
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color("ffc75975")
	cylinder.material = material
	_beacon.mesh = cylinder
	get_parent().add_child(_beacon)
	_target()


func _notification(what: int) -> void:
	if what not in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED] or not is_instance_valid(_player):
		return
	if splits.size() < order.size():
		_player.hud.visible = what == NOTIFICATION_PAUSED
		visible = not _player.hud.visible


func _target() -> void:
	var goal := _positions[splits.size()]
	_beacon.global_position = goal + Vector3.UP
	var pos := _player.global_position
	if goal.y > 4:
		if pos.y >= 4 and absf(pos.x) <= 18 and absf(pos.z) < 4:
			_direction = "Upper deck • Cross the amber beacon"
			_next_point = goal
			return
		if absf(pos.z) < 2.7 and absf(pos.x) >= 17 and (absf(pos.x) >= 25 or pos.y > 0.4):
			_direction = "Climb the ramp • Jump at both lips [%s]" % GameConfig.controls.label("jump", _player.using_gamepad)
			_next_point = Vector3(signf(pos.x) * 16, 4.4, 0)
			return
		_direction = "Overpass • Approach the foot of the west ramp"
		goal = Vector3(-27, 0, 0)
	else:
		_direction = "Below the overpass" if order[splits.size()] == 5 else "Ground level • Follow the bends"
		if pos.y > 3.6 and absf(pos.z) < 4:
			_next_point = Vector3(pos.x, 0, 6)
			return
	_ground_path(pos, goal)
	# The grid rounds to whole meters. A straight row can clear cover while
	# the player's capsule still clips its corner. Step onto the row first.
	var travel := _next_point - pos
	travel.y = 0
	if travel.length_squared() > 1 and _player.test_move(_player.global_transform, travel):
		if roundf(pos.z) == _next_point.z:
			_next_point.x = pos.x
		elif roundf(pos.x) == _next_point.x:
			_next_point.z = pos.z


func _point(pos: Vector3) -> Vector2:
	return Vector2(pos.x, pos.z)


func _physics_process(_delta: float) -> void:
	if splits.size() == order.size():
		return
	var pos := _player.global_position
	var here := _point(pos)
	if _ticks == 0 and here.distance_to(trace[0]) < 0.001:
		return
	_ticks += 1
	var goal := _positions[splits.size()]
	# Never count the tunnel and the deck as the same gate.
	var hit := absf(pos.y - goal.y) < 1.5 and here.distance_to(_point(goal)) <= _radius
	if hit or here.distance_to(trace[-1]) >= 0.8:
		trace.append(here)
	if hit:
		splits.append(_time_ms())
		AudioManager.play_menu_cue()
		if splits.size() == order.size():
			_finish()
			return
	if hit or _ticks % 6 == 0:
		_target()


func _time_ms() -> int:
	return roundi(_ticks * 1000.0 / Engine.physics_ticks_per_second)


func _process(_delta: float) -> void:
	if splits.size() == order.size():
		return
	_show_marker()
	var hint := _direction
	if _ticks == 0:
		hint = "Move to start • Cross each amber beacon"
	_header.text = "GATE %d / %d    •    %s    /    %s\n%s" % [
		splits.size() + 1, order.size(), Rules.NAMES[order[splits.size()]].to_upper(),
		Rules.clock(_time_ms()), hint]


func _finish() -> void:
	_header.hide()
	_marker.hide()
	_player.hud.hide()
	_player.hud.process_mode = Node.PROCESS_MODE_DISABLED
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var panel := RoutePanel.new()
	add_child(panel)
	var prior := Rules.best(code)
	var saved := Rules.record(code, splits[-1])
	panel.caption("ROUTE COMPLETE    /    " + Rules.clock(splits[-1]), 26, RoutePanel.ICE)
	var verdict := "First finish"
	if prior:
		verdict = "New best" if splits[-1] < prior else "Best  " + Rules.clock(prior)
		verdict += "    (%+.3f s)" % ((splits[-1] - prior) / 1000.0)
	panel.caption(code + "    •    " + (verdict if saved else "Could not save time"))
	panel.plate()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	panel.column.add_child(row)
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(224, 224)
	row.add_child(chart)
	chart.draw.connect(_draw_route.bind(chart))
	var times := Label.new()
	times.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	times.add_theme_font_size_override("font_size", 17)
	times.text = "GATE    /    ELAPSED\n"
	for i in splits.size():
		times.text += "\n%d   %s    •    %s" % [i + 1, Rules.NAMES[order[i]], Rules.clock(splits[i])]
	row.add_child(times)
	panel.button("Replay same route", _leave.bind(true))
	panel.button("Main menu   /   Restore setup", _leave.bind(false))
	panel.wire(_leave.bind(false))


func _draw_route(chart: Control) -> void:
	var center := chart.size / 2
	chart.draw_rect(Rect2(Vector2.ZERO, chart.size), Color("05080d"))
	chart.draw_rect(Rect2(center - Vector2(63, 14), Vector2(126, 28)), Color("24385f"))
	var path := PackedVector2Array()
	for point in trace:
		path.append(center + point * 3.5)
	chart.draw_polyline(path, RoutePanel.ICE, 2, true)
	chart.draw_circle(path[0], 4, Color("73f299"))
	for i in order.size():
		var at := center + _point(_positions[i]) * 3.5
		# Separate the two labels at the overpass.
		if order[i] == 0 or order[i] == 5:
			at.y += -11 if order[i] == 0 else 11
		chart.draw_circle(at, 10, RoutePanel.AMBER)
		chart.draw_string(ThemeDB.fallback_font, at + Vector2(-5, 5), str(i + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("05080d"))


func _leave(replay: bool) -> void:
	if _leaving:
		return
	_leaving = true
	MatchManager.stop_match()
	if replay:
		await Deployment.begin("Sector 7 Ruins")
		get_tree().paused = false
		get_tree().reload_current_scene()
	else:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main.tscn")
