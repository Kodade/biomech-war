extends CanvasLayer
## Read-only objective presentation plus local ping input. The camera never
## supplies a moving target ID, just a point frozen when the button goes down.
const Projector := preload("res://scripts/world_marker_projector.gd")
const PINGS := ["◆ MARK", "▲ MOVE", "■ COVER", "+ NEED AMMO"]
const AMBER := Color("#ffc759")
const CYAN := Color("#73edff")
var game: Node
var player: Node3D
var header := Label.new()
var marker := Label.new()
var prompt := Label.new()
var next_marker := Label.new()
var lamps: Array[Node3D] = []
var pings := {}
var _warning := -1
## Cycling while held leaves movement and camera controls free.
var _held := -1.0
var _target := Vector3.ZERO


func setup(controller: Node) -> void:
	# The bodycam pass lives in the player HUD at layer 1. Project once,
	# then draw every marker above that pass so the lens cannot crop it.
	layer = 2
	# Solo pauses the tree before the overlay gets its next visibility update.
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = controller
	var online := NetworkManager.is_multiplayer_active()
	player = game.get_parent().get_node_or_null("Player_%d" % multiplayer.get_unique_id() if online else "Player")
	for label in [header, prompt, marker, next_marker]:
		_style(label)
	for i in range(game.SITES.size()):
		var station := Node3D.new()
		game.add_child(station)
		station.position = game.SITES[i]
		lamps.append(station)
		# Segmented perimeter lamps delineate the scoring radius without collision.
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var segment := BoxMesh.new()
		segment.size = Vector3(0.32, 0.08, 0.10)
		segment.material = material
		for n in range(24):
			var lamp := MeshInstance3D.new()
			lamp.mesh = segment
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			station.add_child(lamp)
			lamp.rotation.y = TAU * n / 24
			lamp.position = lamp.basis.z * game.RADIUS + Vector3.UP * 0.05
		var beacon := Label3D.new()
		station.add_child(beacon)
		beacon.position.y = 2.5
		beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beacon.font_size = 76
		beacon.name = "Beacon"


func _style(label: Label) -> void:
	add_child(label)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color("#070e18"))


func refresh() -> void:
	var next: int = game.warning_site()
	if next != _warning and next >= 0:
		AudioManager.play_signal_warning()
	_warning = next
	next_marker.visible = next >= 0
	if next >= 0:
		next_marker.text = "▲ NEXT " + game.NAMES[next].left(1)
		next_marker.modulate = AMBER
	for i in range(lamps.size()):
		var station := lamps[i]
		station.visible = i == game.site or i == next
		var color := AMBER if i == next else CYAN
		station.get_child(0).mesh.material.albedo_color = color
		var beacon := station.get_node("Beacon") as Label3D
		beacon.modulate = color
		beacon.text = ("▲ NEXT " if i == next else "◆ LIVE ") + game.NAMES[i].left(1)
	var status: String = "NEUTRAL" if game.control_team.is_empty() else game.control_team.to_upper()
	header.modulate = AMBER if next >= 0 or game.overtime else CYAN
	header.text = "◆ %s   /   %s   /   %ds" % [game.NAMES[game.site], status, ceili(minf(game.rotate_in, game.remaining))]
	if next >= 0:
		header.text += "    ▲ NEXT  " + game.NAMES[next]
	if game.overtime:
		header.text = "OVERTIME   ◆ A  DECK   /   %s   /   HOLD %.1f OF 5s" % [status, game.streak]


func _input(event: InputEvent) -> void:
	if not is_instance_valid(player) or player.is_dead() or player._paused or not MatchManager.is_match_active():
		return
	if event.is_action_pressed("team_ping"):
		_held = 0.0
		var cam: Camera3D = player.camera
		var end := cam.global_position - cam.global_basis.z * 75
		var query := PhysicsRayQueryParameters3D.create(cam.global_position, end, 1, [player.get_rid()])
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
		_target = hit.get("position", player.global_position)
		if absf(_target.x) > 19 or absf(_target.z) > 38 or _target.y < -6 or _target.y > 6:
			_target = player.global_position
	elif event.is_action_released("team_ping") and _held >= 0:
		game.send_ping(_choice(), _target)
		_held = -1.0


func _choice() -> int:
	return 0 if _held < 0.35 else 1 + int((_held - 0.35) / 0.8) % 3


func mark(pid: int, kind: int, point: Vector3) -> void:
	if pings.has(pid):
		pings[pid].label.queue_free()
	var label := Label.new()
	_style(label)
	label.modulate = AMBER
	var place := "N PLAZA" if point.z > 29 else "S PLAZA"
	if absf(point.z) <= 29:
		place = "WEST" if point.x < 0 else "EAST"
		place += " SERVICE" if absf(point.x) > 9 else " CONVOY"
	var floor_name := "LOWER" if point.y < -2 else "DECK"
	label.text = "%s • %s %s" % [PINGS[kind], place, floor_name]
	pings[pid] = {"label": label, "point": point, "left": 4.0}


func _process(delta: float) -> void:
	visible = MatchManager.is_match_active() and is_instance_valid(player) and not player._paused
	if not visible or player.is_dead():
		_held = -1.0
	if get_tree().paused:
		return
	for pid in pings.keys():
		pings[pid].left -= delta
		if pings[pid].left <= 0:
			pings[pid].label.queue_free()
			pings.erase(pid)
	if not visible:
		return
	if Input.is_action_pressed("scoreboard"):
		hide()
		return
	if _held >= 0:
		_held += delta
	if _held < 0.35:
		prompt.text = "%s / %s   Tap to mark • Hold for orders" % [
			GameConfig.controls.label("team_ping"), GameConfig.controls.label("team_ping", true)]
	else:
		prompt.text = "Release for  %s" % PINGS[_choice()]
	var view := get_viewport().get_visible_rect().size
	header.reset_size()
	prompt.reset_size()
	header.position = Vector2((view.x - header.size.x) / 2, 73)
	prompt.position = Vector2((view.x - prompt.size.x) / 2, view.y - 48)
	var goal: Vector3 = game.SITES[game.site]
	var height := goal.y - player.global_position.y
	var cue := "UP" if height > 2 else ("DOWN" if height < -2 else "◆")
	marker.text = "%s %d m" % [cue, ceili(player.global_position.distance_to(goal))]
	marker.modulate = CYAN
	if absf(height) > 2:
		marker.text += " • END RAMPS"
	_place(marker, goal, view)
	if _warning >= 0:
		_place(next_marker, game.SITES[_warning], view)
		if marker.get_rect().intersects(next_marker.get_rect()):
			next_marker.position.y += 28
	for ping in pings.values():
		_place(ping.label, ping.point, view)


func _place(label: Label, point: Vector3, view: Vector2) -> void:
	var cam: Camera3D = player.camera
	var pixel := Projector.project(cam, point + Vector3.UP, view, GameConfig.bodycam_filter)
	if not pixel.is_finite() or pixel.x < 0 or pixel.x > view.x:
		var right := cam.to_local(point).x >= 0
		pixel = Vector2(view.x if right else 0.0, view.y / 2)
		if label == marker:
			label.text = label.text + "  >" if right else "<  " + label.text
	if pixel.distance_to(view / 2) < 70:
		pixel.y = view.y / 2 + (82 if label == marker else -82)
	label.reset_size()
	var margin := label.size / 2 + Vector2(16, 124)
	label.position = pixel.clamp(margin, view - margin) - label.size / 2
