extends SceneTree
## Run directly with -s tests/test_realism_world.gd. No public services.
const RIG := "res://scripts/character_rig.gd"
const DT := 1.0 / 60.0
var failures := 0
var reach := {}
var max_error := 0.0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures < 16:
			printerr("FAIL ", label)


func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	test_custom_model()
	var actor : Node3D = load(RIG).new()
	current_scene.add_child(actor)
	actor.set_process(false)
	actor.setup("Man", "Human Resistance")
	var args := OS.get_cmdline_user_args()
	if args.has("--legacy-presentation") or (args.has("--rifle-study") and not args.has("--realism")):
		check(actor.rifle.has_node("BotProp") and not actor._feet, "legacy body")
		actor.set_weapon_model("pistol_1911")
		check(not actor.rifle.get_child(0).has_node("Gloves"), "legacy prop")
		test_legacy_overrides(actor)
		finish()
		return
	test_remote_pitch(actor)
	var control : Node3D = load(RIG).new()
	control._world = false
	current_scene.add_child(control)
	control.set_process(false)
	for gender in ["Man", "Woman"]:
		for skin in ["Human Resistance", "Biomech Infiltrator"]:
			actor.setup(gender, skin)
			control.setup(gender, skin)
			# Compare identical points in the idle breathing cycle.
			actor._anim_time = 0
			control._anim_time = 0
			test_kit(actor, control)
	control.free()
	test_slow_walk()
	await test_ground(actor)
	actor.free()
	test_bots()
	var menu: Control = load("res://scripts/main.gd").new()
	root.add_child(menu)
	for i in 4:
		menu._primary_btn.select(i)
		menu._refresh_summary()
		check(menu._preview_rig._equipped_model == ["ar15", "mp5", "shotgun_m870", "sniper_m24"][i], "preview primary")
	menu.free()
	await test_replica()
	finish()


func finish() -> void:
	print("Stage G failures ", failures, " max palm error (mm) ", max_error * 1000)
	quit(int(failures > 0))


# A movement snapshot alone cannot tell us whether the owner is aiming.
func test_remote_pitch(actor: Node3D) -> void:
	var low := []
	var raised := []
	for pitch in [-.45, .45]:
		actor.reset_pose()
		for tick in 36:
			if tick == 18:
				actor.remote_shot()
			actor.remote_view(DT, pitch)
			actor.update_locomotion(DT, 0, false)
			if tick == 17:
				low.append(actor.rifle.rotation.x)
		raised.append(actor.rifle.rotation.x)
	check(is_equal_approx(low[0], low[1]), "low carry ignores pitch")
	check(raised[1] - raised[0] > .6, "tracer raise follows pitch")


# Shadow the override path only inside this test process. A separate mesh
# must not survive rejection of a nested first-person skeleton.
func test_legacy_overrides(actor: Node3D) -> void:
	var path := "res://assets/models/weapons/ar15.glb"
	for extra in [Skeleton3D.new(), StaticBody3D.new(), null]:
		var valid := extra == null
		var source := Node3D.new()
		var part := MeshInstance3D.new()
		part.name = "Custom"
		part.mesh = BoxMesh.new()
		source.add_child(part)
		part.owner = source
		if extra:
			part.add_child(extra)
			extra.owner = source
		var packed := PackedScene.new()
		check(packed.pack(source) == OK, "pack weapon override")
		source.free()
		packed.take_over_path(path)
		actor.set_weapon_model("ar15")
		var prop: Node3D = actor.rifle.get_child(0)
		check(prop.has_node("Custom") == valid, "keep only static custom weapon")
		check(prop.has_node("Muzzle"), "weapon remains equipped")
		check(prop.find_children("*", "Skeleton3D", true, false).is_empty(), "no imported arms")
		check(prop.find_children("*", "CollisionObject3D", true, false).is_empty(), "no imported body")
		actor.set_weapon_model("pistol_1911")


func test_custom_model() -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var packed := PackedScene.new()
	check(packed.pack(mesh) == OK, "pack non-emissive override")
	mesh.free()
	packed.take_over_path("user://world_override.tscn")
	var rig: Node3D = load("res://tests/fixtures/world_override.gd").new()
	current_scene.add_child(rig)
	rig.setup("Man", "Biomech Infiltrator", "juggernaut")
	check(rig._mixamo_model != null and not rig._body_root.visible, "override hides procedural body")
	rig.start_windup(.5)
	rig._process(.2)
	check(rig._glb_telegraph_beacon.is_visible_in_tree() and rig._muzzle_charge.is_visible_in_tree(),
			"override preserves attack warnings without clips or emission")
	rig.free()


