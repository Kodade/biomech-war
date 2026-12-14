extends "res://scripts/ruins/kit.gd"
## Dress the existing four chassis as burned-out electric yard tractors.
## Wheel centres and cab frames follow the lean of the original crushed hull.


func wreck(pose: Transform3D, noise: Texture2D, index: int) -> void:
	frame = pose * Transform3D(Basis(Vector3.BACK, deg_to_rad(6)), Vector3(0, 0.55, 0))
	var paint := OCHRE if index % 2 == 0 else Color("a44025")
	for d in [-1, 1]:
		var z: float = 0.84 * d
		box(Vector3(0, 0, z), Vector3(2.66, 0.96, 0.099), paint)
		box(Vector3(0, -0.29, z), Vector3(2.73, 0.25, 0.14), CHAR)
		for x in [-0.91, 0.88]:
			var hub := Vector3(x, -0.18, z)
			pipe(hub, hub + Vector3(0, 0, d * 0.234), 0.445, CHAR, RUBBER)
			pipe(hub, hub + Vector3(0, 0, d * 0.25), 0.27, IRON)
			pipe(hub, hub + Vector3(0, 0, d * 0.28), 0.12, RUST)
			for i in 6:
				var angle := i * TAU / 6
				box(hub + Vector3(cos(angle) * 0.18, sin(angle) * 0.18, d * 0.278), Vector3.ONE * 0.049, STONE)
			box(hub + Vector3(0, 0.53, d * 0.054), Vector3(0.92, 0.105, 0.43), CHAR)
		box(Vector3(-0.1, 0.063, d * 0.901), Vector3(0.69, 0.67, 0.04), IRON)
		for y in 6:
			box(Vector3(-0.1, 0.32 - y * 0.096, d * 0.94), Vector3(0.57, 0.057, 0.067), CHAR)
		# Twisted roof uprights and a narrow blackened windshield opening.
		beam(Vector3(-1.18, 0.51, d * 0.71), Vector3(-0.98, 1.14, d * 0.66), 0.103, paint)
		beam(Vector3(0.54, 0.55, d * 0.71), Vector3(0.22, 1.06, d * 0.66), 0.096, CHAR)
		box(Vector3(-0.42, 0.77, d * 0.605), Vector3(1.08, 0.49, 0.065), Color("100f0e"))
		box(Vector3(d * 1.34, -0.27, 0), Vector3(0.17, 0.21, 1.76), IRON)
		box(
			Vector3(1.325, 0.31, d * 0.58),
			Vector3(0.11, 0.18, 0.31),
			FIRE if d == 1 else CHAR,
			INDICATOR if d == 1 else STEEL
		)
	box(Vector3(-0.46, 1.15, 0), Vector3(1.51, 0.129, 1.55), paint, STEEL, Vector3(0.095, 0, 0.02))
	box(Vector3(0.945, 0.57, 0), Vector3(0.91, 0.16, 1.59), paint, STEEL, Vector3(0, 0, -0.09))
	for i in 6:
		box(Vector3(1.319, 0.43 - i * 0.112, 0), Vector3(0.081, 0.074, 0.73), CHAR)
	frame = pose
	for i in 47:
		var p := Vector3(rng.randfn(0, 1.5), 0.03, rng.randfn(0, 1.35))
		var s := rng.randf_range(0.07, 0.37)
		box(p, Vector3(s, 0.47 * s, 1.6 * s), CHAR if i % 3 else RUST, STEEL, Vector3(0.26, i, 0.08))
	plume(Vector3(0.88, 0.77, -0.29), 4.6, noise, 1.06)
	plume(Vector3(-1.54, -0.18, 0.43), 2.48, noise, 1.24)
	lamp(Vector3(1.14, 1.65, 0), FIRE, 5.6, 6.0)
	finish()


func plume(base: Vector3, height: float, noise: Texture2D, strength: float) -> void:
	var cloud := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(height * 0.67, height)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ruins_smoke.gdshader")
	mat.set_shader_parameter("turbulence", noise)
	mat.set_shader_parameter("phase", rng.randf())
	mat.set_shader_parameter("heat", strength)
	quad.material = mat
	cloud.mesh = quad
	cloud.position = frame * (base + Vector3.UP * height * 0.5)
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.extra_cull_margin = height * 0.35
	add_child(cloud)


func horizon(noise: Texture2D) -> void:
	place()
	for base in [Vector3(19, 8, -37), Vector3(34, 7, 7), Vector3(-27, 7, 34), Vector3(-35, 7, -11)]:
		plume(base, 29.0, noise, 1.29)
		plume(base + Vector3(4, -0.5, 3), 18.0, noise, 1.02)
