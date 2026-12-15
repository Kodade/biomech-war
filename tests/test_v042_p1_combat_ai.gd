extends SceneTree
## Run with godot --headless --path . -s tests/test_v042_p1_combat_ai.gd.
## Separate viewports give each ENet peer an independent physics world.

var failures := 0
var world: Node3D
var clients: Array[SubViewport] = []
var markers := 0


class FeedbackRecorder extends Node3D:
	var weapon: Node3D
	var results: Array = []

	func present_hit(head: bool, armor: bool, broke: bool, killed: bool) -> void:
		results.append([head, armor, broke, killed])
		weapon.present_hit(head, armor, broke, killed)


class Dummy extends CharacterBody3D:
	var armor := 5.0
	var hp := 20.0

	func apply_damage(amount: float, _head: bool, _blast: bool, _attacker: Node) -> bool:
		if hp <= 0:
			return false
		hp -= amount
		armor = 0.0
		return true

	func is_dead() -> bool:
		return hp <= 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func box(body: PhysicsBody3D, pos: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = pos
	world.add_child(body)


func run() -> void:
	world = Node3D.new()
	world.name = "Arena"
	root.add_child(world)
	current_scene = world
	var audio_rpc: Dictionary = root.get_node("AudioManager").get_script().get_rpc_config()
	for cue in ["_rpc_play_gunshot_3d", "_rpc_impacts", "_rpc_play_explosion_3d", "_rpc_spawn_smoke_volume"]:
		check(audio_rpc[cue].rpc_mode == MultiplayerAPI.RPC_MODE_AUTHORITY, cue + " rejects peer senders")
	var grenade := load("res://scripts/projectile_grenade.gd")
	check(grenade.DetonationEffects.get_rpc_config().present.rpc_mode == MultiplayerAPI.RPC_MODE_AUTHORITY,
			"only host can present a grenade")
	await test_cover()
	await test_network()
	print("P1 failures: ", failures)
	quit(1 if failures else 0)


func test_cover() -> void:
	var floor_body := StaticBody3D.new()
	box(floor_body, Vector3(0, -0.5, 0), Vector3(50, 1, 50))
	var wall := StaticBody3D.new()
	box(wall, Vector3(0, 1, -3), Vector3(4, 3, 0.5))
	wall.set_meta("audio_surface", "steel")
	check(FxManager.impact_category(wall) == "metal" and FxManager.sparks_for("metal"), "steel sparks")
	wall.remove_meta("audio_surface")
	wall.name = "ConcreteWall"
	check(FxManager.impact_category(wall) == "concrete" and not FxManager.sparks_for("concrete"), "concrete dust")
	var dummy := Dummy.new()
	check(FxManager.impact_category(dummy, dummy) == "armor", "vest contact")
	dummy.armor = 0.0
	check(FxManager.impact_category(dummy, dummy) == "flesh", "unarmored contact")
	dummy.free()
	var selected := FxManager.select_impacts([{"category":"concrete"}, {"category":"metal"}, {"category":"armor"}], 2)
	check(selected.size() == 2 and selected[0].category == "armor" and selected[1].category == "metal", "bounded pellet batch")
	var bot: CharacterBody3D = load("res://scripts/biomech_bot.gd").new()
	world.add_child(bot)
	bot.set_physics_process(false)
	bot._flank_angle = 0.0
	bot._flank_sign = 1.0
	bot.last_known_player_pos = Vector3(0, 0, -9)
	await physics_frame
	await physics_frame
	var steps := 0
	while steps < 240 and bot.position.z > -6.0:
		bot.move_and_collide(bot._tick_chase(0.025) * 0.025)
		steps += 1
	check(bot.position.z <= -6.0, "corner cleared in %.2f seconds" % (steps * 0.025))
	bot._chase_anchor = bot.position
	bot._chase_elapsed = 0.54
	bot._steer_chase(Vector3.FORWARD, 4.0, 0.02)
	check(bot._escape_time > 0.0 and bot._escape_dir.z > 0, "stuck chase backs out")
	bot.free()

	var player := Node3D.new()
	world.add_child(player)
	player.add_to_group("player")
	var director: Node = load("res://scripts/wave_director.gd").new()
	world.add_child(director)
	director._spawn_points.assign([Vector3(15, 0, 0), Vector3(0, 0, -13)])
	check(director._pick_spawn_index() == 1, "unseen lane beats first distant lane")
	var first := Node3D.new()
	world.add_child(first)
	first.position = director._spawn_points[1]
	director._active_bots.append(first)
	check(director._pick_spawn_index() == 0, "same-frame wave spawns reserve their lane")
	director._spawn_points.remove_at(0)
	check(director._pick_spawn_index() == -1, "retry when all lanes are occupied")
	director._spawn_points.push_front(Vector3(15, 0, 0))
	director._active_bots.clear()
	first.free()
	var blocker := StaticBody3D.new()
	box(blocker, Vector3(0, 1, -13), Vector3.ONE)
	await physics_frame
	await physics_frame
	check(director._pick_spawn_index() == 0, "free visible fallback beats occupied cover")
	for node in [wall, blocker, player, director, floor_body]:
		node.free()


func connect_client(port: int) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	clients.append(view)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, view.get_path())
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1", port) == OK, "client created")
	api.multiplayer_peer = peer
	var arena := Node3D.new()
	arena.name = "Arena"
	view.add_child(arena)
	var audio: Node = load("res://scripts/audio_manager.gd").new()
	audio.name = "AudioManager"
	view.add_child(audio)


