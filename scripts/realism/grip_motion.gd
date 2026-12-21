extends RefCounted
## Sample the imported fingers first, then place each chain about its grip.
## Coordinates below are in weapon metres, independent of skin and body.
const Pair := preload("res://scripts/realism/rifle_pair.gd")
var pair: Pair
var pistol: bool
var tree := AnimationTree.new()
var right: Vector3
var left: Vector3


func _init(imported: Pair, sidearm: bool) -> void:
	pair = imported
	pistol = sidearm
	right = Vector3(.001, -.064, .057) if pistol else Vector3(0, -.073, .138)
	left = Vector3(.0075, -.079, .0495) if pistol else Vector3(0, -.002, -.216)
	for side in ["GripLeft", "GripRight"]:
		if pair.rifle.has_node(side):
			continue
		var marker := Marker3D.new()
		marker.name = side
		marker.position = left if side == "GripLeft" else right
		pair.rifle.add_child(marker)
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0
	space.max_space = 3
	space.sync = true
	for label in ["Grip", "StraightTrigger", "Release", "Open"]:
		var node := AnimationNodeAnimation.new()
		node.animation = label
		space.add_blend_point(node, space.get_blend_point_count(), -1, label)
	tree.tree_root = space
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.anim_player = ^"../AnimationPlayer"
	pair.arms.add_child(tree)
	tree.active = true
	tree.advance(0)


# Keep the cuff on the wrist. Counter-rotate at the wrist so the elbow
# can stay below the camera while the support palm turns upright.
func place(side: String, target: Vector3, angle: float, bend := 0.0) -> void:
	var rig := pair.rig
	var upper := rig.find_bone("Upper_" + side)
	var wrist := rig.find_bone("Wrist_" + side)
	var pivot: Vector3 = Pair.MARKERS.GripLeft if side == "L" else Pair.MARKERS.GripRight
	var hand := rig.get_bone_global_pose(wrist)
	var arm := rig.get_bone_global_pose(upper)
	var turn := Basis(Vector3.RIGHT, deg_to_rad(angle))
	var elbow := Basis(Vector3.RIGHT, deg_to_rad(bend))
	arm.origin = target + turn * (hand.origin - pivot) + elbow * (arm.origin - hand.origin)
	arm.basis = elbow * arm.basis
	hand.origin = target + turn * (hand.origin - pivot)
	hand.basis = turn * hand.basis
	rig.set_bone_global_pose(upper, arm)
	rig.set_bone_global_pose(wrist, hand)


func sample(t: float, shot: float, empty: bool) -> void:
	var lift := smoothstep(0, .19, t) - smoothstep(.79, 1, t)
	var reach := smoothstep(.09, .29, t) - smoothstep(.71, .93, t)
	if not pistol:
		# Return to the stock before the firing hand operates the bolt.
		reach = smoothstep(.09, .29, t) - smoothstep(.70, .78, t)
	var loose := 4 * reach * (1 - reach)
	var draw := smoothstep(.3, .42, t) - smoothstep(.57, .70, t)
	var dip := smoothstep(.42, .50, t) - smoothstep(.50, .57, t)
	var roll := -.52 if pistol else .52
	pair.transform = Transform3D(Basis(Vector3.BACK, roll * lift), Vector3(-.04, .086, -.065)*lift)
	var action := pair.rifle.get_node("Action") as Node3D
	var mag := pair.rifle.get_node("Magazine") as Node3D
	var travel := Vector3(0, -.11, .036) if pistol else Vector3.DOWN*.065
	mag.position = travel * draw + Vector3(-.045, -.18, .02) * dip
	var hold := Vector3(.010, -.161, .086) if pistol else Vector3(.011, -.052, -.03)
	var support := left.lerp(hold, reach) + mag.position + Vector3(-.083, -.02, 0)*loose
	var trigger := smoothstep(0, .08, t) - smoothstep(.94, 1, t)
	var weight := trigger + loose
	var firing := right
	var grasp := 0.0
	var angle := 4.0 if pistol else -2.0
	if pistol:
		var stroke := smoothstep(0, .04, shot) - smoothstep(.047, .106, shot)
		if empty:
			stroke = 1 - smoothstep(.71, .77, t)
		action.position = Vector3.BACK * .038 * stroke
		var hammer := pair.rifle.get_node("Hammer") as Node3D
		hammer.position.y = .008 - .014 * stroke
		hammer.rotation_degrees.x = 55 + 33 * stroke
	else:
		# Unlock and cam the handle up before extracting. Hold the knob
		# through the forward stroke, then close before leaving the bolt.
		var cycle := shot if t == 0 or shot < 1.12 else (t-.78)*5.2
		var unlock := smoothstep(.22, .34, cycle) - smoothstep(.74, .86, cycle)
		var pull := smoothstep(.34, .49, cycle) - smoothstep(.58, .74, cycle)
		grasp = smoothstep(.055, .22, cycle) - smoothstep(.86, 1.12, cycle)
		var turn := Basis(Vector3.BACK, .86*unlock)
		var axis := Vector3(.01, .024, 0)
		action.transform = Transform3D(turn, axis - turn*axis + Vector3.BACK*.083*pull)
		var knob: Vector3 = action.transform * action.get_node("BoltKnob").position
		# Free the thumb behind the grip before sweeping out and up.
		var swing := smoothstep(.18, 1, grasp)
		firing = right.lerp(knob + Vector3(.017, -.014, .004), swing)
		firing.x += .074 * 4 * swing * (1 - swing)
		angle += 22 * swing
		weight = maxf(weight, 4 * grasp * (1-grasp))
	tree.set("parameters/blend_position", weight)
	tree.advance(.4)
	place("R", firing, angle)
	if grasp > 0:
		var free := smoothstep(0, .18, grasp) - smoothstep(.42, .8, grasp)
		var base := pair.rig.find_bone("Thumb1_R")
		var opened := pair.rig.get_bone_global_pose(base)
		opened.basis = Basis(Vector3.RIGHT, .26 * free) * Basis(Vector3.UP, .95 * free) * opened.basis
		pair.rig.set_bone_global_pose(base, opened)
		# Uncurl the pads before sliding the hand sideways off the stock.
		for digit in ["Middle1_R", "Ring1_R", "Little1_R"]:
			var knuckle := pair.rig.find_bone(digit)
			var pad := pair.rig.get_bone_global_pose(knuckle)
			pad.basis = Basis(Vector3.UP, -.13 * free) * pad.basis
			pair.rig.set_bone_global_pose(knuckle, pad)
		# Hook the index around the handle instead of pointing past the scope.
		for digit in ["Index1_R", "Index2_R", "Index3_R"]:
			var bone := pair.rig.find_bone(digit)
			var finger := pair.rig.get_bone_global_pose(bone)
			finger.basis = Basis(Vector3.RIGHT, -.35*grasp) * Basis(Vector3.UP, .58*grasp) * finger.basis
			pair.rig.set_bone_global_pose(bone, finger)
	place("L", support, lerpf(72, 85, reach) if pistol else 0.0, 22 if pistol else 0)
	if pistol:
		_brace()
		_press_trigger(shot, trigger)
		# Lay the support thumb forward alongside the frame.
		var thumb := pair.rig.find_bone("Thumb1_L")
		var pose := pair.rig.get_bone_global_pose(thumb)
		pose.basis = Basis(Vector3.BACK, -.18*(1-reach)) * Basis(Vector3.RIGHT, -.80*(1-reach)) * pose.basis
		pair.rig.set_bone_global_pose(thumb, pose)
		pair.fit_support_sleeve(1)


