extends SceneTree
## Exercise real imported resources even though headless play skips rendering and sound.

const PBRMaterials := preload("res://scripts/pbr_materials.gd")
const AudioScript := preload("res://scripts/audio_manager.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	_check_projection()
	_check_scans()
	_check_audio()
	print("Asset, audio and projection failures: ", failures)
	quit(1 if failures else 0)


func _check_projection() -> void:
	var hud := load("res://scripts/hud.gd")
	var view := Vector2(1920, 1080)
	var center := view * 0.5
	_check(hud._bodycam_marker_position(center, view) == center, "Center moved")
	# Start at known display pixels and sample the scene exactly as the shader does.
	for pixel: Vector2 in [Vector2(0, 540), Vector2(1910, 260), Vector2(380, 1079), Vector2.ZERO]:
		var p := pixel / view * 2.0 - Vector2.ONE
		var sample_uv := Vector2.ONE * 0.5 + p * (0.465 + 0.017 * p.dot(p))
		var result: Vector2 = hud._bodycam_marker_position(sample_uv * view, view)
		_check(result.distance_to(pixel) < 0.001, "Bodycam projection at %s" % pixel)


func _check_scans() -> void:
	var sets := {"floor": "worn_asphalt", "concrete": "cracked_concrete",
			"rust": "rusty_corrugated_iron", "grate": "metal_grate_rusty"}
	var channels := {"color": "diff", "normal": "nor_gl", "grime": "rough"}
	for kind in sets:
		var maps := PBRMaterials._load_maps(kind)
		_check(maps.get("scan", false), "Procedural fallback for " + kind)
		for channel in channels:
			var path := "res://assets/textures/%s_%s_1k.jpg" % [sets[kind], channels[channel]]
			var texture: Texture2D = maps.get(channel)
			_check(texture != null and texture.resource_path == path
					and texture.get_size() == Vector2(1024, 1024), path)


func _check_audio() -> void:
	var buses := ["Master", "SFX", "World", "Weapons", "Foley", "Impacts", "Feedback", "Ambience", "UI"]
	AudioServer.set_bus_layout(load("res://default_bus_layout.tres"))
	_check(AudioServer.bus_count == buses.size(), "Expected nine buses")
	for index in buses.size():
		_check(AudioServer.get_bus_index(buses[index]) == index, "Bus " + buses[index])

	# Separate instances keep the idempotent clip cache from masking a missing fallback.
	var pack := AudioScript.new()
	var synth := AudioScript.new()
	synth.use_studio_pack = false
	pack.ensure_clips_built()
	synth.ensure_clips_built()
	_check(AudioScript.CLIP_BUS.size() >= 30, "Expected at least 30 sound families")
	var ogg_count := 0
	for family in AudioScript.CLIP_BUS:
		_check(pack.get_clip_variant_count(family) > 0, "Missing pack family " + family)
		for stream in pack._clips.get(family, []):
			if stream is AudioStreamOggVorbis:
				ogg_count += 1
				_check(stream.get_length() > 0, "Invalid OGG " + family)
			else:
				_check(stream is AudioStreamWAV and stream.get_length() > 0, "Invalid fallback clip " + family)
		_check(synth.get_clip_variant_count(family) > 0, "Missing synth family " + family)
		for stream in synth._clips.get(family, []):
			_check(stream is AudioStreamWAV and stream.get_length() > 0, "Invalid synth " + family)
	_check(ogg_count == 87, "Expected 87 OGG variants, got %d" % ogg_count)
	pack.free()
	synth.free()

	var beds := {}
	for arena in AudioScript.ARENA_ACOUSTICS:
		var path := AudioScript.AMBIENCE_PATH % AudioScript.ARENA_ACOUSTICS[arena].get("bed", arena)
		beds[path] = true
		var bed := load(path)
		_check(bed is AudioStreamOggVorbis and bed.get_length() > 0, path)
	_check(beds.size() == 4, "Expected four distinct arena beds")
