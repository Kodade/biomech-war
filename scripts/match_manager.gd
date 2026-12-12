extends Node
## Global Arena Match Loop Manager (Autoload: MatchManager).
## Tracks the 10-minute match timer, first-to-25 kills win condition,
## and live scoreboard across player and Biomech AI combatants.
##
## v0.1.7: Team Deathmatch. When GameConfig.is_tdm() each combatant carries a team
## ("resistance" / "biomech"), kills on the other team add to `team_scores`, and the first
## team to TDM_KILL_LIMIT wins. Team kills (friendly fire) never score for anyone.

const MATCH_DURATION: float = 600.0  # 10 minutes
const KILL_LIMIT: int = 25      # Free-For-All: first operator to 25 kills
const TDM_KILL_LIMIT: int = 35  # Team Deathmatch: first team to 35 kills

signal timer_updated(time_left: float)
signal scoreboard_updated()
signal kill_recorded(killer_name: String, victim_name: String, weapon_name: String, is_headshot: bool)
signal match_ended(winner_name: String, player_won: bool)

var time_left: float = MATCH_DURATION
var _active: bool = false
var _scores: Dictionary = {}  # combatant_name -> { "name": String, "kills": int, "deaths": int, "team": String }
## v0.1.7 Team Deathmatch totals (team id -> kills). Always present; only used in TDM.
var team_scores: Dictionary = { "resistance": 0, "biomech": 0 }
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


## Team of the local player: GameConfig.player_team in solo, our peer's lobby team online.
func get_local_player_team() -> String:
	if not GameConfig.is_tdm():
		return GameConfig.TEAM_NONE
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		if nm.has_method("get_player_team"):
			return String(nm.get_player_team(multiplayer.get_unique_id()))
	return GameConfig.player_team


func start_match() -> void:
	# Ensure scene tree is not stuck paused from a previous match or pause menu
	if get_tree() != null:
		get_tree().paused = false

	time_left = MATCH_DURATION
	_scores.clear()
	team_scores = { GameConfig.TEAM_RESISTANCE: 0, GameConfig.TEAM_BIOMECH: 0 }
	_winner_name = ""
	_player_won = false
	_timer_sync_accum = 0.0

	# Keep GameConfig counters synchronized for the new match
	GameConfig.kills = 0
	GameConfig.deaths = 0

	# In solo mode, register "YOU" immediately. In multiplayer, sector7_ruins.gd
	# registers every connected peer's display name so there is no phantom "YOU" row.
	if not _is_multiplayer():
		register_combatant("YOU", GameConfig.player_team if GameConfig.is_tdm() else "")
	_active = true

	timer_updated.emit(time_left)
	scoreboard_updated.emit()


func is_match_active() -> bool:
	return _active


func stop_match() -> void:
	_active = false


## Adds a scoreboard row. `team_id` is "" in Free-For-All (old callers keep working).
## Re-registering with a non-empty team updates that combatant's team.
func register_combatant(combatant_name: String, team_id: String = "") -> void:
	if combatant_name.is_empty():
		return
	if not _scores.has(combatant_name):
		_scores[combatant_name] = _new_score_row(combatant_name, team_id)
		scoreboard_updated.emit()
	elif team_id != "" and String((_scores[combatant_name] as Dictionary).get("team", "")) != team_id:
		_scores[combatant_name]["team"] = team_id
		scoreboard_updated.emit()


func _new_score_row(combatant_name: String, team_id: String) -> Dictionary:
	return {
		"name": combatant_name,
		"kills": 0,
		"deaths": 0,
		"team": team_id,
	}


## Team id for a scoreboard name ("" if unknown or in Free-For-All). In multiplayer, a
## human peer that was registered without a team falls back to its lobby team.
func get_combatant_team(combatant_name: String) -> String:
	var stored: String = GameConfig.TEAM_NONE
	if _scores.has(combatant_name):
		var row: Dictionary = _scores[combatant_name]
		stored = String(row.get("team", ""))
	if stored != "" or not GameConfig.is_tdm():
		return stored
	if combatant_name == get_local_player_name():
		return get_local_player_team()
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active() and nm.has_method("get_player_team"):
		var roster: Dictionary = nm.get("players")
		for raw_id in roster.keys():
			var peer_id: int = int(raw_id)
			if String(nm.get_player_display_name(peer_id)) == combatant_name:
				return String(nm.get_player_team(peer_id))
	return GameConfig.TEAM_NONE


