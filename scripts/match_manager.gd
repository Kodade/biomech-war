extends Node
## Global Arena Match Loop Manager (Autoload: MatchManager).
## Tracks the 10-minute match timer, first-to-25 kills win condition,
## and live scoreboard across player and Biomech AI combatants.

const MATCH_DURATION: float = 600.0  # 10 minutes
const KILL_LIMIT: int = 25

signal timer_updated(time_left: float)
signal scoreboard_updated()
signal match_ended(winner_name: String, player_won: bool)

var time_left: float = MATCH_DURATION
var _active: bool = false
var _scores: Dictionary = {}  # combatant_name -> { "name": String, "kills": int, "deaths": int }
var _winner_name: String = ""
var _player_won: bool = false


func start_match() -> void:
	# Ensure scene tree is not stuck paused from a previous match or pause menu
	if get_tree() != null:
		get_tree().paused = false

	time_left = MATCH_DURATION
	_scores.clear()
	_winner_name = ""
	_player_won = false

	# Keep GameConfig counters synchronized for the new match
	GameConfig.kills = 0
	GameConfig.deaths = 0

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
	_weapon_name: String = "",
	_is_headshot: bool = false
) -> void:
	if not _active:
		return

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
	if not victim_name.is_empty():
		_scores[victim_name]["deaths"] = int(_scores[victim_name]["deaths"]) + 1

	scoreboard_updated.emit()

	# Check kill-limit victory condition
	if not killer_name.is_empty() and killer_name != victim_name:
		if int(_scores[killer_name]["kills"]) >= KILL_LIMIT:
			_end_match(killer_name)


func get_scoreboard_sorted() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for entry in _scores.values():
		rows.append(entry)
	rows.sort_custom(_sort_scoreboard_rows)
	return rows


func get_player_kills() -> int:
	if _scores.has("YOU"):
		return int(_scores["YOU"]["kills"])
	return 0


func _process(delta: float) -> void:
	if not _active:
		return

	time_left = maxf(0.0, time_left - delta)
	timer_updated.emit(time_left)

	if time_left <= 0.0:
		var sorted_board := get_scoreboard_sorted()
		var winner := String(sorted_board[0]["name"]) if not sorted_board.is_empty() else "YOU"
		_end_match(winner)


func _end_match(winner_name: String) -> void:
	if not _active:
		return
	_active = false
	_winner_name = winner_name
	_player_won = (winner_name == "YOU")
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
