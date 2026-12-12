extends Node
## Global Arena Match Loop Manager (Autoload: MatchManager).
## Tracks the 10-minute match timer, first-to-25 kills win condition,
## and live scoreboard across player and Biomech AI combatants.

const MATCH_DURATION: float = 600.0  # 10 minutes
const KILL_LIMIT: int = 25

signal timer_updated(time_left: float)
signal scoreboard_updated()
signal kill_recorded(killer_name: String, victim_name: String, weapon_name: String, is_headshot: bool)
signal match_ended(winner_name: String, player_won: bool)

var time_left: float = MATCH_DURATION
var _active: bool = false
var _scores: Dictionary = {}  # combatant_name -> { "name": String, "kills": int, "deaths": int }
var _winner_name: String = ""
var _player_won: bool = false
var _timer_sync_accum: float = 0.0


func _is_multiplayer() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	return nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active()


func _is_host() -> bool:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_host"):
		return nm.is_host()
	return true


func get_local_player_name() -> String:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		if nm.has_method("get_player_display_name"):
			return String(nm.get_player_display_name(multiplayer.get_unique_id()))
	return "YOU"


func start_match() -> void:
	# Ensure scene tree is not stuck paused from a previous match or pause menu
	if get_tree() != null:
		get_tree().paused = false

	time_left = MATCH_DURATION
	_scores.clear()
	_winner_name = ""
	_player_won = false
	_timer_sync_accum = 0.0

	# Keep GameConfig counters synchronized for the new match
	GameConfig.kills = 0
	GameConfig.deaths = 0

	# In solo mode, register "YOU" immediately. In multiplayer, sector7_ruins.gd
	# registers every connected peer's display name so there is no phantom "YOU" row.
	if not _is_multiplayer():
		register_combatant("YOU")
	_active = true

	timer_updated.emit(time_left)
	scoreboard_updated.emit()


func is_match_active() -> bool:
	return _active


func stop_match() -> void:
	_active = false


func register_combatant(combatant_name: String) -> void:
	if combatant_name.is_empty():
		return
	if not _scores.has(combatant_name):
		_scores[combatant_name] = {
			"name": combatant_name,
			"kills": 0,
			"deaths": 0,
		}
		scoreboard_updated.emit()


func record_kill(
	killer_name: String,
	victim_name: String,
	weapon_name: String = "",
	is_headshot: bool = false
) -> void:
	if not _active:
		return
	if _is_multiplayer():
		_rpc_record_kill.rpc(killer_name, victim_name, weapon_name, is_headshot)
	else:
		_apply_kill_record(killer_name, victim_name, weapon_name, is_headshot)


@rpc("any_peer", "call_local", "reliable")
func _rpc_record_kill(
	killer_name: String,
	victim_name: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	if not _active:
		return
	_apply_kill_record(killer_name, victim_name, weapon_name, is_headshot)


func _apply_kill_record(
	killer_name: String,
	victim_name: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	if not killer_name.is_empty() and not _scores.has(killer_name):
		_scores[killer_name] = {
			"name": killer_name,
			"kills": 0,
			"deaths": 0,
		}
	if not victim_name.is_empty() and not _scores.has(victim_name):
		_scores[victim_name] = {
			"name": victim_name,
			"kills": 0,
			"deaths": 0,
		}

	if not killer_name.is_empty() and killer_name != victim_name:
		_scores[killer_name]["kills"] = int(_scores[killer_name]["kills"]) + 1
		# In multiplayer, credit the local player's GameConfig.kills when they score a kill.
		if _is_multiplayer() and killer_name == get_local_player_name():
			GameConfig.kills += 1
	if not victim_name.is_empty():
		_scores[victim_name]["deaths"] = int(_scores[victim_name]["deaths"]) + 1

	scoreboard_updated.emit()
	kill_recorded.emit(killer_name, victim_name, weapon_name, is_headshot)

	# Check kill-limit victory condition (host-authoritative in multiplayer)
	if not killer_name.is_empty() and killer_name != victim_name:
		if int(_scores[killer_name]["kills"]) >= KILL_LIMIT:
			if not _is_multiplayer():
				_end_match(killer_name)
			elif _is_host():
				_rpc_end_match.rpc(killer_name)


func get_scoreboard_sorted() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for entry in _scores.values():
		rows.append(entry)
	rows.sort_custom(_sort_scoreboard_rows)
	return rows


func get_player_kills() -> int:
	var local_name: String = get_local_player_name()
	if _scores.has(local_name):
		return int(_scores[local_name]["kills"])
	return 0


func _process(delta: float) -> void:
	if not _active:
		return

	if _is_multiplayer():
		# Only the Host ticks down the authoritative match clock and decides match end.
		if not _is_host():
			return
		time_left = maxf(0.0, time_left - delta)
		timer_updated.emit(time_left)
		_timer_sync_accum += delta
		if _timer_sync_accum >= 1.0:
			_timer_sync_accum = 0.0
			_rpc_sync_timer.rpc(time_left)
		if time_left <= 0.0:
			var sorted_board: Array[Dictionary] = get_scoreboard_sorted()
			var winner: String = String(sorted_board[0]["name"]) if not sorted_board.is_empty() else get_local_player_name()
			_rpc_end_match.rpc(winner)
		return

	# Solo mode: unchanged v0.1.0 behavior
	time_left = maxf(0.0, time_left - delta)
	timer_updated.emit(time_left)

	if time_left <= 0.0:
		var sorted_board := get_scoreboard_sorted()
		var winner := String(sorted_board[0]["name"]) if not sorted_board.is_empty() else "YOU"
		_end_match(winner)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_timer(new_time_left: float) -> void:
	if not _active:
		return
	time_left = maxf(0.0, new_time_left)
	timer_updated.emit(time_left)


@rpc("any_peer", "call_local", "reliable")
func _rpc_end_match(winner_name: String) -> void:
	_end_match(winner_name)


func _end_match(winner_name: String) -> void:
	if not _active:
		return
	_active = false
	_winner_name = winner_name
	_player_won = (winner_name == get_local_player_name())
	match_ended.emit(_winner_name, _player_won)


func _sort_scoreboard_rows(a: Dictionary, b: Dictionary) -> bool:
	var kills_a: int = int(a["kills"])
	var kills_b: int = int(b["kills"])
	if kills_a != kills_b:
		return kills_a > kills_b
	var deaths_a: int = int(a["deaths"])
	var deaths_b: int = int(b["deaths"])
	if deaths_a != deaths_b:
		return deaths_a < deaths_b
	return String(a["name"]) < String(b["name"])
