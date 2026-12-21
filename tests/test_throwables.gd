extends SceneTree
const SkinTest := preload("res://tests/test_resistance_rig.gd")
const Visibility := preload("res://tests/throwable_visibility.gd")
const SLOTS := {"frag": 5, "flashbang": 6, "smoke": 10, "echo": 6, "arc": 5}
var failures := 0
var args := OS.get_cmdline_user_args()
var clearance := args.has("--clearance")
var capture := args.has("--capture") or clearance


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func run() -> void:
	if args.has("--sector"):
		await sector()
		return
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-40, 28, 0)
	lamp.light_energy = 2.6
	arena.add_child(lamp)
	var config = root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	config.controls.options.toggle_ads = false
	config.camera_shake_scale = 0
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		config.clear_solo_session()
		config.character_skin = skin
		config.character_gender = "Man" if skin == "Human Resistance" else "Woman"
		print(skin)
		for id in SLOTS:
			if id == "echo":
				config.begin_field_trial(config.SoloSession.ECHO)
			elif id == "arc":
				config.begin_support_setup("sector7_ruins")
				config.support_trial = config.SupportTrial.ARC
			else:
				config.clear_solo_session()
			await inventory(arena, id, skin.left(1))
	print("throw failures ", failures)
	quit(1 if failures else 0)


func inventory(arena, id: String, skin: String) -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var m = actor.weapon_manager
	m.set_process(false)
	if args.has("--missing-arms"):
		m._rifle_assets.sleeves = null
	var slot: int = SLOTS[id]
	var w: Dictionary = m.weapons[slot]
	w.mag = 2
	m.switch_slot(slot)
	var held = m._held
	print(id, " ", w.name)
	var legacy := args.has("--legacy-presentation") or args.has("--missing-arms")
	check((held == null) == legacy and m.current_slot == slot, "dispatch")
	m._process(1)
	if held:
		check(Visibility.canister(held, actor.camera), "visible equipped " + id)
	if capture:
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("777983")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 1
		actor.camera.environment = env
		root.scaling_3d_scale = 1
		if clearance:
			await check_reticle(actor, slot, skin + id)
			actor.free()
			return
		await snap(skin + id + "-ready")
		if held:
			await shell_pixels(held, true)
	elif held:
		check(held.id == id, "trial dispatch")
		if id == "echo":
			check_disc(held.kit.shell)
		contacts(held, m)
	var cues: Array[String] = []
	if held:
		check(held.pair.rig.has_node("Carapace" if skin == "B" else "Ripstop"), "faction")
		held.contact.connect(func(cue): cues.append(cue))
		Input.action_press("ads")
		m._process(.2)
		check(actor.hud._ch_top.visible and not m.is_scoped(), "crosshair")
		Input.action_release("ads")
		m._process(1)
		var before: Transform3D = held.pair.global_transform
		m._view_lag = Vector3(.04, .02, 0)
		m._process(0)
		check(before.is_equal_approx(held.pair.global_transform), "zero shake")
	seed(579)
	m._fire_once(w)
	print("seed ", id, " ", m._recoil_rot, " ", randf())
	check(w.mag == 1 and is_equal_approx(m._cooldown,.9), "equipped cost")
	check(not held or Visibility.empty_hand(held, actor.camera), "equipped handoff " + id)
	projectile(m, id)
	if capture:
		for stage in ["launch","cast","follow"]:
			m._process(0 if stage == "launch" else .12)
			await snap(skin + id + "-" + stage)
			if held and stage == "launch":
				await shell_pixels(held, false)
	m._process(1)
	if held:
		check(cues == ["release","out","grip"] and not held.throwing and held.pair.visible, "return")
	m._quick_tactical(slot)
	projectile(m, id)
	m._process(.1)
	if held:
		check(held.throwing and not m._quick and Visibility.empty_hand(held, actor.camera), "same slot")
	m.switch_slot(1)
	m._process(1)
	check(w.mag == 0 and not m._held and m._viewmodel_root.visible, "abort")
	w.mag = 2
	var rifle: Dictionary = m.weapons[1]
	rifle.mag -= 3
	var ammo: int = rifle.mag
	var action: String = {5:"quick_frag",6:"quick_flash",10:"quick_smoke"}[slot]
	await process_frame
	Input.action_press("reload")
	m._process(.01)
	Input.action_release("reload")
	await process_frame
	m._process(.65)
	check(m._reloading, "live rifle reload")
	Input.action_press(action)
	m._process(.01)
	Input.action_release(action)
	projectile(m, id)
	check(not m._reloading and rifle.mag == ammo and w.mag == 1 and m.current_slot == 1, "interrupt")
	check((m._quick == null) == legacy and m._viewmodel_root.visible == legacy, "quick ownership")
	await process_frame
	for frame in 12:
		if not legacy:
			check(Visibility.empty_hand(m._quick, actor.camera), "quick handoff " + id)
		m._process(.015)
	if capture:
		await snap(skin + id + "-quick")
		if m._quick:
			await shell_pixels(m._quick, false)
	m._quick_tactical(slot)
	check(w.mag == 1, "blocked during cooldown")
	m._process(.71)
	check(not m._quick and m._viewmodel_root.visible and m._cooldown > 0, "gun restored")
	m._process(.02)
	m._quick_tactical(slot)
	projectile(m, id)
	check(w.mag == 0 and rifle.mag == ammo, "repeat")
	actor._die("test")
	check(not m.visible and not m._quick, "death")
	actor._respawn(actor.global_position)
	m.set_process(false)
	check(m.visible and m._viewmodel_root.visible and not m._quick, "respawn")
	actor._spawn_protect_timer = 0
	m._process(1)
	w.mag = 2
	m.weapons[8].unlocked = true
	m.switch_slot(8)
	Input.action_press("ads")
	m._process(1)
	m._quick_tactical(slot)
	projectile(m, id)
	check(m.is_scoped() and not m._quick and w.mag == 1, "keep scope")
	Input.action_release("ads")
	m._process(1)
	m.switch_slot(1)
	m._quick_tactical(slot)
	projectile(m, id)
	m.switch_slot(slot)
	m._process(.01)
	check(not m._quick and (legacy or not m._held.pair.visible), "abort to empty")
	m._process(1)
	m._fire_once(w)
	Input.action_press(action)
	m._handle_quick_throws()
	Input.action_release(action)
	check(w.mag == 0 and Visibility.projectile_count(arena, slot) == 0, "empty stock")
	await process_frame
	m.resupply_ammo()
	m._process(.01)
	check(w.mag == 1 and (legacy or Visibility.canister(m._held, actor.camera)), "resupply")
	await near_wall(m, id)
	actor.free()


