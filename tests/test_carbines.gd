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
	var config = root.get_node("GameConfig")
	config.starting_primary = "MP5"
	config.begin_field_trial(config.SoloSession.R6)
	config.controls.options.toggle_ads = false
	for skin in ["Human Resistance", "Biomech Infiltrator"]:
		for body in ["Man", "Woman"]:
			config.character_skin = skin
			config.character_gender = body
			print(skin, " ", body)
			# Each comparison starts with a fresh impact pool and the same recoil.
			var arena := Node3D.new()
			root.add_child(arena)
			current_scene = arena
			await inventory(arena)
			unload_current_scene()
			await process_frame
	quit(1 if failures else 0)


func inventory(arena: Node3D) -> void:
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	if OS.get_cmdline_user_args().has("--missing-arms"):
		manager._rifle_assets.sleeves = null
	for slot in [2, 1]:
		if slot == 1 and OS.get_cmdline_user_args().has("--invalid-r6"):
			invalid_receivers(manager)
		manager.switch_slot(slot)
		await process_frame
		await trajectory(manager, slot)
		if (OS.get_cmdline_user_args().has("--legacy-presentation")
				or OS.get_cmdline_user_args().has("--missing-arms")
				or (slot == 1 and OS.get_cmdline_user_args().has("--invalid-r6"))):
			check(not manager._rifle and manager._viewmodel_root.get_child(0).has_node("Gloves"), "legacy %d" % slot)
			continue
		check(manager._rifle != null, "paired %d" % slot)
		if not manager._rifle:
			continue
		var runtime = manager._rifle
		var pair = runtime.pair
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
		if slot == 1:
			var stock: MeshInstance3D = pair.rifle.get_node("Buttstock")
			var optic: MeshInstance3D = pair.rifle.get_node("Optic")
			check(stock.mesh.get_aabb().end.z < .185 and optic.mesh.get_aabb().size.z > .11, "short stock and long optic")
		var source: Vector3 = manager._get_muzzle_world_position()
		runtime.clearance = .4
		manager._process(.1)
		var muzzle: Vector3 = actor.camera.to_local(manager._active_muzzle.global_position)
		check(-muzzle.z < .4 and source.distance_to(manager._get_muzzle_world_position()) < .001, "cover pullback")
		runtime.clearance = 2
		manager._process(1)
		contacts(runtime, slot)
		aim(actor, manager, slot)
		cycle(manager, slot)
		reloads(manager, slot)
		empty_reload(manager, slot)
		# Pool time can advance independently while presentation is paused.
		for catch_up in [false, true]:
			manager._fire_once(manager.weapons[slot])
			var expired = runtime.pending_case
			manager._shot_pool._process(2)
			if catch_up:
				manager._fire_once(manager.weapons[slot])
			manager._process(.06)
			check(not expired.casing.visible and not runtime.pending_case, "expired case stays hidden")
		manager._fire_once(manager.weapons[slot])
		manager.switch_slot(5)
		check(not runtime.pending_case, "swap drops pending case")
		manager.switch_slot(slot)
		runtime = manager._rifle
		manager._reloading = true
		manager._reload_remaining = manager.weapons[slot].reload_time
		manager._process(.36)
		manager.switch_slot(5)
		check(not manager._reloading and runtime.pair.transform.is_equal_approx(Transform3D.IDENTITY), "swap cancellation")
		check(not manager._rifle and manager._viewmodel_root.visible and not manager.is_scoped(), "swap")
	if manager._rifle_assets and manager._rifle_assets.sleeves:
		manager.switch_slot(2)
		var active = manager._rifle
		manager._fire_once(manager.weapons[2])
		var effect = active.pending_case
		actor._die("test")
		check(not manager.visible and not manager._muzzle_light.visible and not active.pending_case, "death")
		manager._shot_pool._process(1.4)
		check(not effect.casing.visible and not effect.flash.visible, "expired effects")
		actor._respawn(actor.global_position)
		manager.set_process(false)
		check(manager.visible and not active.pending_case, "respawn")
		manager._shot_pool.cursor = manager._shot_pool.slots.find(effect)
		manager._shot_pool.emit_shot("mp5", Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY, 0)
		check(effect.casing.visible and effect.flash.visible and effect.age == 0, "reuse")
	arena.remove_child(actor)
	actor.free()