# Crown the web of the firing hand above the backstrap and stack both
# thumbs forward on the left side. Preserve the imported phalanx lengths.
func _brace() -> void:
	var rig := pair.rig
	# Wrap the heel of the palm around the backstrap while the fingers
	# stay seated on the front strap.
	var fingers := {}
	for digit in ["Index1_R", "Middle1_R", "Ring1_R", "Little1_R"]:
		var index := rig.find_bone(digit)
		fingers[index] = rig.get_bone_global_pose(index)
	var wrist := rig.find_bone("Wrist_R")
	var hand := rig.get_bone_global_pose(wrist)
	var turn := Basis(Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-18)), deg_to_rad(-24))
	hand.basis = turn * hand.basis
	var target := Vector3(.024, -.052, .129)
	var upper := rig.find_bone("Upper_R")
	rig.set_bone_pose_position(upper, rig.get_bone_pose_position(upper) + target - hand.origin)
	hand.origin = target
	rig.set_bone_global_pose(wrist, hand)
	for index in fingers:
		rig.set_bone_global_pose(index, fingers[index])
	var goals := [Vector3(-.017, -.027, .093), Vector3(-.033, -.024, .068), Vector3(-.035, -.022, .040)]
	for i in 3:
		var joint := rig.find_bone("Thumb%d_R" % (i+1))
		var pose := rig.get_bone_global_pose(joint)
		if i == 0:
			pose.origin = Vector3(.004, -.044, .108)
		var direction := pose.origin.direction_to(goals[i])
		pose.basis = Basis(Quaternion(pose.basis.y.normalized(), direction)) * pose.basis
		rig.set_bone_global_pose(joint, pose)


# Bend the three index joints toward the shoe. The imported straight
# index takes over again as the hand clears the guard for a reload.
func _press_trigger(shot: float, release: float) -> void:
	var press := 1.0 - smoothstep(.055, .15, shot)
	var shoe := pair.rifle.get_node("Trigger") as Node3D
	shoe.position.z = .011 + .0021 * press
	var goals := [Vector3(.032, -.028, .012), Vector3(.014, -.028, -.004),
			Vector3(-.003, -.028, -.001)]
	for i in 3:
		var joint := pair.rig.find_bone("Index%d_R" % (i + 1))
		var pose := pair.rig.get_bone_global_pose(joint)
		var goal: Vector3 = goals[i] + Vector3.BACK * press * .0025 * i / 2
		var turn := Quaternion(pose.basis.y.normalized(), pose.origin.direction_to(goal))
		pose.basis = Basis(turn.slerp(Quaternion.IDENTITY, release)) * pose.basis
		pair.rig.set_bone_global_pose(joint, pose)