func near_wall(m, id: String) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3, 3, .1)
	wall.add_child(shape)
	current_scene.add_child(wall)
	wall.global_transform = m.camera.global_transform.translated_local(Vector3.FORWARD * .65)
	await physics_frame
	await physics_frame
	var slot: int = SLOTS[id]
	for quick in [false, true]:
		if quick:
			m.switch_slot(1)
			m.resupply_ammo()
			m._process(1)
			m._quick_tactical(slot)
		else:
			m._fire_once(m.weapons[slot])
		var runtime = m._quick if quick else m._held
		check(m.weapons[slot].mag == 0, "last item debit")
		for frame in 55:
			if runtime and runtime.throwing and runtime.pair.visible:
				check(Visibility.empty_hand(runtime, m.camera), "last item handoff " + id)
			if frame == 0:
				projectile(m, id, .42)
			m._process(1.0/60)
		check(not m._quick and m._viewmodel_root.visible, "wall recovery")
	wall.free()


func projectile(m, id: String, distance := .9) -> void:
	check(Visibility.projectile_count(current_scene, SLOTS[id]) == 1, "single launch " + id)
	var item = current_scene.get_child(-1)
	var script: String = {"frag":"projectile_grenade", "flashbang":"projectile_grenade",
			"smoke":"projectile_smoke", "arc":"arc_clamp", "echo":"echo_puck"}[id]
	if not item.get_script() or not item.get_script().resource_path.ends_with("/" + script + ".gd"):
		check(false, "missing projectile " + id)
		return
	var warning := false
	for part in item.find_children("*", "MeshInstance3D", true, false):
		if Visibility.drawn(part, m.camera) and part.material_override is StandardMaterial3D:
			warning = warning or part.material_override.emission_enabled
	check(warning, "world warning " + id)
	var forward: Vector3 = -m.camera.global_basis.z
	var speed := 12 if id == "echo" else (15 if id == "smoke" else 16)
	var velocity: Vector3 = item.velocity if id == "echo" else item.linear_velocity
	var expected: Vector3 = m.camera.global_position + forward*distance
	if distance < .9:
		check(item.global_position.distance_to(expected) < .0001, "close wall launch")
	else:
		check(item.global_position.is_equal_approx(expected), "launch")
	check(velocity.is_equal_approx(forward*speed + Vector3.UP*(2.5 if id == "echo" else 4.5)), "velocity")
	if id != "echo":
		check(is_equal_approx(item.fuse_time, {"frag":2.5,"arc":2.5,"flashbang":1.8,"smoke":1.2}[id]), "fuse")
	item.free()


