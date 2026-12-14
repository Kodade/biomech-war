extends "res://scripts/server_lab/parts.gd"
## North Server Lab. Purely visual, with local deterministic variation.
const FRAME := Color("626969")
const CASE := Color("37454b")
const DARK := Color("192026")
const STEEL_EDGE := Color("afb6b3")
const AMBER := Color("e28a31")
const PALE := Color("e6e1cb")
const ICE := Color("b3f5ff")
const HEAT := Color("ffb049")
const RED := Color("ff3615")
var rng := RandomNumberGenerator.new()


func build(quality: String) -> void:
	rng.seed = 704
	_shell()
	_air_return()
	for i in Layout.RACKS.size():
		_bank(Layout.RACKS[i], i)
	_overhead()
	_failure()
	_service_details()
	finish()
	_lighting(quality)


func _shell() -> void:
	# Thin finishes over existing collision planes, inset from the door openings.
	box(Vector3(0, 0.005, 16.45), Vector3(35.38, 0.014, 14.34), PALE, FLOOR)
	box(Vector3(0, 4.49, 16.45), Vector3(35.38, 0.03, 14.34), FRAME)
	box(Vector3(0, 2.32, 23.59), Vector3(35.38, 4.36, 0.06), PALE, PLASTER)
	for side in [-1, 1]:
		for span in [Vector2(1.6, 9.4), Vector2(12.6, 17.7)]:
			var x: float = side * (span.y + span.x) / 2.0
			box(Vector3(x, 2.25, 9.31), Vector3(span.y - span.x, 4.5, 0.04), PALE, PLASTER)
		for span in [Vector2(9.3, 12.4), Vector2(15.6, 23.55)]:
			box(Vector3(side * 17.68, 2.25, (span.x + span.y) * 0.5),
				Vector3(0.04, 4.5, span.y - span.x), PALE, PLASTER)
		for n in 14:
			var drain := Vector3(1.83 * side, 0.018, 9.9 + n)
			box(drain, Vector3(0.29, 0.01, 0.994), DARK, GRILLE)
			for edge in [-1, 1]:
				box(drain + Vector3(0.145 * edge, 0.005, 0), Vector3(0.016, 0.01, 1), FRAME)
			for j in 12:
				box(drain + Vector3(0, 0.008, j / 12.0 - 0.46), Vector3(0.28, 0.008, 0.034), FRAME)
		for x in [3.4, 8.7, 13.1, 16.8]:
			for z in [9.42, 23.46]:
				var pos := Vector3(side * x, 2.25, z)
				box(pos, Vector3(0.26, 4.48, 0.19), CASE)
				for y in [-1.9, 0.0, 1.9]:
					box(pos + Vector3.UP * y, Vector3(0.34, 0.12, 0.23), FRAME)
		for z in [11, 16, 21]:
			box(Vector3(side * 9, 4.32, z), Vector3(17.8, 0.25, 0.17), CASE)
			box(Vector3(side * 9, 4.19, z), Vector3(17.8, 0.04, 0.32), FRAME)
	for x in [-11, 0, 11]:
		_portal(x, 9.34, "07   /   CONTAINMENT" if x == 0 else "ACCESS   /   %02d" % (1 if x < 0 else 2))
	_portal(0, 6.34, "AIRLOCK")
	for x in [-6, 6]:
		stencil(Vector3(x, 2.3, 9.36), "07", 1.32, Color("343535"))
		stencil(Vector3(x, 1.60, 9.36), "ISOLATION   ZONE", 0.16, DARK)