func invalid_receivers(manager) -> void:
	var source := load("res://assets/realism/rifle/r6.glb") as PackedScene
	for label in ["Receiver", "UpperReceiver", "Bolt", "Optic", "Buttstock"]:
		var kit := source.instantiate()
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * .001
		kit.get_node(label).mesh = cube
		var broken := PackedScene.new()
		check(broken.pack(kit) == OK, "pack tiny " + label)
		kit.free()
		manager._rifle_assets.carbine = broken
		manager.switch_slot(1)
		check(not manager._rifle and manager._viewmodel_root.get_child(0).has_node("Gloves"),
				"reject tiny " + label)
		manager.switch_slot(5)
	# Also exercise the original empty scene through the seeded firing check.
	var invalid := PackedScene.new()
	var empty := Node3D.new()
	check(invalid.pack(empty) == OK, "invalid receiver fixture")
	empty.free()
	manager._rifle_assets.carbine = invalid


func aim(actor, manager, slot: int) -> void:
	var camera: Camera3D = actor.camera
	var sight: Node3D = manager._rifle.pair.rifle.find_child("Sight", true, false)
	Input.action_press("ads")
	manager._process(.016)
	check(not manager.is_scoped() and manager._viewmodel_root.visible, "first ADS tick")
	camera.fov = 44 if slot == 1 else 56
	manager._process(1)
	check(manager._viewmodel_root.visible and not actor.hud._sniper_scoped, "hold")
	for distance in [1, 15, 150]:
		var ray := camera.unproject_position(camera.global_position-camera.global_basis.z*distance)
		var error := ray.distance_to(camera.unproject_position(sight.global_position))
		check(error < 1, "sight %d m %.4f px" % [distance, error])
	if slot == 2:
		var comfort = root.get_node("ProfileManager").comfort
		for color in comfort.COLORS.size():
			comfort.reticle = color
			comfort.bold = color % 2 == 1
			manager._process(.016)
			var front = manager._rifle.front
			check(front.material_override.emission == comfort.COLORS[color]
					and (front.scale.x > 1) == comfort.bold and not actor.hud._ch_top.visible, "post %d" % color)
	else:
		var comfort = root.get_node("ProfileManager").comfort
		for color in comfort.COLORS.size():
			comfort.reticle = color
			comfort.bold = color % 2 == 1
			manager._process(.016)
			var glass = manager._rifle.glass
			check(glass.get_shader_parameter("aiming") and not actor.hud._ch_top.visible, "clear lens")
			check(glass.get_shader_parameter("tint") == (Color.CYAN if color == 0 else comfort.COLORS[color])
					and is_equal_approx(glass.get_shader_parameter("radius"), 3 if comfort.bold else 1.8), "lens comfort")
	var id: String = manager.weapons[slot].model_id
	check(manager._get_muzzle_world_position().is_equal_approx(manager.to_global(manager.WeaponModelsScript.DEFAULT_MUZZLE_OFFSETS["ar15" if slot == 1 else id])), "shot source")
	Input.action_release("ads")
	manager._process(.016)
	check(not manager.is_scoped() and manager._viewmodel_root.visible, "immediate release")
	camera.fov = 78
	manager._process(1)


