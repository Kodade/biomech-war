extends SceneTree
## Bounded neutral-light check of the actual local manager, HUD and lens.
var slots := [3, 8]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	var armored := OS.get_cmdline_user_args().has("--infiltrator")
	config.character_skin = "Biomech Infiltrator" if armored else "Human Resistance"
	config.starting_primary = "AR-15"
	if OS.get_cmdline_user_args().has("--carbines"):
		slots = [2, 1]
		config.begin_field_trial(config.SoloSession.R6)
	config.controls.options.toggle_ads = false
	var comfort = root.get_node("ProfileManager").comfort
	comfort.reticle = 0 if slots.has(1) else 3
	comfort.bold = false
	if slots.has(1) and OS.get_cmdline_user_args().has("--sector"):
		config.bot_count = 0
		config.graphics.scale_percent = 100
		change_scene_to_file("res://scenes/sector7_ruins.tscn")
		await scene_changed
		await vault(current_scene.get_node("Player"))
		return
	var args := OS.get_cmdline_user_args()
	if args.has("--vault") or args.has("--review") or args.has("--matrix"):
		if args.has("--review") or args.has("--matrix"):
			comfort.reticle = 0
		config.bot_count = 0
		config.selected_map_id = "bio_vault"
		config.graphics.scale_percent = 100
		change_scene_to_file("res://scenes/bio_vault.tscn")
		await scene_changed
		var player = current_scene.get_node("Player")
		if args.has("--review"):
			await review(player)
		elif args.has("--matrix"):
			await matrix(player)
		else:
			await vault(player)
		return
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	if not manager._rifle:
		quit(1)
		return
	var camera: Camera3D = actor.camera
	root.scaling_3d_scale = 1.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("777983")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	camera.environment = env
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	arena.add_child(lamp)
	for slot in slots:
		manager.weapons[slot].unlocked = true
		manager.switch_slot(slot)
		manager._rifle.clearance = 2
		var gun = manager._rifle.pair.rifle
		var sight = gun.find_child("Sight", true, false)
		for label in ["hip", "cycle", "return", "raise", "align", "ads", "kick", "lower", "reload", "seat", "handle", "rest", "locked"]:
			if (label == "handle" and slot > 2) or (label == "locked" and slot != 3):
				continue
			var delta := .9
			match label:
				"cycle", "kick":
					manager._fire_once(manager.weapons[slot])
					delta = {1: .046, 2: .028, 3: .043, 8: .49}[slot]
				"locked":
					manager.weapons[slot].mag = 1
					manager._fire_once(manager.weapons[slot])
					delta = .45
				"raise":
					Input.action_press("ads")
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 38
					delta = .10
				"align":
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 25
					delta = .084
				"ads":
					camera.fov = manager.weapons[slot].get("ads_fov", 56) if slot != 8 else 22
				"lower":
					Input.action_release("ads")
					camera.fov = 62
					delta = .1
				"reload":
					camera.fov = 78
					if slot <= 2:
						manager.weapons[slot].mag = 0
					manager._reloading = true
					manager._reload_remaining = manager.weapons[slot].reload_time
					delta = manager._reload_remaining * .37
				"seat":
					delta = manager.weapons[slot].reload_time * (.26 if slot <= 2 else .32)
				"handle":
					delta = manager.weapons[slot].reload_time * .19
				"rest":
					delta = 1.5
			manager._process(delta)
			for frame in 4:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var size := image.get_size()
			var projection := camera.unproject_position(sight.global_position) * Vector2(size) / root.get_visible_rect().size
			print(slot, label, " ", size, " sight offset ", projection - Vector2(size)/2)
			if label == "ads" and projection.distance_to(Vector2(size)/2) > 1:
				quit(1)
				return
			var path := OS.get_environment("OUT").path_join(str(slot)+label+str(size.y)+".png")
			if image.save_png(path) != OK:
				quit(1)
				return
	quit()


# Live physics, input, camera interpolation, bodycam and lighting at 60 Hz.
func vault(actor) -> void:
	var manager = actor.weapon_manager
	if not slots.has(1):
		actor.position = Vector3(-.7, .1, 22)
	actor._spawn_protect_timer = 0
	for slot in slots:
		manager.weapons[slot].unlocked = true
		manager.switch_slot(slot)
		for tick in 185:
			await process_frame
			match tick:
				18: Input.action_press("ads")
				48: Input.action_press("fire")
				49: Input.action_release("fire")
				55: Input.action_release("ads")
				126: Input.action_press("reload")
				127: Input.action_release("reload")
			await RenderingServer.frame_post_draw
			if tick not in [15, 23, 26, 46, 51, 62, 77, 100, 160, 181]:
				continue
			var image := root.get_texture().get_image()
			var path := OS.get_environment("OUT").path_join("%s%d-%03d.jpg" % ["sector" if slot <= 2 else "vault",slot,tick])
			if image.save_jpg(path, .95) != OK or not manager._rifle:
				quit(1)
				return
			var w: Dictionary = manager.weapons[slot]
			if (tick > 48 and w.mag != w.mag_size - 1) or (tick > 126 and not manager._reloading):
				quit(1)
				return
			print(slot, " ", tick, " FOV ", actor.camera.fov, " ammo ", manager.weapons[slot].mag, " reload ", manager._reloading)
	quit()


