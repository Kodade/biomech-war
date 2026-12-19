extends SceneTree
## Check the real imported loops and mixer transitions without requiring speakers.
const Soundscape := preload("res://scripts/arena_soundscape.gd")
const Registry := preload("res://scripts/map_registry.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	var manager = root.get_node("AudioManager")
	manager.set_arena_acoustics("bio_vault")
	_check(
		(
			not manager._clips_built
			and manager._ambience_player.stream == null
			and manager._soundscape._sources.is_empty()
		),
		"Headless startup must stay silent"
	)
	manager.ensure_clips_built()
	for family in ["strap", "settle", "select", "engage"]:
		_check(manager.get_clip_variant_count(family) == (3 if family == "strap" else 1), family)
		_check(
			manager.get_clip_bus(family) == (&"Foley" if family in ["strap", "settle"] else &"UI"), family + " bus"
		)
		for clip in manager._clips.get(family, []):
			_check(clip is AudioStreamOggVorbis and not clip.loop and clip.get_length() > 0, family + " one-shot")
	manager.play_footstep(false, "rubble", true)
	_check(not manager._last_variant.has("strap"), "No harness sound while crouching")
	manager.play_footstep(true, "metal")
	manager.play_landing("metal", 9.0)
	manager.play_menu_cue()
	manager.play_menu_cue(true)
	for family in ["strap", "settle", "select", "engage"]:
		_check(manager._last_variant.has(family), "Missing cue " + family)
	_check_transitions()
	# Let the last one-shots finish before tearing down the dummy mixer.
	await create_timer(0.8).timeout
	print("Soundscape failures: ", failures)
	quit(1 if failures else 0)


func _check_transitions() -> void:
	var mix := Soundscape.new()
	var listener := Camera3D.new()
	var bed := AudioStreamPlayer.new()
	var reverb := AudioEffectReverb.new()
	root.add_child(listener)
	listener.current = true
	root.add_child(mix)
	root.add_child(bed)
	bed.bus = &"Ambience"
	var loops := {}
	for entry in Registry.MAPS:
		var id: String = entry.id
		mix.start(id, bed, reverb, 0.03)
		mix._process(2.0)
		_check(mix._sources.size() == Soundscape.SOURCES[id].size(), id + " source count")
		for voice in mix._sources:
			var stream := voice.stream as AudioStreamOggVorbis
			_check(stream != null and stream.loop and stream.get_length() >= 9.9, id + " loop")
			_check(voice.bus == bed.bus and voice.max_distance > 0, id + " routing")
			loops[stream.resource_path] = true
		mix.fade_out()  # Start the next map during a fade.
		mix.start("switchyard_12", bed, reverb, 0.06)
		mix._process(2.0)
		_check(mix._sources.size() == 2, "Only rail yard emitters after " + id)
		var car := mix._sources.front() as AudioStreamPlayer3D
		var trench := mix._sources.back() as AudioStreamPlayer3D
		_check(car.stream.resource_path.ends_with("/conveyor.ogg") and car.position == Vector3(-7, 2, 0), "Mail car")
		_check(trench.stream.resource_path.ends_with("/transformer.ogg") and trench.position == Vector3(10.5, -0.6, 0), "Trench")
		_check(Soundscape.enclosure("switchyard_12", car.position) == 1.0 and Soundscape.enclosure("switchyard_12", trench.position) == 1.0, "Covered routes")
		_check(Soundscape.enclosure("switchyard_12", Vector3.ZERO) == 0.0, "Open Dispatch")
	_check(loops.size() == 9, "Expected nine distinct positional loops")
	listener.position = Vector3(10, 1.6, -5)
	mix.start("deadlock_bridge", bed, reverb, 0.03)
	mix._process(3.0)
	var open_db := bed.volume_db
	var river := mix._sources.back() as AudioStreamPlayer3D
	var river_db := river.volume_db
	listener.position.y = -3.35
	mix._process(0.03)
	_check(bed.volume_db < open_db and bed.volume_db > open_db - 1.0, "Smooth deck transition")
	mix._process(3.0)
	_check(reverb.wet > 0.15 and river.volume_db > river_db + 14.0, "River audible under deck")
	mix.fade_out()
	mix._process(1.0)
	_check(mix._sources.is_empty() and not mix.is_processing() and bed.stream == null, "Fade cleanup")
	_check(
		(
			Soundscape.enclosure("sector7_ruins", Vector3.ZERO)
			> Soundscape.enclosure("sector7_ruins", Vector3.UP * 6)
		),
		"Overpass"
	)
	_check(
		Soundscape.enclosure("bio_vault", Vector3.RIGHT * 22) > Soundscape.enclosure("bio_vault", Vector3.ZERO),
		"Service corridor"
	)
	_check(
		Soundscape.enclosure("foundry_09", Vector3.ZERO) > Soundscape.enclosure("foundry_09", Vector3.UP * 6),
		"Catwalk"
	)
