extends "res://scripts/characters/section_mesh.gd"
## The two factions use the same attachment points. Only the outer layers
## change. Cache the geometry, but give each actor its own damage and glow.
const DARK := Color("252b32")
const RUBBER := Color("171e26")
const STEEL := Color("a4b1b7")
const EDGE := Color("68757b")
const WEB := Color("514f43")
const LAMP := Color.WHITE
const SOFT := Finish.SOFT
const LIGHT := Finish.LIGHT

static var _cache := {}
var detailed := false
var _variant: String
var _machine: bool
var _slim: bool
var _heavy: bool
var _boss: bool
var _plate: Color
var _coat: Color
var _trim: Color
var _materials: Array[StandardMaterial3D]


func _init(slim: bool, machine: bool, tier: String, materials: Array[StandardMaterial3D]) -> void:
	_slim = slim
	_machine = machine
	_boss = machine and tier == "juggernaut"
	_heavy = _boss or (machine and tier == "enforcer")
	_variant = str([slim, machine, _heavy, _boss])
	_materials = materials
	if machine:
		_plate = Color("afb4b0") if slim else Color("849199")
		_coat = Color("414d58")
		_trim = Color("b33926")
		if _heavy:
			_plate = Color("a66030") if _boss else Color("884439")
			_trim = Color("ffbb59") if _boss else Color("d0c7b4")
	else:
		_plate = Color("939b93") if slim else Color("898772")
		_coat = Color("394f5c") if slim else Color("49534b")
		_trim = Color("7db8d8")


func dress(pivot: Node3D, part: Callable, side := 0) -> void:
	var key := str(detailed) + _variant + str(pivot.name)
	if not _cache.has(key):
		if side == 0:
			part.call()
		else:
			part.call(side)
		_cache[key] = bake()
	var item := MeshInstance3D.new()
	item.name = "Suit"
	item.mesh = _cache[key]
	for i in item.mesh.get_surface_count():
		var finish: String = item.mesh.surface_get_name(i)
		item.set_surface_override_material(i, _materials[Finish[finish]])
	pivot.add_child(item)


func helmet() -> void:
	# Flexible neck seal under a hard collar.
	shell(RUBBER, [[-62, 70, 69], [32, 73, 72], [88, 65, 68]], SOFT)
	for y in [-22, -6, 10]:
		shell(EDGE, [[y, 75, 74], [y + 6, 75, 74]])
	if _machine:
		_sensor()
	else:
		_mask()


func _mask() -> void:
	# A continuous tinted lens under the brow, with a narrow amber reflection.
	shell(DARK, [[10, 61, 87, -18], [58, 100, 116, -6], [165, 120, 134], [244, 103, 114]], SOFT)
	shell(
		Color("743513"),
		[[105, 101, 125, -13], [134, 119, 138, -9], [179, 120, 139, -8], [198, 108, 133, -8]],
		Finish.SHELL,
		16,
		.71
	)
	shell(LAMP, [[152, 119, 139, -9], [167, 121, 140, -8]], LIGHT, 16, .71)
	shell(
		_plate,
		[
			[167, 118, 125, 12],
			[192, 134, 157, -8],
			[220, 132, 149, -4],
			[260, 114, 124, 4],
			[288, 72, 89, 5],
			[296, 36, 55, 6]
		],
		Finish.SHELL,
		16,
		.86
	)
	shell(DARK, [[178, 126, 152, -7], [191, 135, 159, -9]], Finish.SHELL, 16, .86)
	# Filter cassette, cheek seals, ear defenders and rear adjustment band.
	shell(_coat, [[12, 53, 41, -90], [42, 81, 53, -94], [96, 69, 47, -108], [128, 24, 24, -126]], SOFT, 10, .7)
	pad(RUBBER, Vector3(0, 64, -145), Vector3(76, 66, 33), Vector3(-.18, 0, 0))
	for y in [43, 56, 69, 82]:
		pad(EDGE, Vector3(0, y, -162), Vector3(54, 5, 5))
	for s in [-1, 1]:
		var x: int = 122 * s
		pad(DARK, Vector3(x, 132, 9), Vector3(49, 136, 105), Vector3(.16, 0, 0), SOFT, .68)
		pad(_coat, Vector3(x * 1.14, 131, 8), Vector3(29, 100, 80), Vector3(.16, 0, 0))
		pad(_trim, Vector3(x * 1.26, 140, 3), Vector3(5, 16, 58))
		tube(_plate, Vector3(x, 150, -24), Vector3(59 * s, 43, -111), 13)
		tube(DARK, Vector3(57 * s, 63, -119), Vector3(81 * s, 63, -152), 27)
		tube(EDGE, Vector3(81 * s, 63, -152), Vector3(84 * s, 63, -156), 21)
		pad(WEB, Vector3(51 * s, 241, -106), Vector3(22, 98, 18), Vector3(.64, 0, .2 * s), SOFT)
	pad(DARK, Vector3(0, 221, -153), Vector3(79, 48, 28))
	pad(_trim, Vector3(0, 224, -168), Vector3(55, 11, 5))
	pad(_coat, Vector3(0, 166, 132), Vector3(137, 68, 43))
	pad(LAMP, Vector3(0, 166, 155), Vector3(52, 8, 5), Vector3.ZERO, LIGHT)


