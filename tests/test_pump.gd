extends SceneTree
## Run through the actual local inventory and one camera. Physics and input
## are advanced explicitly so a slow CI machine samples the same contacts.
const SkinTest := preload("res://tests/test_resistance_rig.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.starting_primary = "M870"
	config.camera_shake_scale = 0
	config.controls.options.toggle_ads = false
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		for body in ["Man", "Woman"]:
			config.character_skin = skin
			config.character_gender = body
			print(skin, " ", body)
			await inventory(arena)
	quit(1 if failures else 0)


func inventory(arena: Node3D) -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)

	check(manager.current_slot == 7, "starting primary")
	if OS.get_cmdline_user_args().has("--missing-arms"):
		manager.switch_slot(5)
		manager._rifle_assets.sleeves = null
		manager.switch_slot(7)
	await process_frame
	var w: Dictionary = manager.weapons[7]
	check(w.fire_rate == .85 and w.reload_time == 2.2 and w.mag_size == 6 and w.pellets == 8
			and w.damage == 14 and w.spread_deg == 4.2 and not w.auto, "slot rules")
	seed(5707)
	manager._fire_once(w)
	var source: Vector3 = manager._get_muzzle_world_position()
	# Each rendered tracer is centered halfway to its actual hit.
	var tracers := arena.get_child(-1)
	check(tracers.get_child_count() == 8, "one tracer per pellet")
	var ends := PackedVector3Array()
	for beam in tracers.get_children():
		ends.append(2*beam.global_position-source)
	print("seeded ", source, " ", manager._recoil_rot, " ", randf(), " ", ends)
	if OS.get_cmdline_user_args().has("--legacy-presentation") or OS.get_cmdline_user_args().has("--missing-arms"):
		check(not manager._rifle and manager._viewmodel_root.get_child(0).has_node("Gloves"), "fallback")
	else:
		exercise(actor, manager, w)
	arena.remove_child(actor)
	actor.free()


func exercise(actor, manager, w: Dictionary) -> void:
	var runtime = manager._rifle
	var pair = runtime.pair
	var gun = pair.rifle
	var effect = runtime.pending_case
	check(not effect.casing.visible and effect.flash.visible and w.mag == 5 and manager._cooldown == .85, "blast")
	manager._process(.28)
	check(not effect.casing.visible and gun.get_node("Action").position.z > .01, "pull")
	manager._process(.08)
	check(effect.casing.visible and gun.get_node("Bolt").position.z > .05, "extract")
	manager._process(.5)
	check(manager._cooldown == 0 and gun.get_node("Action").position.z == 0, "battery")
	var armored: bool = root.get_node("GameConfig").character_skin == "Biomech Infiltrator"
	check(pair.rig.has_node("Carapace" if armored else "Ripstop"), "selected faction arms")
	check(not actor._fp_sleeves.get_child(0).visible and not pair.rifle.has_node("Gloves")
			and pair.find_children("*", "Skeleton3D", true, false).size() == 1, "one skeleton")
	var clean: bool = pair.find_children("*", "CollisionObject3D", true, false).is_empty()
	for mesh in pair.find_children("*", "MeshInstance3D", true, false):
		clean = clean and mesh.layers == 2
	check(clean, "local layer and no physics")
	runtime.clearance = 2
	manager._process(1)
	var source: Vector3 = manager._get_muzzle_world_position()
	runtime.clearance = .4
	manager._process(.1)
	var muzzle: Vector3 = actor.camera.to_local(manager._active_muzzle.global_position)
	check(-muzzle.z < .4 and source.distance_to(manager._get_muzzle_world_position()) < .001, "cover pullback")
	runtime.clearance = 2
	manager._process(1)

	Input.action_press("ads")
	actor.camera.fov = 56
	manager._process(1)
	var sight: Vector3 = actor.camera.to_local(gun.get_node("Sight").global_position)
	check(Vector2(sight.x, sight.y).length() < .0001 and not actor.hud._ch_top.visible, "zero shake ADS")
	Input.action_release("ads")
	manager._process(1)
	check(actor.hud._ch_top.visible, "hip crosshair")
	if root.get_node("GameConfig").character_gender == "Man":
		contacts(runtime, .48, 6)
		contacts(runtime, 0, 1)
	var cues: Array[String] = []
	runtime.contact.connect(func(cue): cues.append(cue))
	for fill in [1, 2, 6]:
		cues.clear()
		w.mag = 1
		w.reserve = fill
		manager._fire_once(w)
		manager._reloading = true
		manager._reload_remaining = w.reload_time
		manager._process(.4)
		check(gun.get_node("Action").position.z > .05 and not gun.get_node("Shell").visible, "pump before fill")
		manager._process(1.78)
		check(w.mag == 0 and w.reserve == fill and cues.count("seat") == fill, "seats without transfer")
		manager._process(.03)
		check(w.mag == fill and w.reserve == 0 and not manager._reloading, "single transfer")
	w.mag = 3
	w.reserve = 12
	cues.clear()
	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(w.reload_time)
	check(w.mag == 6 and w.reserve == 9 and cues == ["seat", "seat", "seat", "grip"], "long frame partial fill")
	w.mag = 3
	w.reserve = 12
	for t in [.18, 1.1, 2.08]:
		manager._reloading = true
		manager._reload_remaining = w.reload_time
		manager._process(t)
		if t == 1.1:
			var before: int = manager.weapons[5].mag
			manager._quick_tactical(5)
			check(manager.weapons[5].mag == before-1, "quick throw")
		else:
			manager._cancel_reload()
		check(not manager._reloading and w.mag == 3 and w.reserve == 12 and not gun.get_node("Shell").visible and pair.transform == Transform3D.IDENTITY, "abort")
	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(.9)
	manager.switch_slot(5)
	check(not manager._reloading and w.mag == 3, "swap")
	manager.switch_slot(7)
	manager._fire_once(w)
	var active = manager._rifle
	effect = active.pending_case
	actor._die("test")
	check(not manager.visible and not manager._muzzle_light.visible and not active.pending_case, "death")
	manager._shot_pool._process(1.4)
	actor._respawn(actor.global_position)
	manager.set_process(false)
	check(manager.visible and not active.pending_case, "respawn")
	manager._shot_pool.cursor = manager._shot_pool.slots.find(effect)
	manager._shot_pool.emit_shot("shotgun_m870", Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY, 0)
	check(effect.casing.visible and effect.flash.visible and effect.age == 0, "reuse")