func test_kit(actor: Node3D, control: Node3D) -> void:
	var slots: Array = load("res://scripts/weapon_manager.gd").SLOT_MODELS
	for id in slots.slice(1):
		actor.set_weapon_model(id)
		var model := actor.rifle.get_child(0) as MeshInstance3D
		check(model != null and model.name == "WeaponModel_" + id, id)
		check(model.mesh.get_surface_count() == 1 and model.layers == 1, "one world surface")
		check(actor.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
		check(model.find_children("*", "Skeleton3D", true, false).is_empty(), "no arms")
		for tick in 108:
			for rig in [actor, control]:
				rig.set_aiming(tick >= 16)
				if tick == 75:
					rig.mark_shot()
				rig.scale.y = .67 if tick >= 80 else 1.0
				rig._process(DT)
				rig.update_locomotion(DT, 0, false)
			check(actor.get_head_world_position().is_equal_approx(control.get_head_world_position()), "head parity")
			for side in ["Left", "Right"]:
				var hand: Node3D = actor.left_hand if side == "Left" else actor.right_hand
				var marker: Node3D = model.get_node("Grip" + side)
				var error := hand.global_position.distance_to(marker.global_position)
				max_error = maxf(max_error, error)
				check(error < .005, id + " " + side + " palm")
				if tick == 74:
					var key: String = id + side
					if not reach.has(key):
						reach[key] = hand.global_position
					check(hand.global_position.is_equal_approx(reach[key]), key + " reach")
			if tick == 74 and not actor._prop.throwable:
				var cheek: Vector3 = actor.rifle.transform * actor._prop.cheek
				if actor._prop.pistol:
					check(absf(actor.rifle.position.x) < .01 and actor.rifle.position.z < -.5, "two-hand extension")
				else:
					var butt: Vector3 = actor.rifle.transform * actor._prop.shoulder
					check(absf(cheek.y - .59) < .005 and absf(cheek.x - .094) < .005, id + " cheek")
					check(absf(butt.z + .114) < .005, id + " shoulder")
		actor.scale = Vector3.ONE
		control.scale = Vector3.ONE
		actor.reset_pose()
		control.reset_pose()


func test_ground(actor: Node3D) -> void:
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.position = Vector3(0, 1, 2)
	var ramp := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(16, .2, 16)
	collider.shape = box
	collider.position.y = -.1
	ramp.add_child(collider)
	ramp.rotation.z = .28
	current_scene.add_child(ramp)
	for i in 40:
		await physics_frame
		actor.update_locomotion(DT, 0, false)
	for boot: Node3D in [actor.left_foot, actor.right_foot]:
		var sole := boot.to_global(Vector3.DOWN * .09)
		check(absf(ramp.to_local(sole).y) < .005, "sole on ramp")
		check(boot.global_basis.y.dot(ramp.basis.y) > .999, "boot normal")
	check(actor._details[0].visible and actor._details[0].position.y > 0, "near moving seal")
	check(actor._feet.pelvis < -.025, "pelvis follows downhill boot")
	var released := false
	for i in 80:
		actor.position.z += .045
		await physics_frame
		actor.update_locomotion(DT, 2.7, false)
		released = released or actor._feet._weights.x < .1
	check(released, "toe-off releases contact")
	actor.position.y = .8
	for i in 22:
		await physics_frame
		actor.update_locomotion(DT, 0, false)
	check(actor._feet.air > .9, "jump")
	actor.position.y = 0
	for i in 5:
		await physics_frame
		actor.update_locomotion(DT, 0, false)
	check(actor._feet.landing > .5, "landing")
	camera.position = actor.position + Vector3.BACK * 13
	for i in 4:
		await physics_frame
		actor.update_locomotion(DT, 0, false)
	check(absf(actor._feet.detail - .5) < .001, "half correction at 13 m")
	camera.position.z = 24
	for i in 25:
		await physics_frame
		actor.update_locomotion(DT, 0, false)
	check(not actor._details[0].visible, "distant seal hidden")
	check(actor._feet.detail == 0 and actor._feet._planes.is_empty(), "distant per-foot probes off")
	await test_stride_clearance(actor, camera, ramp)
	await test_slope_turn(actor, camera, ramp)
	camera.position = actor.position + Vector3.BACK * 30
	await physics_frame
	await physics_frame
	check(actor._feet._support.normal.is_zero_approx(), "no terrain sample beyond 24 m")
	camera.free()
	ramp.free()


# A slow walk stays low without locking the knee or sliding a planted boot.
# Crouch speed and above keep the original gait.
func test_slow_walk() -> void:
	for speed in [.8, 1.6, 3.6, 6.2]:
		var lifts := []
		for world in [true, false]:
			var actor: Node3D = load(RIG).new()
			actor._world = world
			current_scene.add_child(actor)
			actor.set_process(false)
			actor.setup("Man", "Human Resistance")
			var lift := 0.0
			var knee := PI
			var slip := 0.0
			var planted := 0
			var last := Vector3.INF
			for frame in 300:
				actor.position += Vector3.FORWARD * speed * DT
				actor._process(DT)
				actor.update_locomotion(DT, speed, false)
				if frame < 90:
					continue
				var boot: Vector3 = actor.left_foot.global_position
				lift = maxf(lift, boot.y - .09)
				knee = minf(knee, actor.left_shin.quaternion.get_angle())
				if boot.y < .0901:
					planted += 1
					if last.is_finite():
						slip = maxf(slip, absf(boot.z - last.z))
					last = boot
				else:
					last = Vector3.INF
			lifts.append(lift)
			check(knee > .1, "knee stays bent at %.1f m/s" % speed)
			check(slip < .001 and planted > 30, "boot plants without sliding at %.1f m/s" % speed)
			actor.free()
		if speed < 2:
			check(lifts[0] < .065 and lifts[0] > .04, "low slow step, %.3f m" % lifts[0])
		else:
			check(absf(lifts[0] - lifts[1]) < .002, "standard gait unchanged at %.1f m/s" % speed)


# Measure rendered vertices, including the toe cap and heel during swing.
func test_stride_clearance(actor: Node3D, camera: Camera3D, ramp: StaticBody3D) -> void:
	for angle in [.25, -.25]:
		ramp.rotation = Vector3(angle, 0, 0)
		for distance in [2, 13, 20]:
			actor.setup("Woman", "Human Resistance")
			var boots := [actor.left_foot, actor.right_foot]
			var meshes := []
			for boot in boots:
				meshes.append(boot.get_node("Suit").mesh.get_faces())
			var lowest := INF
			var highest := 0.0
			for frame in 100:
				actor.position = ramp.to_global(Vector3.FORWARD * frame * .064)
				camera.position = actor.position + Vector3.BACK * distance
				await physics_frame
				actor.update_locomotion(1.0 / 30, 1.92, false)
				if frame < 20:
					continue
				for side in 2:
					var pose: Transform3D = ramp.global_transform.affine_inverse() * boots[side].global_transform
					var gap := INF
					for vertex: Vector3 in meshes[side]:
						gap = minf(gap, (pose * vertex).y)
					lowest = minf(lowest, gap)
					highest = maxf(highest, gap)
			print("Slope ", angle, " distance ", distance, " minimum mm ", lowest * 1000, " maximum mm ", highest * 1000)
			check(lowest > -.002 and highest > .05, "boot clears ramp and lifts on swing")
			if distance == 20:
				check(actor._feet._planes.is_empty(), "moving distant per-foot probes off")


# Interpolate after the physics sample, as a remote player does. Include
# capsule clearance above the slope, a crouching stop and a half turn.
func test_slope_turn(actor: Node3D, camera: Camera3D, ramp: StaticBody3D) -> void:
	for angle in [.25, -.25]:
		ramp.rotation = Vector3(0, 0, angle)
		for distance in [2, 13, 20]:
			actor.setup("Man", "Human Resistance")
			var boots := [actor.left_foot, actor.right_foot]
			var shins := [actor.left_shin, actor.right_shin]
			var meshes := []
			var guards := []
			for side in 2:
				meshes.append(boots[side].get_node("Suit").mesh.get_faces())
				guards.append(shins[side].get_node("Suit").mesh.get_faces())
			var plants := [0, 0]
			var lowest := INF
			var turn_gap := 0.0
			var lowest_knee := INF
			var samples := 0
			for frame in 150:
				await physics_frame
				var x := minf(frame, 85) * .026
				actor.position = Vector3(x, x * tan(angle) + .013, 0)
				actor.rotation.y = PI * (clampf((frame - 110) / 30.0, 0, 1) - .5)
				actor.scale.y = 1.0 - (smoothstep(55, 70, frame) - smoothstep(90, 105, frame)) / 3.0
				camera.position = actor.position + Vector3.BACK * distance
				actor.update_locomotion(DT, 1.56 if frame < 85 else 0.0, false)
				if distance == 20 and actor._feet._refresh == 5:
					samples += 1
				if frame < 15:
					continue
				var inverse := ramp.global_transform.affine_inverse()
				for side in 2:
					# The knee pivot may clear a ramp while the guard clips it.
					var shin: Transform3D = inverse * shins[side].global_transform
					for vertex: Vector3 in guards[side]:
						lowest_knee = minf(lowest_knee, (shin * vertex).y)
					var pose: Transform3D = inverse * boots[side].global_transform
					var gap := INF
					for vertex: Vector3 in meshes[side]:
						gap = minf(gap, (pose * vertex).y)
					lowest = minf(lowest, gap)
					if frame < 85 and absf(gap) < .005:
						plants[side] += 1
					if frame >= 110:
						turn_gap = maxf(turn_gap, gap)
			print("Turn ", angle, " distance ", distance, " plants ", plants, " range mm ", lowest * 1000, " to ", turn_gap * 1000)
			if distance == 20:
				check(samples > 0 and samples <= 26, "shared support at most once per six ticks on slow walk")
			check(lowest_knee > 0, "shin mesh above ramp, minimum %.3f mm" % (lowest_knee * 1000))
			check(lowest > -.002, "crouch and turn clear ramp")
			check(turn_gap < .005, "stopped boots stay planted through turn")
			check(mini(plants[0], plants[1]) >= 10, "both boots plant repeatedly")


func test_bots() -> void:
	for tier in ["standard", "enforcer", "juggernaut"]:
		var bot: Node = load("res://scripts/biomech_bot.gd").new()
		bot.bot_tier = tier
		current_scene.add_child(bot)
		var rig: Node3D = bot.rig
		rig.set_overclock(tier == "juggernaut")
		if tier == "juggernaut":
			check(rig._heavy_gait and rig._telegraph_timer > 0, "boss entry")
		rig.start_windup(.5)
		rig._process(.2)
		check(rig._muzzle_charge.visible and rig._muzzle_charge.global_position.distance_to(
				rig.rifle.to_global(rig._prop.muzzle)) < .001, "muzzle charge")
		if tier == "juggernaut":
			check(rig._overclock > 0, "boss overclock")
		rig.mark_shot()
		rig.update_locomotion(DT, 0, true)
		rig.flash_stun()
		rig.play_hit_flinch(Vector3.RIGHT, 1, true)
		rig.play_death_collapse()
		rig._death_tween.custom_step(1)
		check(not rig._muzzle_charge.visible and rig.torso.position.y < .25, "collapse")
		rig.reset_pose()
		check(not rig.is_dead() and rig._recoil == 0, "reset")
		bot.free()


# Exercise the actual host snapshot and tracer RPCs over loopback, with a
# separate SceneMultiplayer for the observer and no external room service.
func test_replica() -> void:
	var server := ENetMultiplayerPeer.new()
	server.set_bind_ip("127.0.0.1")
	check(server.create_server(0, 1) == OK, "listen")
	root.multiplayer.multiplayer_peer = server
	var branch := Node3D.new()
	root.add_child(branch)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, branch.get_path())
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1", server.host.get_local_port()) == OK, "client")
	api.multiplayer_peer = peer
	for i in 120:
		await process_frame
		if root.multiplayer.get_peers().size() == 1:
			break
	var baseline := []
	for gender in ["Man", "Woman"]:
		for skin in ["Human Resistance", "Biomech Infiltrator"]:
			var copies := []
			for parent in [root, branch]:
				var player: Node = load("res://scripts/player.gd").new()
				player.name = "Operator"
				player.peer_id = 42
				player.set_multiplayer_authority(42)
				player.remote_gender = gender
				player.remote_skin = skin
				parent.add_child(player)
				player.set_process(false)
				player.set_physics_process(false)
				player._remote_rig.set_process(false)
				copies.append(player)
			var host: Node = copies[0]
			var observer: Node = copies[1]
			host._host_weapons.switch_slot(3)
			host._publish_state(0, .1, 0, true)
			host.broadcast_tracer(Vector3.UP, Vector3.ONE)
			var rig: Node3D = observer._remote_rig
			for i in 120:
				await process_frame
				if observer._snapshot_seq and rig._remote_kick:
					break
			check(rig._remote_kick == 1 and rig._equipped_model == "pistol_1911", "replica weapon and recoil")
			check(observer.find_children("*", "Skeleton3D", true, false).is_empty(), "no local skeleton on replica")
			check(rig.rifle.find_children("Gloves", "", true, false).is_empty(), "no local gloves on replica")
			observer._process_remote(DT)
			var body: CapsuleShape3D = observer._collider.shape
			var state := [observer.hp, observer.WALK_SPEED, observer.SPRINT_SPEED, observer.CROUCH_SPEED,
					body.height, body.radius, observer._remote_head_shape.shape.radius, observer._remote_head_area.position]
			if baseline.is_empty():
				baseline = state
			check(state == baseline and observer._net_crouched, "replica cosmetic parity")
			host.free()
			observer.free()
	peer.close()
	server.close()
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	set_multiplayer(null, branch.get_path())
	branch.free()
