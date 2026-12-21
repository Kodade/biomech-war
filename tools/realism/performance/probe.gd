extends SceneTree

const Smoke = preload("res://scripts/projectile_smoke.gd")
const Visibility = preload("res://tests/throwable_visibility.gd")
const ROUTE = [
	[0, 24, 0, -22, 0, 0],
	[-15, 7, -15, -8, 0, 1.57],
	[-14, 14, 14, 14, 4, 0],
	[0, 14, 0, -14, 4, 0],
	[15, 9, 15, -9, 0, -1.57],
	[24, -17, 24, -25, 0, 1.57]
]
var stage = OS.get_environment("QA_STAGE")
var full_kit = stage in ["F", "H"]
var arenas = OS.get_environment("QA_ARENAS") == "1"
var output = OS.get_environment("QA_OUT") + "/" + OS.get_environment("QA_NAME")
var modern := OS.get_cmdline_user_args().has("--realism")
var mode = OS.get_environment("QA_MODE")
var brief = mode == "smoke"
var report = {"valid": true, "events": [], "runs": []}
var config
var next_cloud := 0


func _initialize():
	if mode not in ["smoke", "events", "warm", "stress"]:
		quit(2)
		return
	run.call_deferred()


func run():
	config = root.get_node("GameConfig")
	if not OS.get_user_data_dir().begins_with(OS.get_environment("HOME") + "/") or DisplayServer.get_name() == "headless":
		quit(2)
		return
	if not brief:
		config.fullscreen = true
		root.mode = Window.MODE_FULLSCREEN
	await create_timer(2).timeout
	config.graphics.scale_percent = 40
	config.graphics.msaa = Viewport.MSAA_2X
	config.graphics.apply(root)
	config.bodycam_filter = true
	config.starting_primary = "AR-15"
	report.seed = 10299
	report.warmup_s = 4 if brief else 15
	report.cap = Engine.max_fps
	report.bodycam = config.bodycam_filter
	report.driver = RenderingServer.get_current_rendering_driver_name()
	report.engine = Engine.get_version_info().string
	report.gpu = RenderingServer.get_video_adapter_name()
	report.renderer = RenderingServer.get_current_rendering_method()
	report.screen = str(DisplayServer.screen_get_size())
	report.stage = stage
	report.sha = OS.get_environment("QA_SHA")
	report.mode = mode
	report.args = OS.get_cmdline_user_args()
	report.arenas = {}
	report.focus_lost = not root.has_focus()
	root.focus_exited.connect(on_focus_lost)
	if brief or mode == "events":
		for skin in ["Human Resistance"] if stage == "D" else ["Human Resistance", "Biomech Infiltrator"]:
			config.character_skin = skin
			await events(false)
			if full_kit:
				await events(true)
		config.character_skin = "Human Resistance"
	if brief or mode == "warm":
		await measure(false, 2 if brief else 60)
	if brief or mode == "stress":
		await measure(true, 2 if brief else 600)
	if arenas:
		await check_arenas()
	var file = FileAccess.open(output + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	unload_current_scene()
	for i in 5: await process_frame
	quit(0 if report.valid else 2)


# Concurrent captures can take focus during a short instrumentation check.
# Full measurements always require an uninterrupted foreground window.
func on_focus_lost():
	report.focus_lost = true
	if not brief:
		fail("Lost window focus")


func fail(reason):
	print(reason)
	report.valid = false
	quit(2)


func check_display():
	var dimensions = [str(root.size), str(root.get_texture().get_size())]
	report.vsync = DisplayServer.window_get_vsync_mode()
	if report.has("dimensions") and dimensions != report.dimensions:
		report.valid = false
	report.dimensions = dimensions
	report.scale = root.scaling_3d_scale
	report.msaa_enum = root.msaa_3d
	report.fullscreen = root.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if not is_equal_approx(report.scale, 0.4) or report.msaa_enum != 1:
		report.valid = false
	if report.fullscreen == brief or (brief and root.size != Vector2i(1280, 720)):
		report.valid = false
	if not root.has_focus():
		on_focus_lost()
	if not report.valid or report.vsync != 1 or report.renderer != "forward_plus":
		fail("Unexpected display settings or focus")


func check_rifle(player):
	var active = player.get("realism_active") == true
	report.realism_active = active
	if modern != active or player.weapon_manager.current_slot != 1:
		fail("Unexpected rifle or presentation")
	if not player.is_local_authority():
		fail("Expected local Resistance player")


# Load after timing so extra arenas never warm the cold shot.
func check_arenas():
	for arena in ["sector7_ruins", "foundry_09", "deadlock_bridge", "switchyard_12"]:
		config.selected_map_id = arena
		config.game_mode = "ffa"
		if arena == "switchyard_12" and not config.begin_switchyard(false, false, false):
			fail("Switchyard setup failed")
			return
		change_scene_to_file("res://scenes/%s.tscn" % arena)
		await scene_changed
		await process_frame
		await RenderingServer.frame_post_draw
		report.arenas[arena] = current_scene.has_node("ArenaDetails")
		if report.arenas[arena] != modern:
			fail("Unexpected ArenaDetails in " + arena)
			return


func check_rig(runtime):
	if not runtime or not is_instance_valid(runtime.pair) or not is_instance_valid(runtime.pair.rig):
		fail("Missing active presentation rig")
		return false
	var mesh = "Carapace" if config.character_skin == "Biomech Infiltrator" else "Ripstop"
	if not runtime.pair.rig.has_node(mesh):
		fail("Missing " + mesh)
		return false
	return true


func activation(player):
	if not player.realism_active:
		return false
	var manager = player.weapon_manager
	if manager.current_slot in [5, 6, 10]:
		var held = manager.get("_held")
		if not held or held.id != manager.weapons[manager.current_slot].model_id:
			fail("Missing or mismatched held equipment")
			return false
		if not Visibility.canister(held, player.camera):
			fail("Invisible held equipment at slot %d" % manager.current_slot)
			return false
		return check_rig(held)
	return check_rig(manager._rifle)


# Quick throws temporarily replace the visible rifle without changing its slot.
func quick_throws(player, row):
	var manager = player.weapon_manager
	for slot in [5, 6, 10]:
		while manager._cooldown > 0:
			await process_frame
		var action = {5: "quick_frag", 6: "quick_flash", 10: "quick_smoke"}[slot]
		var weapon = manager.weapons[slot]
		var before = weapon.mag
		var prior = Visibility.projectile_count(current_scene, slot)
		Input.action_press(action)
		await process_frame
		Input.action_release(action)
		var overlay = manager.get("_quick")
		var active = overlay != null
		if active != modern or manager.current_slot != 1 or manager._viewmodel_root.visible == active:
			fail("Wrong quick throw presentation")
			return
		if active and (not check_rig(overlay) or overlay.id != weapon.model_id):
			fail("Wrong quick throw rig")
			return
		var launches = Visibility.projectile_count(current_scene, slot) - prior
		var empty = false
		while manager._cooldown > 0:
			if active and manager.get("_quick") == overlay:
				if not Visibility.empty_hand(overlay, player.camera):
					fail("Missing glove or duplicate quick equipment at slot %d" % slot)
					return
				empty = true
			await process_frame
		check_rifle(player)
		if manager.current_slot != 1 or manager.get("_quick") or not manager._viewmodel_root.visible:
			fail("Quick throw did not restore rifle")
			return
		if launches != 1 or before - weapon.mag != 1 or empty != modern:
			fail("Invalid quick handoff at slot %d" % slot)
			return
		row.quick.append([slot, before - weapon.mag, launches, active, empty, activation(player)])


func first_shot(player, row):
	var manager = player.weapon_manager
	while manager._cooldown > 0 or player.is_spawn_protected():
		await process_frame
	var slot = manager.current_slot
	var weapon = manager.weapons[slot]
	var before = weapon.heat if slot == 9 else weapon.mag
	var active = activation(player)
	var start = Time.get_ticks_usec()
	Input.action_press("fire")
	await process_frame
	Input.action_release("fire")
	var elapsed = (Time.get_ticks_usec() - start) / 1000.0
	var used = weapon.heat - before if slot == 9 else before - weapon.mag
	row.shots.append([slot, weapon.model_id, active, elapsed, used])
	if used <= 0:
		fail("No shot at slot %d" % slot)


# Deployment ends at post-draw. Equip is synchronous. Frame includes the next tick.
func events(carbine):
	var sequence = [2, 3, 7, 8, 1]
	if full_kit:
		sequence = [2, 3, 7, 8, 4, 9, 5, 6, 10, 1]
	for label in ["cold", "restart"]:
		if carbine:
			if not config.begin_field_trial(config.SoloSession.R6):
				fail("Cannot start R-6 trial")
				return
		else:
			config.begin_practice()
		await process_frame
		var start = Time.get_ticks_usec()
		change_scene_to_file("res://scenes/sector7_ruins.tscn")
		await scene_changed
		await RenderingServer.frame_post_draw
		var row = {"kind": label, "deployment_ms": (Time.get_ticks_usec() - start) / 1000.0, "swaps": []}
		check_display()
		var player = current_scene.get_node("Player")
		var manager = player.weapon_manager
		while player.is_spawn_protected(): await process_frame
		await process_frame
		row.skin = config.character_skin
		row.shots = []
		row.quick = []
		check_rifle(player)
		await first_shot(player, row)
		if carbine:
			report.events.append(row)
			continue
		await create_timer(0.5).timeout
		# Full-kit smoke must revisit the throwables consumed on lap zero.
		for lap in range(1 if brief and not full_kit else 4):
			if full_kit and lap == 1:
				# Restock outside swap timing. Later laps only equip these items,
				# so this same supply also covers the final quick throws.
				manager.resupply_ammo()
			for slot in sequence:
				await process_frame
				if slot in [5, 6, 10] and manager.weapons[slot].mag <= 0:
					fail("Empty equipment at lap %d slot %d" % [lap, slot])
					return
				start = Time.get_ticks_usec()
				if slot == 4 and lap == 0:
					manager.grant_rpg()
				else:
					manager.switch_slot(slot)
				var equip = (Time.get_ticks_usec() - start) / 1000.0
				if manager.current_slot != slot:
					fail("Failed to equip slot %d" % slot)
					return
				await process_frame
				if slot == 1: check_rifle(player)
				row.swaps.append([lap, slot, equip, (Time.get_ticks_usec() - start) / 1000.0, activation(player)])
				if lap == 0 and slot != 1 and (full_kit or (stage == "E" and slot in [3, 8])):
					await first_shot(player, row)
		if full_kit:
			await quick_throws(player, row)
		report.events.append(row)
	config.clear_solo_session()


# Repeat the Stage D six-leg Foundry camera route once per minute.
func pose(player, seconds):
	var t = fmod(seconds, 60.0) / 60.0
	var a = ROUTE[int(t * 6)]
	var u = fmod(t * 6, 1.0)
	player.position = Vector3(lerpf(a[0], a[2], u), a[4] + 0.001, lerpf(a[1], a[3], u))
	player.rotation.y = a[5] + 0.46 * sin(8.0 * PI * t)


# Keep combat running without losing participants to attrition.
func workload(player, stress):
	player.hp = 100
	var active = 0
	for bot in get_nodes_in_group("biomech_bot"):
		if bot.can_process() and bot.is_physics_processing() and not bot.is_dead() and bot.hp > 0 and bot.is_multiplayer_authority():
			active += 1
			bot.hp = bot._max_hp
	if stress and Time.get_ticks_msec() >= next_cloud:
		Smoke.spawn_smoke_volume(current_scene, player.global_position - player.global_basis.z * 5, 5.5, 10.0)
		next_cloud = Time.get_ticks_msec() + 6000
	return active


# Keep stress on a fixed sightline. Require a dense central puff every frame.
func dense_cloud(camera):
	for cloud in get_nodes_in_group("smoke_volume"):
		var puff = cloud.get_node("SmokePuff_0")
		if cloud.is_smoke_active() and puff.is_visible_in_tree() and camera.is_position_in_frustum(puff.global_position):
			if puff.material_override.albedo_color.a >= 0.45:
				return true
	return false


# Bounded thumbnails allow independent visual review without recording video.
func checkpoint(label):
	var image = root.get_texture().get_image()
	image.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	if image.save_png(output + "-" + label + ".png") != OK:
		fail("Smoke checkpoint failed")
	return image


func measure(stress, seconds):
	seed(report.seed)
	config.selected_map_id = "foundry_09"
	config.game_mode = "coop" if stress else "ffa"
	config.bot_count = 5
	change_scene_to_file("res://scenes/foundry_09.tscn")
	await scene_changed
	await process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player = current_scene.get_node("Player")
	var clear
	if stress:
		pose(player, 0)
		await process_frame
		await RenderingServer.frame_post_draw
		clear = checkpoint("clear")
		var director = current_scene.get_node("WaveDirector")
		director._start_delay_timer.stop()
		director._start_wave(7)
	var warm = Time.get_ticks_usec()
	while Time.get_ticks_usec() - warm < report.warmup_s * 1000000:
		pose(player, 0 if stress else (Time.get_ticks_usec() - warm) * 0.000001)
		workload(player, stress)
		await process_frame
	check_display()
	check_rifle(player)
	var row = {"seconds": seconds, "active_hist": {}, "smoke_hist": {}, "memory_bytes": [], "over20": 0}
	var samples = PackedInt64Array()
	row.slot_hist = {}
	var slots = PackedInt32Array()
	var activations = PackedInt32Array()
	row.transitions = []
	row.rpg_pickups = []
	row.checkpoints = []
	var last_slot = 1
	var start = Time.get_ticks_usec()
	var prev = start
	row.unix_start = Time.get_unix_time_from_system()
	var mm = root.get_node("MatchManager")
	while prev - start < seconds * 1000000:
		pose(player, 0 if stress else (prev - start) * 0.000001)
		var n = workload(player, stress)
		# Restore the rifle during stress only. Warm runs keep natural pickups.
		if stress and player.weapon_manager.current_slot == 4:
			row.rpg_pickups.append([prev - start, activation(player)])
			player.weapon_manager.switch_slot(1)
		var slot = player.weapon_manager.current_slot
		var active = player.get("realism_active") == true
		slots.append(slot)
		activations.append(int(active))
		if slot != last_slot:
			row.transitions.append([prev - start, slot, active, str(player.position)])
			last_slot = slot
		row.slot_hist[slot] = row.slot_hist.get(slot, 0) + 1
		if slot not in [1, 4] or (slot == 1 and active != modern) or (active and not modern) or (stress and slot != 1):
			fail("Invalid slot or presentation %d %s" % [slot, active])
			return
		var clouds = get_node_count_in_group("smoke_volume")
		row.active_hist[n] = row.active_hist.get(n, 0) + 1
		row.smoke_hist[clouds] = row.smoke_hist.get(clouds, 0) + 1
		if not brief and not root.has_focus():
			fail("Lost window focus")
			return
		if n != (8 if stress else 5) or (stress and clouds < 1) or not mm.is_match_active() or player.is_dead():
			print("Invalid workload: ", n, " enemies, ", clouds, " smoke, focus ", root.has_focus())
			report.valid = false
			quit(2)
			return
		if stress:
			if not dense_cloud(root.get_camera_3d()):
				fail("No dense smoke in camera")
				return
			if prev - start >= row.checkpoints.size() * 60000000:
				var shot = checkpoint("cloud%d" % row.checkpoints.size())
				var changed = 0
				for y in range(50, 130, 4):
					for x in range(80, 240, 4):
						if absf(shot.get_pixel(x, y).v - clear.get_pixel(x, y).v) > 0.04:
							changed += 1
				row.checkpoints.append([prev - start, changed])
		if prev - start >= row.memory_bytes.size() * 1000000:
			row.memory_bytes.append([prev - start, OS.get_static_memory_usage(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)])
		await process_frame
		var now = Time.get_ticks_usec()
		samples.append(now - prev)
		if now - prev > 20000: row.over20 += 1
		prev = now
	row.unix_end = Time.get_unix_time_from_system()
	row.frames = samples.size()
	row.fps = row.frames * 1000000.0 / (prev - start)
	row.interval_us = samples
	row.slots = slots
	row.activations = activations
	var ordered = samples.duplicate()
	ordered.sort()
	for pc in [95, 99]:
		row["p%d_ms" % pc] = ordered[ceili(pc * row.frames / 100.0) - 1] / 1000.0
	check_display()
	row.end_slot = player.weapon_manager.current_slot
	report.runs.append(row)
