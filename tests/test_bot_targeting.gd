extends SceneTree
## Headless regression test for v0.2.2 Wave 2C (bot perception, boss phase, wave pacing).
##
## Run from the project root:
##   godot --headless --path . -s res://tests/test_bot_targeting.gd
##
## Proves that:
##   - FFA bots pick other BOTS as targets (not just human players);
##   - a VISIBLE enemy is preferred over a closer enemy hidden behind cover;
##   - the cached line-of-sight is dropped when the target changes (a new target behind a
##     wall is never reported as visible);
##   - active "smoke_volume" clouds block line of sight, inactive ones don't;
##   - TDM bots never target teammates;
##   - Elite difficulty doesn't turn bots into HP sponges, but does sharpen their tactics;
##   - the Juggernaut overclocks below 50% HP and emits phase_shifted;
##   - the wave plan introduces each tier, alternates pressure/breather waves and exposes
##     an upcoming-wave summary.
## Exits with code 0 on success, 1 on any failure.

const PROFILE_PATH: String = "user://profile.cfg"

var BotScript: GDScript
var WaveDirectorScript: GDScript

var _failures: int = 0
var _checks: int = 0
var _world: Node3D
var _gc: Node  # GameConfig autoload (looked up at runtime; -s scripts can't name autoloads)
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


func _make_bot(bot_name: String, pos: Vector3, team: String = "", tier: String = "standard") -> CharacterBody3D:
	var b: CharacterBody3D = BotScript.new()
	b.bot_name = bot_name
	b.name = bot_name
	b.team_id = team
	b.bot_tier = tier
	b.position = pos
	_world.add_child(b)
	# Freeze AI so the scene stays exactly as laid out; we drive perception by hand.
	b.set_physics_process(false)
	return b


## Stand-in human player: group "player" + "damageable", a body capsule, optional team.
func _make_player(pos: Vector3, team: String = "") -> CharacterBody3D:
	var s := GDScript.new()
	s.source_code = "extends CharacterBody3D\nvar team_id: String = \"\"\nvar display_name: String = \"Human\"\nfunc get_team_id() -> String:\n\treturn team_id\nfunc is_dead() -> bool:\n\treturn false\n"
	s.reload()
	var p := CharacterBody3D.new()
	p.set_script(s)
	p.set("team_id", team)
	p.position = pos
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	p.add_child(shape)
	p.add_to_group("damageable")
	p.add_to_group("player")
	_world.add_child(p)
	return p


func _make_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = pos
	_world.add_child(wall)
	return wall


func _make_smoke(pos: Vector3, radius: float, active: bool) -> Node3D:
	var s := GDScript.new()
	s.source_code = "extends Node3D\nvar active: bool = true\nvar radius: float = 3.0\nfunc is_smoke_active() -> bool:\n\treturn active\nfunc get_smoke_radius() -> float:\n\treturn radius\n"
	s.reload()
	var n := Node3D.new()
	n.set_script(s)
	n.set("active", active)
	n.set("radius", radius)
	n.position = pos
	n.add_to_group("smoke_volume")
	_world.add_child(n)
	return n


func _clear_world() -> void:
	for c in _world.get_children():
		c.queue_free()
	await _wait_physics(2)


