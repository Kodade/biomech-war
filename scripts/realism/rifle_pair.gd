extends Node3D
## Detached local presentation. The local manager can retain both scenes for one round.
const RIFLE := "res://assets/realism/rifle/ar15.glb"
const CUFFS := "res://assets/realism/rifle/cuffs.res"
const ARMS := "res://assets/realism/arms/resistance.glb"
const INFILTRATOR := "res://assets/realism/arms/infiltrator.glb"
const ARM_PATHS := {"Human Resistance": ARMS, "Biomech Infiltrator": INFILTRATOR}
const MARKERS := {
	"GripRight": Vector3(0, -.082, .102), "GripLeft": Vector3(0, .006, -.213),
	"MagWell": Vector3(0, -.035, -.035), "Sight": Vector3(0, .082, .01),
	"Muzzle": Vector3(0, .014, -.530), "CaseExit": Vector3(.031, .016, -.010),
}
# Imported bounds in metres. Catch axis swaps, displaced pivots and unit errors.
const BOUNDS := {
	"Receiver": AABB(Vector3(-.0285,-.136,-.523), Vector3(.060,.239,.748)),
	"Magazine": AABB(Vector3(-.0155,-.189,-.098), Vector3(.031,.1635,.094)),
	"Action": AABB(Vector3(-.037,.0275,.0435), Vector3(.074,.012,.1015)),
	"Lens": AABB(Vector3(-.015,.067,-.01), Vector3(.03,.03,.00001)),
}
const POSES := ["Grip", "StraightTrigger", "Release", "Open", "Magazine", "Twist"]
# Minimum extents of the paired left/right surfaces in their bind pose.
const SKIN_SIZE := {
	"Binding": Vector3(.52,.30,.53), "Flax": Vector3(.52,.32,.60),
	"Glove": Vector3(.56,.39,.63), "Oxide": Vector3(.17,.08,.33),
	"Ripstop": Vector3(.61,.37,.53), "Scuff": Vector3(.17,.07,.31),
	"Suede": Vector3(.20,.14,.46),
}

const ARMOR_SIZE := {
	"Glove": SKIN_SIZE.Glove, "Seal": Vector3(.58,.36,.52),
	"Carapace": Vector3(.49,.33,.57), "Titanium": Vector3(.45,.26,.47),
	"Status": Vector3(.18,.07,.31),
}

var rifle: Node3D
var arms: Node3D
var rig: Skeleton3D
var player: AnimationPlayer
var rests: Dictionary[StringName, Transform3D] = {}
var bone_rests: Array[Transform3D] = []


# Keep resources, never a live skeleton or animation state, between equips.
class Assets:
	var gun: PackedScene
	var carbine: PackedScene
	var sleeves: PackedScene
	var cuffs: ArrayMesh
	var skin: String


static func load_assets() -> Assets:
	var assets := Assets.new()
	assets.gun = _scene(RIFLE)
	if ResourceLoader.exists(CUFFS, "ArrayMesh"):
		assets.cuffs = load(CUFFS) as ArrayMesh
	# Resolve the autoload after startup, including in standalone SceneTree tests.
	var config := (Engine.get_main_loop() as SceneTree).root.get_node("GameConfig")
	assets.skin = config.character_skin
	if ARM_PATHS.has(assets.skin):
		assets.sleeves = _scene(ARM_PATHS[assets.skin])
	return assets


static func create(assets: Assets = load_assets()):
	var pair = _assemble(assets.gun, assets.sleeves, assets.skin == "Biomech Infiltrator")
	if pair and assets.cuffs:
		pair._fit_cuffs(assets.cuffs)
	return pair


static func _scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	return load(path) as PackedScene


static func _assemble(gun: PackedScene, sleeves: PackedScene, armored := false):
	if not gun or not sleeves or not gun.can_instantiate() or not sleeves.can_instantiate():
		return null
	var pair = new()
	for scene in [gun, sleeves]:
		var instance: Node = scene.instantiate()
		if not instance is Node3D:
			if instance:
				instance.free()
			pair.free()
			return null
		pair.add_child(instance)
	pair.rifle = pair.get_child(0)
	pair.arms = pair.get_child(1)
	if not pair._validate(armored):
		pair.free()
		return null
	return pair


