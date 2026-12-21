extends "res://scripts/characters/limb_motion.gd"
## Cosmetic ground contacts. Physics samples only static terrain. Render
## ticks (including remote interpolation) never query the physics server.
var detail := 0.0
var pelvis := 0.0
var twist := 0.0
var air := 0.0
var landing := 0.0
var _planes := {}
var _heights := Vector2.ZERO
var _weights := Vector2.ZERO
var _normals := [Vector3.UP, Vector3.UP]
var _missing := 0.0
var _grounded := false
var _dt := 0.0
var _grade := Vector3.UP


func probe(actor: Node3D, left: Node3D, right: Node3D) -> void:
	var camera := actor.get_viewport().get_camera_3d()
	detail = 0.0
	_planes.clear()
	if not camera:
		return
	detail = 1.0 - smoothstep(8, 18, camera.global_position.distance_to(actor.global_position))
	if detail <= 0:
		return
	var space := actor.get_world_3d().direct_space_state
	var scale := actor.global_basis.x.length()
	var inv := actor.global_basis.orthonormalized().transposed()
	var exclude: Array[RID] = []
	if actor.get_parent() is CollisionObject3D:
		exclude.append(actor.get_parent().get_rid())
	for foot in [left, right]:
		var point: Vector3 = foot.global_position
		point.y = actor.global_position.y
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .32 * scale,
				point - Vector3.UP * .32 * scale, 1, exclude)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.y < .7:
			continue
		var normal: Vector3 = inv * hit.normal
		var local: Vector3 = inv * (hit.position - actor.global_position) / scale
		_planes[foot] = Plane(normal, local)


func settle(delta: float, aim: float, phase: float, moving: float, vertical: float) -> void:
	_dt = delta
	twist = lerpf(twist, (.12 + .065 * sin(phase) * moving) * (1.0 - aim), 1.0 - exp(-6 * delta))
	# Both probes missing after takeoff distinguishes flight from a step
	# edge. Empty preview worlds never acquire a ground contact.
	var supported := false
	for plane: Plane in _planes.values():
		if plane.d > -.13:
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
	var lower := minf(0, minf(_heights.x * _weights.x, _heights.y * _weights.y))
	pelvis = lerpf(pelvis, maxf(-.085, lower) - .063 * landing, 1 - exp(-19 * delta))


# Outside probe range, infer the along-track incline from displacement.
# Ignore teleports, jumps and stationary poses without a reliable direction.
func estimate_grade(travel: Vector3, rise: float) -> void:
	_grade = Vector3.UP
	if detail > 0 or travel.is_zero_approx():
		return
	var slope := rise / travel.length()
	if absf(slope) <= .7:
		_grade = (Vector3.UP - travel.normalized() * slope).normalized()


func contact(
	side: int, foot: Node3D, target: Vector3, swing: float, weight: float, toe: Basis, floor_y: float
) -> Transform3D:
	var i := 0 if side < 0 else 1
	var normal := Vector3.UP
	var height := 0.0
	if _planes.has(foot):
		var plane: Plane = _planes[foot]
		normal = plane.normal
		height = clampf((plane.d - normal.x * target.x - normal.z * target.z) / normal.y, -.18, .22)
	# Track a continuous ramp directly once aligned. Dampen abrupt changes
	# across different surfaces so a seam cannot snap the ankle.
	var blend := 1.0 - exp(-32 * _dt)
	if absf(height - _heights[i]) < .035 and normal.dot(_normals[i]) > .999:
		blend = 1.0
	_heights[i] = lerpf(_heights[i], height, blend)
	_normals[i] = _normals[i].lerp(normal, blend).normalized()
	# Roll off the ball, then clear the slope before the return stroke.
	var release := smoothstep(0, .34, swing) * (1.0 - smoothstep(.72, 1, swing)) * weight
	_weights[i] = detail * (1 - release) * (1 - air)
	var up := Vector3.UP.lerp(_normals[i], _weights[i]).normalized()
	target.y += _heights[i] * _weights[i] + SOLE * (1.0 / up.y - 1)
	target.y += air * (.14 + .045 * side)
	target.z += air * .115 * side
	var orientation := Basis(Quaternion(Vector3.UP, up)) * toe
	# Fade ankle alignment and release the plant independently of clearance.
	# Project the boot's sole bounds onto the slope in boot space. Only lift
	# when the lowest corner would cross the floor or graze it in swing.
	if detail == 0:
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