func _sensor() -> void:
	# A split ceramic fairing wraps a dark recessed sensor cluster.
	shell(
		DARK, [[14, 48, 68], [78, 87, 103], [147, 116, 131], [233, 113, 119], [269, 62, 88]], Finish.SHELL, 12, .68
	)
	shell(
		_plate,
		[[164, 105, 125], [204, 127, 153, -7], [242, 116, 127, 4], [283, 68, 77, 11], [296, 28, 50, 17]],
		Finish.SHELL,
		12,
		.66
	)
	pad(RUBBER, Vector3(0, 149, -123), Vector3(201, 74, 47))
	for s in [-1, 1]:
		# Sloped brow around inset optics, cheek pistons and vented temples.
		pad(_coat, Vector3(s * 54, 190, -134), Vector3(119, 51, 58), Vector3(.19, -s * .18, s * .26))
		pad(_plate, Vector3(s * 55, 211, -125), Vector3(113, 57, 62), Vector3(.39, -s * .19, s * .29))
		pad(_trim, Vector3(s * 72, 233, -137), Vector3(15, 69, 19), Vector3(.68, -s * .16, s * .29))
		var x: int = s * 51
		var r := 19
		tube(EDGE, Vector3(x, 150, -134), Vector3(x, 150, -154), r + 5)
		tube(RUBBER, Vector3(x, 150, -154), Vector3(x, 150, -165), r)
		tube(LAMP, Vector3(x, 150, -165), Vector3(x, 150, -169), r - 7, LIGHT)
		pad(LAMP, Vector3(x, 150, -155), Vector3(89, 13, 8), Vector3(0, 0, s * .18), LIGHT)
		pad(_plate, Vector3(s * 83, 94, -89), Vector3(44, 123, 60), Vector3(.4, s * -.66, s * -.4))
		tube(STEEL, Vector3(108 * s, 141, -32), Vector3(49 * s, 23, -91), 10)
		tube(EDGE, Vector3(92 * s, 133, 10), Vector3(130 * s, 133, 10), 45)
		tube(RUBBER, Vector3(130 * s, 133, 10), Vector3(136 * s, 133, 10), 33)
		tube(_trim, Vector3(136 * s, 133, 10), Vector3(138 * s, 133, 10), 18)
		for i in 3:
			pad(_coat, Vector3(s * 93, 141 - i * 22, 72), Vector3(31, 13, 79), Vector3(-.37, 0, 0))
		if _heavy:
			pad(_trim, Vector3(s * 106, 211, 18), Vector3(43, 154, 102), Vector3(.41, 0, s * -.24))
	shell(
		_coat, [[7, 38, 41, -76], [42, 66, 55, -71], [108, 67, 60, -77], [133, 31, 35, -109]], Finish.SHELL, 8, .64
	)
	for i in 4:
		pad(EDGE, Vector3(0, 39 + i * 16, -124 - i * 5), Vector3(57 + i * 7, 8, 12))
	pad(_coat, Vector3(0, 230, -119), Vector3(29, 93, 25), Vector3(.72, 0, 0))
	pad(LAMP, Vector3(0, 142, 130), Vector3(20, 51, 6), Vector3.ZERO, LIGHT)


func chest() -> void:
	var w := 170 if _slim else 195
	shell(
		DARK,
		[
			[-100, 130, 92],
			[-43, 173, 119],
			[69, 149, 108],
			[209, 144, 109],
			[391, w, 123],
			[471, w, 104],
			[522, 101, 75]
		],
		SOFT
	)
	shell(_coat, [[467, 124, 122], [503, 132, 133], [531, 103, 106]], SOFT)
	if _machine:
		_carapace(w)
	else:
		_carrier(w)
	if detailed:
		return
	belt()


