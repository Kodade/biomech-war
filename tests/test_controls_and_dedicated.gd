extends SceneTree
## Headless regression test for controls and the dedicated server (v0.2.3 Wave 3C).
##
## Run from the project root:
##   godot --headless --path . -s res://tests/test_controls_and_dedicated.gd
##
## Proves that:
##   - the quick-grenade actions (quick_frag / quick_smoke / quick_flash) are bound to BOTH
##     a keyboard key and a controller button in the InputMap;
##   - crouching shrinks the player's collision capsule (and standing restores it);
##   - a dedicated server (which does not play) opens all 8 slots to REMOTE players: 8 real
##     ENet clients connect, and a 9th is refused; a listen host keeps 7 remote slots + itself;
##   - the public address a dedicated server advertises (--public-address) survives the
##     RoomCodeClient metadata allowlist, so heartbeats keep telling the matchmaker where
##     to send players, while keys outside the allowlist are dropped.
## Exits with code 0 on success, 1 on any failure.

const PUBLIC_ADDRESS: String = "203.0.113.77"  # TEST-NET-3 documentation address
const MAX_PLAYERS: int = 8
const PROFILE_PATH: String = "user://profile.cfg"

var PlayerScript: GDScript

var _failures: int = 0
var _checks: int = 0
var _profile_backup: PackedByteArray = PackedByteArray()
var _profile_existed: bool = false


func _backup_profile() -> void:
	_profile_existed = FileAccess.file_exists(PROFILE_PATH)
	if _profile_existed:
		_profile_backup = FileAccess.get_file_as_bytes(PROFILE_PATH)


func _restore_profile() -> void:
	if _profile_existed:
		var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_profile_backup)
			f.close()
	elif FileAccess.file_exists(PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE_PATH))


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  PASS  ", label)
	else:
		_failures += 1
		print("  FAIL  ", label)


func _wait_physics(frames: int) -> void:
	for i in range(frames):
		await physics_frame


func _has_event(action: String, klass: String) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev.get_class() == klass:
			return true
	return false


