extends Node
## Headless 2-peer ENet Co-op verification for v0.2.1 (Bugs #1, #3, #6, #8).
##
## Run with tests/run_coop_net_test.sh, which starts one HOST and one CLIENT process:
##   godot --headless --path . res://tests/coop_net_test.tscn -- --role=host   --port=24611
##   godot --headless --path . res://tests/coop_net_test.tscn -- --role=client --port=24611
##
## A third role, --role=solo, runs offline Co-op and checks the solo paths still work
## (bot kill credit, death spends one of the 5 solo squad lives, automatic respawn).
##
## Both peers use the SAME callsign ("OPERATOR"). The script prints "CHECK <name> PASS|FAIL"
## lines; the runner also scans both logs for "Node not found" and script errors.
##
## Timeline (seconds after the arena loads):
##   ~1.5  host WaveDirector starts Wave 1 (3 bots immediately, the rest fed by timer)
##    4.0  both peers report their WaveBot_* nodes
##    4.3  client sends forged damage followed by one real sniper input
##    4.7  host verifies the forgery failed, then triggers an environmental death
##    4.6  client tries to spoof a kill + match end with authority-only RPCs (host must reject)
##    6.5  both peers report squad lives, the client's death, the despawned bot, the scoreboard
##    8.0  client checks the host respawned it, then quits; host quits at 9.0

const ARENA_TIMEOUT: float = 20.0
const PROFILE_PATH: String = "user://profile.cfg"

var role: String = "host"
var port: int = 24611
var _arena_time: float = -1.0
var _wait_time: float = 0.0
var _started: bool = false
var _did_report_bots: bool = false
var _did_damage: bool = false
var _did_bot_kill: bool = false
var _did_respawn_check: bool = false
var _did_spoof: bool = false
var _did_final: bool = false
var _lives_at_damage: int = -1
var _failures: int = 0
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


func _quit_clean(exit_code: int) -> void:
	_restore_profile()
	get_tree().quit(exit_code)


func _ready() -> void:
	_backup_profile()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.substr(7)
		elif arg.begins_with("--port="):
			port = arg.substr(7).to_int()
	# Survive the arena scene change: move ourselves under the root (out of current_scene).
	call_deferred("_reparent_to_root")
	_compile_check()

	GameConfig.player_name = "OPERATOR"
	NetworkManager.set_game_mode(GameConfig.MODE_COOP)
	if role == "solo":
		GameConfig.bot_difficulty = GameConfig.DIFF_RECRUIT
		var map_registry: Script = load("res://scripts/map_registry.gd")
		get_tree().call_deferred("change_scene_to_file", String(map_registry.call("get_scene_path", GameConfig.selected_map_id)))
	elif role == "host":
		GameConfig.bot_difficulty = GameConfig.DIFF_RECRUIT
		var err: Error = NetworkManager.host_game(port)
		_log("host_game(%d) -> %d" % [port, err])
	else:
		var err2: Error = NetworkManager.join_game("127.0.0.1", port)
		_log("join_game(%d) -> %d" % [port, err2])


func _reparent_to_root() -> void:
	var root: Node = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)


## Loads every gameplay script with the autoloads present, so compile errors surface here.
func _compile_check() -> void:
	var bad: int = 0
	for file_name: String in DirAccess.get_files_at("res://scripts"):
		if not file_name.ends_with(".gd"):
			continue
		var scr: Script = load("res://scripts/%s" % file_name) as Script
		if scr == null or not scr.can_instantiate():
			bad += 1
			_log("compile failure: %s" % file_name)
	_check("all_scripts_compile", bad == 0, "%d failures" % bad)


