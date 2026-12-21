extends SceneTree

const Stride := preload("res://scripts/realism/stride.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	verify.call_deferred()


func plants(speed: float, hz: int, crouched := false) -> int:
	var stride := Stride.new()
	var contacts := 0
	for tick in 3 * hz:
		if stride.advance(1.0 / hz, Vector3.FORWARD * speed / hz, true, 0, 6.2, 9.2, crouched):
			contacts += 1
	return contacts


func verify() -> void:
	# Fail closed if an assertion interrupts the coroutine.
	create_timer(3).timeout.connect(func(): quit(1))
	for hz in [30, 60, 120]:
		assert(plants(6.2, hz) == 7)
		assert(plants(9.2, hz) == 9)
		assert(plants(3.6, hz, true) == 5)
		assert(plants(.62, hz) == 1)

	var stride := Stride.new()
	var last := -1
	var low := 1.0
	var high := -1.0
	for tick in 120:
		if stride.advance(DT, Vector3.FORWARD * 6.2 * DT, true, 0, 6.2, 9.2, false):
			assert(last == -1 or tick - last == 27)
			last = tick
		var offset := stride.carry(DT, false)
		if tick > 36:
			low = minf(low, offset.y)
			high = maxf(high, offset.y)
			if tick == last + 3:
				assert(offset.y < -.0033)
	# Stage B hip grip is 653 mm from the camera.
	var pixels := (high - low) * 360 / (.653 * tan(deg_to_rad(39)))
	assert(pixels > 3 and pixels < 6)
	var phase := stride.phase
	for tick in 60:
		assert(not stride.advance(DT, Vector3.RIGHT, false, 0, 6.2, 9.2, false))
	assert(stride.phase == phase and stride.carry(DT, false).length() < .00001)
	assert(not stride.advance(DT, Vector3.RIGHT, true, 9, 6.2, 9.2, false))
	var dip := stride.carry(DT, false).y
	assert(dip < -.007)
	for tick in 60:
		assert(not stride.advance(DT, Vector3.ZERO, true, 0, 6.2, 9.2, false))
		var y := stride.carry(DT, false).y
		assert(y > dip)
		dip = y
	assert(stride.carry(DT, false).length() < .00001)
	for tick in 27:
		stride.advance(DT, Vector3.RIGHT * 6.2 * DT, true, 0, 6.2, 9.2, false)
	var side := stride.carry(DT, false)
	assert(side.x < -.001)
	stride.advance(DT, Vector3.ZERO, true, 0, 6.2, 9.2, false)
	var stopping := stride.carry(DT, false)
	assert(stopping.length() > .0001 and stopping.length() < side.length())
	assert(stride.carry(DT, true).length() < stopping.length())
	assert(stride.carry(.5, true).length() < .00001)

	var audio := root.get_node("AudioManager")
	audio.ensure_clips_built()
	var seen := []
	for cue in ["release", "out", "seat", "bolt", "grip"]:
		var family: String = "rifle_" + cue
		assert(audio.get_clip_bus(family) == &"Foley")
		var clip: AudioStreamWAV = audio._clips[family][0]
		assert(clip.data.count(0) < clip.data.size() and not hash(clip.data) in seen)
		seen.append(hash(clip.data))
		audio.play_rifle_contact(cue)
	assert(audio._next_2d == 5)
	audio.play_rifle_contact("unknown")
	assert(audio._next_2d == 5)

	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(100, 1, 100)
	collider.position.y = -.5
	floor_body.add_child(collider)
	root.add_child(floor_body)
	# Force the procedural path regardless of the launch flag or future default.
	var config := root.get_node("GameConfig")
	config.character_skin = "Unsupported test skin"
	var player = load("res://scripts/player.gd").new()
	root.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	await physics_frame
	assert(not player.realism_active and player.realism_carry(DT, false) == Vector3.ZERO)
	Input.action_press("move_forward")
	for tick in 4:
		player._physics_process(DT)
	assert(player.is_on_floor() and player._footstep_timer > .3)
	player.realism_active = true
	var voice: int = audio._next_2d
	for tick in 13:
		player._physics_process(DT)
	assert(audio._next_2d == voice)
	player._physics_process(DT)
	assert(audio._next_2d == (voice + 2) % audio._pool_2d.size())
	assert(player.realism_carry(DT, false).length() > .001)
	var saved: float = config.camera_shake_scale
	config.camera_shake_scale = 0
	assert(player.realism_carry(DT, false) == Vector3.ZERO)
	config.camera_shake_scale = saved
	player.global_position.x += 10
	player._physics_process(DT)
	assert(player._stride.phase > .5 and player._stride.phase < .55)
	player.realism_active = false
	assert(player.realism_carry(DT, false) == Vector3.ZERO)
	Input.action_release("move_forward")
	# The spatial path still takes exactly one voice and uses the old timer.
	player._footstep_timer = 0
	voice = audio._next_3d
	player._update_footsteps(DT, true, true, false, true)
	assert(audio._next_3d == voice + 1 and is_equal_approx(player._footstep_timer, .32))
	player.free()
	# Let the dummy mixer finish the Ogg voices before releasing the pool.
	await create_timer(.8).timeout
	print("PASS realism stride, projected walking travel %.2f px" % pixels)
	quit(0)
