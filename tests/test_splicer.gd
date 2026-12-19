extends SceneTree
## Run with Godot --headless --path . -s res://tests/test_splicer.gd in a disposable home.
var failures := 0
var arena: Node3D
var gc: Node


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	gc = root.get_node("GameConfig")
	var menu: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._on_mode_selected(2)
	for i in 4:
		await process_frame
	var selector: Button = menu._trials_btn
	check(selector.visible and not gc.support_enabled(), "classic by default")
	check(selector.focus_mode == Control.FOCUS_ALL and not selector.focus_neighbor_top.is_empty() and
		root.get_visible_rect().encloses(selector.get_global_rect()), "focusable Field Trials at 720p")
	menu._room_lookup_active = true
	menu._refresh_mode_widgets()
	menu.launch_support_trial(3)
	menu.open_field_trials()
	check(not menu.has_node("FieldTrials") and not gc.support_enabled(), "pending join blocks trial")
	menu._room_lookup_active = false
	menu.queue_free()
	await process_frame

	arena = Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var director: Node = load("res://scripts/wave_director.gd").new()
	arena.add_child(director)
	var classic: Array = director._build_wave_roster(4)
	check(classic.size() == 9 and not classic.has("splicer"), "classic wave intact")
	gc.support_trial = gc.SupportTrial.ARC
	check(director._build_wave_roster(4) == classic, "Arc alone keeps roster")
	gc.support_trial = gc.SupportTrial.BOTH
	for mode in ["ffa", "tdm"]:
		gc.game_mode = mode
		check(not gc.support_enabled() and director._build_wave_roster(4) == classic, mode + " ignores trials")
	gc.game_mode = "coop"
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_server(0, 1) == OK, "local host")
	root.multiplayer.multiplayer_peer = peer
	check(not gc.support_enabled() and director._build_wave_roster(4) == classic, "online host stays classic")
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer.close()
	var profile := root.get_node("ProfileManager")
	var stats: Dictionary = profile.get_career_stats()
	var last: String = profile.last_map_id
	var player: CharacterBody3D = load("res://scripts/player.gd").new()
	player.position = Vector3(30, 0, 30)
	arena.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player._spawn_protect_timer = 0.0
	var lanes: Array[Vector3] = []
	for i in 10:
		lanes.append(Vector3(i * 3, 0, -12))
	director.setup(lanes, [], arena)
	director._start_delay_timer.stop()
	director._current_wave = 3
	check(director.get_upcoming_wave_summary().counts.splicer == 1, "preview includes support")
	director._start_wave(4)
	director._spawn_timer.stop()
	for i in 10:
		director._on_spawn_timer_timeout()
	var bots: Array = director._active_bots.duplicate()
	check(bots.size() == 8 and director._spawn_queue.size() == 1 and director._total_in_wave == 9, "real wave respects cap")
	check(bots.filter(func(b): return b.bot_tier == "splicer").size() == 1, "one replacement")
	for bot in bots:
		bot.set_physics_process(false)
	var support: CharacterBody3D = bots[1]
	var ally: CharacterBody3D = bots[0]
	var link: Node = support.repair
	support.position = Vector3.ZERO
	ally.position = Vector3(4, 0, 0)
	ally.armor = 0.0
	await physics_frame
	await physics_frame
	check(link.tick(0.01) and link.cable.visible and link.tone.playing and
		is_equal_approx(link.tone.stream.get_length(), 2.0), "visible and audible repair")
	link.tick(1.99)
	check(ally.armor == 0.0, "no partial repair")
	link.tick(0.02)
	check(ally.armor == 35.0 and not link.cable.visible, "two-second repair")
	link.tick(5.1)
	support.apply_damage(1.0, false, false, null)
	check(not link.cable.visible and not link.tone.playing, "shooting Splicer cuts link")
	link.tick(3.1)
	ally.apply_damage(1.0, false, false, null)
	check(not link.cable.visible and link.elapsed == 0.0, "shooting recipient cuts link")
	link.tick(3.1)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.25, 4, 4)
	wall.add_child(shape)
	wall.position = Vector3(2, 1, 0)
	arena.add_child(wall)
	await physics_frame
	await physics_frame
	check(not link.tick(2.1) and ally.armor < 35.0, "cover interrupts even on completion frame")
	var weapon: Node = player.weapon_manager
	weapon.switch_slot(5)
	check(weapon.weapons[5].name == "ARC CLAMP", "slot five identifies clamp")
	weapon._quick_tactical(5)
	var clamp: RigidBody3D = arena.get_child(-1)
	clamp.set_physics_process(false)
	clamp.freeze = true
	clamp.position = Vector3(0, 1, 0)
	check(clamp.has_method("_nearest") and weapon.weapons[5].mag == 0, "real throw consumes frag slot")
	ally._windup_timer = 0.3
	check(clamp._nearest(clamp.position, 5.5) == null, "cover blocks Arc")
	check(clamp._nearest(Vector3.UP * support.EYE_HEIGHT, 5.0, support) == null, "chain cannot pass through cover")
	gc.support_trial = gc.SupportTrial.SPLICER
	ally.apply_clamp()
	check(ally._windup_timer > 0.0, "Splicer alone disables clamp")
	gc.support_trial = gc.SupportTrial.BOTH
	wall.queue_free()
	await process_frame
	await physics_frame
	link.tick(3.1)
	bots[2].position = Vector3(0, 0, 4.5)
	bots[2]._windup_timer = 0.3
	clamp._physics_process(0.1)
	check(not link.cable.visible and ally._windup_timer == 0.0 and bots[2]._windup_timer > 0.0, "repair plus one visible charge only")
	var boss: CharacterBody3D = load("res://scenes/biomech_bot.tscn").instantiate()
	boss.no_respawn = true
	boss.bot_tier = "juggernaut"
	arena.add_child(boss)
	boss.set_physics_process(false)
	boss._entry_timer = 0.0
	boss._windup_timer = 0.2
	boss.apply_clamp()
	check(boss._windup_timer == 0.0 and boss.arc_immunity > 0.0, "boss loses burst")
	boss._windup_timer = 0.2
	boss.apply_clamp()
	check(boss._windup_timer > 0.0, "boss resists repeat")
	check(boss._aura_mat.emission.b > 0.9, "immunity lights the boss ring")
	boss.arc_immunity = 0.01
	boss._physics_process(0.02)
	check(boss.arc_immunity == 0.0 and boss._aura_mat.emission.b < 0.9, "immunity expires")
	bots[7].apply_damage(10000.0, false, false, null)
	check(director._active_bots.size() == 8 and director._spawn_queue.is_empty(), "death feeds final slot")
	profile.record_match_result(30, 2, true, "foundry_09")
	check(profile.get_career_stats() == stats and profile.last_map_id == last, "no career or Continue changes")
	arena.queue_free()
	await process_frame
	menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	check(not gc.support_enabled(), "returning to menu resets trial")
	await process_frame
	await process_frame
	menu._on_mode_selected(2)
	gc.round_preset = "short"
	menu.open_field_trials()
	var picker := menu.get_node("FieldTrials")
	picker.find_child("Support", true, false).pressed.emit()
	picker.find_child("Both", true, false).pressed.emit()
	await scene_changed
	await process_frame
	check(gc.wave_limit() == 10 and gc.support_enabled() and current_scene.has_node("WaveDirector") and profile.last_map_id == last,
		"Deploy enters a real arena without replacing Continue")
	current_scene.queue_free()
	await create_timer(0.2).timeout
	quit(1 if failures else 0)
