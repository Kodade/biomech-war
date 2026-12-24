extends RefCounted
## Pose two rigid segments in their parent's coordinates. Bend the knee
## forward or elbow down using a pole (the preferred side of the triangle).
const LEG := 0.45
const ARM := 0.31
const SOLE := 0.09
var _phase := 0.0
var _stride := Vector3.ZERO
var _period := 0.78


func _solve(
	upper: Node3D, lower: Node3D, tip: Node3D, goal: Vector3, pole: Vector3, length: float, orientation: Basis
) -> void:
	var reach := goal - upper.position
	var axis := reach.normalized()
	var half := minf(reach.length() * .5, length - .00001)
	var bend := sqrt(maxf(0, length * length - half * half))
	var joint := axis * half + pole.slide(axis).normalized() * bend
	# The rest pose points down each bone's local Y axis.
	upper.basis = Basis(Quaternion(Vector3.DOWN, joint.normalized()))
	var end := Basis(Quaternion(Vector3.DOWN, (axis * half * 2 - joint).normalized()))
	lower.basis = upper.basis.transposed() * end
	tip.basis = end.transposed() * orientation


func hold(upper: Node3D, lower: Node3D, hand: Node3D, prop: Transform3D, side: int, compact: bool) -> void:
	var anchor := Vector3(.017, -.065, .067)
	if side < 0:
		anchor = Vector3(-.04, -.052, -.17) if not compact else Vector3(-.05, -.07, 0)
	_solve(upper, lower, hand, prop * anchor, Vector3(side * .58, -1, .24), ARM, prop.basis)


## Integrate travel once for both feet. Shorten the support interval as
## speed rises so the return stroke gains flight time during a sprint.
func advance(delta: float, velocity: Vector3, phase: float, rate: float) -> void:
	_stride = _stride.lerp(velocity, 1.0 - exp(-17.0 * delta))
	_period = TAU / rate
	_phase = fposmod(phase / TAU - .14, 1.0)


func contact(_side: int, _foot: Node3D, target: Vector3, _swing: float, _weight: float, toe: Basis, _floor_y: float) -> Transform3D:
	return Transform3D(toe, target)


## Ankle rise at mid-swing, in meters.
func step_height(_speed: float, run: float) -> float:
	return lerpf(.094, .238, run)


func step(
	thigh: Node3D, shin: Node3D, foot: Node3D, side: int, hip: float, floor_y: float, crouch: float, fall := 0.0, hip_z := 0.0
) -> void:
	var t := fposmod(_phase + (.5 if side > 0 else 0.0), 1.0)
	var speed := _stride.length()
	var weight := smoothstep(0, .9, speed)
	var run := smoothstep(1.8, 6, speed)
	var distance := maxf(.001, speed * _period)
	var contact := minf(.56, .468 / distance)
	var swing := clampf((t - contact) / (1 - contact), 0, 1)
	var travel := (.5 - t / contact) if t < contact else (smoothstep(0, 1, swing) - .5)
	var lift := sin(PI * swing) * weight
	var stance := Vector3(side * (.047 + .045 * crouch), 0, side * .068 - .134 * crouch)
	var target := Vector3(thigh.position.x, floor_y + SOLE, 0) + stance * (1.0 - weight * .85)
	var slide := _stride.normalized() * distance * contact * travel
	# A sidestep widens and gathers. Never let the boots cross.
	slide.x = side * maxf(-.022, side * slide.x)
	target += slide
	target.y += lift * step_height(speed, run) * (1.0 - .38 * crouch)
	thigh.position = Vector3(thigh.position.x, hip, fall + hip_z)
	target.z += fall * (.12 + side * .09)
	var toe := Basis.from_euler(Vector3(-lift * (.26 + .61 * run) * (1 - swing), -side * .14, 0))
	var plant := contact(side, foot, target, swing, weight, toe, floor_y)
	_solve(thigh, shin, foot, plant.origin, Vector3(side * (.13 + .16 * crouch), 0, -1), LEG, plant.basis)
