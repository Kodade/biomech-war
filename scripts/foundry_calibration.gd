extends SubViewport
## Measure presented frame intervals, including CPU and GPU stalls. Run at
## backing resolution, independent of the small preview rectangle in the UI.

signal stage_changed(description: String)
signal finished(results: Array)

const WARMUP := 30
const SAMPLES := 90
const TARGET_MS := 20.0
const VIEWS := [Vector3(-25, 1.65, 7), Vector3(0, 5.65, 8)]
const NAMES := ["Floor", "Bridge"]

var _arena: Node3D
var _camera := Camera3D.new()
var _stage := 0
var _frames := 0
var _last_usec := 0
var _times: Array[float] = []
var _results := []
var _window: Window
var _was_disabled: bool


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	own_world_3d = true
	render_target_update_mode = UPDATE_ALWAYS
	_window = get_window()
	size = Vector2i((_window.get_visible_rect().size * _window.get_final_transform().get_scale()).round())
	GameConfig.graphics.apply(self)
	# Avoid measuring the paused arena twice. Restore it even on scene exit.
	_was_disabled = _window.disable_3d
	_window.disable_3d = true
	_arena = load("res://scripts/foundry_09.gd").new()
	_arena.benchmark_only = true
	add_child(_arena)
	add_child(_camera)
	_begin_stage()
	RenderingServer.frame_post_draw.connect(_sample)


func _exit_tree() -> void:
	_window.disable_3d = _was_disabled


func _begin_stage() -> void:
	var view := _stage / 2
	var shadows := _stage % 2 == 0
	_camera.position = VIEWS[view]
	_camera.look_at(Vector3(-21, 1.7, 0))
	_arena.set_bath_shadows(shadows)
	_frames = 0
	_times.clear()
	stage_changed.emit("%d/4  %s · shadows %s" % [_stage + 1, NAMES[view], "on" if shadows else "off"])


func _sample() -> void:
	var now := Time.get_ticks_usec()
	_frames += 1
	if _frames > WARMUP:
		_times.append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _times.size() < SAMPLES:
		return
	_times.sort()
	var p95 := _times[ceili(SAMPLES * 0.95) - 1]
	var fps: float = 1000.0 * SAMPLES / _times.reduce(func(a, b): return a + b)
	print("Foundry %s shadows=%s %s scale=%d%% MSAA index=%d n=%d FPS=%.1f p95=%.2f ms" % [
		NAMES[_stage / 2], _stage % 2 == 0, size, GameConfig.graphics.scale_percent,
		msaa_3d, SAMPLES, fps, p95])
	_results.append(p95)
	_stage += 1
	if _stage < 4:
		_begin_stage()
	else:
		RenderingServer.frame_post_draw.disconnect(_sample)
		finished.emit(_results)


## Prefer keeping detail. Only remove bath shadows for a measurable improvement
## in the worse view. If still slow, suggest a smaller render budget.
static func recommend(p95: Array, scale: int, msaa: int, shadows: bool) -> Dictionary:
	var on := maxf(p95[0], p95[2])
	var off := maxf(p95[1], p95[3])
	if shadows and on > TARGET_MS and off < on * 0.95:
		shadows = false
	if (on if shadows else off) > TARGET_MS:
		scale = maxi(40, scale - 15)
		msaa = maxi(0, msaa - 1)
	return {"scale": scale, "msaa": msaa, "shadows": shadows}
