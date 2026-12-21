extends RefCounted
## Local AR presentation only. The parent supplies carry, aim and recoil.
const Pair := preload("res://scripts/realism/rifle_pair.gd")
const CONTACTS := {"release": .47, "out": .63, "seat": 1.23, "bolt": 1.48, "grip": 1.83}

var _pair: Pair
var _tree := AnimationTree.new()
var _upper: int
var _wrist: int
var _grip: Vector3
var _hold: Vector3
var _index: Array[int] = []
var _rest: Array[Quaternion] = []
var _pads: Array[int] = []
var _outer: Array[int] = []


func _init(pair: Pair) -> void:
	_pair = pair
	_upper = pair.rig.find_bone("Upper_L")
	_wrist = pair.rig.find_bone("Wrist_L")
	# Sync all four short clips at their authored endpoints. Only the blend
	# coordinate moves after priming, even when seeking backwards on cancel.
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0
	space.max_space = 3
	space.sync = true
	for pose in ["Grip", "StraightTrigger", "Release", "Magazine"]:
		var node := AnimationNodeAnimation.new()
		node.animation = pose
		space.add_blend_point(node, space.get_blend_point_count(), -1, pose)
	_tree.tree_root = space
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.anim_player = ^"../AnimationPlayer"
	pair.arms.add_child(_tree)
	_tree.active = true
	_tree.advance(0)
	_pose(3)
	_hold = pair.rig.get_bone_global_pose(_wrist).origin
	_pose(0)
	_grip = pair.rig.get_bone_global_pose(_wrist).origin
	for i in 3:
		var joint := pair.rig.find_bone("Index%d_R" % (i + 1))
		_index.append(joint)
		_rest.append(pair.rig.get_bone_pose_rotation(joint))
	for digit in ["Middle", "Ring", "Little"]:
		for i in 3:
			_outer.append(pair.rig.find_bone("%s%d_L" % [digit, i + 1]))
	for side in ["L", "R"]:
		for digit in ["Thumb", "Middle", "Ring", "Little"]:
			_pads.append(pair.rig.find_bone(digit + "3_" + side))
	_shape_grip(0, 0)


# Local Y runs down the finger. Curl around local Z from the authored
# grip every time, so successive rounds never accumulate rotation.
func press_trigger(weight: float) -> void:
	const CURL := [.7, 2.0, 4.0]
	for i in 3:
		var turn := Quaternion(Vector3.BACK, deg_to_rad(CURL[i]) * weight)
		_pair.rig.set_bone_pose_rotation(_index[i], _rest[i] * turn)


func _shape_grip(peel: float, reach: float) -> void:
	var rig := _pair.rig
	# Compress across the pad without shortening the distal segment.
	for joint in _pads:
		var open := peel - reach if rig.get_bone_name(joint).ends_with("_L") else 0.0
		rig.set_bone_pose_scale(joint, Vector3(lerpf(.84, 1, open), 1, 1))
	if peel <= 0 or peel >= 1:
		return
	# Delay the outer digits and then their tips. Rejoin the authored open
	# pose before the wrist leaves the rail, also on a reverse seek.
	for i in _outer.size():
		var joint := _outer[i]
		var delay := .06 + .09 * floori(i / 3.0) + .035 * (i % 3)
		var fraction := maxf(0, (peel - delay) / (1 - delay)) / peel
		var closed := rig.get_bone_rest(joint).basis.get_rotation_quaternion()
		rig.set_bone_pose_rotation(joint, closed.slerp(rig.get_bone_pose_rotation(joint), fraction))


func _pose(weight: float) -> void:
	_tree.set("parameters/blend_position", weight)
	_tree.advance(.4)


func sample(seconds: float, empty: bool) -> void:
	var t := clampf(seconds, 0, 1.9)
	var lift := smoothstep(0, .32, t) - smoothstep(1.58, 1.9, t)
	var trigger := smoothstep(.01, .10, t) - smoothstep(1.83, 1.90, t)
	var peel := smoothstep(.10, .21, t) - smoothstep(1.78, 1.83, t)
	var reach := smoothstep(.21, .47, t) - smoothstep(1.55, 1.78, t)
	var bolt := smoothstep(1.32, 1.43, t) - smoothstep(1.43, 1.48, t) if empty else 0.0
	var travel := _travel(t)
	# A small seating impulse settles through the planted firing hand.
	var seat := smoothstep(1.20, 1.255, t) - smoothstep(1.255, 1.39, t)
	var roll := Basis(Vector3.BACK, -.82 * lift + .022 * seat)
	var offset := Vector3(.005, .078, -.10) * lift + roll.y * .008 * seat
	_pair.transform = Transform3D(roll, offset)
	_pair.rifle.get_node("Action").transform = _pair.rests.Action.translated(Vector3.BACK * .042 * bolt)
	_pair.rifle.get_node("Magazine").transform = _pair.rests.Magazine.translated(travel)
	_pose(trigger + peel + reach)
	_shape_grip(peel, reach)
	if lift == 0:
		return
	# Interpolating shoulder rotations alone swings the knuckles through
	# the receiver. Translate the whole chain so the cuff follows the wrist.
	var rig := _pair.rig
	var target := _grip.lerp(_hold, reach) + travel
	target += Vector3(-.11, -.055, -.035 * reach) * (4 * reach * (1 - reach))
	var correction := target - rig.get_bone_global_pose(_wrist).origin
	rig.set_bone_pose_position(_upper, rig.get_bone_pose_position(_upper) + correction)
	_pair.fit_support_sleeve(lift)


# Draw straight down through the lip. Exchange below frame, then approach
# from farther left and pause briefly at the well before the seating stroke.
func _travel(t: float) -> Vector3:
	var draw := smoothstep(.50, .715, t) - smoothstep(1.12, 1.23, t)
	var dip := smoothstep(.735, .89, t) - smoothstep(.89, 1.12, t)
	var arc := smoothstep(.89, 1.01, t) - smoothstep(1.01, 1.12, t)
	return Vector3(.115, -.245, .045) * dip + Vector3(-.05, 0, -.025) * arc + Vector3.DOWN * .096 * draw