func _process(delta: float) -> void:
	_wait_time += delta
	if role == "host" and not _started:
		if NetworkManager.players.size() >= 2 and _wait_time > 1.0:
			_started = true
			_log("roster ready (%d players), starting Co-op match" % NetworkManager.players.size())
			NetworkManager.start_multiplayer_match()
		elif _wait_time > ARENA_TIMEOUT:
			_check("client_connected", false, "no client after %.0fs" % ARENA_TIMEOUT)
			_quit_clean(1)
		return

	var scene: Node = get_tree().current_scene
	if role == "solo":
		_process_solo(scene, delta)
		return
	if _arena_time < 0.0:
		if scene != null and scene.get_node_or_null("WaveDirector") != null:
			_arena_time = 0.0
			_log("arena loaded: %s" % scene.name)
		elif _wait_time > ARENA_TIMEOUT * 2.0:
			_check("arena_loaded", false, "timeout")
			_quit_clean(1)
		return
	_arena_time += delta

	if not _did_report_bots and _arena_time >= 4.0:
		_did_report_bots = true
		var names: Array[String] = _wave_bot_names(scene)
		_log("wave bots: %s" % ", ".join(names))
		_check("wave1_bots_exist", names.size() >= 3 and names.has("WaveBot_1_1") and names.has("WaveBot_1_3"), "%d WaveBot nodes" % names.size())

	# Stage a clear shot above the arena. Freeze only the host proxies so
	# client-supplied positions cannot determine the result.
	if role == "host" and not _did_bot_kill and _arena_time >= 3.5:
		_did_bot_kill = true
		var shooter: Node = scene.get_node("Player_%d" % multiplayer.get_peers()[0])
		var bot: Node = scene.get_node("WaveBot_1_1")
		shooter.set_process(false)
		shooter.global_position = Vector3(0, 40, 0)
		shooter.hp = 100.0
		shooter.armor = 40.0
		bot.set_physics_process(false)
		bot.global_position = Vector3(0, 40, -8)
		bot.hp = 100.0
		bot.armor = 100.0

	if role == "client" and not _did_bot_kill and _arena_time >= 4.3:
		_did_bot_kill = true
		_lives_at_damage = MatchManager.squad_lives
		var me: Node = _local_player(scene)
		var bot: Node = scene.get_node("WaveBot_1_1")
		for amount in [999.0, NAN, INF, -1.0]:
			bot.rpc_bot_damage.rpc_id(1, amount, true, true, "fake", "FAKE")
			me.rpc_take_damage.rpc_id(1, amount, true, true, "fake", "FAKE", Vector3.ZERO, false)
		me.send_weapon_input("equip", 8, Vector3.FORWARD, true)
		me.send_weapon_input("fire", 8, Vector3.FORWARD, true)
		_check("client_death_not_local", not me.is_dead())

	if role == "host" and not _did_damage and _arena_time >= 4.7:
		_did_damage = true
		var shooter: Node = scene.get_node("Player_%d" % multiplayer.get_peers()[0])
		_check("forged_damage_rejected", MatchManager.get_rejected_net_hits(shooter.peer_id) >= 8
				and shooter.hp == 100.0 and shooter.armor == 40.0)
		var bot: Node = scene.get_node("WaveBot_1_1")
		_check("host_resolved_sniper_headshot", bot.is_dead() and bot.hp == -70.0 and bot.armor == 100.0)
		shooter.set_process(true)
		shooter.apply_damage(500.0, false, true, null)

	if role == "client" and not _did_spoof and _arena_time >= 4.6:
		_did_spoof = true
		var my_id: String = MatchManager.get_local_entity_id()
		# Aimed at the host only: a client can always corrupt its OWN local state, but the
		# host (and therefore every other peer) must reject authority-only RPCs from it.
		_log("spoof attempt: _rpc_apply_kill x5 and _rpc_end_coop_match sent to host")
		for _i: int in range(5):
			MatchManager._rpc_apply_kill.rpc_id(1, my_id, "OPERATOR", "bot:WaveBot_1_1", "X", "SPOOF", true)
		MatchManager._rpc_end_coop_match.rpc_id(1, true, 10)

	if not _did_final and _arena_time >= 6.5:
		_did_final = true
		_final_report(scene)

	if role == "client" and not _did_respawn_check and _arena_time >= 8.0:
		_did_respawn_check = true
		var me_again: Node = _local_player(scene)
		_check("client_respawned_by_host", me_again != null and not bool(me_again.call("is_dead")) and float(me_again.get("hp")) == 100.0, "still dead or wrong hp")
		_quit_clean(1 if _failures > 0 else 0)
	if role == "host" and _arena_time >= 9.0:
		_quit_clean(1 if _failures > 0 else 0)


