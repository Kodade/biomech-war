extends Node3D
## The host samples living bodies on the actual bridge. Clients only display snapshots.
const Display := preload("res://scripts/signal_theft/display.gd")
const Routes := preload("res://scripts/signal_theft/routes.gd")
const SITES := [Vector3(-6.55, 0, 0), Vector3(-12, -5, 0), Vector3(12, -5, 0), Vector3(6.55, 0, 0)]
const NAMES := ["A  OUTER DECK", "B  WEST LOWER", "C  EAST LOWER", "D  EAST ROAD"]
const RADIUS := 1.72
const CONTEST := "contested"
const EPS := 0.00001

var site := 0
var remaining := 300.0
var rotate_in := 45.0
var overtime := false
var control_team := ""
var streak := 0.0
var points := {"resistance": 0, "biomech": 0}
## Stable scoreboard id -> Vector2(uncontested seconds, contested seconds).
var stats := {}
var routes := Routes.new()
var display := Display.new()
var _fighters: Array[Node3D] = []
var _last_ping := {}
var _sync := 0.0


func _ready() -> void:
	for body in get_parent().get_children():
		if body.has_method("get_entity_id") and body.has_method("is_dead"):
			_fighters.append(body)
			if body.name.begins_with("Bot_"):
				routes.assign(body)
				body.objective = self
	add_child(display)
	display.setup(self)
	_refresh()


func warning_site() -> int:
	if not overtime and rotate_in <= 10.0 + EPS and remaining > rotate_in + EPS:
		return (site + 1) % SITES.size()
	return -1


func occupants() -> Dictionary:
	var inside := {}
	for body in _fighters:
		if not is_instance_valid(body) or body.is_queued_for_deletion() or body.is_dead():
			continue
		var offset: Vector3 = body.global_position - SITES[site]
		if absf(offset.y) <= 1.5 and Vector2(offset.x, offset.z).length() <= RADIUS:
			inside[body.get_entity_id()] = body.team_id
	return inside


func _physics_process(delta: float) -> void:
	if not MatchManager.is_match_active() or not NetworkManager.is_host():
		return
	var inside := occupants()
	var team := ""
	for side in inside.values():
		if team != "" and team != side:
			team = CONTEST
			break
		team = side
	var changed := team != control_team
	if changed:
		control_team = team
		streak = 0.0

	# Clip to the current site's final frame. No outgoing occupant earns time at the next.
	var step := minf(delta, remaining)
	if not overtime:
		step = minf(step, rotate_in)
		rotate_in -= step
	remaining -= step
	_sync += step
	if control_team != "":
		for id in inside:
			var times: Vector2 = stats.get(id, Vector2.ZERO)
			stats[id] = times + (Vector2.DOWN if control_team == CONTEST else Vector2.RIGHT) * step
		if control_team != CONTEST:
			streak += step
			if overtime and streak + EPS >= 5.0:
				_finish(control_team)
				return
			if not overtime and streak + EPS >= 1.0:
				var ticks := floori(streak + EPS)
				streak -= ticks
				points[control_team] = mini(90, points[control_team] + ticks)
				changed = true
				if points[control_team] >= 90:
					_finish(control_team)
					return

	if remaining <= EPS:
		if overtime or points.resistance != points.biomech:
			_finish("" if overtime else ("resistance" if points.resistance > points.biomech else "biomech"))
			return
		overtime = true
		remaining = 30.0
		_rotate(0)
		changed = true
	elif rotate_in <= EPS and not overtime:
		_rotate((site + 1) % SITES.size())
		changed = true
	if changed or _sync >= 0.25 or (rotate_in <= 10.0 + EPS and rotate_in + step > 10.0 + EPS):
		_publish()


func _rotate(index: int) -> void:
	site = index
	rotate_in = 45.0
	control_team = ""
	streak = 0.0
	routes.reset()


func _finish(team: String) -> void:
	_publish()
	MatchManager.finish_signal_round(team)


func _publish() -> void:
	_sync = 0.0
	_refresh()
	if NetworkManager.is_multiplayer_active():
		_snapshot.rpc(site, remaining, rotate_in, overtime, control_team, streak, points, stats)


@rpc("authority", "call_remote", "reliable")
func _snapshot(index: int, clock: float, countdown: float, extra: bool, side: String, held: float, scores: Dictionary, totals: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	site = index
	remaining = clock
	rotate_in = countdown
	overtime = extra
	control_team = side
	streak = held
	points = scores
	stats = totals
	_refresh()


func _refresh() -> void:
	MatchManager.apply_signal_state(remaining, points, stats)
	display.refresh()


func send_ping(kind: int, point: Vector3) -> void:
	if NetworkManager.is_host():
		_relay(1, kind, point)
	else:
		_request_ping.rpc_id(1, kind, point)


@rpc("any_peer", "call_remote", "reliable")
func _request_ping(kind: int, point: Vector3) -> void:
	if multiplayer.is_server():
		_relay(multiplayer.get_remote_sender_id(), kind, point)


func _relay(pid: int, kind: int, point: Vector3) -> void:
	if not NetworkManager.is_host() or not MatchManager.is_match_active():
		return
	if kind < 0 or kind >= Display.PINGS.size() or not point.is_finite():
		return
	if absf(point.x) > 19 or absf(point.z) > 38 or point.y < -6 or point.y > 6:
		return
	var online := NetworkManager.is_multiplayer_active()
	var sender := get_parent().get_node_or_null("Player_%d" % pid if online else "Player")
	var now := Time.get_ticks_msec()
	if not sender or sender.is_dead() or now < _last_ping.get(pid, 0):
		return
	if online and not NetworkManager.players.has(pid):
		return
	_last_ping[pid] = now + 300
	if sender.team_id == MatchManager.get_local_player_team():
		display.mark(pid, kind, point)
	if online:
		for peer in NetworkManager.players:
			if peer != 1 and NetworkManager.get_player_team(peer) == sender.team_id:
				_receive_ping.rpc_id(peer, pid, kind, point)


@rpc("authority", "call_remote", "reliable")
func _receive_ping(pid: int, kind: int, point: Vector3) -> void:
	if multiplayer.get_remote_sender_id() == 1 and MatchManager.is_match_active():
		display.mark(pid, kind, point)
