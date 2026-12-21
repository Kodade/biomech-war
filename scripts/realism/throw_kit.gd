extends RefCounted
## Local by default. All dimensions are metres. A common recessed waist fits
## the closed glove, while the collars, caps and pull tabs identify each tool.
const STEEL := Color("747e82")
const RUBBER := Color("20272b")
var shell := Node3D.new()
var pin := Node3D.new()
var finishes := {}


func part(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.layers = 2
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not finishes.has(color):
		var finish := StandardMaterial3D.new()
		finish.albedo_color = color
		finish.metallic = .62 if color == STEEL else .23
		finish.roughness = .37 if color == STEEL else .58
		finishes[color] = finish
	item.material_override = finishes[color]
	item.position = at
	parent.add_child(item)
	return item


func drum(y: float, radius: float, height: float, color: Color, top := -1.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top < 0 else top
	mesh.height = height
	mesh.radial_segments = 24
	part(shell, mesh, Vector3.UP*y, color)


func block(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return part(parent, mesh, at, color)


func build(id: String) -> Node3D:
	shell.name = "Canister"
	pin.name = "Pull"
	shell.add_child(pin)
	var accent: Color = {"frag": Color("f2bc42"), "flashbang": Color("f4f4e7"),
			"smoke": Color("f47536"), "echo": Color("ffad35"), "arc": Color("22e9fc")}[id]
	var paint := Color("545939") if id == "frag" else Color("39464c")
	drum(0, .017, .108, paint)
	drum(-.055, .019, .006, RUBBER)
	drum(-.048, .0175, .004, accent)
	drum(.055, .022, .008, STEEL)
	match id:
		"frag":
			drum(-.065, .018, .015, paint, .024)
			drum(-.073, .016, .004, STEEL)
			drum(.066, .024, .016, paint, .015)
			for i in 4:
				drum(.033 + .006*i, .018, .004, RUBBER)
			drum(.071, .019, .004, accent)
		"flashbang":
			drum(.079, .022, .04, STEEL)
			for row in 2:
				for i in 10:
					var angle := TAU*i/10
					var at := Vector3(0, .070 + row*.016, .0215).rotated(Vector3.UP, angle)
					block(shell, at, Vector3(.008,.011,.002), RUBBER).rotation.y = angle
			drum(.1, .024, .007, accent)
		"smoke":
			drum(.077, .023, .036, Color("bac0ae"))
			drum(.08, .0235, .015, accent)
			drum(.097, .024, .004, STEEL)
			drum(-.068, .018, .02, STEEL)
		"arc":
			drum(.077, .022, .038, RUBBER)
			for i in 3:
				drum(.065 + .012*i, .026, .006, accent)
			drum(.096, .025, .005, STEEL)
		"echo":
			# Bridge the collar to the disc with 1 mm overlap at both ends.
			drum(.065, .017, .014, STEEL)
			drum(.082, .039, .022, RUBBER)
			drum(.084, .040, .004, accent)
			drum(.096, .038, .006, STEEL)
			drum(.100, .028, .004, RUBBER)
	var cap: float = {"frag": .074, "flashbang": .104, "smoke": .099, "arc": .099, "echo": .102}[id]
	block(shell, Vector3(0,cap+.008,0), Vector3(.024,.016,.024), RUBBER)
	block(shell, Vector3(.007,cap+.018,0), Vector3(.038,.005,.015), STEEL)
	pin.position = Vector3(-.056 if id == "echo" else -.046,cap+.009,0)
	block(pin, Vector3(.022,0,0), Vector3(.046,.004,.004), STEEL)
	if id in ["arc", "echo"]:
		block(pin, Vector3.ZERO, Vector3(.018,.022,.013), accent)
	else:
		var ring := TorusMesh.new()
		ring.inner_radius = .012
		ring.outer_radius = .016
		part(pin, ring, Vector3.ZERO, STEEL).rotation.x = PI/2
	return shell


# Keep the original projectile footprint and warning colors at distance.
# The pull stays behind. All other parts share the equipped silhouette.
static func airborne(id: String, warning: Color, energy: float) -> Node3D:
	var kit := new()
	var body := kit.build(id)
	kit.pin.free()
	body.scale = Vector3(2.9, 1.1, 2.9)
	for part in body.get_children():
		part.layers = 1
	for finish in kit.finishes.values():
		finish.emission_enabled = true
		finish.emission = warning
		finish.emission_energy_multiplier = energy * (.22 if finish.albedo_color in [STEEL, RUBBER] else 1.0)
	return body
