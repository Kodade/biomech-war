extends RigidBody3D
## Physical throwable for Frag Grenade (splash damage) and Flashbang (blind/stun).

const FxManagerScript := preload("res://scripts/fx_manager.gd")

var is_flashbang: bool = false
var fuse_time: float = 2.5
var blast_radius: float = 5.5
var max_damage: float = 105.0
var thrower: Node3D = null


func _ready() -> void:
	mass = 0.6
	_build_visuals()
	get_tree().create_timer(fuse_time).timeout.connect(_detonate)


func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	shape.shape = sphere
	add_child(shape)

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.07
	cyl.height = 0.18
	mesh.mesh = cyl

	var mat := StandardMaterial3D.new()
	if is_flashbang:
		mat.albedo_color = Color(0.85, 0.9, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.75, 1.0)
		mat.emission_energy_multiplier = 1.5
	else:
		mat.albedo_color = Color(0.22, 0.35, 0.2)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.25, 0.1)
		mat.emission_energy_multiplier = 1.2
	mesh.material_override = mat
	add_child(mesh)


func _detonate() -> void:
	var origin := global_position

	if is_flashbang:
		# Bright blinding light burst for flashbang
		var fx := OmniLight3D.new()
		fx.light_color = Color(0.95, 0.98, 1.0)
		fx.light_energy = 12.0
		fx.omni_range = 18.0
		get_tree().current_scene.add_child(fx)
		fx.global_position = origin
		get_tree().create_timer(0.2).timeout.connect(fx.queue_free)
		_apply_flashbang(origin)
	else:
		# Layered frag explosion FX + optional audio
		FxManagerScript.spawn_explosion_fx(get_tree().current_scene, origin, blast_radius)
		var am := get_node_or_null("/root/AudioManager")
		if am != null:
			am.play_explosion(origin)
		_apply_frag(origin)

	queue_free()


func _apply_frag(origin: Vector3) -> void:
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var dist := origin.distance_to(target.global_position + Vector3(0, 1.0, 0))
		if dist <= blast_radius:
			var falloff := 1.0 - (dist / blast_radius) * 0.75
			if target.has_method("apply_damage"):
				if thrower and thrower.has_method("set_last_attack_context"):
					thrower.set_last_attack_context("FRAG GRENADE", false)
				target.apply_damage(max_damage * falloff, false, true, thrower)


func _apply_flashbang(origin: Vector3) -> void:
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var dist := origin.distance_to(target.global_position + Vector3(0, 1.4, 0))
		if dist <= 16.0 and target.has_method("apply_flashbang"):
			var intensity: float = clampf(1.0 - (dist / 16.0) * 0.65, 0.25, 1.0)
			target.apply_flashbang(origin, intensity)
