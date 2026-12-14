extends SceneTree
## Headless regression test for v0.2.1 bugs #4, #15 and #17.
##
## Run from the project root:
##   godot --headless -s tests/test_hit_regions.gd
##
## Proves that:
##   - horizontal rays aimed at the exact head centre of remote players (every cosmetic
##     combo) and wave bots (all 3 tiers) resolve as HEADSHOTS from all 4 cardinal
##     directions, even though the movement capsule wraps the head sphere;
##   - a wall in front of a head still blocks the shot (no shooting through cover);
##   - pickups — active or inactive — never intercept weapon rays, and inactive pickups
##     switch their collision shape and monitoring off;
##   - damage rejected by the target (TDM friendly fire) reports as NOT accepted, so the
##     hitmarker is not confirmed.
## Exits with code 0 on success, 1 on any failure.

# Loaded at runtime (not preload) so the GameConfig/NetworkManager autoloads exist first.
var PlayerScript: GDScript
var BotScript: GDScript
var WeaponManagerScript: GDScript
var PickupScript: GDScript

const DIRECTIONS: Dictionary = {
	"north": Vector3(0, 0, -1),
	"south": Vector3(0, 0, 1),
	"east": Vector3(1, 0, 0),
	"west": Vector3(-1, 0, 0),
}

const PROFILE_PATH: String = "user://profile.cfg"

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


