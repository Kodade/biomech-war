extends CharacterBody3D
## Starter Biomech Patrol Bot / Target Dummy for Sector 7 Ruins.
## Supports 100 HP + 50 Armor, 2x headshot hitbox, flashbang stun, and respawn.

@export var bot_name: String = "T-800 UNIT"
@export var patrol_offset: Vector3 = Vector3(8, 0, 0)

var hp: float = 100.0
var armor: float = 50.0
var _start_pos: Vector3
var _patrol_dir: float = 1.0
var _stun_timer: float = 0.0
var _dead: bool = false
var _body_mesh: MeshInstance3D
var _body_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("damageable")
	_start_pos = global_position
	_build_bot_nodes()


func _build_bot_nodes() -> void:
	# Main torso capsule collider
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	shape.shape = cap
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)

	# Chrome/titanium biomechanical body mesh
	_body_mesh = MeshInstance3D.new()
	var mesh_cap := CapsuleMesh.new()
	mesh_cap.radius = 0.38
	mesh_cap.height = 1.5
	_body_mesh.mesh = mesh_cap
	_body_mesh.position = Vector3(0, 0.85, 0)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.28, 0.31, 0.35)
	_body_mat.metallic = 0.85
	_body_mat.roughness = 0.28
	_body_mesh.material_override = _body_mat
	add_child(_body_mesh)

	# Glowing crimson Terminator optic visor
	var visor := MeshInstance3D.new()
	var v_box := BoxMesh.new()
	v_box.size = Vector3(0.42, 0.1, 0.25)
	visor.mesh = v_box
	visor.position = Vector3(0, 1.56, -0.22)
	var v_mat := StandardMaterial3D.new()
	v_mat.albedo_color = Color(1.0, 0.1, 0.1)
	v_mat.emission_enabled = true
	v_mat.emission = Color(1.0, 0.08, 0.08)
	v_mat.emission_energy_multiplier = 4.0
	visor.material_override = v_mat
	add_child(visor)

	# Dedicated headshot Area3D (2x damage, bypasses vest armor)
	var head_area := Area3D.new()
	head_area.add_to_group("head_hitbox")
	var head_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.26
	head_shape.shape = sphere
	head_area.position = Vector3(0, 1.62, 0)
	head_area.add_child(head_shape)
	add_child(head_area)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _stun_timer > 0.0:
		_stun_timer -= delta
		return

	var target := _start_pos + (patrol_offset if _patrol_dir > 0.0 else Vector3.ZERO)
	var diff := target - global_position
	diff.y = 0.0
	if diff.length() < 0.4:
		_patrol_dir *= -1.0
	else:
		var move := diff.normalized() * 3.0
		velocity.x = move.x
		velocity.z = move.z
		look_at(global_position + move, Vector3.UP)
		move_and_slide()


func apply_damage(amount: float, is_headshot: bool, is_explosive: bool, attacker: Node3D) -> void:
	if _dead:
		return

	var dmg := amount * (2.0 if is_headshot else 1.0)
	if not is_headshot and armor > 0.0:
		var absorb_ratio := 0.40 if is_explosive else 0.65
		var absorbed: float = min(armor, dmg * absorb_ratio)
		armor -= absorbed
		dmg -= absorbed

	hp -= dmg
	_flash_hit(is_headshot)

	if hp <= 0.0:
		_die(attacker)


func apply_flashbang(_origin: Vector3, _intensity: float) -> void:
	if _dead:
		return
	_stun_timer = 3.0
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(0.6, 0.85, 1.0)
	get_tree().create_timer(0.4).timeout.connect(func():
		if _body_mat:
			_body_mat.emission_enabled = false
	)


func _flash_hit(is_headshot: bool) -> void:
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(1.0, 0.1, 0.1) if is_headshot else Color(1.0, 0.6, 0.2)
	get_tree().create_timer(0.1).timeout.connect(func():
		if _body_mat:
			_body_mat.emission_enabled = false
	)


func _die(attacker: Node3D) -> void:
	_dead = true
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if attacker and attacker.has_method("notify_kill"):
		attacker.notify_kill(bot_name)

	get_tree().create_timer(5.0).timeout.connect(func():
		hp = 100.0
		armor = 50.0
		global_position = _start_pos
		_dead = false
		visible = true
		process_mode = Node.PROCESS_MODE_INHERIT
	)
