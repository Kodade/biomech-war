extends Node
## Global Arena Match Loop Manager (Autoload: MatchManager).
## Tracks the 10-minute match timer, first-to-25 kills win condition,
## and live scoreboard across player and Biomech AI combatants.
##
## v0.1.7: Team Deathmatch. When GameConfig.is_tdm() each combatant carries a team
## ("resistance" / "biomech"), kills on the other team add to `team_scores`, and the first
## team to TDM_KILL_LIMIT wins. Team kills (friendly fire) never score for anyone.
##
## v0.1.8: Co-op Wave Survival. When GameConfig.is_coop() every human fights on the
## Resistance side against 10 Biomech waves. This manager only stores + syncs the wave state
## (wave number, enemies left, intermission countdown, shared squad lives); the waves
## themselves are spawned and judged by WaveDirector, which calls sync_wave_state(),
## broadcast_wave_banner(), consume_squad_life() and end_coop_match() on the host.
## In Co-op the match clock counts UP (survival time) and never ends the match, and kill
## limits are ignored.

const MATCH_DURATION: float = 600.0  # 10 minutes
const KILL_LIMIT: int = 25      # Free-For-All: first operator to 25 kills
const TDM_KILL_LIMIT: int = 35  # Team Deathmatch: first team to 35 kills

signal timer_updated(time_left: float)
signal scoreboard_updated()
signal kill_recorded(killer_name: String, victim_name: String, weapon_name: String, is_headshot: bool)
signal match_ended(winner_name: String, player_won: bool)
## v0.1.8 Co-op: fired on every peer whenever the host syncs the wave state.
signal wave_changed(wave_num: int, enemies_remaining: int, total_in_wave: int, intermission_left: float, squad_lives: int)
## v0.1.8 Co-op: big centre-screen banner text ("WAVE 3", "INCOMING: 12 BIOMECHS", ...).
signal wave_banner(title: String, subtitle: String)

## v0.1.8 Co-op Wave Survival: surviving this many waves wins the match.
const COOP_MAX_WAVES: int = 10
const COOP_SOLO_LIVES: int = 5  # Shared respawns in solo Co-op.

var time_left: float = MATCH_DURATION
var _active: bool = false
var _scores: Dictionary = {}  # combatant_name -> { "name": String, "kills": int, "deaths": int, "team": String }
## v0.1.7 Team Deathmatch totals (team id -> kills). Always present; only used in TDM.
var team_scores: Dictionary = { "resistance": 0, "biomech": 0 }
var _winner_name: String = ""
var _player_won: bool = false
var _timer_sync_accum: float = 0.0

# v0.1.8 Co-op wave state (host-authoritative, mirrored to clients by sync_wave_state()).
var current_wave: int = 0          # 0 = before wave 1
var enemies_remaining: int = 0     # Biomechs still alive in the current wave
var total_in_wave: int = 0         # Biomechs spawned for the current wave
var intermission_left: float = 0.0 # Seconds until the next wave (0 while a wave is live)
var squad_lives: int = 5           # Shared squad respawns left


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
	# v0.1.8: in Co-op everyone (human) is on the Resistance side.
	if GameConfig.is_coop():
		return GameConfig.TEAM_RESISTANCE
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

	# v0.1.8: Co-op counts survival time UP from 0; other modes count down from 10 minutes.
	time_left = 0.0 if GameConfig.is_coop() else MATCH_DURATION
	_scores.clear()
	team_scores = { GameConfig.TEAM_RESISTANCE: 0, GameConfig.TEAM_BIOMECH: 0 }
	_winner_name = ""
	_player_won = false
	_timer_sync_accum = 0.0

	# v0.1.8 Co-op wave state. Squad lives: 5 in solo, 3 + 2 per human operator online.
	current_wave = 0
	enemies_remaining = 0
	total_in_wave = 0
	intermission_left = 0.0
	if _is_multiplayer():
		squad_lives = 3 + 2 * maxi(1, _get_human_count())
	else:
		squad_lives = COOP_SOLO_LIVES

	# Keep GameConfig counters synchronized for the new match
	GameConfig.kills = 0
	GameConfig.deaths = 0

	# In solo mode, register "YOU" immediately. In multiplayer, sector7_ruins.gd
	# registers every connected peer's display name so there is no phantom "YOU" row.
	if not _is_multiplayer():
		var solo_team: String = GameConfig.TEAM_NONE
		if GameConfig.is_coop():
			solo_team = GameConfig.TEAM_RESISTANCE  # v0.1.8: solo Co-op operator defends as Resistance
		elif GameConfig.is_tdm():
			solo_team = GameConfig.player_team
		register_combatant("YOU", solo_team)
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
	if stored != "" or not _uses_teams():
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
## v0.1.8: also works in Co-op (humans = Resistance, wave Biomechs = Biomech).
func is_same_team(name_a: String, name_b: String) -> bool:
	if not _uses_teams():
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

	# v0.1.8 Co-op: no kill-limit victory. WaveDirector decides win/loss via end_coop_match().
	if GameConfig.is_coop():
		return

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
		# v0.1.8 Co-op: the clock shows elapsed survival time and never ends the match.
		if GameConfig.is_coop():
			time_left += delta
		else:
			time_left = maxf(0.0, time_left - delta)
		timer_updated.emit(time_left)
		_timer_sync_accum += delta
		if _timer_sync_accum >= 1.0:
			_timer_sync_accum = 0.0
			_rpc_sync_timer.rpc(time_left)
		if not GameConfig.is_coop() and time_left <= 0.0:
			_rpc_end_match.rpc(_get_timer_winner(get_local_player_name()))
		return

	# v0.1.8 Co-op (solo): count survival time upward; WaveDirector ends the match.
	if GameConfig.is_coop():
		time_left += delta
		timer_updated.emit(time_left)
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


