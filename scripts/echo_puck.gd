extends CharacterBody3D
## A world body so the same rays that hit cover can destroy the puck.
## The first floor contact starts one timeline for audio, captions and light.

const RADIUS := 0.14
const RANGE := 16.0
const CUES := [0.0, 0.45, 0.9, 1.35, 1.8, 2.25, 3.0]
var _flight := 0.0
var _elapsed := 0.0
var _next := 0
var _surface := ""
var _lamp: MeshInstance3D


static func model(size_factor := 1.0, airborne := false) -> Node3D:
	var disc := Node3D.new()
	disc.name = "EchoPuck"
	disc.scale = Vector3.ONE * size_factor
	if airborne:
		# Keep the wide disc within the collision envelope, under the blinking beacon.
		var shell := preload("res://scripts/realism/throw_kit.gd").airborne("echo", Color("ffa945"), .6)
		shell.scale = Vector3(3.5, .55, 3.5)
		shell.position.y = -.01
		disc.add_child(shell)
	for part in [["Shell", RADIUS, 0.10, 0.0, "26394a"], ["Band", 0.143, 0.023, 0.0, "ffa945"],
			["Cap", 0.10, 0.018, 0.055, "617589"], ["Beacon", 0.055, 0.024, 0.068, "68ffff"]]:
		if airborne and part[0] != "Beacon":
			continue
		var piece := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = part[1]
		cylinder.bottom_radius = part[1]
		cylinder.height = part[2]
		piece.mesh = cylinder
		piece.position.y = part[3]
		piece.name = part[0]
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(part[4])
		if piece.name == &"Beacon":
			material.emission_enabled = true
			material.emission = Color.CYAN
			material.emission_energy_multiplier = 4.0
		piece.material_override = material
		disc.add_child(piece)
	return disc


func _ready() -> void:
	var body := model(1.0, preload("res://scripts/realism/rollout.gd").enabled())
	add_child(body)
	_lamp = body.get_node("Beacon")
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = 0.12
	collision.shape = shape
	add_child(collision)


func _physics_process(delta: float) -> void:
	if GameConfig.field_trial() != GameConfig.SoloSession.ECHO:
		queue_free()
		return
	if _surface.is_empty():
		_flight += delta
		if _flight > 6.0:
			queue_free()
			return
		velocity.y -= 12.0 * delta
		var hit := move_and_collide(velocity * delta)
		if hit == null:
			return
		if hit.get_normal().y < 0.65 or hit.get_collider() is CharacterBody3D:
			velocity = velocity.bounce(hit.get_normal()) * 0.45
			return
		_surface = AudioManager.surface_of(hit.get_collider())
		velocity = Vector3.ZERO
		# Only invite each bot once. Later steps cannot restart its search.
		for bot in get_tree().get_nodes_in_group("biomech_bot"):
			if global_position.distance_to(bot.global_position) <= RANGE:
				bot.investigate_echo(self)
	else:
		_elapsed += delta
	_lamp.visible = fmod(_elapsed, 0.45) < 0.16
	while _next < CUES.size() and _elapsed >= CUES[_next]:
		_play_cue(_next)
		_next += 1
	if _next == CUES.size():
		queue_free()


func _play_cue(index: int) -> void:
	var caption := "Footsteps · " + _surface.capitalize()
	if index == CUES.size() - 1:
		caption = "Echo puck · Click"
		AudioManager.play_3d("empty_click", global_position, -3.0, 1.2, RANGE)
	elif index == CUES.size() - 2:
		caption = "Reload"
		AudioManager.play_3d("reload", global_position, -4.0, 1.0, RANGE)
	else:
		AudioManager.play_3d(AudioManager._surface_clip(_surface), global_position, -6.0, 1.0, RANGE)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.camera.global_position.distance_to(global_position) <= RANGE:
		player.hud.show_echo_caption(caption)


func apply_damage(amount: float, _head: bool, _explosive: bool, _attacker: Node3D) -> bool:
	if amount <= 0.0 or is_queued_for_deletion():
		return false
	set_physics_process(false)
	queue_free()
	return true