func gap(points: PackedVector3Array, center: Vector3, half: Vector3, angle := 0.0) -> float:
	var nearest := INF
	var inverse := Basis(Vector3.RIGHT, -angle)
	for point in points:
		if absf(point.x-center.x) > half.x+.009:
			continue
		var q := (inverse*(point-center)).abs()-half
		nearest = minf(nearest, q.max(Vector3.ZERO).length()+minf(0, q[q.max_axis_index()]))
	return nearest*1000


func tube(points: PackedVector3Array, center: Vector3, radius: float, half: float) -> float:
	var nearest := INF
	for point in points:
		if absf(point.z-center.z) > half+.008:
			continue
		var p := point-center
		var q := Vector2(Vector2(p.x, p.y).length()-radius, absf(p.z)-half)
		nearest = minf(nearest, q.max(Vector2.ZERO).length()+minf(0, maxf(q.x, q.y)))
	return nearest*1000


func contacts(runtime, start: float, rounds: int) -> void:
	var pair = runtime.pair
	var gun = pair.rifle
	var shell = gun.get_node("Shell")
	var seen := 0
	var peak := Vector3.ZERO
	var closest := INF
	var visible := false
	for frame in 133:
		var t := frame/60.0
		runtime.motion.pose(t, t if start > 0 else 1.0, start, rounds)
		var points := SkinTest.deform(pair.rig.get_node("Glove"), pair.rig)
		var right := gap(points, Vector3(0, -.082, .102), Vector3(.016, .05225, .022), deg_to_rad(-22))
		var slide: Vector3 = gun.get_node("Action").position
		var pump := tube(points, slide+Vector3(0, -.006, -.26), .024, .095)
		for rib in 6:
			pump = minf(pump, tube(points, slide+Vector3(0, -.006, -.19-.028*rib), .0265, .005))
		var body := gap(points, Vector3(0, .012, .01), Vector3(.025, .028, .105))
		var stock := gap(points, Vector3(0, .004, .15), Vector3(.021, .036, .0462), deg_to_rad(-6))
		var saddle := gap(points, Vector3(-.037, .006, 0), Vector3(.012, .036, .062))
		var barrel := tube(points, Vector3(0, .024, -.31), .0145, .24)
		var guard := gap(points, Vector3(0, -.042, .045), Vector3(.009, .003, .0275))
		var magazine := tube(points, Vector3(0, -.006, -.285), .0135, .215)
		var gate := gap(points, Vector3(0, -.020, -.046), Vector3(.0175, .005, .041))
		var load_gap := 99.0
		if shell.visible:
			load_gap = minf(tube(points, shell.position, .010, .028), tube(points, shell.position+Vector3.BACK*.031, .011, .005))
		# The 6 mm bevel retains a box inset by 6*(1-1/sqrt(3)) mm.
		# A circumscribed cylinder overestimates the 16-gon by <= 0.51 mm.
		var trigger_bound := gap(points, Vector3(0, -.082, .102), Vector3(.0134, .04965, .0194), deg_to_rad(-22))
		peak.x = maxf(peak.x, trigger_bound)
		if t <= start or t >= 2.10:
			peak.y = maxf(peak.y, pump+.51)
		if shell.visible:
			peak.z = maxf(peak.z, load_gap+.22)
			if not visible:
				seen += 1
		visible = shell.visible
		var clearance: float = [right, pump, body, stock, saddle, barrel, guard, magazine, gate, load_gap].min()
		closest = minf(closest, clearance)
		if clearance < -1.2:
			check(false, "frame %d compression %.3f mm" % [frame, clearance])
	print("133 frames, upper bounds (trigger, slide, shell) mm ", peak, " minimum clearance ", closest)
	check(peak[peak.max_axis_index()] <= 5 and seen == rounds, "locked grips and %d distinct feeds" % rounds)
	runtime.reset()
