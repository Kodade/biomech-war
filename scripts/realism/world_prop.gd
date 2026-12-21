extends "res://scripts/characters/section_mesh.gd"
## Original world drawings. One shared indexed surface per weapon. Coordinates
## are millimetres in receiver space, including the four fitting points.
const IRON := Color("353f49")
const GRIP := Color("21272c")
const EDGE := Color("717e86")
const SAND := Color("907859")
# Butt, cheek comb, firing palm, support palm. Stockless weapons use the
# shoulder and cheek as virtual references behind the outstretched hands.
const FIT := {
	"ar15": [Vector3(0, -21, 245), Vector3(-24, 55, 208), Vector3(17, -65, 67), Vector3(-28, -42, -112)],
	"mp5": [Vector3(0, -25, 225), Vector3(-22, 50, 185), Vector3(18, -71, 58), Vector3(-26, -39, -107)],
	"shotgun_m870": [Vector3(0, -35, 255), Vector3(-24, 43, 215), Vector3(16, -52, 94), Vector3(-29, -39, -128)],
	"sniper_m24": [Vector3(0, -33, 264), Vector3(-25, 58, 220), Vector3(17, -57, 92), Vector3(-27, -33, -95)],
	"rpg7": [Vector3(0, -46, 214), Vector3(-45, 34, 171), Vector3(21, -83, 43), Vector3(-22, -79, -136)],
	"plasma_rifle": [Vector3(0, -26, 236), Vector3(-33, 49, 195), Vector3(20, -78, 76), Vector3(-37, -53, -115)],
	"pistol_1911": [Vector3(130, -65, 420), Vector3(90, 23, 448), Vector3(18, -60, 44), Vector3(-31, -78, 16)],
	"frag": [Vector3(38, 0, 210), Vector3(-16, 128, 240), Vector3(29, -12, 16), Vector3(-43, 34, -6)],
	"flashbang": [Vector3(38, 0, 210), Vector3(-16, 128, 240), Vector3(28, -20, 15), Vector3(-41, 43, -6)],
	"smoke": [Vector3(38, 0, 210), Vector3(-16, 128, 240), Vector3(31, -25, 16), Vector3(-45, 48, -6)],
}
static var meshes := {}
var shoulder: Vector3
var cheek: Vector3
var right: Vector3
var left: Vector3
var muzzle: Vector3
var pistol: bool
var throwable: bool


func build(id: String, tip: Vector3, material: Material) -> MeshInstance3D:
	shoulder = FIT[id][0] * .001
	cheek = FIT[id][1] * .001
	right = FIT[id][2] * .001
	left = FIT[id][3] * .001
	muzzle = tip
	pistol = id == "pistol_1911"
	throwable = id in ["frag", "flashbang", "smoke"]
	if not meshes.has(id):
		if throwable:
			_canister(id)
		else:
			_firearm(id, FIT[id])
		meshes[id] = bake()
	var model := MeshInstance3D.new()
	model.name = "WeaponModel_" + id
	model.mesh = meshes[id]
	model.material_override = material
	var anchors := {"Shoulder": shoulder, "Cheek": cheek, "GripRight": right, "GripLeft": left, "Muzzle": muzzle}
	for key in anchors:
		var marker := Marker3D.new()
		marker.name = key
		marker.position = anchors[key]
		model.add_child(marker)
	return model


