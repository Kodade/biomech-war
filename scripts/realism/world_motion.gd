extends "res://scripts/characters/limb_motion.gd"
## Cosmetic ground contacts. Physics samples only static terrain. Render
## ticks (including remote interpolation) never query the physics server.
var detail := 0.0
var pelvis := 0.0
var twist := 0.0
var air := 0.0
var landing := 0.0
var _planes := {}
var _actor: Node3D
var _inverse := Basis.IDENTITY
var _support := Plane()
var _sample_position := Vector3.ZERO
var _refresh := 0
var _crouch := 0.0
var _heights := Vector2.ZERO
var _weights := Vector2.ZERO
var _normals := [Vector3.UP, Vector3.UP]
var _missing := 0.0
var _grounded := false
var _dt := 0.0
var _grade := Vector3.UP


func probe(actor: Node3D, left: Node3D, right: Node3D) -> void:
	var camera := actor.get_viewport().get_camera_3d()
	_actor = actor
	detail = 0.0
	_planes.clear()
	if not camera or camera.global_position.distance_squared_to(actor.global_position) > 24 * 24:
		_support = Plane()
		_refresh = 0
		return
	detail = 1.0 - smoothstep(8, 18, camera.global_position.distance_to(actor.global_position))
	# Beyond ankle detail, share one static support sample across both
	# boots and six physics ticks. Refresh early after a large move.
	if detail == 0 and _refresh > 0 and actor.global_position.distance_squared_to(_sample_position) < .09:
		_refresh -= 1
		return
	_support = Plane()
	_refresh = 5 if detail == 0 else 0
	_sample_position = actor.global_position
	var space := actor.get_world_3d().direct_space_state
	var scale := actor.global_basis.x.length()
	var exclude: Array[RID] = []
	if actor.get_parent() is CollisionObject3D:
		exclude.append(actor.get_parent().get_rid())
	for foot in [left, right] if detail > 0 else [actor]:
		var point: Vector3 = foot.global_position
		point.y = actor.global_position.y
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .32 * scale,
				point - Vector3.UP * .32 * scale, 1, exclude)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.y < .7:
			continue
		var plane := Plane(hit.normal, hit.position)
		if foot == actor:
			_support = plane
		else:
			_planes[foot] = plane


func settle(delta: float, aim: float, phase: float, moving: float, vertical: float) -> void:
	_dt = delta
	if _actor:
		_inverse = _actor.global_basis.orthonormalized().transposed()
		_crouch = clampf((1.0 - _actor.scale.y / _actor.scale.x) * 3.0, 0, 1)
	twist = lerpf(twist, (.12 + .065 * sin(phase) * moving) * (1.0 - aim), 1.0 - exp(-6 * delta))
	# Both probes missing after takeoff distinguishes flight from a step
	# edge. Empty preview worlds never acquire a ground contact.
	var supported := false
	for plane: Plane in _planes.values():
		if plane.distance_to(_actor.global_position) < .13 * _actor.global_basis.x.length():
			supported = true
	if supported:
		if _missing > .09:
			landing = air
		_grounded = true
		_missing = 0
	elif detail == 0 or absf(vertical) > 1:
		_grounded = false
		_missing = 0
	elif _grounded:
		_missing += delta
	air = move_toward(air, detail if _missing > .035 else 0.0, delta * 9)
	landing = move_toward(landing, 0, delta * 4)
	# A crouched rig already has bent legs. Lowering the hips again
	# drives the trailing knee into an uphill ramp.
	var lower := minf(0, minf(_heights.x * _weights.x, _heights.y * _weights.y))
	pelvis = lerpf(pelvis, maxf(-.085, lower) * (1 - _crouch) - .063 * landing, 1 - exp(-19 * delta))


# Outside probe range, infer the along-track incline from displacement.
# Ignore teleports, jumps and stationary poses without a reliable direction.
func estimate_grade(travel: Vector3, rise: float) -> void:
	_grade = Vector3.UP
	if detail > 0 or not _support.normal.is_zero_approx() or travel.is_zero_approx():
		return
	var slope := rise / travel.length()
	if absf(slope) <= .7:
		_grade = (Vector3.UP - travel.normalized() * slope).normalized()


