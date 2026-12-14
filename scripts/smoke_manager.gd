extends Node
## A stable child of the audio autoload so every peer has the same RPC path.
signal presented(origin: Vector3)

const ProjectileSmokeScript := preload("res://scripts/projectile_smoke.gd")
## Host-authoritative smoke volume validation limits.
const SMOKE_MIN_RADIUS: float = 2.0
const SMOKE_MAX_RADIUS: float = 12.0
const SMOKE_MIN_DURATION: float = 2.0
const SMOKE_MAX_DURATION: float = 25.0

var _active_smoke_volumes: Array[Dictionary] = []


func spawn_smoke_volume(origin: Vector3, radius := 5.5, duration := 10.0) -> void:
	if not multiplayer.is_server() or not origin.is_finite() or not is_finite(radius) or not is_finite(duration):
		return
	radius = clampf(radius, SMOKE_MIN_RADIUS, SMOKE_MAX_RADIUS)
	duration = clampf(duration, SMOKE_MIN_DURATION, SMOKE_MAX_DURATION)
	var expiry := Time.get_ticks_msec() + roundi(duration * 1000.0)
	_record_smoke_volume(origin, radius, duration, expiry)
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_rpc_spawn_smoke_volume(origin, radius, duration, expiry)
	else:
		_rpc_spawn_smoke_volume.rpc(origin, radius, duration, expiry)


func get_active_smoke_volumes() -> Array[Dictionary]:
	_prune_expired_smoke_volumes()
	return _active_smoke_volumes.duplicate(true)


func _record_smoke_volume(origin: Vector3, radius: float, duration: float, expiry_msec: int) -> void:
	_prune_expired_smoke_volumes()
	_active_smoke_volumes.append({
		"origin": origin,
		"radius": radius,
		"duration": duration,
		"expiry_msec": expiry_msec,
	})


func _prune_expired_smoke_volumes() -> void:
	var now: int = Time.get_ticks_msec()
	var kept: Array[Dictionary] = []
	for vol: Dictionary in _active_smoke_volumes:
		if int(vol.get("expiry_msec", 0)) > now:
			kept.append(vol)
	_active_smoke_volumes = kept


@rpc("authority", "call_local", "reliable")
func _rpc_spawn_smoke_volume(origin: Vector3, radius: float, duration: float, server_expiry_msec: int) -> void:
	presented.emit(origin)
	var scene := get_tree().current_scene
	if is_instance_valid(scene):
		ProjectileSmokeScript.spawn_smoke_volume(scene, origin, radius, duration, server_expiry_msec)