func actor(arena: Node, id: int) -> CharacterBody3D:
	var node: CharacterBody3D = load("res://scripts/player.gd").new()
	node.name = "Operator"
	node.peer_id = id
	node.set_multiplayer_authority(id)
	arena.add_child(node)
	node.set_physics_process(false)
	node.set_process(false)
	node._spawn_protect_timer = 0.0
	return node


func test_network() -> void:
	var server := ENetMultiplayerPeer.new()
	check(server.create_server(0, 2) == OK, "host created")
	root.multiplayer.multiplayer_peer = server
	var mm := root.get_node("MatchManager")
	mm.start_match()
	mm.set_process(false)
	for i in 2:
		connect_client(server.host.get_local_port())
	for i in 120:
		await process_frame
		if server.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and root.multiplayer.get_peers().size() == 2:
			break
	check(root.multiplayer.get_peers().size() == 2, "three ENet peers connected")
	var id := clients[0].multiplayer.get_unique_id()
	var host := actor(world, id)
	var owner := actor(clients[0].get_node("Arena"), id)
	var observer := actor(clients[1].get_node("Arena"), id)
	var wall := StaticBody3D.new()
	box(wall, Vector3(1.5, 1, 0), Vector3(0.2, 3, 5))
	await create_timer(0.1).timeout
	owner._rpc_move.rpc_id(1, 2, 0, Vector3(3, 0, 0), 0.0, 0.0, 5.0, false)
	await create_timer(0.1).timeout
	host._process_remote(0.06)
	await create_timer(0.1).timeout
	check(host._movement_seq == 2 and host.position.x > 0 and host.position.x < 1.4, "host capsule cannot cross cover")
	check(observer._net_target_pos.is_equal_approx(host.position), "observer follows host position")
	var accepted := host.position
	host._accept_move(1, 0, Vector3.ZERO, 0.0, 0.0, 0.0, false)
	check(host.position == accepted, "old proposal ignored")
	host._dead = true
	host._publish_state(0, 0, 0, false)
	await create_timer(0.08).timeout
	owner._rpc_snapshot.rpc_id(observer.multiplayer.get_unique_id(), 500, Vector3.UP, 0.0, 0.0, 0.0, false, false)
	observer._rpc_confirm_shot.rpc_id(id, true, true, true, true)
	await create_timer(0.08).timeout
	check(observer._dead and observer._net_target_pos == accepted, "forged revival ignored")
	host._dead = false
	host._life += 1
	host.position = Vector3(0, 0, 5)
	host._net_target_pos = host.position
	host._publish_state(0, 0, 0, false)
	await create_timer(0.08).timeout
	observer._apply_snapshot(1, Vector3.ZERO, 0, 0, 0, true, false)
	host._accept_move(3, 0, Vector3.ZERO, 0, 0, 0, false)
	check(not observer._dead and observer.position == host.position and host._movement_seq == 2, "late packets cannot undo respawn")
	host._net_last_sync_msec = Time.get_ticks_msec()
	host._net_move_credit = 0.0
	host._net_vertical_credit = 0.0
	var start := host.position
	var clock: int = host._net_last_sync_msec
	for i in 100:
		host._accept_move(4 + i, 1, start + Vector3(0, 5, 5), 0, 0, 0, false)
	var elapsed := (Time.get_ticks_msec() - clock + 1) / 1000.0
	check(host.position.y <= elapsed * 30 and host.position.z - start.z <= elapsed * 10.5, "packet flood earns only elapsed movement")
	wall.free()
	await test_feedback(host, owner, observer)
	for view in clients:
		view.multiplayer.multiplayer_peer.close()
		set_multiplayer(null, view.get_path())
		view.free()
	server.close()
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func test_feedback(host: CharacterBody3D, owner: CharacterBody3D, observer: CharacterBody3D) -> void:
	owner.weapon_manager.hit_confirmed.connect(func(_head): markers += 1)
	var bot: CharacterBody3D = load("res://scripts/biomech_bot.gd").new()
	bot.position = Vector3(0, 0, -4)
	owner.get_parent().add_child(bot)
	bot.set_physics_process(false)
	bot.set_process(false)
	var target := Dummy.new()
	box(target, host.position + Vector3(0, 1.5, -4), Vector3(2, 2, 1))
	await physics_frame
	await physics_frame
	host._spawn_protect_timer = 1.0
	owner.send_weapon_input("fire", 1, Vector3.FORWARD, true)
	owner.weapon_manager._fire_hitscan(28.0, "AR-15")
	var recorder := FeedbackRecorder.new()
	recorder.weapon = owner.weapon_manager
	owner.add_child(recorder)
	owner.weapon_manager = recorder
	observer._rpc_confirm_shot.rpc_id(owner.peer_id, true, true, true, true)
	await create_timer(0.1).timeout
	check(markers == 0 and bot.rig._flash_timer == 0.0 and target.hp == 20, "no flash or marker for rejected shot or forged confirmation")
	host._spawn_protect_timer = 0.0
	owner.send_weapon_input("equip", 7, Vector3.FORWARD, true)
	owner.send_weapon_input("fire", 7, Vector3.FORWARD, true)
	check(markers == 0, "no marker before host reply")
	await create_timer(0.2).timeout
	check(markers == 1 and target.is_dead() and recorder.results == [[false, true, true, true]], "one confirmed kill for whole shotgun blast")
