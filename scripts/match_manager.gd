extends Node
## Global Arena Match Loop Manager (Autoload: MatchManager).
## Tracks the selected round clock, score limit,
## and live scoreboard across player and Biomech AI combatants.
##
## v0.1.7: Team Deathmatch. When GameConfig.is_tdm() each combatant carries a team
## ("resistance" / "biomech"), kills on the other team add to `team_scores`, and the first
## team to reach the selected limit wins. Team kills (friendly fire) never score for anyone.
##
## v0.1.8: Co-op Wave Survival. When GameConfig.is_coop() every human fights on the
## Resistance side against Biomech waves. This manager only stores + syncs the wave state
## (wave number, enemies left, intermission countdown, shared squad lives); the waves
## themselves are spawned and judged by WaveDirector, which calls sync_wave_state(),
## broadcast_wave_banner(), consume_squad_life() and end_coop_match() on the host.
## In Co-op the match clock counts UP (survival time) and never ends the match, and kill
## limits are ignored.
##
## v0.2.1: Host-authoritative scoring keyed by stable entity ids. Scoreboard rows are keyed
## by "peer:<id>" (humans) or "bot:<node name>" (bots); callsigns are display-only, and
## duplicates are shown as "OPERATOR #2". Only the host judges kills, squad lives and match
## outcomes; the RPCs that replicate them are "authority" mode so clients cannot spoof them.

const SKIRMISH_DURATION: float = 240.0
const SKIRMISH_KILL_LIMIT: int = 10
const SHORT_TDM_KILL_LIMIT := 15
const MATCH_DURATION: float = 600.0  # 10 minutes
const KILL_LIMIT: int = 25      # Free-For-All: first operator to 25 kills
const TDM_KILL_LIMIT: int = 35  # Team Deathmatch: first team to 35 kills

signal timer_updated(time_left: float)
signal scoreboard_updated()
signal kill_recorded(killer_id: String, victim_id: String, weapon_name: String, is_headshot: bool)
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
## v0.2.1: rows are keyed by a STABLE entity id ("peer:<id>" for humans, "bot:<node name>" for
## bots), never by callsign, so two operators both called "OPERATOR" keep separate rows.
## entity_id -> { "id", "name" (unique display label), "callsign", "peer_id", "kills", "deaths", "team" }
var _scores: Dictionary = {}
## v0.1.7 Team Deathmatch totals (team id -> kills). Always present; only used in TDM.
var team_scores: Dictionary = { "resistance": 0, "biomech": 0 }
var _winner_name: String = ""
var _player_won: bool = false
var _timer_sync_accum: float = 0.0
## v0.3.1 (Finding #2) host-only anti-cheat ledger: peer id -> { reason -> count } of client
## combat inputs the host rejected this match (invalid slot, fire rate or legacy damage).
var _rejected_net_hits: Dictionary = {}
var _last_reject_log_msec: Dictionary = {}  # peer id -> msec of last console warning
const REJECT_LOG_INTERVAL_MSEC: int = 5000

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


## Display label of the local operator. With duplicate callsigns this is the disambiguated
## label ("OPERATOR #2"). Use get_local_entity_id() for identity checks.
func get_local_player_name() -> String:
	var nm := get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active():
		var label: String = get_entity_display_name(get_local_entity_id())
		if label != "":
			return label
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


## Competitive countdown in seconds. Co-op and Practice use their own clocks.
func get_round_duration() -> float:
	if GameConfig.is_signal_theft():
		return 300.0
	return SKIRMISH_DURATION if GameConfig.is_skirmish() or GameConfig.is_short_round() else MATCH_DURATION


func start_match() -> void:
	# Ensure scene tree is not stuck paused from a previous match or pause menu
	if get_tree() != null:
		get_tree().paused = false

	# Co-op counts upward. Practice owns its own training clock.
	time_left = 0.0 if GameConfig.is_coop() or GameConfig.is_practice() else get_round_duration()
	_scores.clear()
	team_scores = { GameConfig.TEAM_RESISTANCE: 0, GameConfig.TEAM_BIOMECH: 0 }
	_winner_name = ""
	_player_won = false
	_timer_sync_accum = 0.0
	_rejected_net_hits.clear()
	_last_reject_log_msec.clear()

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
		register_entity(get_local_entity_id(), "YOU", solo_team, 1)
	_active = true

	timer_updated.emit(time_left)
	scoreboard_updated.emit()


func is_match_active() -> bool:
	return _active