func belt() -> void:
	shell(RUBBER, [[-10, 178, 126], [48, 174, 120]], SOFT, 12, .68)
	pad(EDGE, Vector3(0, 20, -130), Vector3(84, 54, 16))
	pad(DARK, Vector3(0, 20, -141), Vector3(57, 30, 8))
	for s in [-1, 1]:
		# Utility belt and quick-release catches.
		pad(_coat, Vector3(s * 152, 7, -69), Vector3(87, 111, 95), Vector3(0, -.44 * s, 0), SOFT)
		pad(_plate, Vector3(s * 160, 32, -81), Vector3(89, 39, 99), Vector3(0, -.44 * s, 0))
		pad(_trim, Vector3(s * 139, 6, -121), Vector3(32, 35, 12), Vector3(0, -.44 * s, 0))


func _carrier(w: int) -> void:
	# A folded gaiter covers the neck and tucks under the chin.
	for y in [491, 515, 535]:
		shell(_coat, [[y, 124, 120], [y + 20, 132, 131, -6], [y + 37, 129, 127, -9]], SOFT)
	shell(
		_coat,
		[[110, w - 36, 125], [140, w - 21, 144], [364, w + 6, 157], [465, w - 13, 140], [497, w - 54, 127]],
		SOFT,
		12,
		.65
	)
	pad(_plate, Vector3(0, 360, -148), Vector3(w * 1.48, 175, 48), Vector3(-.05, 0, 0))
	pad(DARK, Vector3(0, 378, -175), Vector3(148, 49, 12))
	for i in 3:
		pad(_trim, Vector3(-38 + i * 28, 378, -183), Vector3(15, 30, 5), Vector3(0, 0, -.32))
	for s in [-1, 1]:
		var x: int = s * (w - 60)
		if detailed:
			pad(WEB, Vector3(x, 510, 0), Vector3(61, 41, 221), Vector3(-.04, 0, 0), SOFT)
			if s > 0:
				for y in [170, 211, 252]:
					pad(WEB, Vector3(0, y, -146), Vector3(w * 1.73, 27, 31), Vector3.ZERO, SOFT)
		pad(WEB, Vector3(x, 391, -135), Vector3(62, 265, 54), Vector3(-.15, 0, -.12 * s), SOFT)
		pad(DARK, Vector3(x, 419, -153), Vector3(71, 64, 43))
		pad(EDGE, Vector3(x, 422, -175), Vector3(57, 13, 8))
		pad(_trim, Vector3(x, 462, -148), Vector3(49, 18, 9))
		pad(WEB, Vector3(x, 462, 98), Vector3(62, 164, 95), Vector3(.31, 0, 0), SOFT)
		pad(_coat, Vector3(x, 262, 164), Vector3(87, 203, 116), Vector3.ZERO, SOFT)
	for i in [-1, 0, 1]:
		pad(WEB, Vector3(i * 94, 218, -148 if detailed else -155), Vector3(89, 150, 76), Vector3.ZERO, SOFT)
		pad(_coat, Vector3(i * 94, 255, -178), Vector3(89, 70, 44), Vector3.ZERO, SOFT)
		pad(DARK, Vector3(i * 94, 222, -200), Vector3(29, 39, 8))
	pad(WEB, Vector3(0, 311, 187), Vector3(223, 334, 138), Vector3.ZERO, SOFT)
	pad(_coat, Vector3(0, 263, 242), Vector3(202, 152, 70), Vector3.ZERO, SOFT)
	for y in [214, 258, 302, 402]:
		pad(DARK, Vector3(0, y, 273 if y < 400 else 255), Vector3(192, 19, 14), Vector3.ZERO, SOFT)
	pad(_trim, Vector3(0, 436, 257), Vector3(113, 26, 9))
	tube(DARK, Vector3(143, 306, 196), Vector3(148, 593, 214), 6)


