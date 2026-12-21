extends RefCounted
## One unit of phase per boot plant. Start halfway through the first step.
var phase := 0.5
var _weight := 0.0
var _side := 0.0
var _dip := 0.0
var _aim := 1.0


## Advance only in physics. The caller supplies actual horizontal displacement
## in body space, so pushing against a wall cannot keep the boots playing.
func advance(delta: float, travel: Vector3, grounded: bool, landing: float,
		walk_speed: float, sprint_speed: float, crouched: bool) -> bool:
	var distance := Vector2(travel.x, travel.z).length() if grounded else 0.0
	var speed := distance / delta
	var run := smoothstep(walk_speed, sprint_speed, speed)
	var pace := minf(speed / walk_speed, 1.0) + 0.4 * run
	var blend := 1.0 - exp(-10.0 * delta)
	_weight = lerpf(_weight, pace * (0.8 if crouched else 1.0), blend)
	var strafe := clampf(travel.x / (delta * walk_speed), -1, 1) if grounded else 0.0
	_side = lerpf(_side, strafe, blend)
	_dip *= exp(-10.0 * delta)
	if landing > 0.0:
		# The landing sound already supplies this contact.
		phase = floorf(phase)
		_dip = 0.009 * minf(landing / 10.0, 1.0)
		return false

	# Match the old full-speed cadence, stretching time at low stick input.
	var spacing := 2.09 if crouched else lerpf(2.79, 2.94, run)
	var previous := floorf(phase)
	phase = fmod(phase + distance / spacing, 2.0)
	return previous != floorf(phase)


## Sample once per presentation frame. The hands bottom out 10% of a
## step after the boot lands. Only the pair moves, never the shot origin.
func carry(delta: float, aiming: bool) -> Vector3:
	_aim = lerpf(_aim, 0.0 if aiming else 1.0, 1.0 - exp(-22.0 * delta))
	var angle := PI * (phase - 0.1)
	var x := -0.003 * sin(angle) * _weight - 0.002 * _side
	var y := -0.0035 * cos(2.0 * angle) * _weight - _dip
	return Vector3(x, y, 0.0) * _aim
