extends "res://scripts/realism/grip_motion.gd"
## Seekable fractions of the slot clock. The hand travels outside the receiver.
const CUES := {"release": .25, "out": .36, "seat": .63, "bolt": .85, "grip": .96}


var mp5: bool


func _init(imported: Pair, compact: bool) -> void:
	super(imported, false)
	mp5 = compact
	var gun := pair.rifle
	right = Vector3(0, -.075, .072) if mp5 else Pair.MARKERS.GripRight
	left = Vector3(0, .003, -.166) if mp5 else Vector3(0, .006, -.244)
	gun.get_node("GripRight").position = right
	gun.get_node("GripLeft").position = left


func pose(t: float, shot: float, empty: bool) -> void:
	var gun := pair.rifle
	# Roll back toward the support hand for the final charging stroke.
	var lift := smoothstep(0, .18, t) - smoothstep(.84, 1, t)
	var seat := smoothstep(.60, .63, t) - smoothstep(.63, .71, t)
	var grasp := 0.0
	var pull := 0.0
	if empty:
		grasp = smoothstep(.64, .76, t) - smoothstep(.85, .96, t)
		pull = smoothstep(.76, .82, t) - smoothstep(.82, .85, t)
	var roll := Basis(Vector3.BACK, (-.62 if mp5 else -.78)*lift + .025*seat + (.43 if mp5 else .86)*grasp)
	pair.transform = Transform3D(roll, Vector3(-.018, .073, -.092)*lift + roll.y*.007*seat)

	# The wrist follows the magazine until the seating impulse ends.
	var reach := smoothstep(.07, .25, t) - smoothstep(.64, .80 if empty else .96, t)
	var draw := smoothstep(.26, .36, t) - smoothstep(.55, .63, t)
	var dip := smoothstep(.36, .45, t) - smoothstep(.45, .55, t)
	var mag := gun.get_node("Magazine") as Node3D
	mag.position = Vector3.DOWN*.094*draw + Vector3(.056, -.235, .01)*dip
	var hold := Vector3(.014, -.121, -.079) if mp5 else Vector3(0, -.119, -.051)
	var support := left.lerp(hold, reach) + mag.position
	support += Vector3(-.102, -.046, 0) * (4*reach*(1-reach))

	# The charging handle only travels on empty reloads.
	var action := gun.get_node("Action") as Node3D
	action.position.z = (.063 if mp5 else .042)*pull
	var cycle := shot / (.067 if mp5 else .115)
	var stroke := smoothstep(0, .4, cycle) - smoothstep(.44, 1, cycle)
	gun.get_node("Bolt").position.z = (.044 if mp5 else .063)*maxf(stroke, pull)
	var latch := Vector3(-.037, .034, -.137) if mp5 else Vector3(-.028, .034, .135)
	support = support.lerp(latch + action.position + Vector3(-.033 if mp5 else -.030, .023, 0), grasp)
	support.x -= .092 * 4*grasp*(1-grasp)

	var trigger := smoothstep(0, .07, t) - smoothstep(.96, 1, t)
	var open := maxf(4*reach*(1-reach)*(1-grasp), 4*grasp*(1-grasp))
	tree.set("parameters/blend_position", trigger + open)
	tree.advance(.4)
	place("R", right, 2 if mp5 else 0, 8 if mp5 else 0)
	place("L", support, lerpf(114 if mp5 else 106, 0, grasp)*reach, 14 if mp5 else -4)
	pair.fit_support_sleeve(lift)