func _run() -> void:
	_backup_profile()
	PlayerScript = load("res://scripts/player.gd")
	_test_grenade_bindings()
	await _test_crouch_capsule()
	await _test_dedicated_server()

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	print("RESULT: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------

func _test_grenade_bindings() -> void:
	print("\n[Controls] Quick-grenade actions have keyboard + controller bindings")
	for action in ["quick_frag", "quick_smoke", "quick_flash"]:
		_check(InputMap.has_action(action), "%s exists in the InputMap" % action)
		_check(_has_event(action, "InputEventKey"), "%s has a keyboard binding" % action)
		_check(_has_event(action, "InputEventJoypadButton"), "%s has a joypad binding" % action)


func _test_crouch_capsule() -> void:
	print("\n[Controls] Crouching shrinks the collision capsule")
	var world := Node3D.new()
	world.name = "CrouchWorld"
	root.add_child(world)
	current_scene = world

	# Floor so the player stands on something; nothing overhead, so standing back up is allowed.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)

	var player: CharacterBody3D = PlayerScript.new()
	player.peer_id = 1
	player.position = Vector3(0, 0.05, 0)
	world.add_child(player)
	# Freeze movement/input so only the crouch call changes the capsule.
	player.set_physics_process(false)
	player.set_process(false)
	player.set_process_unhandled_input(false)
	await _wait_physics(3)

	var collider: CollisionShape3D = player.get("_collider")
	var cap: CapsuleShape3D = collider.shape as CapsuleShape3D if collider != null else null
	_check(cap != null, "player has a capsule collider")
	if cap == null:
		world.queue_free()
		return
	var stand_h: float = cap.height
	player.call("_set_local_crouch", true)
	await _wait_physics(1)
	var crouch_h: float = cap.height
	print("        standing h=%.2f  crouched h=%.2f" % [stand_h, crouch_h])
	_check(bool(player.call("is_crouched")), "player reports crouched")
	_check(crouch_h < stand_h - 0.1, "crouched capsule is shorter than standing (%.2f < %.2f)" % [crouch_h, stand_h])
	_check(collider.position.y < PlayerScript.STAND_HEIGHT * 0.5, "crouched capsule centre drops (feet stay planted)")
	player.call("_set_local_crouch", false)
	await _wait_physics(1)
	_check(is_equal_approx(cap.height, stand_h) and not bool(player.call("is_crouched")),
			"standing back up restores the full capsule")

	world.queue_free()
	current_scene = null
	await _wait_physics(2)


# ---------------------------------------------------------------------------
# Dedicated server
# ---------------------------------------------------------------------------

func _test_dedicated_server() -> void:
	print("\n[Dedicated] 8 remote player slots + public-address heartbeat metadata")
	var nm: Node = root.get_node("NetworkManager")
	var rc: Object = nm.get("room_client")

	# Listen host: occupies a slot itself, so 7 remote peers + host = 8.
	nm.set("is_dedicated_server", false)
	_check(int(nm.call("get_max_players")) == MAX_PLAYERS, "match capacity is %d players" % MAX_PLAYERS)
	_check(int(nm.call("get_max_remote_peers")) == MAX_PLAYERS - 1, "listen host allows 7 remote peers (+ itself)")

	# Dedicated server: does not play, so every slot is a remote peer.
	nm.set("is_dedicated_server", true)
	_check(int(nm.call("get_max_remote_peers")) == MAX_PLAYERS, "dedicated server allows 8 remote peers")

	var port: int = 42000 + randi() % 2000
	var err: int = nm.call("host_game", port, PUBLIC_ADDRESS)
	_check(err == OK, "dedicated host_game(%d, %s) -> %s" % [port, PUBLIC_ADDRESS, error_string(err)])
	if err != OK:
		nm.set("is_dedicated_server", false)
		return
	_check((nm.get("players") as Dictionary).is_empty(), "dedicated server does not add itself to the roster")

	# Connect 8 real ENet clients (+1 extra that must be refused). Each client is polled by
	# hand; the server's SceneMultiplayer polls itself every frame.
	var clients: Array[ENetMultiplayerPeer] = []
	for i in range(MAX_PLAYERS + 1):
		var c := ENetMultiplayerPeer.new()
		var cerr: int = c.create_client("127.0.0.1", port)
		if cerr == OK:
			clients.append(c)
		else:
			print("        client %d create_client failed: %s" % [i, error_string(cerr)])
	var deadline: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		for c in clients:
			c.poll()
		await process_frame
		if root.multiplayer.get_peers().size() >= MAX_PLAYERS and Time.get_ticks_msec() > deadline - 3500:
			break  # 8 in, and the 9th has had >= 1.5 s to (wrongly) squeeze in too
	var connected_clients: int = 0
	for c in clients:
		if c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			connected_clients += 1
	var server_peers: int = root.multiplayer.get_peers().size()
	print("        server sees %d remote peers, %d/%d clients report connected" % [server_peers, connected_clients, clients.size()])
	_check(server_peers == MAX_PLAYERS, "dedicated server accepted all 8 remote players (got %d)" % server_peers)
	_check(connected_clients == MAX_PLAYERS, "exactly 8 clients connected; the 9th was refused (got %d)" % connected_clients)

	# Heartbeat metadata: the advertised public address must survive the allowlist.
	var meta: Dictionary = nm.call("build_room_metadata")
	_check(str(meta.get("address", "")) == PUBLIC_ADDRESS, "room metadata advertises the public address")
	_check(int(meta.get("max_players", 0)) == MAX_PLAYERS, "room metadata max_players == 8")
	_check(bool(meta.get("is_dedicated", false)), "room metadata flags is_dedicated")
	_check(bool(meta.get("internet_ready", false)), "dedicated server with a public address is internet_ready")

	var dirty: Dictionary = meta.duplicate()
	dirty["host_token"] = "leak-me"
	dirty["evil_key"] = "drop-me"
	var hb: Dictionary = rc.call("build_heartbeat_payload", dirty)
	print("        heartbeat payload keys: %s" % str(hb.keys()))
	_check(str(hb.get("address", "")) == PUBLIC_ADDRESS, "heartbeat payload keeps address = %s" % PUBLIC_ADDRESS)
	_check(str(hb.get("public_ip", "")) == PUBLIC_ADDRESS, "heartbeat payload keeps public_ip = %s" % PUBLIC_ADDRESS)
	_check(int(hb.get("max_players", 0)) == MAX_PLAYERS and bool(hb.get("is_dedicated", false)),
			"heartbeat payload keeps max_players + is_dedicated")
	_check(not hb.has("host_token") and not hb.has("evil_key"), "heartbeat payload drops non-allowlisted keys")
	var reg: Dictionary = rc.call("build_registration_payload", str(meta.get("host_name", "")), PUBLIC_ADDRESS, port, meta)
	_check(str(reg.get("address", "")) == PUBLIC_ADDRESS and int(reg.get("port", 0)) == port,
			"registration payload keeps address + port")

	# Tear down: drop the clients, close the server, leave NetworkManager as we found it.
	for c in clients:
		c.close()
	nm.call("disconnect_game")
	nm.set("is_dedicated_server", false)
	await process_frame
	_check(not bool(nm.call("is_multiplayer_active")), "server closed cleanly")
