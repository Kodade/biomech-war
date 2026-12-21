extends "res://scripts/projectile_grenade.gd"
## The normal throw and bounce give a 2.5 s interception window. No blast damage.
const Support := preload("res://scripts/splicer.gd")
const CYAN := Color(0.1, 0.85, 1.0)
const CHAIN_RANGE := 5.0
var scan_delay := 0.0


static func add_coils(model: Node3D, radius := 0.052) -> void:
	var material := Support.glow(CYAN)
	for offset in [-0.5, 0.0, 0.5]:
		var coil := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = radius * 0.85
		ring.outer_radius = radius * 1.14
		coil.mesh = ring
		coil.material_override = material
		coil.position.y = radius * offset
		model.add_child(coil)


func _airborne_model() -> Node3D:
	return Kit.airborne("arc", CYAN, 1.2)


func _build_visuals() -> void:
	super._build_visuals()
	if not Rollout.enabled():
		add_coils(self, 0.08)


func _physics_process(delta: float) -> void:
	scan_delay -= delta
	if scan_delay > 0.0 or is_queued_for_deletion():
		return
	scan_delay = 0.05
	var first := _nearest(global_position, blast_radius)
	if first == null:
		return
	var point: Vector3 = first.global_position + Vector3.UP * first.EYE_HEIGHT
	var second := _nearest(point, CHAIN_RANGE, first)
	_zap(global_position, first)
	if second != null:
		_zap(point, second)
	queue_free()


func _nearest(origin: Vector3, radius: float, previous: CharacterBody3D = null) -> CharacterBody3D:
	var best: CharacterBody3D
	for bot in get_tree().get_nodes_in_group("biomech_bot"):
		if bot == previous or not bot.can_clamp():
			continue
		if previous != null and previous.team_id != bot.team_id:
			continue
		var point: Vector3 = bot.global_position + Vector3.UP * bot.EYE_HEIGHT
		var distance := origin.distance_to(point)
		if distance > radius or has_cover(self, origin, point) or bot._is_sight_blocked_by_smoke(origin, point):
			continue
		radius = distance
		best = bot
	return best


func _zap(origin: Vector3, bot: CharacterBody3D) -> void:
	bot.apply_clamp()
	var end: Vector3 = bot.global_position + Vector3.UP * bot.EYE_HEIGHT
	AudioManager.play_armor_hit_3d(end, true)
	var beam := MeshInstance3D.new()
	beam.mesh = BoxMesh.new()
	beam.material_override = Support.glow(CYAN)
	get_parent().add_child(beam)
	Support.align_beam(beam, origin, end, 0.09)
	var tween := beam.create_tween()
	tween.tween_property(beam, "scale", Vector3(0.005, 0.005, beam.scale.z), 0.24)
	tween.tween_callback(beam.queue_free)


func _detonate() -> void:
	# A missed clamp expires harmlessly, never falling back to a frag.
	queue_free()
