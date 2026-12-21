extends SceneTree
## Headless checks for procedural geometry, rig isolation and pickup visibility.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var models := load("res://scripts/weapon_models.gd")
	_check_rifle_pose(models)
	for id in models.DEFAULT_MUZZLE_OFFSETS:
		var gun: Node3D = models.build_weapon_model(id)
		var wear := gun.get_node("SightWear") as MeshInstance3D
		_check(wear.layers == models.PBR.VIEWMODEL_LAYER and not wear.material_override.emission_enabled,
				id + " has non-emissive sight wear")
		for hand in ["Left", "Right"]:
			_check(gun.has_node("Gloves/" + hand + "/PalmSeam"), id + " glove binding")
		_check(gun.has_node("Muzzle"), id + " muzzle marker")
		gun.free()

	var first: Node3D = models.build_weapon_model("ar15")
	var second: Node3D = models.build_weapon_model("ar15")
	var palm := "Gloves/Left/Palm"
	_check(first.get_node(palm).mesh == second.get_node(palm).mesh, "shared palm geometry")
	var rest: Vector3 = second.get_node("Gloves/Left").position
	models.ReloadPose.new(first).sample(0.42)
	_check(first.get_node("Gloves/Left").position != rest and second.get_node("Gloves/Left").position == rest,
			"independent reload poses")
	first.free()
	second.free()

	var pickup := load("res://scripts/pickup.gd")
	var colors := [Color(1, 0.25, 0.18), Color(0.2, 0.65, 1), Color(1, 0.78, 0.2)]
	var profiles := []
	for kind in 3:
		var item: Area3D = pickup.new()
		item.pickup_type = kind
		root.add_child(item)
		var body: MeshInstance3D = item._mesh
		var bounds := body.get_aabb()
		var bands := 0
		for trim: MeshInstance3D in body.get_children():
			bounds = bounds.merge(trim.transform * trim.get_aabb())
			if trim.material_override.emission_enabled:
				bands += 1
				_check(trim.material_override.emission == colors[kind], "original band color")
		_check(bands == 2, "two visible bands")
		_check(item._shape.shape.size == Vector3.ONE * 1.2, "unchanged trigger")
		profiles.append(bounds.size.x / bounds.size.y)
		item._set_active(false)
		_check(not body.is_visible_in_tree(), "all trim hides on collection")
		item._set_active(true)
		_check(body.is_visible_in_tree(), "pickup returns on respawn")
		item.free()
	_check(profiles[0] < 0.9 and profiles[1] > 0.9 and profiles[1] < 1.2 and profiles[2] > 1.5,
			"tall rocket, square vest and wide ammo case")
	print("Weapon readability failures ", failures)
	quit(int(failures > 0))


func _check_rifle_pose(models: Script) -> void:
	var config := root.get_node("GameConfig")
	var skin: String = config.character_skin
	var gender: String = config.character_gender
	for style in ["Human Resistance", "Biomech Infiltrator"]:
		for size in ["Man", "Woman"]:
			config.character_skin = style
			config.character_gender = size
			var rifle: Node3D = models.build_weapon_model("ar15")
			var pose = load("res://scripts/rifle_pose.gd").new(rifle)
			var bridge: MeshInstance3D = pose.hand.get_node("Wrist")
			var end := Vector3.UP * (bridge.mesh as CylinderMesh).height * 0.5
			var support: Transform3D = pose.hand.transform
			var sleeve: Transform3D = pose.sleeve.transform
			var trigger: Node3D = rifle.get_node("Gloves/Right")
			var fixed := trigger.transform
			for frame in 115:
				var t := frame / 114.0
				pose.sample(t)
				var cuff: Vector3 = pose.hand.transform * (bridge.transform * end)
				_check(cuff.distance_to(pose.sleeve.position) < 0.005, "wrist meets sleeve")
				_check(trigger.transform == fixed, "trigger grip stays locked")
				if t >= 0.25 and t <= 0.69:
					var palm: Vector3 = pose.hand.transform * pose.hand.get_node("Palm").position
					# Each magazine segment is a rotated box. Measure against
					# its mesh in local space, including the curved lower half.
					var nearest := INF
					for part: MeshInstance3D in pose.magazine.get_children():
						var box := part.get_aabb()
						var local: Vector3 = part.transform.affine_inverse() * (palm - pose.magazine.position)
						nearest = minf(nearest, local.distance_to(local.clamp(box.position, box.end)))
					var pad: MeshInstance3D = pose.hand.get_node("Palm")
					var radius := pad.get_aabb().size.x * pad.scale.x * 0.5
					_check(absf(nearest - radius) < 0.005, "palm touches magazine")
			for cancel in [0.12, 0.42, 0.91]:
				pose.sample(cancel)
				pose.sample(0.0)
				_check(pose.hand.transform == support and pose.sleeve.transform == sleeve
						and pose.rear.transform == pose.rear_rest
						and rifle.transform == pose.rest and pose.magazine.position == Vector3.ZERO
						and pose.action.position == Vector3.ZERO, "cancel restores rifle")
			rifle.free()
	config.character_skin = skin
	config.character_gender = gender
