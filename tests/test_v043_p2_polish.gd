extends SceneTree
## Run with godot --headless --path . -s res://tests/test_v043_p2_polish.gd

const Projector := preload("res://scripts/world_marker_projector.gd")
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
	test_reload()
	test_models()
	test_projection()
	await test_smoke()
	print("P2 failures: ", failures)
	quit(1 if failures else 0)


func test_reload() -> void:
	var manager: Node3D = load("res://scripts/weapon_manager.gd").new()
	current_scene.add_child(manager)
	manager.set_process(false)
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	manager.setup(camera, null)
	manager.switch_slot(1)
	var model: Node3D = manager._viewmodel_root.get_child(0)
	var hand: Node3D = model.get_node("Gloves/Left")
	var mag: Node3D = model.get_node("Magazine")
	var action: Node3D = model.get_node("Action")
	var rest := hand.transform
	var duration: float = manager.weapons[1].reload_time
	for ending in ["finish", "death", "swap"]:
		manager.weapons[1].mag = 0
		manager._reloading = true
		manager._reload_remaining = duration
		manager._process(duration * 0.23)
		check(hand.transform != rest and mag.position == Vector3.ZERO, "reach before dip")
		manager._process(duration * 0.19)
		check(mag.position.y < -0.1 and hand.position.y < -0.2, "paired dip")
		if ending == "finish":
			manager._process(duration * 0.34)
			check(mag.position == Vector3.ZERO and action.position.z > 0, "return and final accent")
			manager._process(duration * 0.25)
			check(manager.weapons[1].mag > 0, "reload completed")
		elif ending == "death":
			manager.clear_scope()
		else:
			manager.switch_slot(2)
			check(manager.current_slot == 2 and model.get_parent() == null, "model replaced")
		check(not manager._reloading and hand.transform == rest and mag.position == Vector3.ZERO
				and action.position == Vector3.ZERO and model.transform == Transform3D.IDENTITY, ending + " resets pose")


func test_models() -> void:
	var rig: Node3D = load("res://scripts/character_rig.gd").new()
	current_scene.add_child(rig)
	rig.setup("Man", "Human Resistance")
	var head: Vector3 = rig.get_head_world_position()
	for id in ["ar15", "mp5", "pistol_1911", "shotgun_m870", "sniper_m24", "rpg7", "plasma_rifle"]:
		rig.set_weapon_model(id)
		var model: Node3D = rig.rifle.get_child(0)
		rig.set_weapon_model(id)
		check(rig.rifle.get_child_count() == 1 and model == rig.rifle.get_child(0)
				and model.name == "WeaponModel_" + id and model.is_visible_in_tree()
				and not model.has_node("Gloves") and head == rig.get_head_world_position(), id + " stable prop")


func test_projection() -> void:
	var view := Vector2(1920, 1080)
	for point in [Vector2.ZERO, Vector2(0.99, -0.85), Vector2(-1, 1)]:
		var source: Vector2 = point * (0.93 + 0.034 * point.length_squared())
		var actual := Projector.bodycam_marker_position((source + Vector2.ONE) * view / 2, view)
		check(actual.distance_to((point + Vector2.ONE) * view / 2) < 0.01, "inverse at " + str(point))


func test_smoke() -> void:
	var audio := root.get_node("AudioManager")
	var smoke := audio.get_node("SmokeManager")
	var config: Dictionary = smoke.get_script().get_rpc_config()
	check(config._rpc_spawn_smoke_volume.rpc_mode == MultiplayerAPI.RPC_MODE_AUTHORITY, "RPC rejects peer senders")
	var server := ENetMultiplayerPeer.new()
	check(server.create_server(0, 1) == OK, "host created")
	root.multiplayer.multiplayer_peer = server
	var view := SubViewport.new()
	root.add_child(view)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, view.get_path())
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_client("127.0.0.1", server.host.get_local_port()) == OK, "client created")
	api.multiplayer_peer = peer
	var remote: Node = load("res://scripts/audio_manager.gd").new()
	remote.name = "AudioManager"
	view.add_child(remote)
	for frame in 120:
		await process_frame
		if root.multiplayer.get_peers().size() == 1:
			break
	await test_snapshot(view)
	remote.replicate_smoke_volume(Vector3.ONE)
	check(get_nodes_in_group("smoke_volume").is_empty() and remote.get_active_smoke_volumes().is_empty(), "peer cannot originate smoke")
	audio.replicate_smoke_volume(Vector3.UP, 6.0, 2.0)
	for frame in 120:
		await process_frame
		if get_nodes_in_group("smoke_volume").size() == 2:
			break
	check(audio.get_active_smoke_volumes().size() == 1 and get_nodes_in_group("smoke_volume").size() == 2, "one host record and both visuals")
	await create_timer(2.3).timeout
	check(audio.get_active_smoke_volumes().is_empty() and get_nodes_in_group("smoke_volume").is_empty(), "expired on both peers")
	peer.close()
	server.close()
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	set_multiplayer(null, view.get_path())
	view.queue_free()
	await process_frame


## Host and observer copies of an operator owned by a third peer.
func test_snapshot(view: SubViewport) -> void:
	var actors: Array[Node] = []
	for parent in [root, view]:
		var actor: Node = load("res://scripts/player.gd").new()
		actor.name = "Operator"
		actor.peer_id = 42
		actor.set_multiplayer_authority(42)
		parent.add_child(actor)
		actor.set_physics_process(false)
		actor.set_process(false)
		actors.append(actor)
	var host := actors[0]
	var observer := actors[1]
	host._host_weapons.switch_slot(2)
	host._publish_state(0, 0, 0, false)
	for frame in 120:
		await process_frame
		if observer._snapshot_seq > 0:
			break
	observer._apply_snapshot(0, Vector3.ZERO, 0, 0, 0, false, false, 1)
	check(host._remote_rig._equipped_model == "mp5" and observer._remote_rig._equipped_model == "mp5",
			"host and observer agree despite stale snapshot")
	for actor in actors:
		actor.free()
