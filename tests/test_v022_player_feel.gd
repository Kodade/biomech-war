extends SceneTree
## Headless regression test for v0.2.2 Wave 2A (bugs #11, #12 + design #6, #7b).
##
## Run from the project root:
##   godot --headless -s tests/test_v022_player_feel.gd
##
## Proves that:
##   - controller grenade buttons drive the quick_* actions weapon_manager.gd reads
##     (and the keyboard keys still do too);
##   - crouching shrinks the movement capsule, standing up is refused under a low ceiling
##     and allowed again once clear (also right next to a wall);
##   - a crouched REMOTE operator (stance replicated through _rpc_sync_state) has a lower
##     capsule + head hit-region: a ray at the crouched head is a headshot, a ray at the old
##     standing head height misses;
##   - a 0.35 stick tilt walks slower than a full tilt (magnitude is not normalized away),
##     and the camera_shake_scale setting exists and is clamped;
##   - respawn scoring prefers a spawn hidden behind cover over an exposed one at a similar
##     distance, and steers away from a recent death position.
## Exits with code 0 on success, 1 on any failure.

const PROFILE_PATH: String = "user://profile.cfg"

var PlayerScript: GDScript
var WeaponManagerScript: GDScript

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


func _box(world: Node3D, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	world.add_child(body)
	return body


func _has_event(action: String, klass: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev.get_class() == klass:
			return true
	return false


func _run() -> void:
	_backup_profile()
	PlayerScript = load("res://scripts/player.gd")
	WeaponManagerScript = load("res://scripts/weapon_manager.gd")
	var gc: Node = root.get_node("GameConfig")

	# --- Bug #11: grenade bindings ------------------------------------------------------
	print("\n[Bug #11] Controller grenades bind to the quick_* actions")
	for action in ["quick_frag", "quick_flash", "quick_smoke"]:
		_check(_has_event(action, "InputEventKey"), "%s keeps its keyboard key" % action)
		_check(_has_event(action, "InputEventJoypadButton"), "%s has a joypad button" % action)
	for action in ["throw_frag", "throw_flash", "throw_smoke"]:
		_check(not InputMap.has_action(action), "dead action %s is gone" % action)

	# --- Design #6 setting --------------------------------------------------------------
	print("\n[Design #6] camera_shake_scale setting")
	_check(is_equal_approx(float(gc.get("camera_shake_scale")), 1.0), "camera_shake_scale defaults to 1.0")
	gc.set("camera_shake_scale", 3.0)
	_check(is_equal_approx(float(gc.call("get_camera_shake_scale")), 1.0), "camera_shake_scale clamps to 1.0")
	gc.set("camera_shake_scale", -1.0)
	_check(is_equal_approx(float(gc.call("get_camera_shake_scale")), 0.0), "camera_shake_scale clamps to 0.0")
	gc.set("camera_shake_scale", 1.0)
	_check(is_equal_approx(_two_step_equivalence(), 0.0),
			"exp smoothing: two 1/120 s steps == one 1/60 s step")

	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	current_scene = world

	# --- Bug #12 (remote): replicated crouch lowers capsule + head ----------------------
	print("\n[Bug #12] Replicated crouch on a remote proxy")
	var enet := ENetMultiplayerPeer.new()
	var err: int = enet.create_server(41000 + randi() % 2000, 4)
	if err != OK:
		push_error("could not open ENet test server: %d" % err)
		_restore_profile()
		quit(1)
		return
	root.multiplayer.multiplayer_peer = enet

	var shooter := CharacterBody3D.new()
	shooter.position = Vector3(0, 0, 500)
	world.add_child(shooter)
	var wm: Node3D = WeaponManagerScript.new()
	wm.owner_player = shooter
	shooter.add_child(wm)

	var remote: CharacterBody3D = PlayerScript.new()
	remote.peer_id = 2
	remote.display_name = "Remote"
	remote.position = Vector3(0, 0, 0)
	world.add_child(remote)
	remote.set_physics_process(false)
	remote.set_process(false)
	await _wait_physics(3)

	var cap: CapsuleShape3D = (remote.get("_collider") as CollisionShape3D).shape as CapsuleShape3D
	var head: Area3D = remote.get_node("HeadHitbox") as Area3D
	var stand_head: Vector3 = head.global_position
	_check(is_equal_approx(cap.height, 1.8), "remote capsule starts standing (1.8 m)")

	remote.call("_rpc_sync_state", Vector3.ZERO, 0.0, 0.0, 0.0, false, true)
	await _wait_physics(3)
	var crouch_head: Vector3 = head.global_position
	print("        standing head y=%.2f  crouched head y=%.2f  capsule h=%.2f" % [stand_head.y, crouch_head.y, cap.height])
	_check(is_equal_approx(cap.height, 1.2), "remote capsule shrinks to 1.2 m when owner crouches")
	_check(bool(remote.call("is_crouched")), "remote reports crouched")
	_check(crouch_head.y < stand_head.y - 0.4, "remote head hit-region drops when crouched")
	var hit_low: Dictionary = wm.resolve_hitscan(crouch_head + Vector3(0, 0, 8), crouch_head + Vector3(0, 0, -22))
	_check(hit_low.get("target") == remote and bool(hit_low.get("is_headshot", false)), "ray at crouched head -> HEADSHOT")
	var hit_high: Dictionary = wm.resolve_hitscan(stand_head + Vector3(0, 0, 8), stand_head + Vector3(0, 0, -22))
	_check(hit_high.is_empty(), "ray at old standing head height -> miss (no phantom head)")

	remote.call("_rpc_sync_state", Vector3.ZERO, 0.0, 0.0, 0.0, false, false)
	await _wait_physics(2)
	_check(is_equal_approx(cap.height, 1.8) and absf(head.global_position.y - stand_head.y) < 0.2,
			"remote stands back up when owner stands")
	# A moving replica should start a stride, then stop when the owner reports no ground speed.
	remote.call("_rpc_sync_state", Vector3.RIGHT * 0.3, 0.0, 0.0, 6.2, false)
	remote.call("_process_remote", 0.05)
	_check(remote.get("_footstep_timer") > 0.1, "remote walking starts footstep cadence")
	remote.call("_rpc_sync_state", Vector3.RIGHT * 0.6, 0.0, 0.0, 0.0, false)
	remote.call("_process_remote", 0.05)
	_check(remote.get("_footstep_timer") <= 0.1, "no strides with zero ground speed")
	remote.queue_free()

	var host: CharacterBody3D = PlayerScript.new()
	host.peer_id = 1
	host.position = Vector3(10, 2, 0)
	world.add_child(host)
	_check((-host.global_basis.z).is_equal_approx(Vector3.LEFT), "host spawns facing arena center")
	host.call("_set_paused", true)
	host.call("_physics_process", host.call("get_spawn_protect_remaining") + 0.1)
	_check(not paused and not host.call("is_spawn_protected"), "host shield expires during multiplayer pause")
	host.call("_set_paused", false)
	host.free()

	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	enet.close()
	await _wait_physics(2)

	# --- Bug #12 (local): capsule + overhead clearance ----------------------------------
	print("\n[Bug #12] Local crouch capsule + overhead clearance")
	_box(world, Vector3(40, 1, 40), Vector3(0, -0.5, -200))
	var local: CharacterBody3D = PlayerScript.new()
	local.peer_id = 1
	local.position = Vector3(0, 0.05, -200)
	world.add_child(local)
	local.set_physics_process(false)
	local.set_process(false)
	local.set_process_unhandled_input(false)
	await _wait_physics(3)
	# The study uses existing camera motion settings without moving the camera.
	local._walk_weight = 1.0
	_check(local.rifle_carry() != Vector3.ZERO, "walk produces a carry offset")
	gc.camera_shake_scale = 0.0
	_check(local.rifle_carry() == Vector3.ZERO, "zero shake suppresses carry")
	gc.camera_shake_scale = 1.0
	Input.action_press("ads")
	_check(local.rifle_carry() == Vector3.ZERO, "ADS suppresses carry")
	Input.action_release("ads")
	local._walk_weight = 0.0
	var lcap: CapsuleShape3D = (local.get("_collider") as CollisionShape3D).shape as CapsuleShape3D
	_check(is_equal_approx(lcap.height, 1.8), "local capsule starts at 1.8 m")
	_check(bool(local.call("_set_local_crouch", true)) and is_equal_approx(lcap.height, 1.2),
			"crouching shrinks local capsule to 1.2 m")
	_check(is_equal_approx((local.get("_collider") as CollisionShape3D).position.y, 0.6), "crouched capsule keeps feet planted")

	var ceiling := _box(world, Vector3(4, 0.3, 4), Vector3(0, 0.05 + 1.5 + 0.15, -200))  # underside at 1.55 m
	await _wait_physics(2)
	_check(bool(local.call("_set_local_crouch", false)) and is_equal_approx(lcap.height, 1.2),
			"releasing crouch under a 1.5 m ceiling keeps you crouched")
	ceiling.queue_free()
	var wall := _box(world, Vector3(0.3, 4, 4), Vector3(0.4 + 0.15 + 0.01, 2.0, -200))  # touching wall, no roof
	await _wait_physics(2)
	_check(not bool(local.call("_set_local_crouch", false)) and is_equal_approx(lcap.height, 1.8),
			"with the ceiling gone (wall beside you) you stand back up")
	wall.queue_free()

	# --- Design #6: analog movement -----------------------------------------------------
	print("\n[Design #6] Analog stick magnitude")
	var walk: float = PlayerScript.WALK_SPEED
	var v_part: Vector3 = local.call("compute_move_velocity", Vector2(0, -0.35), walk)
	var v_full: Vector3 = local.call("compute_move_velocity", Vector2(0, -1.0), walk)
	var v_over: Vector3 = local.call("compute_move_velocity", Vector2(1, -1), walk)
	print("        speed @0.35 = %.2f m/s, @1.0 = %.2f m/s, keyboard diagonal = %.2f m/s" % [v_part.length(), v_full.length(), v_over.length()])
	_check(v_part.length() > 0.1 and v_part.length() < v_full.length() * 0.5, "0.35 tilt moves proportionally slower than full tilt")
	_check(absf(v_full.length() - walk) < 0.01, "full tilt = full walk speed")
	_check(absf(v_over.length() - walk) < 0.01, "diagonal input clamped to length 1.0 (no faster diagonals)")

	# Real InputMap path: a 0.35 joypad axis event really produces partial movement input.
	var ev := InputEventJoypadMotion.new()
	ev.device = 0
	ev.axis = JOY_AXIS_LEFT_Y
	ev.axis_value = -0.35
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var in_part: Vector2 = local.call("read_move_input")
	ev = ev.duplicate()
	ev.axis_value = -1.0
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var in_full: Vector2 = local.call("read_move_input")
	ev = ev.duplicate()
	ev.axis_value = 0.0
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	print("        read_move_input @0.35 = %.3f, @1.0 = %.3f" % [in_part.length(), in_full.length()])
	_check(in_part.length() > 0.05 and in_part.length() < in_full.length(), "0.35 stick event -> partial move input (not swallowed by deadzone)")
	_check(in_full.length() <= 1.0001 and in_full.length() > 0.99, "full stick event -> move input length 1.0")

	# --- Design #7b: respawn scoring ----------------------------------------------------
	print("\n[Design #7b] Smart respawn scoring")
	PlayerScript.clear_recent_deaths()
	var enemy_pos := Vector3(0, 0, -300)
	var exposed := Vector3(20, 0, -300)
	var hidden := Vector3(-20, 0, -300)
	_box(world, Vector3(80, 1, 20), Vector3(0, -0.5, -300))
	_box(world, Vector3(1, 4, 6), Vector3(-6, 2, -300))   # cover between enemy and `hidden`
	await _wait_physics(3)
	var space: PhysicsDirectSpaceState3D = local.get_world_3d().direct_space_state
	var enemies: Array[Vector3] = [enemy_pos]
	var no_bodies: Array[Vector3] = []
	var no_deaths: Array[Dictionary] = []
	var excl: Array[RID] = [local.get_rid()]
	var s_exposed: float = local.call("score_spawn_point", exposed, enemies, no_bodies, no_deaths, space, excl)
	var s_hidden: float = local.call("score_spawn_point", hidden, enemies, no_bodies, no_deaths, space, excl)
	print("        exposed=%.1f hidden=%.1f" % [s_exposed, s_hidden])
	_check(s_hidden > s_exposed, "spawn behind cover beats an exposed spawn at equal distance")

	var occupied_bodies: Array[Vector3] = [hidden + Vector3(0.5, 0, 0)]
	var s_occupied: float = local.call("score_spawn_point", hidden, enemies, occupied_bodies, no_deaths, space, excl)
	_check(s_occupied < s_exposed, "an occupied spawn is avoided")

	var no_enemies: Array[Vector3] = []
	PlayerScript.record_death_position(exposed + Vector3(1, 0, 0), 1)
	var deaths: Array[Dictionary] = local.call("_recent_death_entries")
	var s_death: float = local.call("score_spawn_point", exposed, no_enemies, no_bodies, deaths, null, excl)
	var s_clear: float = local.call("score_spawn_point", hidden, no_enemies, no_bodies, deaths, null, excl)
	_check(s_death < s_clear, "spawn next to our recent death is penalised")

	var far_exposed := Vector3(39, 0, -300)
	var near_hidden := Vector3(-7.5, 0, -300)
	var s_far: float = local.call("score_spawn_point", far_exposed, enemies, no_bodies, no_deaths, space, excl)
	var s_near: float = local.call("score_spawn_point", near_hidden, enemies, no_bodies, no_deaths, space, excl)
	print("        far-exposed=%.1f  near-hidden(7.5m)=%.1f" % [s_far, s_near])
	_check(s_far > s_near, "a hidden spawn right next to an enemy is still worse than a far one")
	PlayerScript.clear_recent_deaths()

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Exponential smoothing is frame-rate independent: blending twice at 120 FPS lands at the
## same point as once at 60 FPS. Returns the (tiny) difference.
func _two_step_equivalence() -> float:
	var a: float = 0.0
	a = lerpf(a, 1.0, PlayerScript.exp_blend(12.0, 1.0 / 120.0))
	a = lerpf(a, 1.0, PlayerScript.exp_blend(12.0, 1.0 / 120.0))
	var b: float = lerpf(0.0, 1.0, PlayerScript.exp_blend(12.0, 1.0 / 60.0))
	return snappedf(a - b, 0.000001)