# Compare a frozen pose with its canister removed. This also catches a
# stocked model that passes layer checks but is offscreen or occluded.
func shell_pixels(runtime, stocked: bool) -> void:
	var shell: Node3D = runtime.kit.shell
	var visible := shell.visible
	var before := root.get_texture().get_image()
	shell.hide()
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image()
	shell.visible = visible
	var changed := 0
	for y in range(before.get_height()/2, before.get_height(), 3):
		for x in range(0, before.get_width(), 3):
			var d := before.get_pixel(x, y) - after.get_pixel(x, y)
			if absf(d.r) + absf(d.g) + absf(d.b) > .25:
				changed += 1
	print("shell pixels sampled ", changed)
	check(changed > 30 if stocked else changed < 10, "rendered shell " + runtime.id)


func snap(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(OS.get_environment("OUT") + "/" + label + ".png") == OK, "image")


func contacts(held, m) -> void:
	var rig: Skeleton3D = held.pair.rig
	var worst := INF
	var samples := 0
	var lock := Vector2.ZERO
	held.throwing = true
	for frame in 55:
		var t := frame/54.0
		m._cooldown = .9*(1-t)
		held.present(m, 0, false)
		if t < .73:
			check(Visibility.empty_hand(held, m.camera), "empty follow-through %d" % frame)
			continue
		check(held.kit.shell.is_visible_in_tree(), "held shell at frame %d" % frame)
		var points := SkinTest.deform(rig.get_node("Glove"), rig)
		var grip := INF
		var pull := INF
		for part in held.kit.shell.find_children("*", "MeshInstance3D", true, false):
			if not part.is_visible_in_tree():
				continue
			var local: Transform3D = m.camera.global_transform.affine_inverse() * part.global_transform
			var bounds: AABB = local * part.get_aabb()
			check(bounds.position.z > -m.owner_player.CAPSULE_RADIUS and bounds.end.z < -.05, "cover")
			var gap := distance(points, part, held.kit.shell)
			if part == held.kit.shell.get_child(1):
				grip = gap
			if part.get_parent() == held.kit.pin and part.get_index() == 1:
				pull = gap
			if gap < -1.2 and gap < worst:
				print("overlap ", frame, " ", part.get_path(), " ", gap)
			worst = minf(worst, gap)
		if is_finite(grip) and is_finite(pull):
			samples += 1
		lock.x = maxf(lock.x, grip)
		lock.y = maxf(lock.y, pull)
	print("mm grip / pull / minimum ", lock, " ", worst)
	check(samples > 0 and is_finite(worst), "finite held contact samples")
	check(worst >= -1.2 and lock.x <= 5 and lock.y <= 5, "surface fit")
	held.reset()


# Exact boxes and circular envelopes for the faceted drums and rings.
func distance(points: PackedVector3Array, part: MeshInstance3D, shell: Node3D) -> float:
	var pose := shell.global_transform.affine_inverse() * part.global_transform
	var bounds := (pose * part.get_aabb()).grow(.006)
	var inverse := pose.affine_inverse()
	var nearest := INF
	var mesh := part.mesh
	for point in points:
		if not bounds.has_point(point):
			continue
		var p := inverse * point
		var gap: float
		if mesh is BoxMesh:
			var q: Vector3 = p.abs()-mesh.size*.5
			gap = q.max(Vector3.ZERO).length()+minf(0,q[q.max_axis_index()])
		elif mesh is CylinderMesh:
			var radius := lerpf(mesh.bottom_radius, mesh.top_radius, clampf(.5+p.y/mesh.height,0,1))
			var d := Vector2(Vector2(p.x,p.z).length()-radius,absf(p.y)-mesh.height*.5)
			gap = d.max(Vector2.ZERO).length()+minf(0,maxf(d.x,d.y))
		else:
			var ring := mesh as TorusMesh
			var mid := (ring.inner_radius+ring.outer_radius)*.5
			gap = Vector2(Vector2(p.x,p.z).length()-mid,p.y).length() - (ring.outer_radius-mid)
		nearest = minf(nearest, gap)
	return nearest*1000