func _carapace(w: int) -> void:
	for i in 4:
		shell(
			_coat,
			[[60 + i * 45, 133, 123], [92 + i * 45, 165, 146], [99 + i * 45, 156, 137]],
			Finish.SHELL,
			10,
			.7
		)
		pad(EDGE, Vector3(0, 81 + i * 45, -141), Vector3(77, 26, 27))
	for s in [-1, 1]:
		var x: int = s * (w - 94)
		for i in 3:
			pad(
				_plate,
				Vector3(x, 257 + i * 66, -106),
				Vector3(w - 24 + i * 12, 68, 95),
				Vector3(-.22, -.21 * s, .29 * s)
			)
		pad(_plate, Vector3(x, 447, -95), Vector3(w, 93, 125), Vector3(.22, -.12 * s, .24 * s))
		pad(_trim, Vector3(x, 448, -159), Vector3(73, 16, 7), Vector3(0, -.12 * s, .24 * s))
		tube(STEEL, Vector3(104 * s, 47, 4), Vector3((w - 8) * s, 306, 18), 26)
		tube(EDGE, Vector3((w - 55) * s, 148, 8), Vector3((w - 7) * s, 307, 18), 34)
		tube(DARK, Vector3(x, 166, 124), Vector3(x, 470, 128), 57)
		for i in 6:
			pad(_plate, Vector3(x, 198 + i * 49, 145), Vector3(119, 31, 94), Vector3(.37, 0, s * -.18))
		if _heavy:
			pad(_coat, Vector3(165 * s, 402, 135), Vector3(110, 346, 137), Vector3(.26, 0, s * -.14))
			for i in 4:
				pad(LAMP, Vector3(165 * s, 427 + i * 26, 215 + i * 7), Vector3(55, 9, 10), Vector3.ZERO, LIGHT)
	if _heavy:
		# Raised heat exchangers on either side of the neck.
		for s in [-1, 1]:
			var h := 697 if _boss else 603
			pad(_coat, Vector3(180 * s, h - 138, 133), Vector3(98, 277, 178), Vector3(.29, 0, -s * .11))
			for i in 3:
				pad(
					EDGE,
					Vector3(193 * s, h - 39 - i * 39, 135 - i * 12),
					Vector3(109, 23, 197),
					Vector3(.29, 0, -s * .11)
				)
				pad(LAMP, Vector3(193 * s, h - 57 - i * 39, 34 - i * 12), Vector3(65, 9, 12), Vector3.ZERO, LIGHT)
	# Spine and hot circular power cell.
	for i in 8:
		pad(EDGE, Vector3(0, 96 + i * 51, 144), Vector3(86, 44, 75), Vector3(.18, 0, 0))
		pad(LAMP, Vector3(0, 96 + i * 51, 183), Vector3(25, 21, 8), Vector3.ZERO, LIGHT)
	for z in [-1, 1]:
		tube(DARK, Vector3(0, 372, z * 116), Vector3(0, 372, z * 187), 76)
		tube(STEEL, Vector3(0, 372, z * 187), Vector3(0, 372, z * 194), 58)
		tube(RUBBER, Vector3(0, 372, z * 194), Vector3(0, 372, z * 202), 49)
		tube(LAMP, Vector3(0, 372, z * 202), Vector3(0, 372, z * 205), 34, LIGHT)
		tube(DARK, Vector3(0, 372, z * 205), Vector3(0, 372, z * 208), 18)


func _hinge(s: int, y: int, r: int) -> void:
	tube(DARK, Vector3(-s * r, y, 0), Vector3(s * r, y, 0), r)
	tube(EDGE, Vector3(s * r, y, 0), Vector3(s * (r + 8), y, 0), r * .74)
	tube(RUBBER, Vector3(s * (r + 8), y, 0), Vector3(s * (r + 12), y, 0), r * .46)
	tube(_trim, Vector3(s * (r + 12), y, 0), Vector3(s * (r + 15), y, 0), r * .27)


# Flexing bellows sit inside the sliding cuff. A separate pivot lets the
# outer plate lag the piston slightly without delaying the hand or boot.
func seal(s: int) -> void:
	for y in [-74, -59, -44, -29]:
		shell(RUBBER, [[y, 57, 58], [y + 7, 65, 65], [y + 14, 58, 58]], Finish.SHELL, 10)
	tube(STEEL, Vector3(s * 55, -131, 12), Vector3(s * 55, -22, 12), 11)


func cuff(s: int) -> void:
	pad(_plate, Vector3(62 * s, -93, 9), Vector3(32, 68, 91), Vector3(0, 0, -s * .16))
	for z in [-17, 35]:
		tube(DARK, Vector3(74 * s, -86, z), Vector3(82 * s, -86, z), 9)