# ---------------------------------------------------------------------------
# v0.1.8 Co-op Wave Survival API (called by WaveDirector on the host / in solo)
# ---------------------------------------------------------------------------

## True in modes where combatants carry a team: Team Deathmatch and Co-op.
func _uses_teams() -> bool:
	return GameConfig.is_tdm() or GameConfig.is_coop()


## Number of human operators in the multiplayer roster (a dedicated server is not in it).
func _get_human_count() -> int:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm == null:
		return 1
	var roster: Dictionary = nm.get("players")
	return roster.size()


## Host: publish the current wave state to every peer (and ourselves). In solo it just
## updates the local values. Lobby clients cannot change the wave state.
func sync_wave_state(wave_num: int, remaining: int, total: int, intermission: float, lives: int) -> void:
	if _is_multiplayer():
		if not _is_host():
			return
		_rpc_sync_wave_state.rpc(wave_num, remaining, total, intermission, lives)
	else:
		_apply_wave_state(wave_num, remaining, total, intermission, lives)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_wave_state(wave_num: int, remaining: int, total: int, intermission: float, lives: int) -> void:
	_apply_wave_state(wave_num, remaining, total, intermission, lives)


func _apply_wave_state(wave_num: int, remaining: int, total: int, intermission: float, lives: int) -> void:
	current_wave = maxi(0, wave_num)
	enemies_remaining = maxi(0, remaining)
	total_in_wave = maxi(0, total)
	intermission_left = maxf(0.0, intermission)
	squad_lives = maxi(0, lives)
	wave_changed.emit(current_wave, enemies_remaining, total_in_wave, intermission_left, squad_lives)


## Host: show a wave banner on every screen. In solo it just emits locally.
func broadcast_wave_banner(title: String, subtitle: String) -> void:
	if _is_multiplayer():
		if not _is_host():
			return
		_rpc_wave_banner.rpc(title, subtitle)
	else:
		wave_banner.emit(title, subtitle)


@rpc("authority", "call_local", "reliable")
func _rpc_wave_banner(title: String, subtitle: String) -> void:
	wave_banner.emit(title, subtitle)


## Host: an operator died and wants to respawn. Spends one shared squad life and returns
## true if the respawn is allowed. With no lives left the swarm wins: the match ends as a
## defeat and this returns false. On a lobby client it only reports whether lives remain.
func consume_squad_life() -> bool:
	if _is_multiplayer() and not _is_host():
		return squad_lives > 0
	if squad_lives <= 0:
		end_coop_match(false, current_wave)
		return false
	squad_lives -= 1
	sync_wave_state(current_wave, enemies_remaining, total_in_wave, intermission_left, squad_lives)
	return true


## Host: grant extra shared squad lives (e.g. a wave-clear bonus) and sync them.
func add_squad_life(amount: int = 1) -> void:
	if amount <= 0:
		return
	if _is_multiplayer() and not _is_host():
		return
	squad_lives += amount
	sync_wave_state(current_wave, enemies_remaining, total_in_wave, intermission_left, squad_lives)


## Host: finish a Co-op match. `survived` = all COOP_MAX_WAVES cleared (Resistance wins),
## otherwise the Biomech swarm wins. Every peer records its career best wave.
func end_coop_match(survived: bool, wave_reached: int) -> void:
	if not _active:
		return
	if _is_multiplayer():
		if not _is_host():
			return
		_rpc_end_coop_match.rpc(survived, wave_reached)
	else:
		_apply_end_coop_match(survived, wave_reached)


@rpc("authority", "call_local", "reliable")
func _rpc_end_coop_match(survived: bool, wave_reached: int) -> void:
	_apply_end_coop_match(survived, wave_reached)


func _apply_end_coop_match(survived: bool, wave_reached: int) -> void:
	if not _active:
		return
	_active = false
	current_wave = maxi(current_wave, wave_reached)
	_winner_name = "RESISTANCE SURVIVED" if survived else "BIOMECH SWARM"
	_player_won = survived
	var pm := get_node_or_null("/root/ProfileManager")
	if pm != null and pm.has_method("record_coop_wave"):
		pm.record_coop_wave(wave_reached)
	match_ended.emit(_winner_name, _player_won)


## Snapshot of the Co-op wave state (for HUD / late joiners).
func get_wave_state() -> Dictionary:
	return {
		"wave": current_wave,
		"remaining": enemies_remaining,
		"total": total_in_wave,
		"intermission": intermission_left,
		"lives": squad_lives,
	}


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
