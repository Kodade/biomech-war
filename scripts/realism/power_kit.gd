extends "res://scripts/realism/rifle_runtime.gd"
## Local power crate kit. The inventory owns ammunition and the vent timer.
const Rifle := preload("res://scripts/realism/rifle_runtime.gd")
const Grip := preload("res://scripts/realism/grip_motion.gd")
const Models := preload("res://scripts/weapon_models.gd")
const CUES := {"release": .09, "out": .34, "seat": .68, "bolt": .73, "grip": .94}
var slot: Dictionary
var round_node: Node3D
var loading_lane: PhysicsShapeQueryParameters3D
var fins: Array[MeshInstance3D] = []
var core: StandardMaterial3D
var sight: MeshInstance3D
var venting := false


static func equip(id: String, actor: CharacterBody3D, assets: Pair.Assets, weapon: Dictionary):
	if id not in ["rpg7", "plasma_rifle"]:
		return null
	if ResourceLoader.exists(Models.OVERRIDE_DIR + id + ".glb"):
		return null
	var base = Rifle.create("ar15", actor, assets)
	if not base:
		return null
	var kit := new()
	kit.pair = base.pair
	kit.slot = weapon
	kit.pair.rifle.free()
	kit.pair.rifle = Models._build_rpg7() if id == "rpg7" else Models._build_plasma_rifle()
	kit.pair.rifle.get_node("Gloves").free()
	kit.pair.add_child(kit.pair.rifle)
	kit.pair.name = "WeaponModel_" + id
	if id == "rpg7":
		kit.reload_duration = weapon.reload_time
		kit.launcher()
		# The round rises from below the barrel and crosses the support side.
		var box := BoxShape3D.new()
		box.size = Vector3(.68, .68, .01)
		kit.loading_lane = PhysicsShapeQueryParameters3D.new()
		kit.loading_lane.shape = box
		kit.loading_lane.collision_mask = 1
		kit.loading_lane.exclude = [actor.get_rid()]
	else:
		kit.accelerator()
	return kit


func launcher() -> void:
	var gun := pair.rifle
	var steel: Material = gun.get_node("LaunchTube").material_override
	var wood: Material = gun.get_node("Heatshield").material_override
	# The shoulder and bell extend behind the eye on the world model.
	for label in ["ExhaustCone", "FrontGrip", "SideOptic", "WarheadNeck"]:
		gun.get_node(label).free()
	for part in gun.get_children():
		if part is MeshInstance3D and part.mesh is SphereMesh and part.name != &"OpticReticle":
			part.free()
	gun.get_node("OpticRiser").scale.y = .55
	gun.get_node("OpticRiser").position.y = .037
	gun.get_node("SightWear").position.y = .046
	gun.get_node("LaunchTube").scale.y = .73
	gun.get_node("LaunchTube").position.z = -.073
	gun.get_node("RearGrip").position = Vector3(0, -.104, .102)
	gun.get_node("RearGrip").rotation_degrees.x = -22
	Models._add_box(gun, Vector3(.026, .042, .032), Vector3(0, -.046, .078), steel)
	Models._add_box(gun, Vector3(.052, .049, .15), Vector3(0, -.051, -.19), wood, Vector3.ZERO, "Foregrip")
	for z in [-.28, -.30, -.316]:
		Models._ring(gun, Vector3(0, 0, z), .033, .002, steel)
	for z in [-.107, -.086, -.067, -.045, -.023]:
		Models._ring(gun, Vector3(-.058, .068, z), .018, .003, steel)
	sight = gun.get_node("OpticReticle")
	sight.position.z = .007
	round_node = Node3D.new()
	round_node.name = "Round"
	gun.add_child(round_node)
	for label in ["WarheadRearCone", "WarheadRedBand", "WarheadNoseCone", "WarheadFuse"]:
		var part := gun.get_node(label) as Node3D
		part.position.z -= .1
		part.reparent(round_node, false)
	Models._add_cylinder(round_node, .017, .017, .22, Vector3(0, 0, -.38), steel, Vector3(-90, 0, 0))
	Models._add_box(round_node, Vector3(.052, .049, .136), Vector3(0, 0, -.414), wood, Vector3.ZERO, "Collar")
	gun.get_node("Muzzle").position.z = -.78