## v0.3.1 host only: Players and bots report refused combat messages. Counts are kept
## per peer and reason, and a throttled warning goes to the server console so a dedicated
## server operator can spot a cheating client.
func note_rejected_net_hit(pid: int, reason: String) -> void:
	if not _is_host():
		return
	var per_peer: Dictionary = _rejected_net_hits.get(pid, {})
	per_peer[reason] = int(per_peer.get(reason, 0)) + 1
	_rejected_net_hits[pid] = per_peer
	var now: int = Time.get_ticks_msec()
	if now - int(_last_reject_log_msec.get(pid, -100000)) >= REJECT_LOG_INTERVAL_MSEC:
		_last_reject_log_msec[pid] = now
		print("[BioMech War] Rejected hit(s) from peer %d: %s" % [pid, str(per_peer)])


## v0.3.1: total rejected client hits for `pid` this match (diagnostics / tests).
func get_rejected_net_hits(pid: int) -> int:
	var total: int = 0
	var per_peer: Dictionary = _rejected_net_hits.get(pid, {})
	for reason in per_peer:
		total += int(per_peer[reason])
	return total


func stop_match() -> void:
	_active = false


## v0.2.1: stable scoreboard id for a human operator. Peer 1 is the host (and the solo player).
## Two operators may share a callsign ("OPERATOR"), so rows are never keyed by name.
func player_entity_id(pid: int) -> String:
	return "peer:%d" % pid


## v0.2.1: stable scoreboard id for a bot, built from its deterministic node name
## ("Bot_3", "WaveBot_2_5"), which is identical on the host and every client.
func bot_entity_id(node_name: String) -> String:
	return "bot:%s" % node_name


## Scoreboard id of the operator playing on this machine.
func get_local_entity_id() -> String:
	if _is_multiplayer():
		return player_entity_id(multiplayer.get_unique_id())
	return player_entity_id(1)


## v0.2.1: adds (or updates) a scoreboard row keyed by a stable entity id. `callsign` is
## display-only; duplicate callsigns get a "#2", "#3" suffix in the row's "name" label.
## `pid` is the owning peer id for humans and 0 for bots.
func register_entity(entity_id: String, callsign: String, team_id: String = "", pid: int = 0) -> void:
	if entity_id.is_empty():
		return
	var clean_callsign: String = callsign if not callsign.is_empty() else entity_id
	if _scores.has(entity_id):
		var row: Dictionary = _scores[entity_id]
		var changed: bool = false
		if team_id != "" and String(row.get("team", "")) != team_id:
			row["team"] = team_id
			changed = true
		if String(row.get("callsign", "")) != clean_callsign:
			row["callsign"] = clean_callsign
			changed = true
		if changed:
			_refresh_display_names()
			scoreboard_updated.emit()
		return
	_scores[entity_id] = _new_score_row(entity_id, clean_callsign, team_id, pid)
	_refresh_display_names()
	scoreboard_updated.emit()


## Legacy name-based registration (arena scripts still call this after spawning).
## If an entity already registered under this callsign/label, only its team is updated,
## so a player or bot that registered by id never gets a duplicate name-keyed row.
## `team_id` is "" in Free-For-All (old callers keep working).
func register_combatant(combatant_name: String, team_id: String = "") -> void:
	if combatant_name.is_empty():
		return
	var ids: Array[String] = _find_ids_by_name(combatant_name)
	if ids.is_empty():
		register_entity("name:%s" % combatant_name, combatant_name, team_id, 0)
		return
	if team_id == "":
		return
	var changed: bool = false
	for entity_id: String in ids:
		var row: Dictionary = _scores[entity_id]
		if String(row.get("team", "")) != team_id:
			row["team"] = team_id
			changed = true
	if changed:
		scoreboard_updated.emit()


func _new_score_row(entity_id: String, callsign: String, team_id: String, pid: int) -> Dictionary:
	return {
		"id": entity_id,
		"name": callsign,      # display label (callsign, or "CALLSIGN #2" when duplicated)
		"callsign": callsign,  # raw callsign, display-only metadata
		"peer_id": pid,        # owning peer for humans, 0 for bots
		"kills": 0,
		"deaths": 0,
		"team": team_id,
	}


