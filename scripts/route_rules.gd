extends RefCounted
## V1 fixes the arena, spawn, gate radius, permutation and timing rules.
## Change the prefix before comparing runs under different rules.
const PATH := "user://sector_routes.cfg"
const NAMES := ["Overpass", "West yard", "East yard", "Spawn yard", "Far yard", "Tunnel"]


static func weekly(unix_seconds: int, expert := false) -> String:
	# Week zero begins Monday 1969-12-29 UTC.
	var week := floori((unix_seconds + 259200) / 604800.0)
	return "S7-V1-%s-%06d" % ["X" if expert else "S", week % 1000000]


static func valid(code: String) -> bool:
	if code.length() != 14 or not (code.begins_with("S7-V1-S-") or code.begins_with("S7-V1-X-")):
		return false
	var digits := code.right(6)
	return digits.is_valid_int() and digits[0] not in ["+", "-"]


static func gates(code: String) -> Array[int]:
	if not valid(code):
		return []
	# Private, explicitly specified shuffle. Ambient effects may use the global RNG.
	var state := code.right(6).to_int() + 1
	var order: Array[int] = [1, 2, 4, 5]
	for i in range(order.size() - 1, 0, -1):
		state = (state * 48271) % 2147483647
		var j := (state >> 8) % (i + 1)
		var temp := order[i]
		order[i] = order[j]
		order[j] = temp
	if code.contains("-X-"):
		order.insert(2, 3)
	order.append(0)
	return order


static func clock(ms: int) -> String:
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]


static func best(code: String) -> int:
	var file := ConfigFile.new()
	if not valid(code) or file.load(PATH) != OK:
		return 0
	var value = file.get_value("times", code, 0)
	return value if value is int and value > 0 else 0


static func earned() -> bool:
	var file := ConfigFile.new()
	return file.load(PATH) == OK and file.get_value("identity", "runner", false) == true


static func record(code: String, ms: int) -> bool:
	if not valid(code) or ms <= 0:
		return false
	var file := ConfigFile.new()
	if file.load(PATH) not in [OK, ERR_FILE_NOT_FOUND]:
		return false
	var prior := best(code)
	if prior > 0 and prior <= ms:
		return true
	file.set_value("times", code, ms)
	file.set_value("identity", "runner", true)
	return file.save(PATH) == OK