func _portal(x: float, z: float, title: String) -> void:
	for side in [-1, 1]:
		var post := Vector3(x + side * 1.89, 0, z)
		box(post + Vector3.UP * 1.55, Vector3(0.57, 3.1, 0.16), FRAME)
		box(post + Vector3(side * -0.19, 1.51, 0.12), Vector3(0.16, 3, 0.14), DARK)
		box(post + Vector3(side * -0.19, 1.93, 0.196), Vector3(0.039, 1.6, 0.02), ICE, LAMP)
		for y in [0.31, 0.56, 0.81]:
			box(post + Vector3(0.04 * side, y, 0.09), Vector3(0.32, 0.105, 0.025), AMBER, STEEL, Vector3(0, 0, side * 0.46))
	box(Vector3(x, 3.77, z), Vector3(3.2, 1.45, 0.07), PALE, PLASTER)
	box(Vector3(x, 3.38, z + 0.12), Vector3(4.42, 0.73, 0.32), CASE)
	box(Vector3(x, 3.38, z + 0.29), Vector3(3.98, 0.53, 0.04), DARK)
	stencil(Vector3(x, 3.4, z + 0.33), title, 0.32, PALE)
	box(Vector3(x, 3.73, z + 0.36), Vector3(2.7, 0.046, 0.04), HEAT, LAMP)


func _air_return() -> void:
	# The rear view gets a service wall with paired extraction fans and a return main.
	for side in [-1, 1]:
		var fan := Vector3(side * 4.92, 2.48, 23.44)
		box(fan, Vector3(2.39, 2.41, 0.20), CASE)
		pipe(fan, fan + Vector3.FORWARD * 0.12, 1.04, DARK, RUBBER)
		for j in 10:
			var angle := j * TAU / 10
			var radial := Vector3(cos(angle), sin(angle), 0)
			box(fan + radial * 0.56 + Vector3.FORWARD * 0.145, Vector3(0.84, 0.25, 0.044),
				FRAME, STEEL, Vector3(0.28, 0, angle + 0.18))
		pipe(fan, fan + Vector3.FORWARD * 0.24, 0.25, FRAME)
		for j in range(-10, 11):
			box(fan + Vector3(0, j * 0.098, -0.26), Vector3(2.12, 0.022, 0.047), DARK)
		for j in 3:
			var y := 0.5 + j * 0.26
			pipe(Vector3(0, y, 23.31), Vector3(17.6 * side, y, 23.31), 0.108, AMBER if j == 1 else FRAME)
	stencil(Vector3(0, 2.45, 23.53), "NORTH  /  SERVER LAB", 0.46, DARK, PI)
	stencil(Vector3(0, 1.91, 23.53), "COOLING CIRCUIT    04     •     RETURN", 0.16, DARK, PI)


func _bank(center: Vector3, index: int) -> void:
	# Close the volume inside its original 4 × 2.4 × 1 m collision envelope.
	box(center + Vector3.UP * 1.2, Vector3(3.98, 2.38, 0.84), DARK)
	for y in [0.11, 2.31]:
		box(center + Vector3.UP * y, Vector3(4, 0.18, 1), FRAME)
	for side in [-1, 1]:
		var end := center + Vector3(side * 1.98, 1.2, 0)
		box(end, Vector3(0.04, 2.09, 0.94), CASE)
		for j in 12:
			box(end + Vector3(side * 0.025, j * 0.043 + 0.19, 0), Vector3(0.018, 0.024, 0.66), DARK)
		var face := center + Vector3(0, 0, side * 0.44)
		for j in 6:
			box(face + Vector3((j - 2.5) * 0.786, 1.21, 0), Vector3(0.045, 2.1, 0.10), STEEL_EDGE)
		for j in 5:
			var pos := face + Vector3((j - 2) * 0.786, 0, 0)
			var broken: bool = index == 4 and j == 3 and side == 1
			if index >= 4 and side == 1:
				_blades(pos, broken)
				var tag := ("N" if index == 4 else "C") + "-0" + str(j + 1)
				stencil(pos + Vector3(0, 2.31, 0.065), tag, 0.135, PALE)
			else:
				_service_door(pos, side)
	# Offset risers connect to the cross tray above each bank.
	for k in 4:
		var base := center + Vector3(signf(center.x) * (1.03 + k * 0.19), 2.39, 0)
		pipe(base, base + Vector3.UP * 1.54, 0.071, AMBER if k == 1 else CASE)
		for h in [0.09, 1.26]:
			pipe(base + Vector3.UP * h, base + Vector3.UP * (h + 0.08), 0.099, FRAME)
	box(center + Vector3.UP * 3.98, Vector3(4.18, 0.26, 0.64), FRAME)
	for dx in [-1.83, 1.83]:
		box(center + Vector3(dx, 4.28, 0), Vector3(0.06, 0.43, 0.24), DARK)


