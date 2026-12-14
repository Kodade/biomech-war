extends Area3D

const Combat := preload("res://scripts/combat_authority.gd")
## Physical RPG rocket projectile with glowing exhaust and radial splash damage.

const GrenadeScript := preload("res://scripts/projectile_grenade.gd")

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
	# Sweep the movement segment so the blast starts on the near face of cover.
	var next := global_position + direction * speed * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	if shooter is CollisionObject3D:
		query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.position + hit.normal * 0.02
		_explode(hit.collider)
		return
	global_position = next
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

	var effects := GrenadeScript.effects_for(get_tree().current_scene)
	effects.broadcast(origin, blast_radius, false)

	# Radial splash damage to bots and players
	var shot := Combat.ShotResult.new()
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var point: Vector3 = target.global_position + Vector3.UP
		var dist := origin.distance_to(point)
		if dist <= blast_radius and not GrenadeScript.has_cover(self, origin, point):
			var falloff := 1.0 - (dist / blast_radius) * 0.7
			var dmg := direct_damage if target == direct_hit else splash_damage * falloff
			if target.has_method("apply_damage"):
				if shooter and shooter.has_method("set_last_attack_context"):
					shooter.set_last_attack_context("RPG-7", false)
				shot.apply(target, dmg, false, true, shooter)
	shot.finish(shooter)

	queue_free()
