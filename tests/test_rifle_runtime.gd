extends SceneTree
## The runner supplies expected procedural modes independently of the game gate.
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func run() -> void:
	var args := OS.get_cmdline_user_args()
	# Shadow the imported scene in this process only, leaving the checkout intact.
	var invalid := PackedScene.new()
	if args.has("--invalid-rifle") or args.has("--invalid-arms"):
		var empty := Node3D.new()
		check(invalid.pack(empty) == OK, "pack invalid fixture")
		empty.free()
		var pair := preload("res://scripts/realism/rifle_pair.gd")
		invalid.take_over_path(pair.INFILTRATOR if args.has("--invalid-arms") else pair.RIFLE)
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	config.character_skin = "Biomech Infiltrator" if args.has("--infiltrator") else "Human Resistance"
	config.controls.options.toggle_ads = false
	var actor = load("res://scenes/player.tscn").instantiate()
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	await process_frame
	var study := args.has("--expect-study")
	var enabled := not (study or args.has("--legacy-presentation") or args.has("--expect-fallback"))
	if args.has("--invalid-rifle"):
		check(manager._rifle_assets != null and manager._rifle_assets.gun == invalid
				and manager._rifle_assets.sleeves != null, "invalid fixture reached the rifle factory")
	elif args.has("--invalid-arms"):
		check(manager._rifle_assets != null and manager._rifle_assets.sleeves == invalid
				and manager._rifle_assets.gun != null, "invalid fixture reached the arm factory")
	elif args.has("--expect-fallback"):
		check(manager._rifle_assets != null and (manager._rifle_assets.gun == null
				or manager._rifle_assets.sleeves == null), "missing scene reached the rifle factory")
	elif not enabled:
		check(manager._rifle_assets == null, "procedural modes skip imported scenes")
	check(actor.realism_active == enabled and (manager._rifle != null) == enabled, "local rifle activation")
	if not enabled:
		var expected = load("res://scripts/rifle_pose.gd") if study else load("res://scripts/weapon_models.gd").ReloadPose
		check(manager._reload_pose != null and manager._reload_pose.get_script() == expected,
				"study pose" if study else "ordinary procedural pose")
		check(manager._viewmodel_root.get_child(0).has_node("Gloves/Left")
				and not actor._fp_sleeves.get_child(0).visible, "procedural gloves without duplicate arms")
	if manager._rifle:
		check(not actor._fp_sleeves.get_child(0).visible and not manager._reload_pose, "one set of arms")
		await check_low_cover(actor, manager)
		await check_aim(actor, manager)
		check_framing(actor, manager)
		check_wall_approach(actor, manager)
		check_wall_equip(actor, manager)
		await check_doorway(actor, manager)
		check_trigger(manager)
		check_reload(actor, manager)
		manager.switch_slot(2)
		check(actor.realism_active and manager._rifle.pair.rifle.has_node("Foregrip"), "MP5")
		config.character_skin = "Biomech Infiltrator"
		manager.switch_slot(1)
		check(manager._rifle and manager._rifle.pair.rig.has_node("Carapace"), "Infiltrator Man")
		check(manager._rifle_assets.skin == config.character_skin
				and manager._rifle_assets.sleeves.resource_path == manager._rifle.pair.INFILTRATOR,
				"inventory retains swapped armor")
		manager.switch_slot(2)
		config.character_gender = "Woman"
		manager.switch_slot(1)
		check(manager._rifle and manager._rifle.pair.rig.has_node("Carapace"), "Infiltrator Woman")
		manager.switch_slot(2)
		config.character_skin = "Human Resistance"
		manager.weapons[1].model_id = "r6"
		manager.switch_slot(1)
		check(manager._rifle and manager._rifle.pair.rifle.has_node("Optic"), "R6")
		manager.switch_slot(2)
		manager.weapons[1].model_id = "ar15"
		config.character_gender = "Woman"
		manager.switch_slot(1)
		check(actor.realism_active and manager._rifle.pair.rig.has_node("Ripstop"), "Resistance Woman")
		begin(manager, 0)
		manager._process(.83)
		actor._die("test")
		check(not manager._reloading and rested(manager._rifle) and not manager.visible, "death")
	quit(1 if failures else 0)