func accelerator() -> void:
	var gun := pair.rifle
	var dark: Material = gun.get_node("CoreChassis").material_override
	gun.get_node("PistolGrip").position.y = -.093
	Models._add_box(gun, Vector3(.026, .032, .034), Vector3(0, -.027, .075), dark)
	gun.get_node("StockBody").position.z = .145
	gun.get_node("StockSpine").position.z = .145
	Models._add_box(gun, Vector3(.052, .049, .15), Vector3(0, -.043, -.249), dark, Vector3.ZERO, "Foregrip")
	# Duplicate the finish once. Never heat another player's cached material.
	var cold: Material = gun.get_node("PlasmaChamber").material_override
	core = cold.duplicate()
	for part in gun.get_children():
		if part is MeshInstance3D:
			if part.mesh is TorusMesh and part.position.z > 0:
				part.free()
				continue
			if part.material_override == cold:
				part.material_override = core
			if is_equal_approx(absf(part.position.x), .034) and part.position.z < -.22:
				fins.append(part)
	# Sliding fins run on two fixed heat pipes.
	for side in [-1, 1]:
		Models._add_box(gun, Vector3(.013, .014, .185), Vector3(side * .029, .016, -.31), core)
	for i in 7:
		var z := .205 - .021 * i
		Models._add_box(gun, Vector3(.032, .003, .009), Vector3(0, .044, z), core)
	sight = gun.get_node("CrimsonOpticReticle")
	sight.position.y = .078


func ready() -> void:
	motion = Grip.new(pair, false)
	motion.right = Vector3(0, -.104, .102) if round_node else Vector3(0, -.093, .092)
	motion.left = Vector3(0, -.056, -.19) if round_node else Vector3(0, -.048, -.249)
	pair.rifle.get_node("GripRight").position = motion.right
	pair.rifle.get_node("GripLeft").position = motion.left
	sight.material_override = sight.material_override.duplicate()
	contact.connect(play_contact)
	reset()
	set_aim(false)


func play_contact(cue: String) -> void:
	if cue == "vent":
		AudioManager._play_2d("smoke_hiss", -13, 1.65)
	else:
		AudioManager._play_2d("rifle_" + cue, AudioManager.CONTACT_LEVELS[cue], .76 if round_node else 1.32)


func reset() -> void:
	_elapsed = 0
	venting = slot.get("overheated", false)
	pose(0)


func discharge() -> void:
	if round_node:
		round_node.hide()
	else:
		cool()


func cool() -> void:
	if venting != slot.overheated:
		venting = slot.overheated
		contact.emit("vent" if venting else "grip")
	var heat := float(slot.heat) / 100
	var opening := .6 * smoothstep(.2, 1, heat) + (.4 if venting else 0.0)
	for fin in fins:
		var side := signf(fin.position.x)
		fin.position.x = side * (.034 + opening * .009)
		fin.rotation.z = side * opening * .62
	core.emission = Color("52dfff").lerp(Color("ff531c"), heat)
	core.albedo_color = core.emission
	core.emission_energy_multiplier = .45 + heat * .4


func reload_at(seconds: float, _empty_mag: bool) -> void:
	for cue in CUES:
		var when: float = reload_duration * CUES[cue]
		if _elapsed < when and seconds >= when:
			contact.emit(cue)
	_elapsed = seconds


