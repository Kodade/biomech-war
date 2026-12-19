extends Node
## Add local sources to the stereo bed. The 3D mixer handles distance and turns.
## Each entry is a mono loop, its world position, audible radius and trim in dB.
## Keep these in map coordinates, independent of decorative quality settings.
const SOURCES := {
	"switchyard_12":
	[
		["conveyor", Vector3(-7, 2, 0), 8, -7],
		["transformer", Vector3(10.5, -0.6, 0), 9, -7],
	],
	"bio_vault":
	[
		["server", Vector3(-4.5, 1.6, 16), 12, -6],
		["server", Vector3(12, 1.6, 18.5), 12, -7],
		["coolant", Vector3(-5, 1.4, -16), 14, -4],
		["coolant", Vector3(12, 1.4, -19), 12, -8],
		["pump", Vector3(-23, 1.4, 0), 13, -6],
		["transformer", Vector3(23, 1.4, 0), 13, -7],
		["pump", Vector3(0, 3.5, 0), 9, -8],
	],
	"foundry_09":
	[
		["pour", Vector3(-21, 1.1, 0), 18, -4],
		["pour", Vector3(21, 1.1, 0), 18, -4],
		["conveyor", Vector3(-10, 1, 0), 12, -6],
		["conveyor", Vector3(10, 1, 0), 12, -6],
		["pump", Vector3(-16, 2, 21), 16, -6],
		["pump", Vector3(16, 2, -21), 16, -6],
	],
	"sector7_ruins":
	[
		["embers", Vector3(-23.5, 1, -23.5), 16, -4],
		["embers", Vector3(23.5, 1, 22.5), 16, -4],
		["embers", Vector3(-25, 1, 13.5), 14, -5],
		["embers", Vector3(20.5, 1, -23.5), 16, -5],
		["transformer", Vector3(3.58, 2.97, 0.5), 10, -7],
		["suspension", Vector3(-8, 3.6, 3.5), 15, -7],
	],
	"deadlock_bridge":
	[
		["suspension", Vector3(9, 4, 31), 19, -5],
		["suspension", Vector3(-9, 4, -31), 19, -5],
		["embers", Vector3(-3.5, 2, 0), 15, -4],
		["embers", Vector3(3.5, 2, 0), 15, -5],
		["tide", Vector3(-12, -7, 5), 23, -5],
		["tide", Vector3(12, -7, -5), 23, -5],
	],
}
const DETAIL_PATH := "res://assets/audio/detail/%s.ogg"
const SILENCE := -60.0
const FADE_IN_SEC := 1.5
const FADE_OUT_SEC := 0.9


class Emitter:
	extends AudioStreamPlayer3D
	var trim_db: float


var _sources: Array[Emitter] = []
var _arena := ""
var _bed: AudioStreamPlayer
var _reverb: AudioEffectReverb
var _wet := 0.0
var _extra_wet := 0.0
var _shelter := 0.0
var _fade_db := SILENCE
var _leaving := false


## Use broad, feathered boundaries so stairs and doorways never flip the mix.
## Positions here are listener (eye) height, not floor height.
static func enclosure(arena: String, eye: Vector3) -> float:
	match arena:
		"switchyard_12":
			# The car and covered trench are centered between the two starts.
			var car := 1.0 - smoothstep(1.5, 2.2, absf(eye.x + 7.0))
			car *= 1.0 - smoothstep(5.0, 7.0, absf(eye.z))
			car *= 1.0 - smoothstep(3.0, 3.6, eye.y)
			var trench := 1.0 - smoothstep(2.0, 2.7, absf(eye.x - 10.5))
			trench *= 1.0 - smoothstep(7.0, 10.0, absf(eye.z))
			trench *= 1.0 - smoothstep(0.0, 1.2, eye.y)
			return maxf(car, trench)
		"sector7_ruins":
			var roof := 1.0 - smoothstep(2.6, 4.2, eye.y)
			var span := 1.0 - smoothstep(14.0, 18.0, absf(eye.x))
			return roof * span * (1.0 - smoothstep(2.0, 5.5, absf(eye.z)))
		"deadlock_bridge":
			return 1.0 - smoothstep(-3.0, 0.8, eye.y)
		"bio_vault":
			# Narrow service passages beyond the lab walls.
			return smoothstep(16.5, 20.0, absf(eye.x))
		"foundry_09":
			return 1.0 - smoothstep(2.0, 5.0, eye.y)
	return 0.0


func start(arena: String, bed: AudioStreamPlayer, reverb: AudioEffectReverb, wet: float) -> void:
	clear()
	_arena = arena
	_bed = bed
	_reverb = reverb
	_wet = wet
	_extra_wet = 0.13 if arena in ["sector7_ruins", "deadlock_bridge"] else 0.05
	_shelter = 0.0
	_fade_db = SILENCE
	_leaving = false
	for point: Array in SOURCES[arena]:
		var path := DETAIL_PATH % point[0]
		if not ResourceLoader.exists(path):
			continue  # The underlying bed can still play without a spot loop.
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		var voice := Emitter.new()
		voice.stream = stream
		voice.bus = bed.bus
		voice.position = point[1]
		# A linear falloff has no near-field spike when passing right by a vent.
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		voice.max_distance = point[2]
		voice.volume_db = SILENCE
		voice.trim_db = point[3]
		add_child(voice)
		_sources.append(voice)
		# Different starting phases keep repeated sources from comb filtering.
		voice.play(fmod(_sources.size() * 3.71, voice.stream.get_length()))
	set_process(true)


func fade_out() -> void:
	_leaving = true


func clear() -> void:
	set_process(false)
	for voice in _sources:
		voice.stop()
		voice.queue_free()
	_sources.clear()
	_bed = null
	_reverb = null


func _process(delta: float) -> void:
	if _bed == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null and not _leaving:
		var target := enclosure(_arena, camera.global_position)
		_shelter = lerpf(_shelter, target, 1.0 - exp(-delta * 6.0))
	if _reverb != null:
		_reverb.wet = lerpf(_reverb.wet, _wet + _extra_wet * _shelter, 1.0 - exp(-delta * 3.5))
	var duration := FADE_OUT_SEC if _leaving else FADE_IN_SEC
	_fade_db = move_toward(_fade_db, SILENCE if _leaving else 0.0, delta * -SILENCE / duration)
	if _leaving and _fade_db <= SILENCE:
		_bed.stop()
		_bed.stream = null
		clear()
		return
	_bed.volume_db = _fade_db - 10.0 - 4.0 * _shelter
	for voice in _sources:
		var trim := voice.trim_db
		if _arena == "deadlock_bridge":
			# The road deck screens the river above, and the wrecks below.
			trim -= 15.0 * ((1.0 - _shelter) if voice.position.y < 0.0 else _shelter)
		elif _arena == "sector7_ruins" and voice.position.y < 2.0:
			trim -= 8.0 * _shelter
		voice.volume_db = _fade_db + trim