# A standing player can see over the barrier while the handguard overlaps it.
func check_low_cover(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	var eye := camera.global_transform
	var source: Vector3 = manager._get_muzzle_world_position()
	var barrier := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 1.4, .1)
	shape.shape = box
	barrier.add_child(shape)
	current_scene.add_child(barrier)
	barrier.global_transform = eye.translated_local(Vector3(0, -.9, -.75))
	var runtime = manager._rifle
	runtime.clearance = 2
	manager._process(1.0)
	await physics_frame
	await physics_frame
	var receiver: MeshInstance3D = runtime.pair.rifle.get_node("Receiver")
	var vertices := PackedVector3Array()
	for surface in receiver.mesh.get_surface_count():
		vertices.append_array(receiver.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var overlap := 0.0
	for point in (barrier.global_transform.affine_inverse() * receiver.global_transform) * vertices:
		if absf(point.z) < .05:
			overlap = maxf(overlap, .7 - point.y)
	check(overlap > .01, "unprotected handguard overlaps low cover by %.4f m" % overlap)
	runtime.probe(camera, actor)
	manager._process(1.0 / 60)
	var gap := .70 + camera.to_local(manager._active_muzzle.global_position).z
	check(gap > 0 and gap < .15, "low cover muzzle gap %.4f m" % gap)
	check(camera.global_transform == eye and manager._get_muzzle_world_position().is_equal_approx(source),
			"low cover preserves camera and shot source")
	Input.action_press("ads")
	manager._process(1.0)
	runtime.probe(camera, actor)
	manager._process(1.0)
	check(runtime.clearance > 1 and runtime.glass.get_shader_parameter("aiming")
			and not actor.hud._ch_top.visible, "clear ADS above low cover")
	Input.action_release("ads")
	barrier.free()
	runtime.clearance = 2
	manager._process(1.0)


func check_aim(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	var runtime = manager._rifle
	Input.action_press("ads")
	var handoff := 0
	for frame in range(1, 31):
		manager._process(1.0 / 60)
		var dot: bool = runtime.glass.get_shader_parameter("aiming")
		var bars: bool = actor.hud._ch_top.visible
		if dot and handoff == 0:
			handoff = frame
		if bars == dot or (frame <= 11 and dot) or (handoff and bars):
			check(false, "aim handoff frame %d" % frame)
	check(handoff > 11 and handoff < 20, "bars until lens aligns at frame %d" % handoff)
	manager._process(1.0)
	var sight: Node3D = runtime.pair.rifle.get_node("Sight")
	var direction := -camera.global_basis.z
	for distance in [1, 15, 150]:
		var aim := camera.unproject_position(camera.global_position + direction * distance)
		check(aim.distance_to(camera.unproject_position(sight.global_position)) < .5, "ray %d m" % distance)
	check(not actor.hud._ch_top.visible and runtime.glass.get_shader_parameter("aiming"), "single dot")
	actor.hud.show_hitmarker(true)
	check(actor.hud.hitmarker_label.visible, "hit feedback")
	var comfort = root.get_node("ProfileManager").comfort
	for index in comfort.COLORS.size():
		comfort.reticle = index
		comfort.bold = index % 2 == 1
		manager._process(.016)
		check(runtime.glass.get_shader_parameter("tint") == comfort.COLORS[index]
				and (runtime.glass.get_shader_parameter("radius") > 2) == comfort.bold, "reticle %d" % index)
	var origin: Vector3 = manager._get_muzzle_world_position()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 2, .1)
	shape.shape = box
	wall.add_child(shape)
	current_scene.add_child(wall)
	wall.global_position = camera.global_position + direction * .45
	await physics_frame
	await physics_frame
	runtime.probe(camera, actor)
	check(is_equal_approx(runtime.clearance, .4), "world probe excludes owner")
	wall.free()
	manager._process(.8)
	check(manager._get_muzzle_world_position().is_equal_approx(origin)
			and camera.global_position.distance_to(manager._active_muzzle.global_position) < .4, "wall only moves visuals")
	manager._fire_once(manager.weapons[1])
	manager._process(.001)
	var view: Transform3D = camera.global_transform.affine_inverse() * runtime.pair.global_transform
	var bounds: AABB = view * runtime.pair.rifle.get_node("Receiver").get_aabb()
	check(bounds.end.z < -camera.near and manager.weapons[1].mag == 29, "stock clears on shot")
	Input.action_release("ads")
	manager._process(.001)
	check(actor.hud._ch_top.visible and not runtime.glass.get_shader_parameter("aiming"), "immediate exit")
	runtime.clearance = 2
	manager._process(1.0)
	check(actor.hud._ch_top.visible and not runtime.glass.get_shader_parameter("aiming"), "hip restores bars")
	var config = root.get_node("GameConfig")
	for shake in [1.0, 0.0]:
		config.camera_shake_scale = shake
		camera.rotate_y(.3)
		manager._process(.016)
		var relative: Basis = camera.global_basis.inverse() * runtime.pair.global_basis
		check((relative.get_euler().length() > .001) == (shake > 0), "turn lag at shake %.1f" % shake)


# Drive the same probe distances at two speeds without moving the gameplay camera.
func check_wall_approach(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	var eye := camera.global_transform
	var source: Vector3 = manager._get_muzzle_world_position()
	for speed in [2.6, 6.2]:
		var previous := 2.0
		var nearest := 2.0
		var step: float = speed / 60.0
		var distance := 1.5
		while distance > .4:
			distance = maxf(.4, distance - step)
			manager._rifle.clearance = distance
			manager._process(1.0 / 60)
			var depth := -camera.to_local(manager._active_muzzle.global_position).z
			nearest = minf(nearest, distance - depth)
			if previous < 2 and absf(depth - previous) > step + .02:
				check(false, "abrupt muzzle travel at %.1f m/s" % speed)
			previous = depth
		check(nearest > 0, "wall gap %.3f m at %.1f m/s" % [nearest, speed])
		manager._rifle.clearance = 2
		manager._process(1.0)
	check(camera.global_transform == eye and manager._get_muzzle_world_position().is_equal_approx(source),
			"approach preserves camera and shot source")


func check_wall_equip(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	manager.switch_slot(2)
	manager._process(.5)
	manager.switch_slot(1)
	for delta in [0.0, .008, .008]:
		if delta > 0:
			manager._process(delta)
		var depth := -camera.to_local(manager._active_muzzle.global_position).z
		check(depth > .2 and depth < .4, "safe equip before probe %.3f m" % depth)
	manager._rifle.clearance = 2
	manager._process(.5)
	check(-camera.to_local(manager._active_muzzle.global_position).z > .9, "extends in open space")


# A 1.4 m opening with both jambs at capsule distance. Keep the physics
# bodies fixed and replay lateral movement at 60 Hz in the camera's basis.
func check_doorway(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	var start: Vector3 = actor.global_position
	var config = root.get_node("GameConfig")
	var prior_shake: float = config.camera_shake_scale
	config.camera_shake_scale = 1.0
	var doorway := StaticBody3D.new()
	for side in [-1, 1]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2, 2, .1)
		shape.shape = box
		shape.position = Vector3(side * 1.7, 0, -.45)
		doorway.add_child(shape)
	current_scene.add_child(doorway)
	doorway.global_transform = camera.global_transform
	await physics_frame
	await physics_frame
	var receiver: MeshInstance3D = manager._rifle.pair.rifle.get_node("Receiver")
	var front := PackedVector3Array()
	for surface in receiver.mesh.get_surface_count():
		for vertex: Vector3 in receiver.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if vertex.z < -.1:
				front.append(vertex)
	check(not front.is_empty(), "imported fore-end and barrel")
	for ads in [false, true]:
		if ads:
			Input.action_press("ads")
			camera.fov = actor.ADS_FOV
		for speed: float in [actor.CROUCH_SPEED, actor.WALK_SPEED, actor.SPRINT_SPEED]:
			if ads and speed == actor.SPRINT_SPEED:
				continue # Player disables sprint while aiming.
			for side: int in [-1, 1]:
				actor.global_position = start
				manager._rifle.probe(camera, actor)
				manager._process(1.5)
				check(-camera.to_local(manager._active_muzzle.global_position).z > .8, "open doorway")
				traverse(actor, manager, doorway, receiver, front, speed, side, ads)
	Input.action_release("ads")
	camera.fov = 78
	actor.global_position = start
	doorway.free()
	config.camera_shake_scale = prior_shake
	manager._rifle.clearance = 2
	manager._process(1.0)


func traverse(actor, manager, doorway: Node3D, receiver: MeshInstance3D,
		front: PackedVector3Array, speed: float, side: int, ads: bool) -> void:
	var camera: Camera3D = actor.camera
	var start: Vector3 = actor.global_position
	var source := camera.to_local(manager._get_muzzle_world_position())
	var sight: Node3D = manager._rifle.pair.rifle.get_node("Sight")
	var center := camera.get_viewport().get_visible_rect().get_center()
	var muzzle_gap := 2.0
	var mesh_gap := 2.0
	var stock_gap := 2.0
	var step := speed / 60.0
	# Include a grazing sample with the eye still inside the opening.
	var edge := .7 - (.23 if side > 0 and not ads else .008)
	for tick in range(-floori(edge / step), ceili((1.1 - edge) / step) + 1):
		actor.global_position = start + doorway.global_basis.x * side * (edge + tick * step)
		actor._stride.advance(1.0 / 60, Vector3.RIGHT * side * step, true, 0.0,
				actor.WALK_SPEED, actor.SPRINT_SPEED, speed == actor.CROUCH_SPEED)
		var eye := camera.global_transform
		manager._rifle.probe(camera, actor)
		manager._process(1.0 / 60)
		var muzzle := doorway.to_local(manager._active_muzzle.global_position)
		if absf(muzzle.x) >= .7:
			muzzle_gap = minf(muzzle_gap, .4 + muzzle.z)
		var local := doorway.global_transform.affine_inverse() * receiver.global_transform
		for point in local * front:
			if absf(point.x) >= .7:
				mesh_gap = minf(mesh_gap, .4 + point.z)
		var view := eye.affine_inverse() * receiver.global_transform
		stock_gap = minf(stock_gap, -(view * receiver.get_aabb()).end.z - camera.near)
		var shot := camera.to_local(manager._get_muzzle_world_position())
		if camera.global_transform != eye or not shot.is_equal_approx(source):
			check(false, "doorway moved camera or gameplay origin")
		var dot: bool = manager._rifle.glass.get_shader_parameter("aiming")
		if manager._reloading or dot != ads or actor.hud._ch_top.visible == ads:
			check(false, "doorway aim state")
		if ads and camera.unproject_position(sight.global_position).distance_to(center) > .5:
			check(false, "doorway sight drift")
	check(muzzle_gap > 0 and muzzle_gap < 2 and mesh_gap > 0 and mesh_gap < 2 and stock_gap > 0,
			"doorway ADS=%s side=%d %.1f m/s muzzle/mesh/near gaps %.4f/%.4f/%.4f m" %
			[ads, side, speed, muzzle_gap, mesh_gap, stock_gap])


func begin(manager, rounds: int) -> void:
	manager.weapons[1].mag = rounds
	manager._reloading = true
	manager._reload_remaining = manager.weapons[1].reload_time


func rested(runtime) -> bool:
	var pair = runtime.pair
	return pair.transform.is_equal_approx(Transform3D.IDENTITY) and (
			pair.rifle.get_node("Magazine").transform == pair.rests.Magazine
			and pair.rifle.get_node("Action").transform == pair.rests.Action)


func check_reload(actor, manager) -> void:
	var cues: Array[String] = []
	manager._rifle.contact.connect(func(cue): cues.append(cue))
	for rounds in [0, 12]:
		cues.clear()
		begin(manager, rounds)
		manager._process(.8)
		check(not rested(manager._rifle), "exchange")
		manager._process(.001)
		manager._process(1.0)
		check(manager.weapons[1].mag == rounds and manager._reloading, "no early ammo")
		manager._process(.15)
		var expected := ["release", "out", "seat", "grip"]
		if rounds == 0:
			expected.insert(3, "bolt")
		check(cues == expected and rested(manager._rifle) and manager.weapons[1].mag == 30, "one cue per crossing %d" % rounds)
	for seconds in [.14, .84, 1.76]:
		begin(manager, 3)
		manager._process(seconds)
		var old = manager._rifle
		manager.switch_slot(2)
		manager.switch_slot(1)
		manager._process(2.0)
		check(rested(old) and rested(manager._rifle) and manager.weapons[1].mag == 3, "swap %.2f" % seconds)
	begin(manager, 1)
	manager._process(.84)
	var grenades: int = manager.weapons[5].mag
	manager._quick_tactical(5)
	check(rested(manager._rifle) and not manager._reloading and actor.realism_active
			and manager.weapons[5].mag == grenades - 1, "quick throw")


func check_framing(actor, manager) -> void:
	var camera: Camera3D = actor.camera
	var pair = manager._rifle.pair
	var rig: Skeleton3D = pair.rig
	var magazine: MeshInstance3D = pair.rifle.get_node("Magazine")
	var size := camera.get_viewport().get_visible_rect().size
	Input.action_press("ads")
	camera.fov = 56
	manager._process(1.0)
	begin(manager, 3)
	var previous := 0.0
	for seconds: float in [.475, .798, 1.083, 1.23]:
		manager._process(seconds - previous)
		previous = seconds
		var wrist := rig.get_bone_global_pose(rig.find_bone("Wrist_L"))
		var hand := camera.unproject_position(rig.to_global(wrist.origin)) / size
		var mag := camera.unproject_position(magazine.to_global(magazine.get_aabb().get_center())) / size
		var muzzle := camera.unproject_position(manager._active_muzzle.global_position) / size
		check(hand.y < .94 and mag.y < .94 and muzzle.x > .56 and actor.hud._ch_top.visible,
				"held aim reload %.3f" % seconds)
	manager._cancel_reload()
	Input.action_release("ads")
	camera.fov = 78
	manager._process(1.0)


func check_trigger(manager) -> void:
	manager.switch_slot(2)
	manager.switch_slot(1)
	manager._process(1.0)
	var runtime = manager._rifle
	var rig: Skeleton3D = runtime.pair.rig
	var action: Node3D = runtime.pair.rifle.get_node("Action")
	var slot: Dictionary = manager.weapons[1]
	slot.mag = 30
	var idle: Array[Quaternion] = []
	for i in 3:
		idle.append(rig.get_bone_pose_rotation(rig.find_bone("Index%d_R" % (i + 1))))
	var tip := rig.find_bone("Index3_R")
	var step := 1.0 / 60
	Input.action_press("fire")
	manager._process(step)
	for i in 3:
		var joint := rig.find_bone("Index%d_R" % (i + 1))
		check(idle[i].angle_to(rig.get_bone_pose_rotation(joint)) > .005, "accepted joint %d" % i)
	check(slot.mag == 29, "single accepted shot")
	var pressed := rig.get_bone_pose_rotation(tip)
	var stable := true
	for tick in 15:
		manager._process(step)
		stable = stable and rig.get_bone_pose_rotation(tip) == pressed and action.transform == runtime.pair.rests.Action
	check(stable, "burst holds trigger and charging handle still")
	check(slot.mag < 29, "automatic burst")
	Input.action_release("fire")
	manager._process(.05)
	var relaxed := rig.get_bone_pose_rotation(tip)
	check(relaxed != pressed and relaxed != idle[2], "gradual release")
	manager._process(.15)
	check(rig.get_bone_pose_rotation(tip) == idle[2], "released")
	slot.mag = 0
	Input.action_press("fire")
	manager._process(.2)
	check(rig.get_bone_pose_rotation(tip) == idle[2], "dry fire stays relaxed")
	slot.mag = 1
	manager._process(step)
	check(slot.mag == 0 and rig.get_bone_pose_rotation(tip) == pressed, "last round presses")
	manager._process(.15)
	check(rig.get_bone_pose_rotation(tip) == idle[2], "empty stops held press")
	slot.mag = 30
	manager._process(.2)
	manager.clear_scope()
	check(rig.get_bone_pose_rotation(tip) == idle[2], "interruption resets")
	manager._process(.2)
	begin(manager, 12)
	manager._process(.15)
	check(rig.get_bone_pose_rotation(tip).angle_to(idle[2]) > .2, "reload overrides press")
	manager._cancel_reload()
	Input.action_release("fire")
	check(rig.get_bone_pose_rotation(tip) == idle[2], "cancel restores grip")
	check(is_equal_approx(slot.reload_time, 1.90), "AR reload duration")
	slot.mag = 30
	manager._process(1.0)
	manager._fire_once(slot)
	manager.switch_slot(2)
	check(rig.get_bone_pose_rotation(tip) == idle[2], "swap clears old press")
	manager.switch_slot(1)
	manager._process(1.0)
