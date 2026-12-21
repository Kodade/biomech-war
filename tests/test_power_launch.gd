extends SceneTree
## Compare actual projectiles before their first physics step. No socket required.
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var config = root.get_node("GameConfig")
	config.controls.options.toggle_ads = false
	root.get_node("MatchManager").start_match()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(6, 6, .04)
	wall.add_child(shape)
	arena.add_child(wall)
	for distance in [4.0, .42]:
		wall.position.z = -distance
		await physics_frame
		for slot in [4, 9]:
			for scenario in ["first", "carry", "ads", "swap", "host"]:
				var baseline := launch(slot, scenario, false)
				var actual := launch(slot, scenario, true)
				check(actual == baseline, "launch drift " + str([baseline, actual]))
				print("launch ", distance, " ", slot, " ", scenario, " ", actual)
				if distance < 1 and (slot == 4 or scenario == "host"):
					check(-actual[0].z < distance, "clamped at cover")
	print("Launch failures ", failures)
	quit(1 if failures else 0)


func launch(slot: int, scenario: String, paired: bool) -> Array:
	var actor = load("res://scenes/player.tscn").instantiate()
	current_scene.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var manager = actor.weapon_manager
	manager.set_process(false)
	var aim := Vector3(.08, .04, -1).normalized()
	if scenario == "host":
		manager = load("res://scripts/weapon_manager.gd").new()
		actor.add_child(manager)
		manager.setup_host(actor)
		manager.grant_rpg()
		check(manager.host_input("equip", slot, aim, true) == "", "host equip")
		check(not manager._viewmodel_root and not manager._active_muzzle, "proxy has no view")
	else:
		if not paired:
			manager._rifle_assets = null
		actor.rotation.y = -.08
		manager._process(.016)
		actor._stride.advance(.1, Vector3(.3, 0, -.4), true, 0, 5, 8, false)
		if scenario in ["ads", "swap"]:
			Input.action_press("ads")
			manager._process(.5)
		manager.grant_rpg()
		manager.switch_slot(slot)
		if scenario != "first":
			actor._stride.advance(.1, Vector3(.3, 0, -.4), true, 0, 5, 8, false)
			manager._process(.2)
			manager._physics_process(.016)
			manager._process(.05)
		if scenario == "swap":
			manager.switch_slot(9 if slot == 4 else 4)
			manager.switch_slot(slot)
		var expected := paired and not OS.get_cmdline_user_args().has("--legacy-presentation")
		check((manager._rifle != null) == expected, "local adapter selection")
	seed(57000 + slot)
	if scenario == "host":
		check(manager.host_input("fire", slot, aim, true) == "", "host accepted")
	else:
		manager._fire_once(manager.weapons[slot])
	Input.action_release("ads")
	var projectile = current_scene.get_child(-1)
	check(projectile is Area3D and projectile.shooter == actor, "actual spawn")
	var expected_speed := 36.0 if slot == 4 else 72.0
	check(is_equal_approx(projectile.speed, expected_speed), "launch speed")
	if slot == 9 and scenario != "host":
		var muzzle: Vector3 = manager.to_global(Vector3(0, .016, -.58))
		check(projectile.global_position.distance_to(muzzle + projectile.direction * .15) < .00001, "legacy local plasma")
	var result := [projectile.global_position, projectile.direction * projectile.speed, manager._recoil_rot, randf()]
	projectile.free()
	actor.free()
	return result
