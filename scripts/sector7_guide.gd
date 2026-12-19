extends CanvasLayer
## Shared path and screen cues for offline Sector 7 routes.
const Projector := preload("res://scripts/world_marker_projector.gd")

var _player: CharacterBody3D
var _grid := AStarGrid2D.new()
var _next_point := Vector3.ZERO
var _direction := ""
var _header := Label.new()
var _marker := Label.new()


## Build the ground route from Sector 7's solid boxes. Include the sloping ramps as
## obstacles here so the guide approaches the low end instead of cutting underneath.
func _build_grid() -> void:
	_grid.region = Rect2i(-28, -28, 57, 57)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for body in get_parent().get_children():
		if not body is StaticBody3D:
			continue
		for shape in body.get_children():
			if not shape is CollisionShape3D or not shape.shape is BoxShape3D:
				continue
			var size: Vector3 = shape.shape.size
			var box: AABB = shape.global_transform * AABB(-size / 2, size)
			if box.end.y <= 0.0 or box.position.y > 1.8:
				continue
			box = box.grow(0.45)
			var start := Vector2i(ceili(box.position.x), ceili(box.position.z))
			var end := Vector2i(floori(box.end.x), floori(box.end.z))
			_grid.fill_solid_region(Rect2i(start, end - start + Vector2i.ONE))


func _ground_path(pos: Vector3, goal: Vector3) -> void:
	# Replan after detours and respawns. Show the next bend, never the far side of a wall.
	var start := Vector2i(roundi(pos.x), roundi(pos.z))
	var end := Vector2i(roundi(goal.x), roundi(goal.z))
	_next_point = goal
	# A player hugging cover can round into a blocked cell. Guide them back out.
	if not _grid.is_in_boundsv(start) or _grid.is_point_solid(start):
		var nearest := INF
		for x in range(start.x - 2, start.x + 3):
			for z in range(start.y - 2, start.y + 3):
				var cell := Vector2i(x, z)
				if not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
					continue
				var distance := pos.distance_squared_to(Vector3(x, 0, z))
				if distance < nearest:
					nearest = distance
					_next_point = Vector3(x, 0, z)
		return
	var path := _grid.get_id_path(start, end)
	for i in range(1, path.size() - 1):
		if path[i + 1] - path[i] != path[i] - path[i - 1]:
			_next_point = Vector3(path[i].x, 0, path[i].y)
			break


func _build_labels() -> void:
	for label in [_header, _marker]:
		add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", ProfileManager.comfort.text_size(17))
		label.add_theme_constant_override("outline_size", 6)
		label.add_theme_color_override("font_outline_color", Color("#0A0F1A"))


func _show_marker() -> void:
	var cam: Camera3D = _player.camera
	var view := get_viewport().get_visible_rect().size
	var point := _next_point + Vector3.UP * 0.8
	var pixel := Projector.project(cam, point, view, GameConfig.bodycam_filter)
	var distance := _player.global_position.distance_to(_next_point)
	var elevation := _next_point.y - _player.global_position.y
	var cue := "UP" if elevation > 1.8 else ("DOWN" if elevation < -1.8 else "◆")
	var caption := "%s  %d m" % [cue, ceili(distance)]
	if not pixel.is_finite() or pixel.x < 60 or pixel.x > view.x - 60:
		var right := cam.to_local(point).x >= 0
		pixel = Vector2(view.x - 80 if right else 80, view.y * 0.5)
		caption = "TURN  >" if right else "<  TURN"
	elif pixel.distance_to(view / 2) < 60:
		pixel.y = view.y / 2 + 65
	_marker.text = caption
	_marker.reset_size()
	var edge := maxf(60, _marker.size.x / 2 + 8)
	_marker.position = pixel.clamp(Vector2(edge, 120), view - Vector2(edge, 135)) - _marker.size / 2
	_marker.show()