func _run() -> void:
	_backup_profile()
	_gc = root.get_node("GameConfig")
	BotScript = load("res://scripts/biomech_bot.gd")
	WaveDirectorScript = load("res://scripts/wave_director.gd")
	_world = Node3D.new()
	_world.name = "TestWorld"
	root.add_child(_world)
	current_scene = _world
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_gc.game_mode = _gc.MODE_FFA
	_gc.bot_difficulty = _gc.DIFF_VETERAN

	# --- FFA: bots fight bots -----------------------------------------------------------
	print("\n[FFA] Bots evaluate other bots as well as humans")
	var a: CharacterBody3D = _make_bot("BotA", Vector3(0, 0, 0))
	var b: CharacterBody3D = _make_bot("BotB", Vector3(0, 0, -10))
	var human: CharacterBody3D = _make_player(Vector3(0, 0, 25))
	await _wait_physics(3)
	_check(a._is_hostile(b), "FFA bot treats another bot as hostile")
	_check(a._is_hostile(human), "FFA bot treats a human as hostile")
	_check(a.refresh_target_now() == b and a.has_target_line_of_sight(),
			"FFA bot targets the nearer visible BOT over a farther human")
	_check(b.refresh_target_now() == a, "the other FFA bot targets back (no bot alliance)")

	# --- Visible beats closer-but-occluded ------------------------------------------------
	print("\n[Perception] Visible threats beat closer occluded ones")
	human.position = Vector3(6, 0, 0)          # 6 m away ...
	var wall: StaticBody3D = _make_wall(Vector3(3, 1.5, 0), Vector3(0.4, 3, 3))  # ... behind a wall
	b.position = Vector3(0, 0, -15)            # 15 m away, in the open
	await _wait_physics(3)
	_check(a.refresh_target_now() == b and a.has_target_line_of_sight(),
			"bot picks the VISIBLE bot at 15 m over the occluded human at 6 m")

	# --- LOS cache invalidated on target change -------------------------------------------
	print("\n[Perception] Cached LOS is invalidated when the target changes")
	b._dead = true                       # visible target dies between perception ticks
	a._sight_timer = 5.0                 # no scheduled refresh pending
	a._update_senses(0.016)
	_check(a.get_current_target() == human, "dead target dropped; next candidate selected immediately")
	_check(not a.has_target_line_of_sight(),
			"new target behind the wall is NOT reported visible (stale LOS discarded)")
	b._dead = false
	wall.queue_free()
	await _wait_physics(3)
	_check(a.refresh_target_now() == human and a.has_target_line_of_sight(),
			"once the wall is gone the nearer human is visible and preferred")

	# --- Smoke ---------------------------------------------------------------------------
	print("\n[Perception] Active smoke blocks line of sight")
	var smoke: Node3D = _make_smoke(Vector3(3, 1.5, 0), 1.5, true)
	await _wait_physics(1)
	_check(not a._check_line_of_sight(human), "active smoke between bot and target -> occluded")
	_check(a.refresh_target_now() == b and a.has_target_line_of_sight(),
			"smoke-hidden human loses priority to the visible bot")
	smoke.set("active", false)
	_check(a._check_line_of_sight(human), "inactive smoke no longer blocks sight")
	_check(BotScript.segment_hits_sphere(Vector3(-5, 0, 0), Vector3(5, 0, 0), Vector3(0, 2, 0), 2.1)
			and not BotScript.segment_hits_sphere(Vector3(-5, 0, 0), Vector3(5, 0, 0), Vector3(0, 2, 0), 1.9),
			"segment/sphere test boundary is correct")
	await _clear_world()

	# --- TDM: never target teammates -------------------------------------------------------
	print("\n[TDM] Teammates are never targeted")
	_gc.game_mode = _gc.MODE_TDM
	var t1: CharacterBody3D = _make_bot("TdmA", Vector3(0, 0, 0), "biomech")
	var t2: CharacterBody3D = _make_bot("TdmB", Vector3(0, 0, -5), "biomech")
	var foe: CharacterBody3D = _make_player(Vector3(0, 0, 20), "resistance")
	await _wait_physics(3)
	_check(not t1._is_hostile(t2), "same-team bot is not hostile")
	_check(t1.refresh_target_now() == foe, "TDM bot ignores the nearer teammate and targets the enemy")
	await _clear_world()
	_gc.game_mode = _gc.MODE_FFA

	# --- Difficulty rebalance -----------------------------------------------------------
	print("\n[Difficulty] Elite = smarter, not spongier")
	_gc.bot_difficulty = _gc.DIFF_VETERAN
	var vet: CharacterBody3D = _make_bot("Vet", Vector3(0, 0, 0))
	_gc.bot_difficulty = _gc.DIFF_TERMINATOR
	var elite: CharacterBody3D = _make_bot("Elite", Vector3(10, 0, 0))
	_gc.bot_difficulty = _gc.DIFF_RECRUIT
	var rec: CharacterBody3D = _make_bot("Rec", Vector3(20, 0, 0))
	_gc.bot_difficulty = _gc.DIFF_VETERAN
	_check(elite._max_hp <= vet._max_hp * 1.1, "Elite HP bonus is damped (%.0f vs %.0f)" % [elite._max_hp, vet._max_hp])
	_check(elite._skill > vet._skill and vet._skill > rec._skill, "tactical skill rises with difficulty")
	_check(elite._burst_bloom < rec._burst_bloom and elite._first_shot_spread_mult < rec._first_shot_spread_mult,
			"higher difficulty = tighter burst discipline")
	_check(elite._windup_duration >= BotScript.WINDUP_MIN and rec._windup_duration > elite._windup_duration,
			"every difficulty keeps a readable wind-up telegraph")
	await _clear_world()

	# --- Juggernaut phases --------------------------------------------------------------
	print("\n[Boss] Juggernaut entry telegraph & overclock phase")
	var jug: CharacterBody3D = _make_bot("Jug", Vector3(0, 0, 0), "biomech", "juggernaut")
	var phases: Array[String] = []
	jug.phase_shifted.connect(func(_b: Node3D, phase: String) -> void: phases.append(phase))
	_check(jug._entry_timer > 0.0, "juggernaut starts with an entry telegraph hold")
	var base_cd: float = jug._burst_cooldown_duration
	jug.apply_damage(jug._max_hp * 0.15, true, false, null)  # headshot: 2x, bypasses armor -> 30%
	_check(not jug._overclocked, "no overclock above 50% HP")
	jug.apply_damage(jug._max_hp * 0.12, true, false, null)  # +24% -> 54% lost
	_check(jug._overclocked and phases == ["overclocked"], "overclock + phase_shifted below 50% HP")
	_check(jug._burst_cooldown_duration < base_cd and jug.rig.is_overclocked(),
			"overclock = faster burst cadence + emissive shift")
	await _clear_world()

	# --- Live FFA fight -------------------------------------------------------------------
	print("\n[Live] Two FFA bots actually fight each other (wind-up -> burst pipeline)")
	var floor_body: StaticBody3D = _make_wall(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	var f1: CharacterBody3D = _make_bot("LiveA", Vector3(0, 0.1, 0))
	var f2: CharacterBody3D = _make_bot("LiveB", Vector3(0, 0.1, -12))
	var f3: CharacterBody3D = _make_bot("LiveJug", Vector3(14, 0.1, -6), "", "juggernaut")
	var mm: Node = root.get_node("MatchManager")
	mm.start_match()  # bots freeze when no match is running
	f1.set_physics_process(true)
	f2.set_physics_process(true)
	f3.set_physics_process(true)
	var saw_windup: bool = false
	for i in range(60 * 6):
		await physics_frame
		if f1.rig.get_windup_progress() > 0.0 or f2.rig.get_windup_progress() > 0.0:
			saw_windup = true
	var hurt: bool = f1.hp < f1._max_hp or f2.hp < f2._max_hp or f3.hp < f3._max_hp or f1._dead or f2._dead
	_check(saw_windup, "bots visibly wind up before bursting")
	_check(hurt, "FFA bots damaged each other (HP %.0f / %.0f / %.0f)" % [f1.hp, f2.hp, f3.hp])
	mm.stop_match()
	floor_body.queue_free()
	await _clear_world()

	# A death snapshot may arrive well before the reliable death and despawn.
	var replica := _make_bot("WaveBot_1_1", Vector3.ZERO)
	replica.no_respawn = true
	replica._apply_remote_death()
	await create_timer(BotScript.CORPSE_TIME).timeout
	await process_frame
	_check(is_instance_valid(replica) and replica.is_dead() and not replica.visible,
			"remote wave corpse hides but remains an RPC target until host despawn")
	await _clear_world()

	# --- Wave plan ----------------------------------------------------------------------
	print("\n[Waves] Tier introductions, pacing and preview")
	var wd: Node = WaveDirectorScript.new()
	var seen: Dictionary = {}
	var intro_ok: bool = true
	for w in range(1, WaveDirectorScript.MAX_WAVES + 1):
		var sm: Dictionary = WaveDirectorScript.get_wave_summary(w)
		var roster: Array[String] = wd._build_wave_roster(w)
		_check(roster.size() == int(sm["total"]), "wave %d roster size matches summary (%d)" % [w, roster.size()])
		for tier: String in ["standard", "enforcer", "juggernaut"]:
			if int(sm["counts"][tier]) > 0 and not seen.has(tier):
				seen[tier] = w
				if String(sm["new_tier"]) != tier:
					intro_ok = false
	_check(intro_ok and seen.get("enforcer", 0) < seen.get("juggernaut", 0),
			"each tier is flagged NEW on its first wave, enforcer before juggernaut")
	var paces: Array[String] = []
	for w in range(6, 10):
		paces.append(String(WaveDirectorScript.get_wave_summary(w)["pace"]))
	_check(paces == ["breather", "pressure", "breather", "pressure"], "waves 6-9 alternate breather / pressure")
	var r5: Array[String] = wd._build_wave_roster(5)
	_check(r5.find("juggernaut") == 2, "wave 5 boss walks in behind a 2-unit escort")
	var r4: Array[String] = wd._build_wave_roster(4)
	_check(r4[r4.size() - 1] != "enforcer" and r4[0] == "standard", "enforcers are interleaved, not dumped at the end")
	wd._current_wave = 4
	var up: Dictionary = wd.get_upcoming_wave_summary()
	_check(int(up.get("wave", 0)) == 5 and bool(up.get("is_boss", false)) and String(up.get("text", "")).contains("JUGGERNAUT"),
			"upcoming summary during intermission describes the boss wave: %s" % String(up.get("text", "")))
	wd._current_wave = WaveDirectorScript.MAX_WAVES
	_check(wd.get_upcoming_wave_summary().is_empty(), "no preview after the final wave")
	wd.free()

	_restore_profile()
	print("\n%d checks, %d failures" % [_checks, _failures])
	print("RESULT: ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)