func _service_door(pos: Vector3, side: float) -> void:
	box(pos + Vector3.UP * 1.2, Vector3(0.719, 1.96, 0.054), CASE)
	box(pos + Vector3(0, 1.23, side * 0.033), Vector3(0.61, 1.67, 0.024), DARK, GRILLE)
	box(pos + Vector3(0.29, 1.13, side * 0.052), Vector3(0.046, 0.25, 0.03), STEEL_EDGE)
	box(pos + Vector3(-0.23, 2.125, side * 0.039), Vector3(0.091, 0.025, 0.02), ICE, INDICATOR)


func _blades(pos: Vector3, broken: bool) -> void:
	for k in 14:
		var slot := pos + Vector3(0, 0.298 + k * 0.136, 0.0)
		if broken and k in range(4, 12):
			continue
		box(slot, Vector3(0.71, 0.118, 0.069), CASE if k % 5 else FRAME)
		box(slot + Vector3(-0.05, 0, 0.038), Vector3(0.45, 0.076, 0.015), DARK, GRILLE)
		for side in [-1, 1]:
			box(slot + Vector3(side * 0.31, 0, 0.047), Vector3(0.026, 0.085, 0.029), STEEL_EDGE)
		for j in 3:
			if rng.randf() < 0.48:
				continue
			var lamp := RED if broken else (HEAT if rng.randf() < 0.12 else ICE)
			box(slot + Vector3(0.217 + j * 0.028, 0, 0.04), Vector3(0.017, 0.014, 0.012), lamp, INDICATOR)


func _overhead() -> void:
	for side in [-1, 1]:
		for j in 4:
			var pos := Vector3(side * (2.58 + 0.31 * j), 3.64, 9.36)
			var radius := 0.124 if j < 2 else 0.077
			pipe(pos, pos + Vector3.BACK * 14.15, radius, AMBER if j == 1 else FRAME)
			for z in [1.1, 4.8, 8.3, 12.5]:
				var joint: Vector3 = pos + Vector3.BACK * z
				pipe(joint, joint + Vector3.BACK * 0.085, radius + 0.036, DARK)
				pipe(joint, joint + Vector3.BACK * 0.028, radius + 0.04, STEEL_EDGE)
		for z in [10.5, 14.2, 17.7, 21.9]:
			box(Vector3(side * 3.03, 3.45, z), Vector3(1.57, 0.069, 0.12), FRAME)
			for x in [2.33, 3.74]:
				pipe(Vector3(side * x, 3.42, z), Vector3(side * x, 4.48, z), 0.019, FRAME)
	for z in [11.7, 20.35]:
		for x in range(-16, 17, 4):
			box(Vector3(x, 4.17, z), Vector3(0.05, 0.62, 0.64), FRAME)
		for j in 6:
			pipe(Vector3(-17.68, 3.95, z + j * 0.095 - 0.24),
				Vector3(17.68, 3.95, z + j * 0.095 - 0.24), 0.043, DARK if j != 2 else AMBER, RUBBER)
		for side in [-1, 1]:
			box(Vector3(0, 3.93, z + side * 0.32), Vector3(35.36, 0.20, 0.045), FRAME)
	for data: Array in Layout.LIGHTS:
		var origin: Vector3 = data[0]
		box(origin + Vector3.UP * 0.22, Vector3(1.72, 0.18, 0.50), DARK)
		for side in [-1, 1]:
			box(origin + Vector3(side * 0.68, 0.36, 0), Vector3(0.046, 0.37, 0.22), FRAME)
			box(origin + Vector3(0, 0.11, side * 0.105), Vector3(1.48, 0.048, 0.107), data[2], LAMP)
	# The bent return grille breaks up the pool of light on the aisle.
	var cradle := Vector3(0.62, 3.22, 16.06)
	var tilt := Vector3(0, -0.38, 0)
	for j in 11:
		if j in [3, 7]:
			continue
		var bar := cradle + Vector3(0, 0, (j - 5) * 0.16).rotated(Vector3.UP, tilt.y)
		var angle := tilt + Vector3(0, 0.086 if j == 4 else 0.0, 0)
		box(bar, Vector3(2.25, 0.062, 0.055), CASE, STEEL, angle)
	for side in [-1, 1]:
		var rail := cradle + Vector3(side * 1.12, 0, 0).rotated(Vector3.UP, tilt.y)
		box(rail, Vector3(0.069, 0.11, 1.75), FRAME, STEEL, tilt)
		for z in [-0.8, 0.8]:
			var anchor := rail + Vector3(0, 0, z).rotated(Vector3.UP, tilt.y)
			pipe(anchor, anchor + Vector3.UP * 1.26, 0.019, FRAME)
	# Shadow bars under the amber fitting.
	for j in 8:
		box(Vector3(-5.25 + j * 0.17, 3.17, 18.58), Vector3(0.062, 0.057, 1.59), CASE)
	for z in [17.81, 19.35]:
		box(Vector3(-4.65, 3.15, z), Vector3(1.42, 0.09, 0.057), FRAME)
		for x in [-5.33, -3.97]:
			box(Vector3(x, 3.79, z), Vector3(0.038, 1.32, 0.04), FRAME)