func _process_solo(scene: Node, delta: float) -> void:
	if _arena_time < 0.0:
		if scene != null and scene.get_node_or_null("WaveDirector") != null:
			_arena_time = 0.0
		elif _wait_time > ARENA_TIMEOUT:
			_check("solo_arena_loaded", false, "timeout")
			_quit_clean(1)
		return
	_arena_time += delta
	var me: Node = get_tree().get_first_node_in_group("player")
	if not _did_bot_kill and _arena_time >= 3.0:
		_did_bot_kill = true
		var target: Node = scene.get_node_or_null("WaveBot_1_1")
		if target != null and me != null:
			target.call("apply_damage", 500.0, true, false, me)
		_lives_at_damage = MatchManager.squad_lives
		if me != null:
			me.call("apply_damage", 500.0, false, true, null)
		_check("solo_player_died", me != null and bool(me.call("is_dead")), "player alive")
	if not _did_final and _arena_time >= 3.5:
		_did_final = true
		_check("solo_lives_deducted", MatchManager.squad_lives == _lives_at_damage - 1, "before %d after %d" % [_lives_at_damage, MatchManager.squad_lives])
		var row: Dictionary = {}
		for r: Dictionary in MatchManager.get_scoreboard_sorted():
			if String(r.get("id")) == "peer:1":
				row = r
		_log("solo row: %s" % str(row))
		_check("solo_row_kill_and_death", String(row.get("name", "")) == "YOU" and int(row.get("kills", -1)) == 1 and int(row.get("deaths", -1)) == 1, str(row))
	if not _did_respawn_check and _arena_time >= 7.0:
		_did_respawn_check = true
		_check("solo_respawned", me != null and not bool(me.call("is_dead")), "still dead")
		_quit_clean(1 if _failures > 0 else 0)


func _final_report(scene: Node) -> void:
	var lives: int = MatchManager.squad_lives
	_log("squad lives now: %d (match active: %s)" % [lives, str(MatchManager.is_match_active())])
	_check("match_still_active", MatchManager.is_match_active(), "spoofed match end was applied")

	var client_pid: int = 0
	for raw_id in NetworkManager.players.keys():
		if int(raw_id) != 1:
			client_pid = int(raw_id)
	var client_player: Node = scene.get_node_or_null("Player_%d" % client_pid)
	if role == "host":
		_check("host_sees_client_dead", client_player != null and bool(client_player.call("is_dead")), "client operator not dead on host")
		# 3 + 2 per operator = 7 at start; the client's death must have spent exactly one.
		_check("host_lives_deducted", lives == 6, "expected 6, got %d" % lives)
	else:
		_check("client_dead_after_host_decision", client_player != null and bool(client_player.call("is_dead")), "client not dead")
		_check("client_lives_deducted", _lives_at_damage >= 0 and lives == _lives_at_damage - 1, "before %d after %d" % [_lives_at_damage, lives])

	var rows: Array[Dictionary] = MatchManager.get_scoreboard_sorted()
	var op_rows: Array[Dictionary] = []
	for row: Dictionary in rows:
		if String(row.get("callsign", "")) == "OPERATOR":
			op_rows.append(row)
	var desc: Array[String] = []
	for row: Dictionary in op_rows:
		desc.append("%s=%s(k%d/d%d)" % [String(row.get("id")), String(row.get("name")), int(row.get("kills")), int(row.get("deaths"))])
	_log("OPERATOR rows: %s" % ", ".join(desc))
	var labels: Array[String] = []
	for row: Dictionary in op_rows:
		labels.append(String(row.get("name")))
	labels.sort()
	_check("two_distinct_operator_rows", op_rows.size() == 2 and labels == ["OPERATOR", "OPERATOR #2"], "%d rows %s" % [op_rows.size(), str(labels)])

	var client_row: Dictionary = {}
	for row: Dictionary in op_rows:
		if String(row.get("id")) == "peer:%d" % client_pid:
			client_row = row
	_check("client_row_death_recorded", int(client_row.get("deaths", -1)) == 1, "deaths=%d" % int(client_row.get("deaths", -1)))
	# Exactly one legitimate kill (WaveBot_1_1); the five spoofed kills must not count.
	_check("client_kill_credited_spoofs_rejected", int(client_row.get("kills", -1)) == 1, "kills=%d" % int(client_row.get("kills", -1)))
	_check("killed_bot_despawned", scene.get_node_or_null("WaveBot_1_1") == null, "WaveBot_1_1 still present")


func _wave_bot_names(scene: Node) -> Array[String]:
	var names: Array[String] = []
	for child in scene.get_children():
		if String(child.name).begins_with("WaveBot_"):
			names.append(String(child.name))
	names.sort()
	return names


func _local_player(scene: Node) -> Node:
	return scene.get_node_or_null("Player_%d" % multiplayer.get_unique_id())


func _check(check_name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	_log("CHECK %s %s%s" % [check_name, "PASS" if ok else "FAIL", "" if ok else " (%s)" % detail])


func _log(msg: String) -> void:
	print("[%s] %s" % [role.to_upper(), msg])
