extends Node3D
## One offline support unit. The bot drives this before its normal combat tick.
const DURATION := 2.0
const RANGE := 15.0
const MINT := Color(0.12, 1.0, 0.58)

var bot: CharacterBody3D
var target: CharacterBody3D
var elapsed := 0.0
var cooldown := 0.0
var cable: MeshInstance3D
var tone: AudioStreamPlayer3D
var marker: Label3D


func _ready() -> void:
	bot = get_parent()
	bot.disrupted.connect(cancel)
	marker = Label3D.new()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.position.y = 2.22
	marker.modulate = MINT
	marker.text = "+ SPLICER"
	marker.font_size = 40
	add_child(marker)
	cable = MeshInstance3D.new()
	cable.mesh = BoxMesh.new()
	cable.material_override = glow(MINT)
	cable.hide()
	add_child(cable)
	tone = AudioStreamPlayer3D.new()
	tone.stream = _repair_sound()
	tone.bus = &"World"
	tone.unit_size = 6.0
	tone.max_distance = 30.0
	add_child(tone)


static func glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	return mat


# Four pulsing beats with a rising pitch, stopped immediately on interruption.
func _repair_sound() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 16000
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(2 * sound.mix_rate * int(DURATION))
	for i in range(samples.size() >> 1):
		var t := float(i) / sound.mix_rate
		var wave := sin(TAU * (370.0 * t + 95.0 * t * t))
		samples.encode_s16(2 * i, int(8800 * wave * absf(sin(TAU * t))))
	sound.data = samples
	return sound


func cancel() -> void:
	if is_instance_valid(target) and target.disrupted.is_connected(cancel):
		target.disrupted.disconnect(cancel)
	target = null
	elapsed = 0.0
	cooldown = 3.0
	cable.hide()
	tone.stop()
	marker.text = "+ SPLICER"
	marker.visible = not bot.is_dead()


func _eligible(ally: CharacterBody3D) -> bool:
	return is_instance_valid(ally) and ally != bot and ally.is_inside_tree() and not ally.is_dead() \
		and ally.get_parent() == bot.get_parent() and ally.team_id == bot.team_id \
		and ally.armor < ally._max_armor and bot.global_position.distance_to(ally.global_position) <= RANGE \
		and bot._check_line_of_sight(ally)


func tick(delta: float) -> bool:
	if not GameConfig.support_enabled(GameConfig.SupportTrial.SPLICER) or not bot._match_running():
		cancel()
		return false
	cooldown = maxf(0.0, cooldown - delta)
	if cooldown > 0.0 or bot._stun_timer > 0.0:
		return false
	if not cable.visible:
		if bot._burst_shots_left > 0 or bot._windup_timer > 0:
			return false
		for ally in get_tree().get_nodes_in_group("biomech_bot"):
			if _eligible(ally):
				target = ally
				target.disrupted.connect(cancel)
				cable.show()
				tone.play()
				break
		if target == null:
			cooldown = 0.15
			return false
	elif not _eligible(target):
		cancel()
		return false
	else:
		elapsed += delta
	if elapsed >= DURATION:
		target.armor = minf(target._max_armor, target.armor + 35.0)
		target.rig.flash_color(MINT, 0.3)
		cancel()
		cooldown = 5.0
		return false

	var start: Vector3 = bot.global_position + Vector3.UP * bot.EYE_HEIGHT
	var end: Vector3 = target.global_position + Vector3.UP * bot.EYE_HEIGHT
	var width := 0.045 + elapsed * 0.025
	align_beam(cable, start, end, width)
	marker.text = "+ REPAIR  %.1fs" % (DURATION - elapsed)
	return true


static func align_beam(beam: MeshInstance3D, start: Vector3, end: Vector3, width: float) -> void:
	beam.global_position = start.lerp(end, 0.5)
	if start.distance_squared_to(end) > 0.001:
		var up := Vector3.RIGHT if absf(start.direction_to(end).y) > 0.99 else Vector3.UP
		beam.look_at(end, up)
	beam.scale = Vector3(width, width, maxf(0.01, start.distance_to(end)))