func tail(_s: int) -> void:
	pad(WEB, Vector3(0, -48, 0), Vector3(33, 97, 11), Vector3.ZERO, SOFT)
	pad(EDGE, Vector3(0, -89, 0), Vector3(37, 13, 14))
	pad(_trim, Vector3(0, -23, -6), Vector3(21, 7, 3))


func upper(s: int) -> void:
	var r := 70 if _slim else 81
	if _machine:
		_hinge(s, 0, 69)
		tube(EDGE, Vector3.ZERO, Vector3(0, -304, 0), 41)
		for z in [-47, 47]:
			tube(STEEL, Vector3(0, -79, z), Vector3(0, -261, z), 14)
		pad(_coat, Vector3(37 * s, -137, 0), Vector3(78, 149, 116))
	else:
		shell(
			_coat,
			[
				[-306, 49, 52],
				[-251, r - 7, r],
				[-226, r, r + 4],
				[-208, r - 5, r],
				[-138, r + 5, r + 7],
				[-29, r + 4, r + 9],
				[39, 56, 63]
			],
			SOFT
		)
		if detailed:
			for y in [-275, -250, -225]:
				pad(_coat.lightened(.09), Vector3(s * 42, y, 0), Vector3(51, 19, 122), Vector3(.27, 0, s * .26), SOFT)
		shell(WEB, [[-206, r + 3, r + 7], [-167, r + 4, r + 7]], SOFT)
	# Stepped pauldrons leave the actual shoulder free to rotate.
	var width := 134 if _boss else (107 if _heavy else r + 11)
	shell(
		_plate,
		[
			[-129, width - 18, 84, 0, 26 * s],
			[-74, width, 107, 0, 23 * s],
			[28, width, 105, 0, 16 * s],
			[79, width - 32, 76, 0, 11 * s],
			[91, 39, 44]
		],
		Finish.SHELL,
		10,
		.73
	)
	if _boss:
		shell(
			_coat,
			[
				[-47, 143, 119, 0, 24 * s],
				[71, 144, 134, 0, 26 * s],
				[127, 106, 104, 0, 32 * s],
				[144, 80, 77, 0, 33 * s]
			],
			Finish.SHELL,
			10,
			.54
		)
		for i in 3:
			pad(_trim, Vector3(s * (29 + i * 33), 55, -130), Vector3(19, 57, 9), Vector3(0, s * -.09, s * -.23))
	pad(_trim, Vector3(s * (width + 22), -44, 0), Vector3(8, 33, 120), Vector3(0, 0, .1 * s))
	for i in range(3 if _boss else (2 if _heavy else 1)):
		pad(_coat, Vector3((width + 8 - i * 13) * s, -97 - i * 44, 0), Vector3(40, 59, 147), Vector3(0, 0, .2 * s))
		pad(
			LAMP if _machine else STEEL,
			Vector3((width + 29 - i * 13) * s, -97 - i * 44, 0),
			Vector3(6, 9, 60),
			Vector3.ZERO,
			LIGHT if _machine else Finish.SHELL
		)


func forearm(s: int) -> void:
	_hinge(s, 0, 55)
	shell(DARK, [[-287, 41, 43], [-154, 59, 68], [-58, 59, 61], [-13, 46, 49]], SOFT)
	shell(_coat, [[-242, 50, 52], [-219, 56, 58], [-112, 71, 77], [-69, 62, 69]])
	pad(_plate, Vector3(49 * s, -151, 0), Vector3(44, 157, 92), Vector3(0, 0, -.11 * s))
	for y in [-235, -207]:
		shell(RUBBER, [[y, 59, 61], [y + 15, 60, 62]], SOFT)
	if _machine:
		tube(STEEL, Vector3(0, -44, 51), Vector3(0, -261, 44), 16)
		pad(LAMP, Vector3(73 * s, -140, 0), Vector3(7, 70, 10), Vector3.ZERO, LIGHT)


func hand(s: int) -> void:
	pad(DARK, Vector3(s * 16, 0, 0), Vector3(74, 101, 93), Vector3.ZERO, SOFT, .65)
	pad(_coat, Vector3(s * 49, 3, 0), Vector3(26, 73, 75))
	for i in 4:
		pad(
			EDGE if _machine else WEB,
			Vector3(s * 3, -35 + i * 22, -37),
			Vector3(80, 20, 34),
			Vector3.ZERO,
			SOFT,
			.8
		)
	pad(DARK, Vector3(-31 * s, 17, 16), Vector3(39, 44, 73), Vector3(.53, 0, 0), SOFT)