# A small polyline with a parabolic drop between its two sockets.
func _loop(a: Vector3, b: Vector3, sag: Vector3, radius: float, color: Color) -> void:
	var last := a
	for j in range(1, 13):
		var t := j / 12.0
		var pt := a.lerp(b, t) + sag * (4.0 * t * (1.0 - t))
		pipe(last, pt, radius, color, RUBBER)
		last = pt


func _failure() -> void:
	var rack := Vector3(-3.714, 0, 16.44)
	var insulation := [DARK, Color("29616d"), AMBER, Color("923720"), CASE]
	for j in 6:
		var x := -4.8 + j * 0.065
		_loop(Vector3(x, 3.87, 20.3), Vector3(-3.51, 3.61, 16.46 + j * 0.07),
			Vector3(-0.27, -0.65 - 0.087 * j, 0), 0.026, insulation[j % 5])
	pipe(rack + Vector3.UP * 2.36, rack + Vector3.UP * 3.64, 0.09, AMBER)
	pipe(rack + Vector3.UP * 3.64, rack + Vector3(0.34, 3.64, 0), 0.09, AMBER)
	pipe(rack + Vector3.UP * 2.65, rack + Vector3.UP * 2.79, 0.14, FRAME)
	for j in 8:
		for side in [-1, 1]:
			var end := rack + Vector3(side * 0.26, 0.88 + j * 0.126, 0.012)
			box(end, Vector3(0.116, 0.093, 0.058), FRAME)
			box(end + Vector3(0.043, 0, 0.035), Vector3(0.019, 0.027, 0.014), RED, INDICATOR)
		_loop(rack + Vector3(-0.26, 0.88 + j * 0.126, 0.038),
			rack + Vector3(0.26, 1.76 - j * 0.126, 0.038),
			Vector3(rng.randf_range(-0.21, 0.24), -rng.randf_range(0.14, 0.67), 0.12 + j * 0.023),
			0.013, insulation[j % 5])
	box(rack + Vector3(0.12, 2.02, 0.09), Vector3(0.42, 0.19, 0.026), AMBER)
	stencil(rack + Vector3(0.12, 2.02, 0.107), "OFFLINE", 0.08, DARK)
	# The shutoff wheel remains visible above the open bay.
	var hub := rack + Vector3(0, 2.72, 0.26)
	pipe(hub, hub + Vector3.FORWARD * 0.26, 0.043, FRAME)
	for k in 20:
		var angle := TAU * k / 20
		var point := hub + Vector3.RIGHT.rotated(Vector3.BACK, angle) * 0.212
		pipe(point, hub + Vector3.RIGHT.rotated(Vector3.BACK, angle + TAU / 20) * 0.212, 0.023, RED)
		if k % 5 == 0:
			pipe(point, hub, 0.013, RED)
	# Loose panel and two hoses lying flat beside the spill.
	var panel := rack + Vector3(-0.82, 0.049, 0.71)
	var yaw := -0.37
	box(panel, Vector3(0.72, 0.043, 1.04), CASE, GRILLE, Vector3(0, yaw, 0))
	for side in [-1, 1]:
		box(panel + Vector3(0.35 * side, 0, 0).rotated(Vector3.UP, yaw),
			Vector3(0.03, 0.07, 1.06), FRAME, STEEL, Vector3(0, yaw, 0))
	for j in 2:
		var pt := rack + Vector3(j * 0.18, 0.052, 0)
		var elbow := pt + Vector3(1.21 + j * 0.14, 0, 1.81)
		_loop(pt, elbow, Vector3(0.12, 0, -0.37), 0.031, DARK)
		var radius := 0.44 + j * 0.14
		var origin := elbow + Vector3.LEFT * radius
		var prev := elbow
		for k in range(1, 9):
			var next := origin + Vector3.RIGHT.rotated(Vector3.UP, -k * PI / 16.0) * radius
			pipe(prev, next, 0.031, DARK, RUBBER)
			prev = next
		var connector := prev + Vector3(-3.53, 0, 0.69)
		_loop(prev, connector, Vector3(-0.23, 0, -0.17), 0.031, DARK)
		pipe(connector, connector + Vector3.LEFT * 0.18, 0.057, FRAME)
	var lamp := rack + Vector3(-1.47, 0.23, 0.34)
	box(lamp + Vector3.DOWN * 0.17, Vector3(0.44, 0.09, 0.26), DARK)
	box(lamp, Vector3(0.37, 0.29, 0.16), AMBER, STEEL, Vector3(-0.29, 0, 0))
	box(lamp + Vector3(0, 0.03, 0.08), Vector3(0.30, 0.21, 0.015), HEAT, LAMP, Vector3(-0.29, 0, 0))
	for j in 6:
		box(lamp + Vector3(j * 0.053 - 0.134, 0.03, 0.096), Vector3(0.012, 0.23, 0.014),
			DARK, STEEL, Vector3(-0.29, 0, 0))
	var work_light := OmniLight3D.new()
	work_light.position = lamp + Vector3(0, 0.16, 0.21)
	work_light.light_color = HEAT
	work_light.light_energy = 1.37
	work_light.omni_range = 3.45
	add_child(work_light)
	for j in 80:
		var pos := rack + Vector3(rng.randf_range(-2.43, 1.45), 0.024, rng.randf_range(0.12, 1.83))
		var scale_m := rng.randf_range(0.012, 0.083)
		box(pos, Vector3(scale_m, 0.019, scale_m * 0.39), FRAME if j % 3 else CASE,
			STEEL, Vector3(0, rng.randf_range(0.0, PI), 0))