func _validate(armored: bool) -> bool:
	# Allow only the authored presentation hierarchy, never physics or lights.
	for node in find_children("*", "", true, false):
		if node.get_class() not in ["Node3D", "MeshInstance3D", "Skeleton3D", "AnimationPlayer"]:
			return false
		if node is Node3D:
			if node.top_level or not node.visible:
				return false
			if node.get_parent() != rifle or not MARKERS.has(node.name):
				if not node.transform.is_equal_approx(Transform3D.IDENTITY):
					return false
		if node is MeshInstance3D:
			if not node.mesh or not node.mesh.get_surface_count():
				return false
			node.layers = 2
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if rifle.get_child_count() != MARKERS.size() + BOUNDS.size():
		return false
	for label in MARKERS.keys() + BOUNDS.keys():
		var part := rifle.get_node_or_null(label) as Node3D
		if not part or part.get_child_count():
			return false
		if MARKERS.has(label):
			var angle := float({"GripRight": -22, "GripLeft": -90}.get(label, 0))
			var target := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle)), MARKERS[label])
			if part.get_class() != "Node3D" or not part.transform.is_equal_approx(target):
				return false
		else:
			if not part is MeshInstance3D:
				return false
			var box: AABB = part.mesh.get_aabb()
			var expected: AABB = BOUNDS[label]
			if not box.is_finite() or box.position.distance_to(expected.position) > .001:
				return false
			if box.end.distance_to(expected.end) > .001:
				return false
		rests[part.name] = part.transform
	return _validate_arms(ARMOR_SIZE if armored else SKIN_SIZE)


func _validate_arms(sizes: Dictionary) -> bool:
	rig = arms.get_node_or_null("Resistance/Skeleton3D") as Skeleton3D
	player = arms.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not rig or not player or rig.get_bone_count() != 38 or player.root_node != NodePath(".."):
		return false
	if player.autoplay != "" or player.get_animation_list().size() != POSES.size():
		return false
	if arms.find_children("*", "", true, false).size() != sizes.size() + 3 or rig.get_child_count() != sizes.size():
		return false
	for label in sizes:
		var mesh := rig.get_node_or_null(label) as MeshInstance3D
		if not mesh or not mesh.skin or mesh.skin.get_bind_count() != 38:
			return false
		if mesh.get_node_or_null(mesh.skeleton) != rig:
			return false
		# A Skin resource can survive a mesh swap. Check the vertex buffers too.
		var surface := mesh.mesh as ArrayMesh
		if not surface or surface.get_surface_count() != 1:
			return false
		var required := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_INDEX
		if (surface.surface_get_format(0) & required) != required:
			return false
		var box := mesh.mesh.get_aabb()
		var minimum: Vector3 = sizes[label]
		if box.size.x < minimum.x or box.size.y < minimum.y or box.size.z < minimum.z:
			return false
		if not box.is_finite() or not box.has_volume() or not AABB(Vector3(-.34,-.4,-.31), Vector3(.68,.46,.69)).encloses(box):
			return false
		var bound := {}
		for i in 38:
			var index := rig.find_bone(mesh.skin.get_bind_name(i))
			if index < 0 or bound.has(index) or not mesh.skin.get_bind_pose(i).is_finite():
				return false
			bound[index] = true
	for side in ["_L", "_R"]:
		if not _chain(["Upper", "Forearm", "Twist", "Wrist"], side, -1):
			return false
		for digit in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			if not _chain([digit+"1", digit+"2", digit+"3"], side, rig.find_bone("Wrist"+side)):
				return false
	for i in 38:
		var rest := rig.get_bone_rest(i)
		if not rest.is_finite() or not is_equal_approx(rest.basis.determinant(), 1.0):
			return false
		bone_rests.append(rest)
	for pose in POSES:
		if not player.has_animation(pose):
			return false
		var clip := player.get_animation(pose)
		if clip.loop_mode != Animation.LOOP_NONE or not is_equal_approx(clip.length, 1.0/3.0) or clip.get_track_count() != 114:
			return false
		# Require position, rotation and scale for every bone, including constant tracks.
		for i in 38:
			var path := NodePath("Resistance/Skeleton3D:" + rig.get_bone_name(i))
			for type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
				var track := clip.find_track(path, type)
				if track < 0 or not clip.track_is_enabled(track) or not clip.track_get_key_count(track):
					return false
	return true


