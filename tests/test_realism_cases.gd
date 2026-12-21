extends SceneTree
## Fire the release inventory through the actual viewmodels. Advance extraction
## and spent-case physics together, without waiting on input or the display.
const Fx := preload("res://scripts/fx_manager.gd")
const DT := 1.0 / 60
const Rollout := preload("res://scripts/realism/rollout.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	# A headless diagnostic cannot satisfy the rendered release gate.
	var rendered := OS.get_cmdline_user_args().has("--rendered-cases")
	if rendered != (DisplayServer.get_name() != "headless"):
		printerr("A rendered display is required" if rendered else "A headless display is required")
		quit(1)
		return
	create_timer(10).timeout.connect(func(): quit(1))
	var audio := root.get_node("AudioManager")
	audio.ensure_clips_built()
	var config := root.get_node("GameConfig")
	config.starting_primary = "AR-15"
	for trial in [false, true]:
		if trial:
			config.begin_field_trial(config.SoloSession.R6)
		var dry := await inventory(audio, trial, false)
		var wet := await inventory(audio, trial, true)
		assert(dry == wet)
		# Both presentation modes and renderers must finish on the same draw.
		assert(dry.back() == (1877155104 if trial else 1769676495))
	# Drain the dummy mixer after the manually advanced shots.
	for voices in [audio._pool_2d, audio._pool_3d]:
		for voice in voices:
			voice.stop()
			voice.stream = null
	OS.delay_msec(100)
	print("PASS rendered cases" if rendered else "PASS headless cases")
	quit()


# Replay the entire inventory from a single deployment seed. Compare every
# pellet, recoil and the next draw after all the extraction ticks have landed.
func inventory(audio: Node, trial: bool, impacts: bool) -> Array:
	var results := []
	var arena := Node3D.new()
	root.add_child(arena)
	current_scene = arena
	var actor = load("res://scenes/player.tscn").instantiate()
	seed(59)
	arena.add_child(actor)
	actor.set_physics_process(false)
	actor._spawn_protect_timer = 0
	var gun = actor.weapon_manager
	gun.set_process(false)
	await process_frame
	for slot in ([1] if trial else [1, 2, 3, 7, 8]):
		gun.switch_slot(slot)
		gun._process(1)
		assert((gun._rifle != null) == Rollout.enabled())
		if impacts:
			var pool := Fx._get_impact_pool(arena)
			for i in Fx.IMPACT_EMITTERS_PER_KIND + 1:
				pool.emit_impact(Vector3.ZERO, Vector3.UP, "metal", false)
				pool.emit_impact(Vector3.ZERO, Vector3.UP, "concrete", false)
				pool._process(.04)
			Fx.spawn_explosion_fx(arena, Vector3.UP * 4, 5.5)
		assert(check_shot(gun, audio, trial, results))
	results.append(randi())
	print("Inventory RNG ", results.back())
	unload_current_scene()
	await process_frame
	return results


func check_shot(gun, audio, trial: bool, results: Array) -> bool:
	var pool: Fx.ShotPool = gun._shot_pool
	var shot := pool.slots[pool.cursor]
	var w: Dictionary = gun.weapons[gun.current_slot]
	assert((w.model_id == "r6") == trial)
	var delayed: bool = pool.enhanced and w.model_id != "ar15"
	var has_case := pool.enhanced or not trial
	pool.rng.seed = 59
	var mag: int = w.mag
	gun._fire_once(w)
	var tracers := current_scene.get_child(-1)
	assert(tracers.get_child_count() == w.get("pellets", 1))
	for beam in tracers.get_children():
		results.append(beam.to_global(Vector3(0, 0, -.5)))
	results.append(gun._recoil_rot)
	assert(shot.flash.visible and w.mag == mag - 1)
	assert(shot.casing.visible == (has_case and not delayed))
	if delayed:
		assert(gun._rifle.pending_case == shot)
	var extraction := 0 if shot.casing.visible else -1
	var tick := -1
	for frame in range(1, 85):
		gun._process(DT)
		if shot.casing.visible and extraction < 0:
			extraction = frame
			assert(shot.casing.global_position.is_equal_approx(gun._port.global_position))
		var voice: int = audio._next_3d
		pool._process(DT)
		if voice != audio._next_3d:
			var player = audio._pool_3d[voice]
			assert(player.stream == audio._clips.case_tick[0] and tick == -1)
			assert(is_equal_approx(player.pitch_scale, .69 if gun.current_slot == 7 else 1.0))
			assert(is_equal_approx(shot.casing.position.y, shot.ground))
			tick = frame
	print(w.model_id, " extraction ", extraction, " contact ", tick)
	assert((extraction >= 0) == has_case and (extraction > 0) == delayed)
	assert(tick > extraction if pool.enhanced else tick == -1)
	assert(shot.expired() and not shot.casing.visible and not pool.is_processing())
	return true