# Full 600-tick walk. Preserve every sample of the short handoff.
func review(actor) -> void:
	var manager = actor.weapon_manager
	actor.position = Vector3(0, .05, 22)
	actor.rotation = Vector3.ZERO
	actor._spawn_protect_timer = 0
	for tick in 600:
		await process_frame
		match tick:
			24, 169, 488: Input.action_press("move_forward")
			83, 237, 580: Input.action_release("move_forward")
			91, 315, 412: Input.action_press("ads")
			143, 362, 461: Input.action_release("ads")
			126: Input.action_press("fire")
			130: Input.action_release("fire")
			165: Input.action_press("reload")
			166: Input.action_release("reload")
			291: manager.switch_slot(3)
			380: manager.switch_slot(8)
			484: manager.switch_slot(1)
		await RenderingServer.frame_post_draw
		print(tick, ",", actor.position.z, ",", manager.current_slot, ",",
				manager.weapons[1].mag, ",", manager._reload_remaining, ",", actor.camera.fov)
		if tick >= 411 and tick <= 425:
			if not save_frame(tick) or not manager._rifle or manager.current_slot != 8:
				quit(1)
				return
			print("raise ", manager._rifle.raise, " visible ", manager._viewmodel_root.visible)
	quit()


func save_frame(tick: int) -> bool:
	var image := root.get_texture().get_image()
	return image.save_png(OS.get_environment("OUT").path_join("%04d.png" % tick)) == OK


# --matrix --hz=120 with matching --fixed-fps. Use a fresh OUT per run.
# Events are in 30 Hz units, but every rendered frame goes to disk.
func matrix(actor) -> void:
	var hz := 60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			hz = arg.get_slice("=", 1).to_int()
	if hz not in [30, 60, 120]:
		quit(1)
		return
	var step := int(hz / 30.0)
	var manager = actor.weapon_manager
	actor.position = Vector3(0, .05, 8.36)
	actor.rotation = Vector3.ZERO
	actor._spawn_protect_timer = 0
	manager.switch_slot(8)
	var ammo: int = manager.weapons[8].mag
	# Let frame pacing settle after the scene change.
	for warmup in 12:
		await RenderingServer.frame_post_draw
	var failed := false
	for tick in 66 * step:
		await process_frame
		if tick % step == 0:
			match tick / step:
				2, 30, 37, 39, 42, 51: Input.action_press("ads")
				21, 33, 38, 40: Input.action_release("ads")
				7: Input.action_press("fire")
				8: Input.action_release("fire")
				47:
					Input.action_release("ads")
					manager.clear_scope()
				55:
					Input.action_release("ads")
					manager.switch_slot(3)
				57: manager.switch_slot(8)
		await RenderingServer.frame_post_draw
		var runtime = manager._rifle
		var image := root.get_texture().get_image()
		var path := OS.get_environment("OUT").path_join("%04d.png" % tick)
		if not runtime or image.save_png(path) != OK:
			quit(1)
			return
		var scoped := Input.is_action_pressed("ads")
		var hud = actor.hud
		var ok: bool = manager.is_scoped() == scoped and hud._scope_root.visible == scoped
		var error := reticle_error(image)
		if scoped:
			ok = ok and error <= 1
			ok = ok and not hud._crosshair_root.visible and not runtime.glow.is_visible_in_tree()
			if runtime.raise >= .16:
				ok = ok and not runtime.ocular.is_visible_in_tree()
			if runtime.raise >= .32:
				ok = ok and not runtime.pair.is_visible_in_tree()
		elif runtime.raise == 0 and manager.current_slot == 8:
			ok = ok and runtime.ocular.is_visible_in_tree() and runtime.ocular.transparency == 0
		if tick == 20 * step:
			ok = ok and absf(actor.camera.fov - 22) < .1 and manager.weapons[8].mag == ammo - 1
		if tick == 55 * step:
			ok = ok and manager.current_slot == 3
		if tick == 65 * step:
			ok = ok and manager.current_slot == 8 and runtime.raise == 0
		failed = failed or not ok
		print("frame,", tick, ",", manager.current_slot, ",", scoped, ",", runtime.raise,
				",", actor.camera.fov, ",", manager.weapons[8].mag, ",", error, ",", ok)
	quit(1 if failed else 0)


# Locate the cyan cross by integrating along each arm, ignoring the central
# dot. Pixel coordinates denote centers, including on even output sizes.
func reticle_error(image: Image) -> float:
	var center := image.get_size() / 2
	var peak := Vector2.ZERO
	var best := Vector2.ZERO
	var reach := roundi(5.0 * image.get_height() / 720)
	for offset in range(-4, 4):
		var score := Vector2.ZERO
		for d in range(-reach, reach):
			if d in [-2, -1, 0, 1]:
				continue
			var vertical := image.get_pixelv(center + Vector2i(offset, d))
			var horizontal := image.get_pixelv(center + Vector2i(d, offset))
			score.x += vertical.b - vertical.r
			score.y += horizontal.b - horizontal.r
		for axis in 2:
			if score[axis] > best[axis]:
				peak[axis] = offset + .5
				best[axis] = score[axis]
	if best.x < (reach - 2) * .7:
		return INF
	if best.y < (reach - 2) * .7:
		return INF
	return peak.length()
