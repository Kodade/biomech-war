extends SceneTree
## Run after importing assets with godot --headless --path . -s tools/bake_vault.gd.
## The procedural rooms supply the actual fixture transforms and colors. Integrate
## one diffuse bounce off the static shell. Nearby moving light stays real time.
const Chamber = preload("res://scripts/vault/containment.gd")
const Cryo = preload("res://scripts/vault/cryo.gd")
const Hall = preload("res://scripts/vault/hall.gd")
const Service = preload("res://scripts/vault/service.gd")
const SIZE := 96
const OUTPUT := "res://assets/textures/vault_bounce.png"
var samples := PackedVector3Array()
var patches := 0


func _initialize() -> void:
	call_deferred("_bake")


func _bake() -> void:
	samples.resize(SIZE * SIZE * 4)
	# Keep energy inside each room. The four hall wings meet at open corners.
	_room(Chamber.new(), Rect2(-5.7, -5.7, 11.4, 11.4))
	_room(Cryo.new(), Rect2(-17.7, -23.6, 35.4, 14.3))
	for side in [-1, 1]:
		var run := Service.new()
		run.side = side
		_room(run, Rect2(20.95 * side - 2.65, -23.6, 5.3, 47.2))
	_room(Hall.new(), Rect2(-17.7, -8.7, 35.4, 17.4), true)
	var image := Image.create(SIZE, SIZE * 4, false, Image.FORMAT_RGB8)
	for i in samples.size():
		var energy := samples[i]
		image.set_pixel(i % SIZE, i / SIZE, Color(sqrt(energy.x), sqrt(energy.y), sqrt(energy.z)))
	print("Vault bounce from ", patches, " lit patches")
	quit(image.save_png(OUTPUT))


func _room(room: Node3D, bounds: Rect2, hall := false) -> void:
	root.add_child(room)
	room.build()
	var lights := room.find_children("*", "Light3D", false, false)
	for x in range(floori(bounds.position.x), ceili(bounds.end.x)):
		for z in range(floori(bounds.position.y), ceili(bounds.end.y)):
			if hall and absf(x + 0.5) < 6.3 and absf(z + 0.5) < 6.3:
				continue
			_patch(Vector3(x + 0.5, 0.018, z + 0.5), Vector3.UP, lights, bounds, hall)
		for y in 4:
			for z in [bounds.position.y, bounds.end.y]:
				var n := Vector3.BACK if z < bounds.get_center().y else Vector3.FORWARD
				_patch(Vector3(x + 0.5, y + 0.5, z), n, lights, bounds, hall)
	for z in range(floori(bounds.position.y), ceili(bounds.end.y)):
		for y in 4:
			for x in [bounds.position.x, bounds.end.x]:
				var n := Vector3.RIGHT if x < bounds.get_center().x else Vector3.LEFT
				_patch(Vector3(x, y + 0.5, z + 0.5), n, lights, bounds, hall)
	room.free()


func _patch(point: Vector3, normal: Vector3, lights: Array, bounds: Rect2, hall: bool) -> void:
	var energy := Vector3.ZERO
	for lamp: Light3D in lights:
		var offset := lamp.position - point
		var d := offset.length()
		var incoming := offset.normalized()
		var factor := maxf(normal.dot(incoming), 0.0)
		if lamp is SpotLight3D:
			if d > lamp.spot_range:
				continue
			factor *= smoothstep(cos(deg_to_rad(lamp.spot_angle)), 1.0, lamp.basis.z.dot(incoming))
		elif lamp is OmniLight3D and d > lamp.omni_range:
			continue
		var c := lamp.light_color.srgb_to_linear()
		energy += Vector3(c.r, c.g, c.b) * (lamp.light_energy * factor * 0.36 / (PI * maxf(1.0, d*d)))
	if energy.length_squared() < 0.00001:
		return
	patches += 1
	# Scatter to probes in a local neighborhood. Only the four nearest meters
	# contribute significantly after the cosine and inverse-square falloff.
	var origin := Vector2i(floori((point.x + 24) * 2), floori((point.z + 24) * 2))
	for x in range(maxi(0, origin.x - 8), mini(SIZE, origin.x + 9)):
		for z in range(maxi(0, origin.y - 8), mini(SIZE, origin.y + 9)):
			var pos := Vector2(x * 0.5 - 23.75, z * 0.5 - 23.75)
			if not bounds.has_point(pos) or (hall and absf(pos.x) < 6.3 and absf(pos.y) < 6.3):
				continue
			for layer in 4:
				var ray := Vector3(pos.x, 0.15 + layer * 1.4, pos.y) - point
				var strength := ray.normalized().dot(normal)
				if strength > 0.0 and ray.length_squared() < 16.0:
					samples[x + SIZE * (z + SIZE * layer)] += energy * (strength / (1.0 + ray.length_squared()))
