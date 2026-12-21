extends SceneTree
## Logical clocks run headlessly. Pass -- --capture-impacts in a window for
## fixed-frame Bio-Vault evidence with the real player, mix and grenade.
const Fx := preload("res://scripts/fx_manager.gd")
const Grenade := preload("res://scripts/projectile_grenade.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	run.call_deferred()


func contact(kind: String, point := Vector3.ZERO, normal := Vector3.UP) -> Dictionary:
	return {"category": kind, "position": point, "normal": normal}


func run() -> void:
	create_timer(15).timeout.connect(func(): quit(1))
	var audio := root.get_node("AudioManager")
	audio.ensure_clips_built()
	assert(audio.get_clip_bus("case_tick") == &"Foley")
	assert(audio._clips.case_tick[0].get_length() > .1)
	assert(check_spread())
	if OS.get_cmdline_user_args().has("--capture-impacts"):
		assert(await capture(audio))
	else:
		for round_index in 3:
			assert(await exercise(audio))
		# Headless tests explicitly enable audio. Drain the dummy mixer's
		# last block just as the desktop autoload does at shutdown.
		for voice in audio._pool_3d:
			voice.stop()
			voice.stream = null
		OS.delay_msec(100)
	print("PASS realism impacts")
	quit(0)


# Compare against no effects at all. A test with only preallocated slots
# misses draws inside particle constructors, which also differ by backend.
func check_spread() -> bool:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var gun = load("res://scripts/weapon_manager.gd").new()
	gun.camera = Camera3D.new()
	arena.add_child(gun.camera)
	seed(59)
	var expected: Vector3 = gun._spread_direction(Vector3.FORWARD, 3.0)
	var next_draw := randi()
	for frag_first in [false, true]:
		var pool := Fx._get_impact_pool(arena)
		seed(59)
		assert(pool.get_child_count() == 0)
		if frag_first:
			Fx.spawn_explosion_fx(arena, Vector3.UP * 4, 5.5)
			pool._process(.04)
			assert(gun._spread_direction(Vector3.FORWARD, 3.0) == expected)
			assert(randi() == next_draw)
			seed(59)
		# First hit, lazy allocation and wraparound on both rings.
		for i in Fx.IMPACT_EMITTERS_PER_KIND + 2:
			for kind in ["metal", "concrete", "armor", "rubble", "flesh"]:
				for dt in [.01, .04, .3]:
					Fx.spawn_impact_batch(arena, [contact(kind)])
					pool._process(dt)
					assert(gun._spread_direction(Vector3.FORWARD, 3.0) == expected)
					assert(randi() == next_draw)
					seed(59)
		Fx.spawn_explosion_fx(arena, Vector3.UP * 4, 5.5)
		pool._process(.04)
		assert(gun._spread_direction(Vector3.FORWARD, 3.0) == expected)
		assert(randi() == next_draw)
		pool.free()
	gun.free()
	arena.free()
	print("PASS cold, frag-first and reused impact spread ", expected)
	return true


func exercise(audio: Node) -> bool:
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	arena.add_child(Camera3D.new())
	var floor_body := StaticBody3D.new()
	floor_body.set_meta("audio_surface", "gravel")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	floor_body.add_child(shape)
	floor_body.position.y = -.5
	arena.add_child(floor_body)
	await physics_frame
	await physics_frame
	var pool := Fx._get_impact_pool(arena)
	assert(pool.get_child_count() == 0)
	audio._present_impacts([contact("concrete", Vector3.ZERO, Vector3.LEFT)])
	assert(pool._metal_emitters.is_empty() and pool._dust_emitters.size() == 1)
	var chip := pool._dust_emitters[0]
	assert(pool._lights[0].visible and is_equal_approx(pool._lights[0].light_energy, 1.6))
	assert(chip.global_basis.y.is_equal_approx(Vector3.LEFT))
	assert(audio._last_variant.has("impact_concrete"))
	seed(59)
	var control := randi()
	seed(59)
	var shots := Fx.ShotPool.new()
	arena.add_child(shots)
	shots.rng.seed = 59
	shots.emit_shot("ar15", Vector3.ZERO, Vector3.UP * 1.45, Basis.IDENTITY, 0)
	var shot := shots.slots[0]
	var voice: int = audio._next_3d
	var tick := -1
	for frame in range(1, 85):
		shots._process(DT)
		if voice != audio._next_3d:
			assert(tick == -1 and is_equal_approx(shot.casing.position.y, shot.ground))
			assert(audio._pool_3d[voice].stream == audio._clips.case_tick[0])
			tick = frame
			voice = audio._next_3d
	assert(randi() == control)
	assert(not shot.casing.visible and not shot.smoke.visible)
	if not pool.enhanced:
		assert(tick == -1 and pool.trails.is_empty() and chip.emitting)
	else:
		assert(tick in range(35, 45))
		var trail := pool.trails[chip]
		assert(not chip.emitting and not trail.wisps[0].visible)
		for frame in range(1, 80):
			pool._process(DT)
			if frame == 2:
				assert(chip.emitting and not trail.wisps[0].visible)
				assert(chip.multimesh.visible_instance_count > 0)
				chip._process(chip.lifetime)
				assert(not chip.emitting and chip.multimesh.visible_instance_count == 0)
			if frame == 7:
				assert(trail.wisps[0].visible and not pool._lights[0].visible)
				assert(pool._scorches.is_empty())
			if frame == 15:
				assert(pool._scorches[0].visible)
			if frame == 58:
				assert(not trail.wisps[0].visible)
				assert(pool._scorches[0].material_override.albedo_color.a < .5)
		assert(not pool.is_processing() and not pool._scorches[0].visible)
		Fx.spawn_impact_batch(arena, [contact("metal"), contact("armor"), contact("rubble"), contact("flesh")])
		assert(pool._next_metal == 2 and pool._next_dust == 2)
		assert(pool._metal_emitters[0].process_material.spread > pool._metal_emitters[1].process_material.spread)
		assert(chip.process_material.spread < pool._dust_emitters[1].process_material.spread)
		seed(59)
		Grenade.effects_for(arena).present(Vector3.UP * .12, 5.5, false)
		var frag := pool.trails[pool._dust_emitters[2]]
		assert(frag.category == "rubble" and frag.core.visible and frag.stamp)
		assert(audio._last_variant.has("explosion"))
		pool._process(.17)
		assert(randi() == control)
		assert(not frag.core.visible and frag.wisps[0].visible)
		pool.detonate(Vector3.UP * 4)
		assert(not pool.trails[pool._metal_emitters[3]].stamp)
		var count := 0
		for wave in 12:
			for i in 100:
				Fx.spawn_impact_batch(arena, [contact("metal"), contact("concrete")])
			pool.detonate(Vector3.UP * .12)
			pool._process(.25)
			if wave == 6:
				count = pool.get_child_count()
		assert(pool.get_child_count() == count and pool.trails.size() == 24)
		assert(pool._lights.size() == 6 and pool._scorches.size() == 48)
		pool._process(1.5)
		pool._process(DT)
		assert(not pool.is_processing())
		for mark in pool._scorches:
			assert(not mark.visible)
		print("2400 contacts, children ", count, ", first case tick frame ", tick)
	# The accessible flash remains a separate, cool 200 ms cue.
	var comfort = root.get_node("ProfileManager").comfort
	var saved: bool = comfort.dark_flash
	comfort.dark_flash = true
	Grenade.effects_for(arena).present(Vector3.UP, 5.5, true)
	var flash := arena.get_child(-1) as OmniLight3D
	assert(flash and is_equal_approx(flash.light_energy, .6) and flash.omni_range == 18)
	comfort.dark_flash = saved
	unload_current_scene()
	await process_frame
	await process_frame
	assert(not is_instance_valid(pool) and not is_instance_valid(shots))
	return true


func capture(audio: Node) -> bool:
	var out := OS.get_environment("OUT")
	assert(not out.is_empty() and DisplayServer.get_name() != "headless")
	var config := root.get_node("GameConfig")
	config.bot_count = 0
	config.selected_map_id = "bio_vault"
	config.character_skin = "Human Resistance"
	config.starting_primary = "AR-15"
	change_scene_to_file("res://scenes/bio_vault.tscn")
	await scene_changed
	var actor := current_scene.get_node("Player")
	while actor.is_spawn_protected():
		await process_frame
	actor.set_physics_process(false)
	actor.position = Vector3(0, 0, 21.5)
	actor.camera.rotation.x = -.33
	root.scaling_3d_scale = 1
	audio.stop_arena_ambience()
	for i in 20:
		await process_frame
	var records := {}
	for bus in ["Foley", "Impacts"]:
		var record := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), record)
		record.set_recording_active(true)
		records[bus] = record
	var point := Vector3(-.45, 0, 17.4)
	var prop := Grenade.new()
	prop.freeze = true
	prop.position = point + Vector3.UP * .12
	current_scene.add_child(prop)
	var pool := Fx._get_impact_pool(current_scene)
	var ticking := false
	for frame in range(-5, 188):
		if frame == 0:
			Grenade.effects_for(current_scene).present(prop.position, 5.5, false)
			prop.queue_free()
		if frame == 84:
			var gun = actor.weapon_manager
			var shot = gun._shot_pool.slots[gun._shot_pool.cursor]
			gun._fire_once(gun.weapons[1])
			assert(shot.flash.visible and shot.casing.visible)
			audio._present_impacts([contact("metal", point), contact("rubble", point + Vector3.RIGHT * 1.3)])
		await RenderingServer.frame_post_draw
		if not ticking and audio._last_variant.has("case_tick"):
			ticking = true
			print("Case contact on capture frame ", frame)
		if frame in [-1, 0, 3, 8, 15, 25, 42, 65, 78, 84, 87, 92, 102, 120, 163]:
			if pool.enhanced and frame >= 0 and frame < 84:
				var trail := pool.trails[pool._dust_emitters[0]]
				var mark := not pool._scorches.is_empty() and pool._scorches[0].visible
				print("Frame ", frame, " age ", snappedf(trail.age, .001), " light ", pool._lights[0].visible,
						" particles ", trail.emitter.emitting, " dust ", trail.wisps[0].visible, " mark ", mark)
			var image := root.get_texture().get_image()
			assert(image.get_size() == Vector2i(1280, 720))
			assert(image.save_png(out + "/impact-%03d.png" % frame) == OK)
	for bus in records:
		records[bus].set_recording_active(false)
		var wav: AudioStreamWAV = records[bus].get_recording()
		assert(wav.save_to_wav(out + "/" + bus + ".wav") == OK)
		AudioServer.remove_bus_effect(AudioServer.get_bus_index(bus), AudioServer.get_bus_effect_count(AudioServer.get_bus_index(bus)) - 1)
	assert(audio._last_variant.has("case_tick") == pool.enhanced)
	unload_current_scene()
	for i in 8:
		await RenderingServer.frame_post_draw
	return true
