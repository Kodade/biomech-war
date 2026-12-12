extends Area3D
## Physical RPG rocket projectile with glowing exhaust and radial splash damage.

const FxManagerScript := preload("res://scripts/fx_manager.gd")

var direction: Vector3 = Vector3.FORWARD
var speed: float = 36.0
var direct_damage: float = 125.0
var splash_damage: float = 95.0
var blast_radius: float = 6.0
var shooter: Node3D = null
var _lifetime: float = 5.0
var _exploded: bool = false


func _ready() -> void:
	body_entered.connect(_on_impact)
	_build_visuals()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()


func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.16
	shape.shape = sphere
	add_child(shape)

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.08
	cyl.height = 0.55
	mesh.mesh = cyl
	mesh.rotation_degrees = Vector3(90, 0, 0)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.28, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.1)
	mat.emission_energy_multiplier = 2.0
	mesh.material_override = mat
	add_child(mesh)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 3.0
	light.omni_range = 6.0
	add_child(light)


func _on_impact(body: Node3D) -> void:
	if body == shooter:
		return
	_explode(body)


func _explode(direct_hit: Node3D) -> void:
	if _exploded:
		return
	_exploded = true

	var origin := global_position

	# Layered explosion FX (shockwave, flash light, spark burst) + optional audio
	FxManagerScript.spawn_explosion_fx(get_tree().current_scene, origin, blast_radius)
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		am.play_explosion(origin)

	# Radial splash damage to bots and players
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var dist := origin.distance_to(target.global_position + Vector3(0, 1.0, 0))
		if dist <= blast_radius:
			var falloff := 1.0 - (dist / blast_radius) * 0.7
			var dmg := direct_damage if target == direct_hit else splash_damage * falloff
			if target.has_method("apply_damage"):
				if shooter and shooter.has_method("set_last_attack_context"):
					shooter.set_last_attack_context("RPG-7", false)
				target.apply_damage(dmg, false, true, shooter)

	queue_free()