# Keep a slow walk low. The original step height returns by crouch speed
# (3.6 m/s), so standard movement is unchanged.
func step_height(speed: float, run: float) -> float:
	return super(speed, run) * lerpf(.6, 1, smoothstep(2, 3.6, speed))


func contact(
	side: int, foot: Node3D, target: Vector3, swing: float, weight: float, toe: Basis, floor_y: float
) -> Transform3D:
	var i := 0 if side < 0 else 1
	# Retain the crouched stance offset that the stride blends away.
	target.z -= .134 * _crouch * weight * .85
	# Shorten the back of the crouched stride. With a low hip, a trailing
	# ankle pushes the guard through the floor even when its pivot clears.
	target.z = lerpf(target.z, minf(target.z, -.12 + .28 * target.z), _crouch)
	var normal := Vector3.UP
	var height := 0.0
	# Remote interpolation can move and turn the rig after physics.
	# Reproject the world plane at the pose actually being drawn.
	var plane: Plane = _planes.get(foot, _support)
	var sampled := not plane.normal.is_zero_approx()
	if sampled:
		# The body root cancels the rig's vertical crouch scale.
		normal = _inverse * plane.normal
		var d := -plane.distance_to(_actor.global_position) / _actor.global_basis.x.length()
		height = clampf((d - normal.x * target.x - normal.z * target.z) / normal.y, -.18, .22)
	# Track a continuous ramp directly once aligned. Dampen abrupt changes
	# across different surfaces so a seam cannot snap the ankle.
	var blend := 1.0 - exp(-32 * _dt)
	# Smooth changes in terrain, not changes in the character's yaw.
	var world_normal := plane.normal if sampled else Vector3.UP
	if absf(height - _heights[i]) < .035 and world_normal.dot(_normals[i]) > .999:
		blend = 1.0
	_heights[i] = lerpf(_heights[i], height, blend)
	_normals[i] = _normals[i].lerp(world_normal, blend).normalized()
	# Roll off the ball, then clear the slope before the return stroke.
	var release := smoothstep(0, .34, swing) * (1.0 - smoothstep(.72, 1, swing)) * weight
	# Keep a planted sole flush on a slope even as secondary detail fades.
	var alignment := 1.0 if sampled and normal.y < .999999 else detail
	_weights[i] = alignment * (1 - release) * (1 - air)
	var up := Vector3.UP.lerp(_inverse * _normals[i], _weights[i]).normalized()
	target.y += _heights[i] * _weights[i] + SOLE * (1.0 / up.y - 1)
	target.y += air * (.14 + .045 * side)
	target.z += air * .115 * side
	var orientation := Basis(Quaternion(Vector3.UP, up)) * toe
	# Fade ankle alignment and release the plant independently of clearance.
	# Project the boot's sole bounds onto the slope in boot space. Only lift
	# when the lowest corner would cross the floor or graze it in swing.
	if detail == 0 and not sampled:
		normal = _grade
		height = -(normal.x * target.x + normal.z * target.z) / normal.y
	if normal.y < .999999:
		var n := orientation.transposed() * normal
		# FieldSuit.boot extends 82 mm sideways, 205 forward and 95 back.
		var depth := SOLE * n.y + .082 * absf(n.x) + maxf(.205 * n.z, -.095 * n.z)
		var minimum := floor_y + height + depth / normal.y
		target.y = maxf(target.y, minimum + .065 * sin(PI * swing) * weight)
	return Transform3D(orientation, target)


func grip(arm: Node3D, forearm: Node3D, hand: Node3D, prop: Transform3D, anchor: Vector3, side: int, pistol: bool) -> void:
	var pole := Vector3(side * (.32 if pistol else .58), -1, .24)
	_solve(arm, forearm, hand, prop * anchor, pole, ARM, prop.basis)
