extends RefCounted
## Collision-free lanes on Deadlock. Cross the highway behind the plaza barriers,
## never directly through the convoy or across a gap between floors.
var roles := {}
var _paths := {}
var _counts := {}


func assign(bot: Node3D) -> void:
	var rank: int = _counts.get(bot.team_id, 0)
	_counts[bot.team_id] = rank + 1
	roles[bot.name] = rank


func reset() -> void:
	_paths.clear()


func respawn(bot: Node3D) -> void:
	_paths.erase(bot.name)


func direction(bot: Node3D, goal: Vector3) -> Vector3:
	var pos := bot.global_position
	var rank: int = roles[bot.name]
	var end := 1.0 if bot.team_id == "resistance" else -1.0
	# Screen from the team's approach. Leave the centre lane for retakes.
	if rank > 0:
		goal.z = end * (2.0 + rank * 2.5)
		goal.x += signf(goal.x) * (1.0 if rank % 2 else -1.0)
	if not _paths.has(bot.name):
		_paths[bot.name] = _route(pos, goal, end)
	var path: Array = _paths[bot.name]
	while not path.is_empty():
		var offset: Vector3 = path.front() - pos
		offset.y = 0
		if offset.length() > 0.32:
			return offset.normalized()
		path.pop_front()
	var correction := goal - pos
	correction.y = 0
	return correction.normalized() if correction.length() > 0.6 else Vector3.ZERO


func _route(pos: Vector3, goal: Vector3, end: float) -> Array:
	var path := []
	var from_lower := absf(pos.x) > 9.0
	var to_lower := goal.y < -2
	var start_side := signf(pos.x)
	var side := signf(goal.x)
	if from_lower != to_lower or start_side != side:
		if absf(pos.z) > 8:
			end = signf(pos.z)
		if absf(pos.z) < 32:
			if from_lower:
				path.append(Vector3(12.5 * start_side, 0, 34 * end))
			else:
				path.append(Vector3(6.55 * start_side, 0, 27 * end))
				path.append(Vector3(8.1 * start_side, 0, 29 * end))
				path.append(Vector3(8.1 * start_side, 0, 34 * end))
		if to_lower:
			path.append(Vector3(12.5 * side, 0, 34 * end))
			path.append(Vector3(12.5 * side, -5, 17 * end))
		else:
			path.append(Vector3(8.1 * side, 0, 34 * end))
			path.append(Vector3(8.1 * side, 0, 29 * end))
			path.append(Vector3(6.55 * side, 0, 27 * end))
	path.append(goal)
	return path