## Gives every row a unique display label. Rows sharing a callsign are ordered the same way
## on every peer (humans by peer id first, then bots by entity id) so "OPERATOR #2" names
## the same operator on the host and on every client.
func _refresh_display_names() -> void:
	var groups: Dictionary = {}
	for raw_id in _scores.keys():
		var row: Dictionary = _scores[raw_id]
		var cs: String = String(row.get("callsign", row.get("name", "")))
		if not groups.has(cs):
			groups[cs] = []
		(groups[cs] as Array).append(row)
	for cs in groups.keys():
		var members: Array = groups[cs]
		members.sort_custom(_sort_same_callsign)
		members[0]["name"] = cs
		# All literal callsigns are already keys, including names like "Rook #2".
		var suffix := 2
		for i in range(1, members.size()):
			while groups.has("%s #%d" % [cs, suffix]):
				suffix += 1
			members[i]["name"] = "%s #%d" % [cs, suffix]
			suffix += 1


func _sort_same_callsign(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = int(a.get("peer_id", 0))
	var pb: int = int(b.get("peer_id", 0))
	var human_a: bool = pa > 0
	var human_b: bool = pb > 0
	if human_a != human_b:
		return human_a
	if pa != pb:
		return pa < pb
	return String(a.get("id", "")) < String(b.get("id", ""))


## Entity ids whose display label (preferred) or raw callsign equals `combatant_name`.
func _find_ids_by_name(combatant_name: String) -> Array[String]:
	var by_label: Array[String] = []
	var by_callsign: Array[String] = []
	for raw_id in _scores.keys():
		var row: Dictionary = _scores[raw_id]
		if String(row.get("name", "")) == combatant_name:
			by_label.append(String(raw_id))
		elif String(row.get("callsign", "")) == combatant_name:
			by_callsign.append(String(raw_id))
	return by_label if not by_label.is_empty() else by_callsign


## Accepts an entity id OR a display name and returns the entity id ("" if unknown).
func _resolve_id(name_or_id: String) -> String:
	if name_or_id.is_empty():
		return ""
	if _scores.has(name_or_id):
		return name_or_id
	var ids: Array[String] = _find_ids_by_name(name_or_id)
	return ids[0] if not ids.is_empty() else ""


## Display label for an entity id ("" if unknown).
func get_entity_display_name(entity_id: String) -> String:
	if _scores.has(entity_id):
		return String((_scores[entity_id] as Dictionary).get("name", ""))
	return ""


func _callsign_of(entity_id: String) -> String:
	if _scores.has(entity_id):
		return String((_scores[entity_id] as Dictionary).get("callsign", ""))
	return ""


## Makes sure a row exists for an id we learned about from a host kill message.
func _ensure_row(entity_id: String, callsign: String) -> void:
	if entity_id.is_empty() or _scores.has(entity_id):
		return
	var pid: int = 0
	if entity_id.begins_with("peer:"):
		pid = entity_id.substr(5).to_int()
	register_entity(entity_id, callsign if callsign != "" else entity_id, "", pid)
	var row: Dictionary = _scores[entity_id]
	if String(row.get("team", "")) == "":
		row["team"] = get_combatant_team(entity_id)


## Team id for a scoreboard entity id or display name ("" if unknown or in Free-For-All).
## In multiplayer, a human peer that was registered without a team falls back to its lobby team.
func get_combatant_team(combatant: String) -> String:
	var entity_id: String = _resolve_id(combatant)
	var stored: String = GameConfig.TEAM_NONE
	var pid: int = 0
	if entity_id != "":
		var row: Dictionary = _scores[entity_id]
		stored = String(row.get("team", ""))
		pid = int(row.get("peer_id", 0))
	if stored != "" or not _uses_teams():
		return stored
	if entity_id == get_local_entity_id():
		return get_local_player_team()
	if pid > 0:
		var nm := get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("is_multiplayer_active") and nm.is_multiplayer_active() and nm.has_method("get_player_team"):
			return String(nm.get_player_team(pid))
	return GameConfig.TEAM_NONE


## Current kills for a team id (0 for unknown teams).
func get_team_score(team_id: String) -> int:
	if team_scores.has(team_id):
		return int(team_scores[team_id])
	return 0


## Kills needed to win a scored round.
func get_kill_limit() -> int:
	if GameConfig.is_skirmish() or GameConfig.is_short_round():
		return SHORT_TDM_KILL_LIMIT if GameConfig.is_tdm() else SKIRMISH_KILL_LIMIT
	return TDM_KILL_LIMIT if GameConfig.is_tdm() else KILL_LIMIT


## True when both combatants (ids or names) are on the same (non-empty) team. Always false
## in Free-For-All. v0.1.8: also works in Co-op (humans = Resistance, wave Biomechs = Biomech).
func is_same_team(name_a: String, name_b: String) -> bool:
	if not _uses_teams():
		return false
	var team_a: String = get_combatant_team(name_a)
	return team_a != "" and team_a == get_combatant_team(name_b)


## Legacy name-based kill report. Names are resolved to entity ids; prefer record_kill_by_id().
func record_kill(
	killer_name: String,
	victim_name: String,
	weapon_name: String = "",
	is_headshot: bool = false
) -> void:
	var killer_id: String = _resolve_id(killer_name)
	if killer_id == "" and killer_name != "":
		killer_id = "name:%s" % killer_name
	var victim_id: String = _resolve_id(victim_name)
	if victim_id == "" and victim_name != "":
		victim_id = "name:%s" % victim_name
	_record_kill_ids(killer_id, killer_name, victim_id, victim_name, weapon_name, is_headshot)


## v0.2.1: report a kill by stable entity ids. In multiplayer ONLY the host may judge kills;
## it replicates the result to every peer with an authority-only RPC. Clients calling this
## are ignored, so they cannot spoof scores.
func record_kill_by_id(
	killer_id: String,
	victim_id: String,
	weapon_name: String = "",
	is_headshot: bool = false
) -> void:
	_record_kill_ids(killer_id, _callsign_of(killer_id), victim_id, _callsign_of(victim_id), weapon_name, is_headshot)


func _record_kill_ids(
	killer_id: String,
	killer_callsign: String,
	victim_id: String,
	victim_callsign: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	if not _active:
		return
	if _is_multiplayer():
		if not _is_host():
			return
		var k_cs: String = _callsign_of(killer_id)
		var v_cs: String = _callsign_of(victim_id)
		_rpc_apply_kill.rpc(
			killer_id, k_cs if k_cs != "" else killer_callsign,
			victim_id, v_cs if v_cs != "" else victim_callsign,
			weapon_name, is_headshot
		)
	else:
		_apply_kill_record(killer_id, killer_callsign, victim_id, victim_callsign, weapon_name, is_headshot)


## Host -> everyone: the authoritative kill result. "authority" = only the host can send it.
@rpc("authority", "call_local", "reliable")
func _rpc_apply_kill(
	killer_id: String,
	killer_callsign: String,
	victim_id: String,
	victim_callsign: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	if not _active:
		return
	_apply_kill_record(killer_id, killer_callsign, victim_id, victim_callsign, weapon_name, is_headshot)


func _apply_kill_record(
	killer_id: String,
	killer_callsign: String,
	victim_id: String,
	victim_callsign: String,
	weapon_name: String,
	is_headshot: bool
) -> void:
	_ensure_row(killer_id, killer_callsign)
	_ensure_row(victim_id, victim_callsign)

	var tdm: bool = GameConfig.is_tdm()
	var killer_team: String = get_combatant_team(killer_id) if tdm else GameConfig.TEAM_NONE
	var victim_team: String = get_combatant_team(victim_id) if tdm else GameConfig.TEAM_NONE
	var is_suicide: bool = killer_id.is_empty() or killer_id == victim_id
	# A team kill (friendly fire) in TDM earns nothing: no personal kill, no team point.
	var is_team_kill: bool = tdm and killer_team != "" and killer_team == victim_team
	var scores_team_point: bool = tdm and killer_team != "" and killer_team != victim_team and not is_suicide

	if not is_suicide and not is_team_kill:
		_scores[killer_id]["kills"] = int(_scores[killer_id]["kills"]) + 1
		# In multiplayer, credit the local player's GameConfig.kills when they score a kill.
		if _is_multiplayer() and killer_id == get_local_entity_id():
			GameConfig.kills += 1
	if not victim_id.is_empty():
		_scores[victim_id]["deaths"] = int(_scores[victim_id]["deaths"]) + 1
	if scores_team_point and not GameConfig.is_signal_theft():
		team_scores[killer_team] = get_team_score(killer_team) + 1

	scoreboard_updated.emit()
	kill_recorded.emit(killer_id, victim_id, weapon_name, is_headshot)

	# Victory is only ever judged by the host (or the solo game).
	if _is_multiplayer() and not _is_host():
		return

	# WaveDirector and the training session decide their own completion.
	if GameConfig.is_coop() or GameConfig.is_practice():
		return

	if GameConfig.is_signal_theft():
		return
	# TDM victory: first team to the selected limit.
	if tdm:
		if scores_team_point and int(team_scores[killer_team]) >= get_kill_limit():
			_declare_winner(GameConfig.get_team_display_name(killer_team), "")
		return

	# Classic FFA and Skirmish share the same scoring rules.
	if not is_suicide and int(_scores[killer_id]["kills"]) >= get_kill_limit():
		_declare_winner(get_entity_display_name(killer_id), killer_id)


## Host / solo: end the match for everyone.
func _declare_winner(winner_name: String, winner_id: String) -> void:
	if not _is_multiplayer():
		_end_match(winner_name, winner_id)
	elif _is_host():
		_rpc_end_match.rpc(winner_name, winner_id)


func get_scoreboard_sorted() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for entry in _scores.values():
		rows.append(entry)
	rows.sort_custom(_sort_scoreboard_rows)
	return rows


func get_player_kills() -> int:
	var local_id: String = get_local_entity_id()
	if _scores.has(local_id):
		return int(_scores[local_id]["kills"])
	return 0


func finish_signal_round(team: String) -> void:
	if GameConfig.is_signal_theft() and _is_host():
		_declare_winner("DRAW" if team.is_empty() else GameConfig.get_team_display_name(team), "")


## Only the bridge controller publishes these snapshots, before the result RPC.
func apply_signal_state(seconds: float, points: Dictionary, stats: Dictionary) -> void:
	if not _active or not GameConfig.is_signal_theft():
		return
	time_left = seconds
	team_scores = points.duplicate()
	for id in stats:
		if _scores.has(id):
			_scores[id].hold = floori(stats[id].x + 0.001)
			_scores[id].contest = floori(stats[id].y + 0.001)
	timer_updated.emit(time_left)
	scoreboard_updated.emit()


func _process(delta: float) -> void:
	if not _active or GameConfig.is_signal_theft():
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
			var result: Array = _get_timer_result(get_local_player_name())
			_rpc_end_match.rpc(String(result[0]), String(result[1]))
		return

	# v0.1.8 Co-op (solo): count survival time upward; WaveDirector ends the match.
	if GameConfig.is_coop():
		time_left += delta
		timer_updated.emit(time_left)
		return

	if GameConfig.is_practice():
		return

	time_left = maxf(0.0, time_left - delta)
	timer_updated.emit(time_left)

	if time_left <= 0.0:
		var solo_result: Array = _get_timer_result("YOU")
		_end_match(String(solo_result[0]), String(solo_result[1]))


## Winner when the clock runs out, as [display_name, entity_id]: the leading team in TDM
## ("RESISTANCE" / "BIOMECH" / "DRAW", no id), otherwise the sole kills leader or a draw
## (or `fallback_name` if the board is empty).
func _get_timer_result(fallback_name: String) -> Array:
	if GameConfig.is_tdm():
		var res: int = get_team_score(GameConfig.TEAM_RESISTANCE)
		var bio: int = get_team_score(GameConfig.TEAM_BIOMECH)
		if res > bio:
			return [GameConfig.get_team_display_name(GameConfig.TEAM_RESISTANCE), ""]
		if bio > res:
			return [GameConfig.get_team_display_name(GameConfig.TEAM_BIOMECH), ""]
		return ["DRAW", ""]
	var sorted_board: Array[Dictionary] = get_scoreboard_sorted()
	if sorted_board.is_empty():
		return [fallback_name, get_local_entity_id()]
	# Deaths and names order the table, but only kills decide a free-for-all.
	if sorted_board.size() > 1 and sorted_board[0]["kills"] == sorted_board[1]["kills"]:
		return ["DRAW", ""]
	return [String(sorted_board[0]["name"]), String(sorted_board[0].get("id", ""))]


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_timer(new_time_left: float) -> void:
	if not _active:
		return
	time_left = maxf(0.0, new_time_left)
	timer_updated.emit(time_left)


## Host -> everyone. "authority" mode: a client can never end the match for others.
@rpc("authority", "call_local", "reliable")
func _rpc_end_match(winner_name: String, winner_id: String = "") -> void:
	_end_match(winner_name, winner_id)


func _end_match(winner_name: String, winner_id: String = "") -> void:
	if not _active:
		return
	_active = false
	_winner_name = winner_name
	if GameConfig.is_tdm():
		# TDM: we win when our team's display name ("RESISTANCE" / "BIOMECH") won. A DRAW is no win.
		var local_team: String = get_local_player_team()
		_player_won = local_team != "" and winner_name == GameConfig.get_team_display_name(local_team)
	else:
		_player_won = winner_id != "" and winner_id == get_local_entity_id()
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
## defeat and this returns false. The new total is replicated to every peer.
## v0.2.1: every death (host's own or any client's) is processed exactly once here on the
## host by player.gd; clients never call this. On a client it changes nothing.
func consume_squad_life() -> bool:
	if _is_multiplayer() and not _is_host():
		return false
	if not _active:
		return false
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