func _lighting(quality: String) -> void:
	for data: Array in Layout.LIGHTS:
		var spot := SpotLight3D.new()
		spot.position = data[0]
		spot.light_color = data[2]
		spot.light_energy = data[3]
		spot.spot_range = data[4]
		spot.spot_angle = data[5]
		spot.spot_angle_attenuation = 1.6
		spot.shadow_enabled = data[6] and quality != "low"
		spot.shadow_bias = 0.035
		spot.light_volumetric_fog_energy = 2.4 if data[6] else 1.0
		add_child(spot)
		spot.look_at(data[1])
	for side in [-1, 1]:
		var fill := OmniLight3D.new()
		fill.position = Vector3(11.5 * side, 3.3, 16.0)
		fill.light_color = ICE
		fill.light_energy = 5.5
		fill.omni_range = 9.0
		add_child(fill)
	if quality == "low" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0, 2.26, 16.45)
	probe.size = Vector3(35.5, 4.55, 14.5)
	probe.interior = true
	probe.intensity = 1.4
	probe.box_projection = true
	probe.cull_mask = Layout.NORTH_LAYER
	probe.enable_shadows = true
	add_child(probe)
	var vapor := FogVolume.new()
	vapor.position = Vector3(-3.76, 2.51, 16.81)
	vapor.size = Vector3(1.8, 2.7, 1.5)
	vapor.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var mist := FogMaterial.new()
	mist.density = 0.067
	mist.edge_fade = 1.5
	vapor.material = mist
	add_child(vapor)
	# Keep the extra scattering local to the spill and the light above the drain.
	var haze := FogVolume.new()
	haze.position = Vector3(-1.35, 1.91, 17.16)
	haze.size = Vector3(5.6, 3.8, 4.6)
	haze.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var dust := FogMaterial.new()
	dust.density = 0.011
	dust.edge_fade = 1.15
	haze.material = dust
	add_child(haze)
	_drips()