func thigh(s: int) -> void:
	var r := 87 if _slim else 97
	if _machine:
		_hinge(s, -67, 68)
		tube(EDGE, Vector3(0, -80, 0), Vector3(0, -425, 0), 49)
		for x in [-48, 48]:
			tube(STEEL, Vector3(x, -115, 39), Vector3(x, -392, 30), 16)
		shell(_coat, [[-342, 56, 57], [-264, r, 88], [-127, r + 6, 97], [-82, 71, 68]])
		pad(_plate, Vector3(22 * s, -229, -63), Vector3(126, 223, 74), Vector3(.13, -.32 * s, -.11 * s))
		pad(_trim, Vector3(23 * s, -165, -101), Vector3(93, 23, 7), Vector3(0, -.32 * s, 0))
	else:
		shell(
			_coat,
			[
				[-449, 64, 64],
				[-370, 76, 80],
				[-330, 87, 96],
				[-310, 81, 87],
				[-197, r, 106],
				[-94, r + 9, 115],
				[-30, r, 102],
				[38, 74, 79]
			],
			SOFT
		)
		if detailed:
			for y in [-412, -385, -358]:
				pad(_coat.lightened(.07), Vector3(0, y, 53), Vector3(127, 21, 49), Vector3(.21, 0, s * .23), SOFT)
		for y in [-292, -160]:
			shell(DARK, [[y, r + 3, 108], [y + 30, r + 4, 110]], SOFT)
		pad(WEB, Vector3(r * s, -222, 0), Vector3(69, 161, 142), Vector3.ZERO, SOFT)
		pad(_plate, Vector3((r + 12) * s, -179, 0), Vector3(65, 54, 148))
		pad(DARK, Vector3((r + 38) * s, -208, 0), Vector3(24, 54, 46))


func shin(s: int) -> void:
	_hinge(s, 0, 72)
	if _machine:
		tube(STEEL, Vector3(0, -43, 0), Vector3(0, -429, 0), 40)
		for x in [-43, 43]:
			tube(EDGE, Vector3(x, -59, 31), Vector3(x, -386, 22), 13)
		shell(_coat, [[-327, 54, 56], [-176, 85, 92, 10], [-107, 80, 85], [-66, 55, 63]])
		pad(_plate, Vector3(0, -204, -62), Vector3(104, 244, 54), Vector3(.15, 0, 0))
		pad(LAMP, Vector3(0, -181, -94), Vector3(9, 105, 6), Vector3(.15, 0, 0), LIGHT)
	else:
		shell(
			_coat,
			[[-393, 58, 58], [-288, 69, 73], [-205, 84, 93, 13], [-112, 84, 91, 12], [-52, 72, 78], [0, 65, 68]],
			SOFT
		)
		shell(DARK, [[-431, 63, 70], [-290, 72, 83], [-260, 82, 89]], SOFT)
		for y in [-378, -336, -294, -112]:
			shell(WEB, [[y, 78, 86], [y + 20, 80, 88]], SOFT)
	shell(
		_plate,
		[[-94, 47, 22, -65], [-38, 78, 39, -68], [32, 77, 42, -66], [83, 48, 25, -59]],
		Finish.SHELL,
		8,
		.59
	)
	pad(_coat, Vector3(0, -8, -101), Vector3(104, 77, 31))
	pad(_trim, Vector3(0, 7, -118), Vector3(63, 11, 7))


func boot(_s: int) -> void:
	if detailed:
		for i in 7:
			pad(EDGE if i in [0, 5] else DARK, Vector3(0, -81, -163 + i * 37), Vector3(161, 17, 19), Vector3(0, .08, 0))
		pad(EDGE, Vector3(0, -66, -196), Vector3(102, 11, 9))
	shell(RUBBER, [[-90, 71, 139, -52], [-79, 80, 146, -52], [-49, 78, 144, -53]], SOFT, 12, .54)
	shell(DARK, [[-52, 76, 142, -53], [-8, 74, 131, -52], [31, 64, 80, -6], [54, 59, 62]], SOFT, 12, .65)
	pad(_plate if _machine else WEB, Vector3(0, -29, -150), Vector3(146, 56, 99), Vector3(-.21, 0, 0))
	for y in [-4, 15, 34]:
		pad(EDGE, Vector3(0, y, -103 + y), Vector3(99, 12, 21), Vector3(.7, 0, 0))
	pad(_coat, Vector3(0, -22, 67), Vector3(124, 74, 48))
