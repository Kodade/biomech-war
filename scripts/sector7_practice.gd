extends "res://scripts/sector7_guide.gd"
## Offline Sector 7 drill. The normal player, weapons and pickup areas own all grants.
const Weapons := preload("res://scripts/weapon_manager.gd")
const BURST_HEAT := 2 * Weapons.PLASMA_HEAT_PER_SHOT
const CRATES := [1, 5, 0] # West vest, tunnel supplies, overpass power weapons.
const TITLES := ["WEST VEST", "TUNNEL AMMO", "OVERPASS POWER CRATE", "RPG-7", "PHASE-40"]
enum Step { VEST, AMMO, POWER, ROCKET, BURST, DONE }
enum Choice { SKIRMISH, RETRY, MENU }

var step := Step.VEST
var elapsed := 0.0
var _session: Node
var _weapons: Weapons
var _defs: Array
var _crate: Area3D
var _burst_heat := 0.0
var _leaving := false
var _options := ProfileManager.deployment_options


func start(session: Node, player: CharacterBody3D, definitions: Array) -> void:
	_session = session
	_player = player
	_weapons = player.weapon_manager
	_defs = definitions
	_build_guide()
	if _options.unguided:
		# Opposite courtyard, facing into the arena. Only the power crate is live.
		step = Step.POWER
		player.global_position = session.get_player_spawn_points()[-1]
		player.spawn_position = player.global_position
		player.rotation.y = PI
		_marker.hide()
	else:
		_weapons.weapon_fired.connect(_on_shot)
		_build_grid()
	_spawn_objective()


## Spawn only the current crate. Visiting the tunnel early cannot start its cooldown.
func _spawn_objective() -> void:
	var id: int = CRATES[step]
	_crate = _session.add_pickup(_defs[id][0], _defs[id][1], id)
	# Pickup's own body_entered handler runs first. Only a successful grant consumes it.
	_crate.body_entered.connect(_on_contact)
	if _options.unguided:
		# HUD scans this group for radar blips. Collision still grants the pickup.
		_crate.remove_from_group("pickup")
		set_physics_process(false)
	else:
		_route()


func _on_contact(body: Node3D) -> void:
	if body != _player or _crate._active:
		return
	_crate.queue_free()
	if _options.unguided:
		_options.last_crate_seconds = elapsed
		ProfileManager.save_profile()
		_finish()
		return
	step += 1
	# Wait until physics has finished flushing contacts before adding new bodies.
	if step <= Step.POWER:
		_spawn_objective.call_deferred()
	else:
		_marker.hide()
		_session.spawn_bots.call_deferred([["RECRUIT", Vector3(15, 4.6, 0),
			[Vector3(15, 4.4, 0), Vector3(10, 4.4, 1)]]])


func _on_shot(_recoil: float) -> void:
	if step == Step.ROCKET and _weapons.current_slot == 4:
		step = Step.BURST
	elif step == Step.BURST and _weapons.current_slot == Weapons.SLOT_PLASMA:
		_burst_heat = _weapons.weapons[Weapons.SLOT_PLASMA].heat


func _process(delta: float) -> void:
	if step == Step.DONE:
		return
	elapsed += delta
	if _options.unguided:
		_header.text = "UNGUIDED   /   Find the power crate"
		if _options.show_timer:
			_header.text += "   /   %s   •   Target 1:00" % _clock()
		return
	if _player.is_dead():
		_marker.hide()
		_header.text = "PRACTICE   /   Respawning • Keep your progress"
		return
	if step == Step.BURST and _burst_heat >= BURST_HEAT:
		var plasma: Dictionary = _weapons.weapons[Weapons.SLOT_PLASMA]
		if not plasma.overheated and plasma.heat <= _burst_heat - Weapons.PLASMA_HEAT_PER_SHOT:
			_finish()
			return
	if step <= Step.POWER:
		_show_marker()
	_header.text = "PRACTICE   /   %d of 5   •   %s" % [step + 1, TITLES[step]]
	if _options.show_timer:
		_header.text += "   /   %s   •   Target 1:30" % _clock()
	_header.text += "\n" + _hint()


func _clock() -> String:
	return "%d:%02d" % [int(elapsed / 60), int(elapsed) % 60]


func _hint() -> String:
	var pad: bool = _player.using_gamepad
	match step:
		Step.VEST:
			return "Move with %s • Walk into the blue-striped crate for 100 armor" % GameConfig.controls.movement(pad)
		Step.AMMO:
			return "Under the overpass • Amber-striped crate refills ammo and throwables"
		Step.POWER:
			return _direction
		Step.ROCKET:
			return "Recruit on deck • Fire from range to avoid splash • %s" % _weapon_hint("slot_4", pad)
		_:
			if _burst_heat >= BURST_HEAT:
				return "Release fire to cool • 100% heat locks the rifle"
			return "%s • Fire a short burst, then release to cool" % _weapon_hint("slot_9", pad)