func _firearm(id: String, fit: Array) -> void:
	var tip := muzzle * 1000
	var stock: Vector3 = fit[0]
	var comb: Vector3 = fit[1]
	var grip: Vector3 = fit[2]
	var pump: Vector3 = fit[3]
	var wood := id in ["shotgun_m870", "sniper_m24"]
	var finish := SAND if wood else IRON
	pad(GRIP, Vector3(0, grip.y, grip.z), Vector3(36, 117, 48), Vector3(-.24, 0, 0))
	pad(IRON, Vector3(0, -43, grip.z - 41), Vector3(17, 10, 76))
	tube(EDGE, Vector3(0, tip.y, 0), tip, 12 if not pistol else 8)
	tube(GRIP, tip, tip + Vector3.BACK * 55, 18 if not pistol else 11)
	if pistol:
		pad(IRON, Vector3(0, 13, -38), Vector3(39, 46, 222))
		pad(EDGE, Vector3(0, 34, -38), Vector3(32, 9, 222))
		pad(EDGE, Vector3(0, -109, 59), Vector3(45, 14, 62))
		pad(GRIP, Vector3(18, 22, -28), Vector3(7, 19, 53))
		pad(GRIP, Vector3(0, 43, 53), Vector3(32, 12, 17))
		pad(GRIP, Vector3(0, 44, -127), Vector3(6, 11, 14))
		for i in 6:
			pad(GRIP, Vector3(0, 13, 22 + i * 7), Vector3(41, 31, 4), Vector3(.19, 0, 0))
		return
	if id == "rpg7":
		tube(IRON, Vector3(0, 0, 365), tip, 39)
		tube(SAND, Vector3(0, 0, 260), Vector3(0, 0, 73), 46)
		tube(GRIP, Vector3(0, 0, 390), Vector3(0, 0, 330), 61)
		pad(GRIP, Vector3(0, pump.y, pump.z), Vector3(40, 112, 44))
		shell(Color("737945"), [[0, 29, 29], [80, 74, 74], [119, 76, 76], [270, 13, 13]],
				Finish.SHELL, 12, 1.0, Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0, -410)))
		return
	pad(finish, Vector3(0, 0, -6), Vector3(61, 83, 261))
	# Raised lips, recessed port, selector axle and a bright bolt edge.
	pad(GRIP, Vector3(31, 16, -24), Vector3(5, 23, 82))
	pad(EDGE, Vector3(34, 21, -24), Vector3(3, 6, 71))
	tube(EDGE, Vector3(-37, -14, 57), Vector3(37, -14, 57), 7)
	pad(EDGE, Vector3(-34, -10, 75), Vector3(6, 9, 44), Vector3(-.26, 0, 0))
	pad(finish, Vector3(0, stock.y * .5, stock.z - 70), Vector3(48, 86, 150), Vector3(.16, 0, 0))
	pad(GRIP, stock, Vector3(57, 131, 19))
	pad(GRIP, comb + Vector3(-comb.x, -17, -24), Vector3(-comb.x * 2, 34, 113))
	pad(GRIP, Vector3(0, 43, -22), Vector3(43, 13, 223))
	if id == "sniper_m24":
		pad(IRON, Vector3(0, 68, 0), Vector3(35, 45, 103))
		tube(GRIP, Vector3(0, 101, 145), Vector3(0, 101, -167), 26)
		tube(IRON, Vector3(0, 101, -91), Vector3(0, 101, -177), 42)
		tube(EDGE, Vector3.ZERO, Vector3(81, -24, 71), 10)
	elif id == "shotgun_m870":
		tube(IRON, Vector3(0, -11, 0), Vector3(0, -11, -455), 15)
	else:
		pad(GRIP, Vector3(0, 70, 0), Vector3(46, 51, 85))
		pad(EDGE, Vector3(0, 73, -4), Vector3(50, 22, 55))
		pad(Color("6aa7ba"), Vector3(0, 72, -43), Vector3(32, 31, 4))
		pad(IRON, Vector3(0, 47, pump.z - 121), Vector3(16, 58, 21), Vector3(.22, 0, 0))
		var smg := id == "mp5"
		pad(IRON, Vector3(0, -101, -39), Vector3(39, 173, 37 if smg else 69), Vector3(.23, 0, 0))
		pad(GRIP, Vector3(0, -181, -58), Vector3(44, 18, 42 if smg else 72))
	var span := 152 if id == "mp5" else 232
	pad(finish, Vector3(0, 0, pump.z - 65), Vector3(67, 75, span))
	for i in 6:
		pad(GRIP, Vector3(0, 5, pump.z - i * span * .13), Vector3(70, 32, 12))
	if id == "plasma_rifle":
		for i in 5:
			tube(EDGE, Vector3(0, 16, -270 - i * 53), Vector3(0, 16, -302 - i * 53), 54 - i * 4)
		pad(Color("50ddd9"), Vector3(0, 10, -78), Vector3(77, 13, 193))


func _canister(id: String) -> void:
	var color: Color = {"frag": Color("73764a"), "flashbang": EDGE, "smoke": Color("537983")}[id]
	var h := 54 if id == "frag" else 79
	shell(color, [[-h, 23, 23], [-h + 11, 38, 38], [h - 26, 38, 38], [h - 10, 25, 25]])
	for i in 3:
		tube(GRIP, Vector3(0, -h + 15 + i * 29, 0), Vector3(0, -h + 21 + i * 29, 0), 39)
	pad(IRON, Vector3(0, h, 0), Vector3(48, 34, 44))
	pad(EDGE, Vector3(0, h + 15, 16), Vector3(24, 8, 67))
