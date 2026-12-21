extends SceneTree
## Exercise the same host inventory, physics queries and damage sinks as ENet.
## The live two-peer test separately verifies sender routing and kill credit.

var failures := 0
var mm: Node
var config: Node
var shooter: CharacterBody3D
var weapon: Node3D


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func snapshot(target: Node) -> Array:
	return [target.hp, target.armor, mm.get_scoreboard_sorted().duplicate(true)]


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(0, 2) != OK:
		quit(1)
		return
	root.multiplayer.multiplayer_peer = peer
	mm = root.get_node("MatchManager")
	config = root.get_node("GameConfig")
	config.game_mode = "ffa"
	config.friendly_fire = false
	mm.start_match()
	var player := load("res://scripts/player.gd")
	shooter = player.new()
	shooter.peer_id = 2
	world.add_child(shooter)
	shooter.set_process(false)
	shooter._spawn_protect_timer = 0.0
	weapon = shooter._host_weapons
	var human: CharacterBody3D = player.new()
	human.peer_id = 1
	world.add_child(human)
	human._spawn_protect_timer = 0.0
	var bot: CharacterBody3D = load("res://scripts/biomech_bot.gd").new()
	world.add_child(bot)
	for target in [human, bot]:
		target.set_physics_process(false)
		target.set_process(false)
		target.position = Vector3(50, 0, 0)
	for target in [human, bot]:
		await exercise(target)
		target.position = Vector3(50, 0, 0)
	await exercise_arsenal(bot)
	shooter.set_physics_process(false)
	world.remove_child(shooter)
	shooter._rpc_move(shooter._movement_seq + 1, shooter._life, Vector3.ZERO, 0, 0, 0, false)
	check(shooter._pending_move.is_empty(), "late movement ignored after arena teardown")
	shooter.free()
	peer.close()
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	print("Combat authority failures: ", failures)
	quit(1 if failures else 0)


func exercise(target: CharacterBody3D) -> void:
	var label := "player " if target.is_in_group("player") else "bot "
	target.position = Vector3(0, 0, -8)
	target.hp = 100.0
	target.armor = 100.0
	shooter.team_id = ""
	target.team_id = ""
	config.game_mode = "ffa"
	weapon._next_fire = 0.0
	weapon.weapons[1].mag = 30
	await physics_frame
	await physics_frame
	var before := snapshot(target)
	for amount in [NAN, INF, -1.0, 0.0]:
		check(not target.apply_damage(amount, true, true, shooter), label + "invalid amount")
	for aim in [Vector3.ZERO, Vector3(NAN, 0, 0), Vector3(INF, 0, 0), Vector3(0, 0, -500)]:
		check(weapon.host_input("fire", 1, aim, false) == "aim", label + "invalid aim")
	for slot in [0, 4, 9, 999]:
		check(weapon.host_input("fire", slot, Vector3.FORWARD, false) == "slot", label + "locked or unknown")
	check(weapon.host_input("fire", 8, Vector3.FORWARD, true) == "unequipped", label + "wrong slot")
	check(weapon.host_input("fake", 1, Vector3.FORWARD, false) == "action", label + "unknown action")
	shooter._dead = true
	check(weapon.host_input("fire", 1, Vector3.FORWARD, false) == "inactive", label + "dead shooter")
	shooter._dead = false
	shooter._spawn_protect_timer = 1.0
	check(weapon.host_input("fire", 1, Vector3.FORWARD, false) == "protected", label + "protected shooter")
	shooter._spawn_protect_timer = 0.0
	mm._active = false
	check(weapon.host_input("fire", 1, Vector3.FORWARD, false) == "inactive", label + "match over")
	mm._active = true
	check(snapshot(target) == before and weapon.weapons[1].mag == 30, label + "invalid input preserves vitals, ammo and score")
	target._dead = true
	check(not target.apply_damage(28.0, false, false, shooter) and snapshot(target) == before, label + "dead target")
	target._dead = false
	if target.is_in_group("player"):
		target._spawn_protect_timer = 1.0
		check(not target.apply_damage(28.0, false, false, shooter) and snapshot(target) == before, label + "protected target")
		target._spawn_protect_timer = 0.0
		config.game_mode = "coop"
		check(not target.apply_damage(28.0, false, false, shooter) and snapshot(target) == before, label + "co-op teammate")
	config.game_mode = "tdm"
	shooter.team_id = "resistance"
	target.team_id = "resistance"
	weapon.host_input("fire", 1, Vector3.FORWARD, false)
	check(snapshot(target) == before, label + "friendly fire")
	target.team_id = "biomech"
	weapon._next_fire = 0.0
	target.position.z = -175
	await physics_frame
	await physics_frame
	weapon.host_input("fire", 1, Vector3.FORWARD, false)
	check(snapshot(target) == before, label + "out of range")
	target.position.z = -8
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	wall.add_child(shape)
	wall.position = Vector3(0, 1.6, -4)
	current_scene.add_child(wall)
	await physics_frame
	await physics_frame
	weapon._next_fire = 0.0
	weapon.host_input("fire", 1, Vector3.FORWARD, false)
	check(snapshot(target) == before, label + "cover")
	wall.queue_free()
	await physics_frame
	await physics_frame
	weapon._next_fire = 0.0
	var body := Vector3(0, -0.65, -8).normalized()
	weapon.host_input("fire", 1, body, false)
	check(is_equal_approx(target.hp, 90.2) and is_equal_approx(target.armor, 81.8), label + "28 body damage split by vest")
	before = snapshot(target)
	check(weapon.host_input("fire", 1, Vector3.FORWARD, false) == "rate" and snapshot(target) == before, label + "cooldown")
	weapon._next_fire = 0.0
	weapon.host_input("fire", 1, Vector3.FORWARD, false)
	check(is_equal_approx(target.hp, 34.2) and is_equal_approx(target.armor, 81.8) and snapshot(target)[2] == before[2], label + "head doubles and bypasses vest")
	weapon._next_fire = 0.0
	weapon.weapons[1].mag = 0
	check(weapon.host_input("fire", 1, body, false) == "empty", label + "empty")
	check(weapon.host_input("reload", 1, body, false) == "" and weapon.host_input("fire", 1, body, false) == "action", label + "reload lock")
	weapon._process(2.0)
	check(weapon.weapons[1].mag == 30, label + "reload completes")