func _chain(names: Array, side: String, parent: int) -> bool:
	for label in names:
		var index := rig.find_bone(label + side)
		if index < 0 or rig.get_bone_parent(index) != parent:
			return false
		parent = index
	return true


## After sampling a fresh pose, keep the cropped sleeve end below the camera.
## Rotate around the planted wrist, extending only the offscreen upper sleeve.
func fit_support_sleeve(roll_weight: float) -> void:
	var weight := clampf(roll_weight, 0, 1)
	var upper := rig.find_bone("Upper_L")
	var fore := rig.find_bone("Forearm_L")
	var wrist := rig.find_bone("Wrist_L")
	var hand := rig.get_bone_global_pose(wrist)
	var arm := rig.get_bone_global_pose(upper)
	var axis := (arm.origin - hand.origin).normalized()
	# Aim left of the floorplate even at full roll, allowing for the fabric radius.
	var goal := basis.inverse() * Vector3(-1.08, -.78, .75).normalized()
	var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(axis, goal), weight))
	arm.basis = turn * arm.basis
	var extension := .24 * weight
	arm.origin = hand.origin + turn * (arm.origin - hand.origin + axis * extension)
	rig.set_bone_global_pose(upper, arm)
	rig.set_bone_pose_position(fore, rig.get_bone_rest(fore).origin + Vector3.UP * extension)
	rig.set_bone_global_pose(wrist, hand)


## Hide both cut ends even at the 110° review FOV. Use a fixed vertical
## envelope so zoom and aspect changes never animate the fabric.
func fit_sleeves(camera_pose: Transform3D) -> void:
	var bottom := Vector3(0, -cos(deg_to_rad(55)), sin(deg_to_rad(55)))
	# Pull the camera's bottom plane into skeleton space. Uniform wall
	# pullback scales the entire assembly, including the fabric radius.
	var normal := (camera_pose.basis.inverse() * bottom).normalized()
	var eye := camera_pose.affine_inverse().origin
	for side in ["L", "R"]:
		var upper := rig.find_bone("Upper_" + side)
		var arm := rig.get_bone_global_pose(upper)
		var missing := .065 - normal.dot(arm.origin - eye)
		if missing <= 0:
			continue
		# Continue along the sleeve. When the bolt hand swings sideways,
		# bend the extension down to avoid an unbounded near-parallel reach.
		var direction := -arm.basis.y
		direction += normal * maxf(0, .5 - normal.dot(direction))
		var fore := rig.find_bone("Forearm_" + side)
		var elbow := rig.get_bone_global_pose(fore)
		arm.origin += direction * (missing / normal.dot(direction))
		rig.set_bone_global_pose(upper, arm)
		# Restore the entire chain from the elbow through the fingertips.
		rig.set_bone_global_pose(fore, elbow)


# The rifle-only bake shares the imported cloth's skin, UVs and material.
# Leave articulated armor and the original cloth fallback alone.
func _fit_cuffs(folds: ArrayMesh) -> void:
	var cloth := rig.get_node_or_null("Ripstop") as MeshInstance3D
	if not cloth or folds.get_surface_count() != 1:
		return
	if folds.surface_get_array_len(0) != cloth.mesh.surface_get_array_len(0):
		return
	cloth.material_override = cloth.get_active_material(0)
	cloth.mesh = folds