# Bounded live scene with normal input, physics and lighting. Check that
# quick flash interrupts the AR exchange even when no test drives _process.
func sector() -> void:
	var config = root.get_node("GameConfig")
	config.character_skin = "Biomech Infiltrator" if args.has("--infiltrator") else "Human Resistance"
	config.starting_primary = "AR-15"
	config.bot_count = 0
	config.graphics.scale_percent = 100
	change_scene_to_file("res://scenes/sector7_ruins.tscn")
	await scene_changed
	var actor = current_scene.get_node("Player")
	actor._spawn_protect_timer = 0
	var m = actor.weapon_manager
	m.switch_slot(5)
	for tick in 175:
		await process_frame
		match tick:
			18: Input.action_press("fire")
			19: Input.action_release("fire")
			77:
				m.switch_slot(1)
				m.weapons[1].mag -= 2
			82: Input.action_press("reload")
			83: Input.action_release("reload")
			106:
				check(m._reloading, "reload started")
				Input.action_press("quick_flash")
			107: Input.action_release("quick_flash")
			111: check(m._quick != null and not m._reloading, "live quick")
			170: check(not m._quick and m.current_slot == 1 and m.weapons[1].mag == 28, "live return")
		if tick in [12, 29, 36, 44, 102, 117, 123, 132, 170]:
			await snap("sector-%03d" % tick)
	print("sector failures ", failures)
	quit(1 if failures else 0)


# Check continuous material up the puck axis, independent of part order.
func check_disc(shell: Node3D) -> void:
	var top := 0.0
	for pass_index in shell.get_child_count():
		for part in shell.get_children():
			if part is MeshInstance3D and part.mesh is CylinderMesh:
				var bounds: AABB = part.transform * part.get_aabb()
				if bounds.position.y <= top + .00001:
					top = maxf(top, bounds.end.y)
	check(top >= .101, "Echo collar connected to disc")


# Sample the rendered silhouettes, including sleeves and hard armor. Hide HUD
# bars so they cannot mask a hand or pin that passes over the target.
func check_reticle(actor, slot: int, label: String) -> void:
	var m = actor.weapon_manager
	actor.hud.hide()
	for quick in [false, true]:
		if quick:
			m.switch_slot(1)
			m._process(1)
			m._quick_tactical(slot)
		else:
			await RenderingServer.frame_post_draw
			await shell_pixels(m._held, true)
			m._fire_once(m.weapons[slot])
		var hand = m._quick if quick else m._held
		check(Visibility.empty_hand(hand, actor.camera), "empty on launch " + label)
		current_scene.get_child(-1).free()
		await RenderingServer.frame_post_draw
		await shell_pixels(hand, false)
		var blocked := 0
		for frame in range(1, 31):
			m._process(1.0/60)
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var center := image.get_size()/2
			var radius := roundi(image.get_height()/30.0)
			var background := image.get_pixel(center.x, center.y - 4*radius)
			var crop := image.get_region(Rect2(center - Vector2i.ONE*radius, Vector2i.ONE*2*radius))
			var hit := false
			for y in crop.get_height():
				for x in crop.get_width():
					var d := crop.get_pixel(x,y) - background
					if absf(d.r) + absf(d.g) + absf(d.b) > .08:
						hit = true
						break
				if hit:
					break
			if hit:
				blocked += 1
			if frame in [9, 11, 13] and not quick:
				var area := Rect2(center - Vector2i.ONE*3*radius, Vector2i.ONE*6*radius)
				image.get_region(area).save_png(OS.get_environment("OUT") + "/%s-%02d.png" % [label,frame])
		print(label, " quick ", quick, " blocked ", blocked)
		check(blocked == 0, "clear target")
		m._process(1)