## Current kills for a team id (0 for unknown teams).
func get_team_score(team_id: String) -> int:
	if team_scores.has(team_id):
		return int(team_scores[team_id])
	return 0


## Kills needed to win the current mode (35 per team in TDM, 25 per operator in FFA).
func get_kill_limit() -> int:
	return TDM_KILL_LIMIT if GameConfig.is_tdm() else KILL_LIMIT


## True when both names are on the same (non-empty) team. Always false in Free-For-All.
func is_same_team(name_a: String, name_b: String) -> bool:
	if not GameConfig.is_tdm():
		return false
	var team_a: String = get_combatant_team(name_a)
	return team_a != "" and team_a == get_combatant_team(name_b)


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
		_scores[killer_name] = _new_score_row(killer_name, get_combatant_team(killer_name))
	if not victim_name.is_empty() and not _scores.has(victim_name):
		_scores[victim_name] = _new_score_row(victim_name, get_combatant_team(victim_name))

	var tdm: bool = GameConfig.is_tdm()
	var killer_team: String = get_combatant_team(killer_name) if tdm else GameConfig.TEAM_NONE
	var victim_team: String = get_combatant_team(victim_name) if tdm else GameConfig.TEAM_NONE
	# A team kill (friendly fire) in TDM earns nothing: no personal kill, no team point.
	var is_team_kill: bool = tdm and killer_team != "" and killer_team == victim_team
	var scores_team_point: bool = tdm and killer_team != "" and killer_team != victim_team \
		and not killer_name.is_empty() and killer_name != victim_name

	if not killer_name.is_empty() and killer_name != victim_name and not is_team_kill:
		_scores[killer_name]["kills"] = int(_scores[killer_name]["kills"]) + 1
		# In multiplayer, credit the local player's GameConfig.kills when they score a kill.
		if _is_multiplayer() and killer_name == get_local_player_name():
			GameConfig.kills += 1
	if not victim_name.is_empty():
		_scores[victim_name]["deaths"] = int(_scores[victim_name]["deaths"]) + 1
	if scores_team_point:
		team_scores[killer_team] = get_team_score(killer_team) + 1

	scoreboard_updated.emit()
	kill_recorded.emit(killer_name, victim_name, weapon_name, is_headshot)

	# TDM victory: first team to TDM_KILL_LIMIT (host-authoritative in multiplayer).
	if tdm:
		if scores_team_point and int(team_scores[killer_team]) >= TDM_KILL_LIMIT:
			var team_winner: String = GameConfig.get_team_display_name(killer_team)
			if not _is_multiplayer():
				_end_match(team_winner)
			elif _is_host():
				_rpc_end_match.rpc(team_winner)
		return

	# FFA: check kill-limit victory condition (host-authoritative in multiplayer)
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
			_rpc_end_match.rpc(_get_timer_winner(get_local_player_name()))
		return

	# Solo mode: unchanged v0.1.0 behavior
	time_left = maxf(0.0, time_left - delta)
	timer_updated.emit(time_left)

	if time_left <= 0.0:
		_end_match(_get_timer_winner("YOU"))


## Winner when the clock runs out: the leading team in TDM ("RESISTANCE" / "BIOMECH" /
## "DRAW"), otherwise the top scoreboard row (or `fallback_name` if the board is empty).
func _get_timer_winner(fallback_name: String) -> String:
	if GameConfig.is_tdm():
		var res: int = get_team_score(GameConfig.TEAM_RESISTANCE)
		var bio: int = get_team_score(GameConfig.TEAM_BIOMECH)
		if res > bio:
			return GameConfig.get_team_display_name(GameConfig.TEAM_RESISTANCE)
		if bio > res:
			return GameConfig.get_team_display_name(GameConfig.TEAM_BIOMECH)
		return "DRAW"
	var sorted_board: Array[Dictionary] = get_scoreboard_sorted()
	if sorted_board.is_empty():
		return fallback_name
	return String(sorted_board[0]["name"])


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
	if GameConfig.is_tdm():
		# TDM: we win when our team's display name ("RESISTANCE" / "BIOMECH") won. A DRAW is no win.
		var local_team: String = get_local_player_team()
		_player_won = local_team != "" and winner_name == GameConfig.get_team_display_name(local_team)
	else:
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
