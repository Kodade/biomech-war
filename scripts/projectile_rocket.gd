extends Area3D
## Physical RPG rocket projectile with glowing exhaust and radial splash damage.

var direction: Vector3 = Vector3.FORWARD
var speed: float = 36.0
var direct_damage: float = 125.0
var splash_damage: float = 95.0
var blast_radius: float = 6.0
var shooter: Node3D = null
var _lifetime: float = 5.0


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
	var origin := global_position

	# Spawn brief visual explosion sphere
	var fx := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.6
	fx.mesh = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.05)
	mat.emission_energy_multiplier = 4.5
	fx.material_override = mat
	get_tree().current_scene.add_child(fx)
	fx.global_position = origin
	get_tree().create_timer(0.18).timeout.connect(fx.queue_free)

	# Radial splash damage to bots and players
	for target in get_tree().get_nodes_in_group("damageable"):
		if not target is Node3D:
			continue
		var dist := origin.distance_to(target.global_position + Vector3(0, 1.0, 0))
		if dist <= blast_radius:
			var falloff := 1.0 - (dist / blast_radius) * 0.7
			var dmg := direct_damage if target == direct_hit else splash_damage * falloff
			if target.has_method("apply_damage"):
				target.apply_damage(dmg, false, true, shooter)

	queue_free()