func _drips() -> void:
	var drops := GPUParticles3D.new()
	drops.position = Vector3(-3.71, 2.62, 16.68)
	drops.amount = 16
	drops.lifetime = 0.725
	drops.preprocess = 0.8
	drops.visibility_aabb = AABB(Vector3(-0.3, -2.8, -0.3), Vector3(0.6, 3, 0.6))
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.DOWN
	motion.spread = 12.0
	motion.gravity = Vector3(0, -9.8, 0)
	motion.initial_velocity_min = 0.05
	motion.initial_velocity_max = 0.24
	motion.scale_min = 0.38
	motion.scale_max = 1.0
	drops.process_material = motion
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.047
	drop.radial_segments = 6
	drop.rings = 2
	var coolant := StandardMaterial3D.new()
	coolant.albedo_color = ICE
	coolant.roughness = 0.12
	drop.material = coolant
	drops.draw_pass_1 = drop
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.layers = Layout.NORTH_LAYER
	add_child(drops)


func _service_details() -> void:
	# Scuffed inspection plates, trunk lines and isolation boxes on the return side.
	for i in Layout.RACKS.size():
		var center: Vector3 = Layout.RACKS[i]
		var x := 0.786 if i % 2 else -0.786
		var plate := center + Vector3(x, 1.52, -0.52)
		box(plate, Vector3(0.42, 0.44, 0.042), FRAME)
		box(plate + Vector3(0, 0.082, -0.025), Vector3(0.34, 0.181, 0.018), AMBER)
		stencil(plate + Vector3(0, 0.085, -0.04), "HV   /   %02d" % (i + 1), 0.073, DARK, PI)
		for j in 6:
			box(plate + Vector3(-0.12 + j * 0.048, -0.088, -0.032), Vector3(0.027, 0.078, 0.032), DARK)
		box(center + Vector3(0, 0.87, -0.49), Vector3(0.33, 0.12, 0.054), FRAME)
		for j in 3:
			var a := plate + Vector3(-0.096 + j * 0.09, -0.21, 0)
			_loop(a, a + Vector3(-x, -0.43, 0.043), Vector3(0, -0.24 - j * 0.076, -0.05),
				0.016, AMBER if j == 1 else DARK)
		for side in [-1, 1]:
			var end := center + Vector3(side * 2.008, 0.55, 0)
			box(end, Vector3(0.019, 0.57, 0.76), DARK)
			for k in 10:
				box(end + Vector3(side * 0.014, k * 0.051 - 0.235, 0),
					Vector3(0.027, 0.026, 0.69), FRAME)
			stencil(end + Vector3(side * 0.017, 0.65, 0), "0%d" % (i + 1), 0.31, PALE, side * PI * 0.5)
	# Cutoff cabinets and notices beside the airlock. Short returns stop before each jamb.
	for side in [-1, 1]:
		var pos := Vector3(side * 2.69, 1.49, 9.42)
		box(pos, Vector3(0.62, 0.84, 0.18), CASE)
		box(pos + Vector3(0, 0.18, 0.094), Vector3(0.47, 0.32, 0.025), DARK)
		for j in 3:
			box(pos + Vector3(-0.11, 0.26 - j * 0.08, 0.11), Vector3(0.11, 0.03, 0.016),
				HEAT if j == 1 else ICE, INDICATOR)
			pipe(pos + Vector3(-0.18 + j * 0.17, 0.4, 0), pos + Vector3(-0.18 + j * 0.17, 2.96, 0), 0.042, FRAME)
		stencil(pos + Vector3(0, -0.17, 0.11), "RESET   /   07", 0.079, PALE)
		for j in 9:
			var scrap := Vector3(side * rng.randf_range(2.2, 3.1), 0.022, rng.randf_range(9.55, 10.34))
			box(scrap, Vector3(0.19, 0.008, 0.27), PALE if j % 2 else FRAME, STEEL, Vector3(0, j, 0))