func cycle(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var before: int = w.mag
	var runtime = manager._rifle
	var action: Node3D = runtime.pair.rifle.get_node("Bolt")
	manager._fire_once(w)
	check(manager._muzzle_light.visible and runtime.pending_case.flash.visible, "immediate flash")
	var casing: Node3D = runtime.pending_case.casing
	check(w.mag == before-1 and is_equal_approx(manager._cooldown, w.fire_rate) and not casing.visible, "accepted shot")
	manager._process(.012)
	check(not casing.visible and not action.transform.is_equal_approx(Transform3D.IDENTITY), "opening")
	manager._process(.016 if slot == 2 else .034)
	check(casing.visible and action.position.z > .03, "extraction")
	manager._process(w.fire_rate)
	check(action.transform.is_equal_approx(Transform3D.IDENTITY), "battery")


func reloads(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var runtime = manager._rifle
	var mag: Node3D = runtime.pair.rifle.get_node("Magazine")
	var cues: Array[String] = []
	runtime.contact.connect(func(cue): cues.append(cue))
	for fraction in [.12, .5, .91, 1.0]:
		cues.clear()
		var reserve: int = w.reserve
		manager._reloading = true
		manager._reload_remaining = w.reload_time
		manager._process(w.reload_time*fraction)
		if fraction < 1:
			check(manager._reloading and w.mag == w.mag_size-1 and w.reserve == reserve, "no early transfer")
			if fraction == .5:
				check(mag.position.y < -.16, "magazine drawn")

				var count: int = manager.weapons[5].mag
				manager._quick_tactical(5)
				check(manager.weapons[5].mag == count-1, "quick frag")
				# A live frag can intercept the next slot's 15 m test ray.
				var frag := current_scene.get_child(-1)
				check(frag.get_script() == manager.GrenadeScript, "physical frag spawned")
				if frag.get_script() == manager.GrenadeScript:
					frag.free()
			else:
				manager._cancel_reload()
		else:
			check(w.mag == w.mag_size and w.reserve == reserve-1, "completion")
			check(cues == ["release", "out", "seat", "grip"], "tactical contacts")
		check(not manager._reloading and mag.position == Vector3.ZERO and runtime.pair.transform.is_equal_approx(Transform3D.IDENTITY), "rest %.2f" % fraction)


func empty_reload(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var runtime = manager._rifle
	var action: Node3D = runtime.pair.rifle.get_node("Bolt")
	manager._cooldown = 0
	w.mag = 1
	manager._fire_once(w)
	manager._process(.12)

	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(.4)
	manager._cancel_reload()
	check(w.mag == 0 and action.position.z == 0, "cancel empty")
	var cues: Array[String] = []
	runtime.contact.connect(func(cue): cues.append(cue))
	manager._reloading = true
	manager._reload_remaining = w.reload_time
	manager._process(w.reload_time)
	check(cues == ["release", "out", "seat", "bolt", "grip"], "contact order on long frame")
	check(w.mag == w.mag_size and action.transform.is_equal_approx(Transform3D.IDENTITY), "empty return")


# Minimum signed distance over the whole glove, including the backs of the fingers.
func gap(points: PackedVector3Array, center: Vector3, half: Vector3, angle := 0.0) -> float:
	var nearest := INF
	var inverse := Basis(Vector3.RIGHT, -angle)
	for point in points:
		var q := (inverse*(point-center)).abs()-half
		nearest = minf(nearest, q.max(Vector3.ZERO).length()+minf(0, q[q.max_axis_index()]))
	return nearest*1000


func contacts(runtime, slot: int) -> void:
	var pair = runtime.pair
	var gun = pair.rifle
	var small := slot == 2
	for t in [0, .25, .26, .45, .63, .64, .76, .82, .85]:
		runtime.motion.pose(t, 1, true)
		var points := SkinTest.deform(pair.rig.get_node("Glove"), pair.rig)
		var right := gap(points, Vector3(0, -.072, .072) if small else Vector3(0, -.082, .102), Vector3(.015, .0475, .020) if small else Vector3(.016, .0525, .022), deg_to_rad(-20 if small else -22))
		var rail := gap(points, Vector3(0, .002, -.16) if small else Vector3(0, .011, -.21), Vector3(.026, .0245, .075) if small else Vector3(.026, .026, .120))
		var body := gap(points, Vector3(0, -.006, .01) if small else Vector3(0, .014, .020), Vector3(.022, .024, .105) if small else Vector3(.024, .022, .110))
		if small:
			var lip: MeshInstance3D = gun.get_node("MagWellLip")
			var box := lip.get_aabb()
			var lip_gap := gap(points, lip.position + box.get_center(), box.size * .5)
			check(lip_gap >= 0, "MP5 well lip %.2f at %.2f mm" % [t, lip_gap])
			body = minf(body, gap(points, Vector3(0, -.044, .025), Vector3(.009, .003, .0225)))
			body = minf(body, gap(points, Vector3(0, -.034, -.058), Vector3(.017, .012, .0245)))
		else:
			body = minf(body, gap(points, Vector3(0, -.052, .034), Vector3(.0075, .003, .033)))
			body = minf(body, gap(points, Vector3(0, -.020, .030), Vector3(.022, .021, .080)))
		var mag := INF
		var start: Vector3 = gun.get_node("Magazine").position + (Vector3(0, -.025, -.058) if small else Vector3(0, -.035, -.035))
		for i in 8:
			var angle := (.73 if small else .45)*(i+.5)/8
			var step := Vector3.DOWN.rotated(Vector3.RIGHT, angle)*(.020 if small else .0175)
			mag = minf(mag, gap(points, start+step*.5, Vector3(.0125, .0125, .017) if small else Vector3(.013, .01125, .031), angle))
			start += step
		mag = minf(mag, gap(points, start, Vector3(.013, .006, .019) if small else Vector3(.0155, .0055, .0335), .73 if small else .45))
		var latch: Vector3 = gun.get_node("Action").position + (Vector3(-.037, .034, -.137) if small else Vector3(-.028, .034, .135))
		var handle := gap(points, latch, Vector3(.0095, .0075, .0105) if small else Vector3(.0075, .0055, .0105))
		var support := rail if t == 0 else (mag if t <= .64 else handle)
		check(right >= -1.2 and right <= 5 and support >= -1.2 and support <= 5, "locked grip %.2f" % t)
		check(minf(minf(body, rail), minf(mag, handle)) >= -1.2, "clearance %.2f" % t)
		print(slot, " ", t, " right rail body mag handle ", Vector4(right, rail, body, mag), " ", handle)
	runtime.reset()


# Queue the actual hitscan endpoint without spawning a world tracer.
func trajectory(manager, slot: int) -> void:
	var w: Dictionary = manager.weapons[slot]
	var small := slot == 2
	check(w.damage == (20 if small else 42) and w.mag_size == (30 if small else 12)
			and w.auto == small and w.reload_time == (1.6 if small else 1.9)
			and w.get("ads_fov", 56) == (56 if small else 44)
			and is_equal_approx(w.fire_rate, 60.0/850 if small else .25), "slot rules")
	var camera: Camera3D = manager.camera
	# Recoil is applied before the ray. Start each trial from identical aim.
	manager.owner_player.head_pivot.rotation.x = 0
	manager._recoil_rot = Vector3.ZERO
	var target := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.025, .025, .02)
	shape.shape = box
	target.add_child(shape)
	current_scene.add_child(target)
	target.global_position = camera.to_global(Vector3(0, 0, -15).rotated(Vector3.RIGHT, w.recoil))
	await physics_frame
	seed(5700+slot)
	manager._begin_pellet_batch()
	manager._fire_once(w)
	var end: Vector3 = manager._pellet_tracer_ends[0]
	manager._pellet_batch_active = false
	check(end.distance_to(camera.to_global(Vector3(0, 0, -14.99))) < .001, "25 mm target at 15 m")
	print("seeded ", slot, " ", end, " ", manager._recoil_rot, " ", randf())
	target.free()
	manager._process(1)
	w.mag += 1
