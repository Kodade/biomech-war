extends SceneTree
## Run with godot --headless --path . -s tools/bake_server_lab.gd
## Low-frequency diffuse bounce for the north room, independent of the GPU.
## Sample the lit floor, walls and cabinet faces as small Lambertian emitters,
## then integrate their contributions at four heights. Direct light stays live.
const Layout = preload("res://scripts/server_lab/layout.gd")
const WIDTH := 72
const DEPTH := 30
const OUTPUT := "res://assets/textures/server_lab_bounce.png"
var blockers: Array[AABB] = []
var points := PackedVector3Array()
var normals := PackedVector3Array()
var flux := PackedVector3Array()


func _initialize() -> void:
	for pos: Vector3 in Layout.RACKS:
		blockers.append(AABB(pos - Vector3(2, 0, 0.5), Layout.BANK_SIZE))
	for x in range(-18, 18):
		for z in range(9, 24):
			_patch(Vector3(x + 0.5, 0.02, z + 0.5), Vector3.UP)
		for y in 4:
			_patch(Vector3(x + 0.5, y + 0.5, 23.55), Vector3.FORWARD)
			if absf(x + 0.5) > 1.6:
				_patch(Vector3(x + 0.5, y + 0.5, 9.35), Vector3.BACK)
	for pos: Vector3 in Layout.RACKS:
		for x in 4:
			for y in 2:
				for normal: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
					_patch(pos + Vector3(x - 1.5, y + 0.55, 0) + normal * 0.52, normal, 0.22)

	var atlas := Image.create(WIDTH, DEPTH * 4, false, Image.FORMAT_RGB8)
	for layer in 4:
		for x in WIDTH:
			for z in DEPTH:
				var p := Vector3(x * 0.5 - 17.75, 0.15 + layer * 1.4, z * 0.5 + 9.25)
				var light := _gather(p)
				# Square-root encoding preserves dark gradients in RGB8.
				atlas.set_pixel(x, layer * DEPTH + z, Color(sqrt(light.x), sqrt(light.y), sqrt(light.z)))
	print("Baked ", points.size(), " emitting patches to ", OUTPUT)
	quit(atlas.save_png(OUTPUT))


func _blocked(a: Vector3, b: Vector3) -> bool:
	for rack in blockers:
		if rack.intersects_segment(a, b) != null:
			return true
	return false


func _patch(p: Vector3, normal: Vector3, reflectance := 0.46) -> void:
	var reflected := Vector3.ZERO
	for lamp in Layout.LIGHTS:
		var offset: Vector3 = lamp[0] - p
		var direction := offset.normalized()
		var axis: Vector3 = (lamp[0] - lamp[1]).normalized()
		var cone := smoothstep(cos(deg_to_rad(lamp[5])), 1.0, direction.dot(axis))
		if cone <= 0.0 or offset.length() >= lamp[4] or _blocked(p, lamp[0]):
			continue
		var color: Color = lamp[2].srgb_to_linear()
		var irradiance: float = lamp[3] * cone * maxf(0.0, normal.dot(direction)) / offset.length_squared()
		reflected += Vector3(color.r, color.g, color.b) * irradiance * reflectance / PI
	if reflected.length_squared() > 0.000001:
		points.append(p)
		normals.append(normal)
		flux.append(reflected)


func _gather(p: Vector3) -> Vector3:
	var light := Vector3.ZERO
	for i in points.size():
		var ray := p - points[i]
		var d2 := ray.length_squared()
		var cosine := normals[i].dot(ray.normalized())
		if cosine > 0.0 and d2 < 100.0 and not _blocked(p, points[i]):
			light += flux[i] * cosine / (1.0 + d2)
	return light