func exercise_arsenal(bot: CharacterBody3D) -> void:
	bot.position = Vector3(0, 0, -3)
	bot.hp = 500.0
	bot.armor = 0.0
	await physics_frame
	await physics_frame
	var aim := Vector3(0, -0.65, -3).normalized()
	weapon.host_input("equip", 7, aim, true)
	weapon.host_input("fire", 7, aim, true)
	check(is_equal_approx(bot.hp, 388.0) and weapon.weapons[7].mag == 5, "one shell, eight body pellets")
	# A zero-width cone makes the long-range falloff assertion deterministic.
	weapon.weapons[7].spread_deg = 0.0
	bot.position.z = -36
	await physics_frame
	await physics_frame
	weapon._next_fire = 0.0
	weapon.host_input("fire", 7, Vector3(0, -0.65, -36).normalized(), true)
	check(is_equal_approx(bot.hp, 343.2), "distant pellets deal 40 percent")
	bot.position.z = -8
	await physics_frame
	await physics_frame
	aim = Vector3(0, -0.65, -8).normalized()
	shooter.host_note_pickup_grant("rpg")
	weapon._next_fire = 0.0
	weapon.host_input("fire", 4, aim, false)
	for frame in range(22):
		await physics_frame
	check(is_equal_approx(bot.hp, 218.2) and weapon.weapons[4].mag == 0, "host rocket direct impact")
	weapon._next_fire = 0.0
	weapon.host_input("equip", 9, aim, false)
	weapon.host_input("fire", 9, aim, false)
	for frame in range(12):
		await physics_frame
	check(is_equal_approx(bot.hp, 194.2), "host plasma sweep")
	weapon._next_fire = 0.0
	weapon.host_input("quick", 5, aim, false)
	var frag := current_scene.get_child(-1)
	check(frag is RigidBody3D and weapon.weapons[5].mag == 0, "quick frag consumes grenade")
	frag._apply_frag(bot.global_position + Vector3.UP + Vector3.RIGHT * 2.75)
	check(is_equal_approx(bot.hp, 128.575), "frag splash uses host distance")
	frag.queue_free()