func pose(t: float) -> void:
	var support: Vector3 = motion.left
	var reach := 0.0
	if round_node:
		var lift := smoothstep(0, .24, t) - smoothstep(.74, 1, t)
		var snap := smoothstep(.63, .68, t) - smoothstep(.68, .76, t)
		pair.transform = Transform3D(Basis(Vector3.BACK, -.5 * lift), Vector3(-.024, .081, .02) * lift + Vector3.BACK * .009 * snap)
		# Fetch below the frame, align the stem ahead of the tube, then seat it.
		var fetch := 1 - smoothstep(.34, .55, t)
		var insert := 1 - smoothstep(.55, .68, t)
		round_node.visible = slot.mag > 0 or t >= .34
		round_node.position = Vector3(.12, -.94, .4) * fetch + Vector3.FORWARD * .12 * insert if t > 0 else Vector3.ZERO
		reach = smoothstep(.09, .34, t) - smoothstep(.73, .94, t)
		support = support.lerp(round_node.position + Vector3(0, -.005, -.414), reach)
		support += Vector3(-.14, -.075, 0) * 4 * reach * (1-reach)
	else:
		cool()
	var trigger := smoothstep(0, .09, t) - smoothstep(.94, 1, t)
	motion.tree.set("parameters/blend_position", trigger + 4 * reach * (1-reach))
	motion.tree.advance(.4)
	motion.place("R", motion.right, 0 if round_node else 2)
	motion.place("L", support, 0)
	if round_node:
		fit_elbow(reach)


# Keep the cropped end of the sleeve below frame at full extension.
func fit_elbow(reach: float) -> void:
	pair.fit_support_sleeve(reach)
	var rig := pair.rig
	var upper := rig.find_bone("Upper_L")
	var wrist := rig.find_bone("Wrist_L")
	var hand := rig.get_bone_global_pose(wrist)
	var arm := rig.get_bone_global_pose(upper)
	var axis := (arm.origin - hand.origin).normalized()
	var fore := rig.find_bone("Forearm_L")
	var extra := .25 * reach
	rig.set_bone_pose_position(fore, rig.get_bone_pose_position(fore) + Vector3.UP * extra)
	arm.origin += axis * extra
	var goal := pair.basis.inverse() * Vector3(-.5, -1, .95).normalized()
	var bend := Basis(Quaternion.IDENTITY.slerp(Quaternion(axis, goal), reach))
	arm.origin = hand.origin + bend * (arm.origin - hand.origin)
	arm.basis = bend * arm.basis
	rig.set_bone_global_pose(upper, arm)
	rig.set_bone_global_pose(wrist, hand)


# Sweep the lower reach before the glove leaves the foregrip. Keep this
# camera-relative so retracting the model cannot make the barrier disappear.
func probe(camera: Camera3D, actor: CharacterBody3D) -> void:
	super.probe(camera, actor)
	if not round_node or _elapsed <= 0:
		return
	loading_lane.transform = camera.global_transform.translated_local(Vector3(0, -.46, 0))
	loading_lane.motion = -camera.global_basis.z * 1.5
	var travel := camera.get_world_3d().direct_space_state.cast_motion(loading_lane)
	if travel[0] < 1:
		clearance = minf(clearance, 1.5 * travel[0])


func equip_pose(manager: Node3D) -> void:
	present(manager, 0, false)


func present(manager: Node3D, delta: float, ads: bool) -> void:
	pose(_elapsed / reload_duration)
	# Account for the long nose and the extra travel during insertion.
	var wall := clearance
	if round_node:
		clearance = .04 + (wall - .04) * .72
	super.present(manager, delta, ads)
	clearance = wall


func framing_offset(manager: Node3D) -> Vector3:
	var hip := clampf(inverse_lerp(manager._ads_pos.x, manager._hip_pos.x, manager._base_pos.x), 0, 1)
	return Vector3(-.075, .049, -.032) * hip + Vector3.FORWARD * .08


func set_aim(aligned: bool) -> void:
	var comfort = ProfileManager.comfort
	sight.material_override.emission = comfort.COLORS[comfort.reticle]
	sight.material_override.albedo_color = sight.material_override.emission
	sight.material_override.emission_energy_multiplier = 1.0
	sight.scale = Vector3.ONE * (.59 if comfort.bold else .42)
	sight.visible = aligned


func _clear_aperture(camera: Camera3D) -> bool:
	var point := camera.to_local(sight.global_position)
	return Vector2(point.x, point.y).length() < -.003 * point.z