func _run() -> void:
	_backup_profile()
	PlayerScript = load("res://scripts/player.gd")
	BotScript = load("res://scripts/biomech_bot.gd")
	WeaponManagerScript = load("res://scripts/weapon_manager.gd")
	PickupScript = load("res://scripts/pickup.gd")
	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	current_scene = world

	# A real (listening) ENet peer makes NetworkManager report multiplayer as active, so
	# player.gd builds genuine REMOTE proxies (capsule + HeadHitbox) for peer ids != 1.
	var enet := ENetMultiplayerPeer.new()
	var err: int = enet.create_server(39000 + randi() % 2000, 4)
	if err != OK:
		push_error("could not open ENet test server: %d" % err)
		_restore_profile()
		quit(1)
		return
	root.multiplayer.multiplayer_peer = enet

	# The shooter: a local body holding a WeaponManager (only resolve_hitscan is used).
	var shooter := CharacterBody3D.new()
	shooter.name = "Shooter"
	shooter.position = Vector3(0, 0, 500)
	world.add_child(shooter)
	var wm: Node3D = WeaponManagerScript.new()
	wm.owner_player = shooter
	shooter.add_child(wm)

	# --- Targets -----------------------------------------------------------------------
	var targets: Array = []
	var x: float = -40.0
	var next_peer: int = 2
	for gender in ["Man", "Woman"]:
		for skin in ["Human Resistance", "Biomech Infiltrator"]:
			var p: CharacterBody3D = PlayerScript.new()
			p.peer_id = next_peer
			next_peer += 1
			p.display_name = "Remote_%s_%s" % [gender, skin.replace(" ", "")]
			p.remote_gender = gender
			p.remote_skin = skin
			p.position = Vector3(x, 0, 0)
			world.add_child(p)
			targets.append({"node": p, "label": "remote player %s / %s" % [gender, skin]})
			x += 12.0
	for tier in ["standard", "enforcer", "juggernaut"]:
		var b: CharacterBody3D = BotScript.new()
		b.bot_tier = tier
		b.bot_name = "Bot_%s" % tier
		b.position = Vector3(x, 0, 0)
		world.add_child(b)
		targets.append({"node": b, "label": "wave bot %s" % tier})
		x += 12.0

	# Freeze AI / interpolation so targets stay put while we shoot at them.
	for t in targets:
		var n: Node = t["node"]
		n.set_physics_process(false)
		n.set_process(false)
	await _wait_physics(3)

	# --- Bug #4: headshots from all 4 cardinal directions ------------------------------
	print("\n[Bug #4] Horizontal rays at the exact head centre register as headshots")
	for t in targets:
		var n: Node3D = t["node"]
		var head: Area3D = n.get_node("HeadHitbox") as Area3D
		var centre: Vector3 = head.global_position
		for dir_name: String in DIRECTIONS:
			var d: Vector3 = DIRECTIONS[dir_name]
			var origin: Vector3 = centre - d * 8.0   # shooter stands 8 m away, facing +d
			var hit: Dictionary = wm.resolve_hitscan(origin, origin + d * 30.0)
			var ok: bool = not hit.is_empty() and bool(hit.get("is_headshot", false)) and hit.get("target") == n
			_check(ok, "%s from %s -> %s" % [t["label"], dir_name,
					"HEADSHOT" if ok else ("body/miss: %s" % str(hit.get("collider")))])

	# Torso shots must still be body hits (head region must not swallow everything).
	print("\n[Bug #4] Torso shots remain body hits")
	for t in targets:
		var n: Node3D = t["node"]
		var torso: Vector3 = n.global_position + Vector3(0, 0.9 * n.global_basis.get_scale().y, 0)
		var hit: Dictionary = wm.resolve_hitscan(torso + Vector3(0, 0, 8), torso + Vector3(0, 0, -22))
		_check(not hit.is_empty() and not bool(hit.get("is_headshot", true)) and hit.get("target") == n,
				"%s torso -> BODY" % t["label"])

	# Cover in front of a head must still block the shot.
	print("\n[Bug #4] A wall in front of the head still blocks the shot")
	var first: Node3D = targets[0]["node"]
	var head_c: Vector3 = (first.get_node("HeadHitbox") as Area3D).global_position
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(3, 3, 0.3)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = head_c + Vector3(0, 0, 3)
	world.add_child(wall)
	await _wait_physics(2)
	var wall_hit: Dictionary = wm.resolve_hitscan(head_c + Vector3(0, 0, 8), head_c + Vector3(0, 0, -22))
	_check(not wall_hit.is_empty() and wall_hit.get("collider") == wall and not bool(wall_hit.get("is_headshot", true)),
			"head behind cover -> wall hit, no headshot")
	wall.queue_free()
	await _wait_physics(2)

	# --- Bug #15: pickups never intercept weapon rays ----------------------------------
	print("\n[Bug #15] Pickups do not intercept weapon raycasts")
	var bot: Node3D = targets[targets.size() - 3]["node"]  # standard bot
	var bot_head: Vector3 = (bot.get_node("HeadHitbox") as Area3D).global_position
	var pickup: Area3D = PickupScript.new()
	pickup.pickup_type = 2  # AMMO
	world.add_child(pickup)
	pickup.global_position = bot_head + Vector3(0, -0.6, 3)  # crate box (1.2 m) straddles the line of fire
	await _wait_physics(2)

	_check(pickup.collision_layer == WeaponManagerScript.PICKUP_LAYER, "pickup sits on the dedicated pickup layer")
	_check((pickup.collision_layer & (WeaponManagerScript.WORLD_BODY_MASK | WeaponManagerScript.HITBOX_LAYER)) == 0,
			"pickup layer is excluded from every weapon ray mask")
	var through_active: Dictionary = wm.resolve_hitscan(bot_head + Vector3(0, 0, 8), bot_head + Vector3(0, 0, -22))
	_check(through_active.get("target") == bot and bool(through_active.get("is_headshot", false)),
			"ray through an ACTIVE pickup reaches the bot behind it (headshot)")

	pickup._set_active(false)
	await _wait_physics(2)
	var pshape: CollisionShape3D = pickup.get("_shape")
	_check(pshape != null and pshape.disabled, "inactive pickup collision shape is disabled")
	_check(not pickup.monitoring, "inactive pickup stops monitoring")
	var through_inactive: Dictionary = wm.resolve_hitscan(bot_head + Vector3(0, 0, 8), bot_head + Vector3(0, 0, -22))
	_check(through_inactive.get("target") == bot and bool(through_inactive.get("is_headshot", false)),
			"ray through an INACTIVE pickup reaches the bot behind it (headshot)")
	var pickup_centre: Vector3 = pickup.global_position + Vector3(0, 0.55, 0)
	var at_pickup: Dictionary = wm.resolve_hitscan(pickup_centre + Vector3(-8, 0, 0), pickup_centre + Vector3(8, 0, 0))
	_check(at_pickup.is_empty(), "ray aimed straight at an inactive pickup hits nothing")

	pickup._set_active(true)
	await _wait_physics(2)
	_check(not pshape.disabled and pickup.monitoring, "respawned pickup re-enables shape + monitoring")
	at_pickup = wm.resolve_hitscan(pickup_centre + Vector3(-8, 0, 0), pickup_centre + Vector3(8, 0, 0))
	_check(at_pickup.is_empty(), "ray aimed straight at an active pickup hits nothing")

	# --- Bug #17: rejected damage is reported as rejected ------------------------------
	# Solo mode for this part so damage resolves locally.
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	enet.close()
	print("\n[Bug #17] Hit confirmation follows the accepted-damage result")
	root.get_node("MatchManager").start_match()
	var tdm_bot: CharacterBody3D = BotScript.new()
	tdm_bot.bot_name = "Bot_TDM"
	tdm_bot.team_id = "biomech"
	tdm_bot.position = Vector3(0, 0, -60)
	world.add_child(tdm_bot)
	tdm_bot.set_physics_process(false)
	tdm_bot.set_process(false)
	var ally := CharacterBody3D.new()
	ally.set_script(_make_team_script())
	ally.set("team_id", "biomech")
	world.add_child(ally)
	var enemy := CharacterBody3D.new()
	enemy.set_script(_make_team_script())
	enemy.set("team_id", "resistance")
	world.add_child(enemy)
	wm.owner_player = ally
	var hp_before: float = tdm_bot.hp
	_check(wm._deal_damage(tdm_bot, 10.0, false) == false and is_equal_approx(tdm_bot.hp, hp_before),
			"friendly-fire hit on teammate bot is REJECTED (no hitmarker)")
	wm.owner_player = enemy
	_check(wm._deal_damage(tdm_bot, 10.0, false) == true and tdm_bot.hp < hp_before,
			"enemy hit on bot is ACCEPTED (hitmarker)")

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	print("RESULT: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _make_team_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends CharacterBody3D\nvar team_id: String = \"\"\nvar display_name: String = \"Tester\"\nfunc get_team_id() -> String:\n\treturn team_id\n"
	s.reload()
	return s