func _weapon_hint(action: String, pad: bool) -> String:
	var controls := GameConfig.controls
	var equip := controls.label(action, pad)
	if equip == "—":
		equip = "%s/%s" % [controls.label("weapon_prev", pad), controls.label("weapon_next", pad)]
	return "%s to equip, %s to fire" % [equip, controls.label("fire", pad)]


func _physics_process(_delta: float) -> void:
	if step <= Step.POWER and Engine.get_physics_frames() % 6 == 0 and is_instance_valid(_crate):
		_route()


func _route() -> void:
	var pos := _player.global_position
	var goal := _crate.global_position
	if step == Step.POWER:
		if pos.y >= 4.0 and absf(pos.x) <= 18 and absf(pos.z) < 4:
			_direction = "Upper deck • Red-striped crate grants RPG-7 and Phase-40"
			_next_point = goal
			return
		if absf(pos.z) < 2.7 and absf(pos.x) >= 17 and (absf(pos.x) >= 25 or pos.y > 0.4):
			_direction = "Climb to the upper deck • Jump at the lips with %s" % GameConfig.controls.label("jump", _player.using_gamepad)
			_next_point = Vector3(signf(pos.x) * 16, 4.4, 0)
			return
		_direction = "Leave the tunnel • Go around to the foot of the west ramp"
		goal = Vector3(-27, 0, 0)
	elif pos.y > 3.6 and absf(pos.z) < 4:
		_next_point = Vector3(pos.x, 0, 6)
		return

	_ground_path(pos, goal)


func _build_guide() -> void:
	_build_labels()
	_header.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var half_width := 460 if ProfileManager.comfort.large_text else 360
	_header.offset_left = -half_width
	_header.offset_right = half_width
	_header.offset_top = 8
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_marker.add_theme_color_override("font_color", Color("#FFC759"))


func _input(event: InputEvent) -> void:
	# Completion owns the pause. Esc and Start must never toggle the player's menu.
	if step == Step.DONE and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu")):
		get_viewport().set_input_as_handled()


func _finish() -> void:
	if step == Step.DONE:
		return
	step = Step.DONE
	_header.hide()
	_marker.hide()
	_player.hud.hide()
	_player.hud.process_mode = Node.PROCESS_MODE_DISABLED
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var shade := ColorRect.new()
	shade.color = Color("#0A0F1AEB")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hud: CanvasLayer = _player.hud
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", hud._make_panel_style(Color("0c1727f7"), Color("546b83"), 6, 26, 20))
	center.add_child(panel)
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 14)
	panel.add_child(choices)
	var result := Label.new()
	result.text = "SECTOR 7   /   CRATE FOUND" if _options.unguided else "SECTOR 7   /   PRACTICE COMPLETE"
	if _options.show_timer:
		result.text += "\n%.2f s   •   Target 60 s" % elapsed if _options.unguided else "\n%s   •   Target 1:30" % _clock()
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud._apply_display_font(result)
	result.add_theme_font_size_override("font_size", 28)
	choices.add_child(result)
	var titles := ["Start Skirmish  •  4 min FFA  •  First to 10", "Retry Practice", "Main Menu"]
	var colors := [Color(0.12, 0.36, 0.44), Color(0.14, 0.32, 0.48), Color(0.28, 0.14, 0.16)]
	var buttons: Array[Button] = []
	for choice in range(titles.size()):
		var button: Button = hud._make_tactical_button(titles[choice], colors[choice])
		var focus: StyleBoxFlat = button.get_theme_stylebox("focus")
		focus.border_color = Color("#FFC759")
		focus.set_border_width_all(3)
		button.custom_minimum_size.y = 48
		choices.add_child(button)
		button.pressed.connect(_leave.bind(choice))
		buttons.append(button)
	for i in buttons.size():
		var button := buttons[i]
		button.focus_neighbor_top = button.get_path_to(buttons[i - 1])
		button.focus_neighbor_bottom = button.get_path_to(buttons[(i + 1) % buttons.size()])
		button.focus_previous = button.focus_neighbor_top
		button.focus_next = button.focus_neighbor_bottom
	buttons[Choice.SKIRMISH].grab_focus()


func _leave(choice: int) -> void:
	if _leaving:
		return
	_leaving = true
	MatchManager.stop_match()
	if choice == Choice.MENU:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	if choice == Choice.SKIRMISH:
		GameConfig.begin_skirmish()
	await Deployment.begin("Sector 7 Ruins")
	get_tree().paused = false
	get_tree().reload_current_scene()
