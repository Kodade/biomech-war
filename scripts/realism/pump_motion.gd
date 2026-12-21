extends "res://scripts/realism/grip_motion.gd"
## Seconds from the manager. Reserve the last 320 ms for the return stroke.
const END := 1.88
const REACH := .29
const SEAT := .74
var back := .34
var lock := .48


func _init(imported: Pair) -> void:
	super(imported, false)
	right = Pair.MARKERS.GripRight
	left = Vector3(0, -.011, -.26)
	pair.rifle.get_node("GripRight").position = right
	var grip := pair.rifle.get_node("GripLeft") as Node3D
	grip.reparent(pair.rifle.get_node("Action"), false)
	grip.position = left


static func seat(start: float, index: int, total: int) -> float:
	return start + REACH + (END-start-REACH)*(index+SEAT)/total


func pose(seconds: float, shot: float, start: float, count: int) -> void:
	var gun := pair.rifle
	# Match the two mechanical transients already in the M870 shot.
	var stroke := smoothstep(back-.18, back, shot) - smoothstep(back+.025, lock, shot)
	gun.get_node("Action").position.z = .068*stroke
	gun.get_node("Bolt").position.z = .068*stroke
	var t := seconds-start
	var reach := smoothstep(0, REACH, t) - smoothstep(END, 2.10, seconds)
	var lift := smoothstep(0, .33, t) - smoothstep(END, 2.20, seconds)
	var roll := Basis(Vector3.UP, .82*lift) * Basis(Vector3.BACK, -.20*lift) * Basis(Vector3.RIGHT, -.62*lift)
	pair.transform = Transform3D(roll, Vector3(-.084, .095, -.03)*lift)
	var phase := clampf((t-REACH)/(END-start-REACH), 0, 1)*count
	var cycle := fmod(phase, 1)
	var push := smoothstep(.04, SEAT, cycle) - smoothstep(SEAT, 1, cycle)
	var shell := gun.get_node("Shell") as Node3D
	shell.visible = phase > 0 and phase < count and cycle < SEAT
	var well: Vector3 = gun.get_node("MagWell").position
	var pickup := Vector3(-.016, -.122, -.014)
	shell.position = pickup.lerp(well, push)
	var feed := smoothstep(.56, SEAT, cycle) - smoothstep(SEAT, 1, cycle)
	# The carrier lifts the round as the thumb drives it into the tube.
	shell.position += Vector3(0, .016, -.070)*feed
	gun.get_node("Carrier").rotation.x = -.18*feed
	var support := left + Vector3.BACK*.068*stroke
	support = support.lerp(shell.position + Vector3(.021, -.022, -.024+.039*feed), reach)
	var open := 4*reach*(1-reach)
	support += Vector3(-.085, -.066, 0)*open
	tree.set("parameters/blend_position", lift+open)
	tree.advance(.4)
	place("R", right, 0)
	place("L", support, 0, -4)
	pair.fit_support_sleeve(lift)
