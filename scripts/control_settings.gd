extends RefCounted
## A profile stores simple input codes, never live event objects. Each action
## has a primary key/mouse input, an alternate key and a controller input.
const ACTIONS := {
	"move_forward":"Forward", "move_left":"Left", "move_back":"Back", "move_right":"Right",
	"sprint":"Sprint", "jump":"Jump", "crouch":"Crouch",
	"fire":"Fire", "ads":"Aim down sights", "reload":"Reload", "weapon_prev":"Previous weapon",
	"weapon_next":"Next weapon", "last_firearm":"Last firearm", "toggle_flashlight":"Flashlight",
	"quick_frag":"Throw frag", "quick_flash":"Throw flash", "quick_smoke":"Throw smoke",
	"scoreboard":"Scoreboard", "slot_1":"AR-15", "slot_2":"MP5", "slot_3":"1911",
	"slot_4":"RPG-7", "slot_5":"Frag", "slot_6":"Flash", "slot_7":"M870",
	"slot_8":"M24", "slot_9":"Phase-40", "slot_0":"Smoke", "team_ping":"Team Ping",
}
const DEFAULTS := {
	"mouse_ads":1.0, "mouse_scope":0.35, "stick_ads":0.6, "stick_scope":0.35,
	"toggle_ads":false, "toggle_crouch":false, "guns_only":false,
}
const PAD_NAMES := ["A","B","X","Y","Back","Guide","Start","L3","R3","LB","RB",
	"D-Up","D-Down","D-Left","D-Right","Misc","P1","P2","P3","P4","Touch"]
const MOUSE_NAMES := ["","LMB","RMB","MMB","Wheel ↑","Wheel ↓","Wheel ←","Wheel →","Mouse 4","Mouse 5"]
var options := DEFAULTS.duplicate()
var bindings := {}
var _defaults := {}


func initialize() -> void:
	for action in ACTIONS:
		var row := ["", "", ""]
		for event in InputMap.action_get_events(action):
			var code := encode(event)
			if code != "":
				row[2 if is_pad(code) else (0 if row[0] == "" else 1)] = code
		_defaults[action] = row
	bindings = _defaults.duplicate(true)


func reset() -> void:
	options = DEFAULTS.duplicate()
	bindings = _defaults.duplicate(true)
	_apply()


func encode(event: InputEvent) -> String:
	if event is InputEventKey and event.keycode != KEY_ESCAPE and event.keycode != KEY_NONE:
		return "k%d" % event.keycode
	if event is InputEventMouseButton:
		return "m%d" % event.button_index
	if event is InputEventJoypadButton and event.button_index not in [JOY_BUTTON_START, JOY_BUTTON_GUIDE]:
		return "b%d" % event.button_index
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and event.axis_value > 0.65:
		return "t%d" % event.axis
	return ""


func is_pad(code: String) -> bool:
	return code.begins_with("b") or code.begins_with("t")


func _decode(code: String) -> InputEvent:
	if code.length() < 2 or code.length() > 10 or not code.substr(1).is_valid_int():
		return null
	var id := code.substr(1).to_int()
	if id < 0 or id >= KEY_UNKNOWN or str(id) != code.substr(1):
		return null
	var event: InputEvent
	match code[0]:
		"k":
			if id < KEY_SPACE or (id >= 127 and id < 160) or id == KEY_ESCAPE or OS.get_keycode_string(id).is_empty():
				return null
			event = InputEventKey.new()
			event.keycode = id
		"m":
			if id < 1 or id >= MOUSE_NAMES.size():
				return null
			event = InputEventMouseButton.new()
			event.button_index = id
		"b":
			if id >= PAD_NAMES.size() or id in [JOY_BUTTON_START, JOY_BUTTON_GUIDE]:
				return null
			event = InputEventJoypadButton.new()
			event.button_index = id
		"t":
			if id not in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				return null
			event = InputEventJoypadMotion.new()
			event.axis = id
			event.axis_value = 1.0
		_:
			return null
	event.device = -1
	return event


func _apply() -> void:
	for action in ACTIONS:
		# Leave analog movement intact even when adding a movement button.
		for event in InputMap.action_get_events(action):
			if encode(event) != "":
				InputMap.action_erase_event(action, event)
		for code in bindings[action]:
			if code != "":
				InputMap.action_add_event(action, _decode(code))


func conflict(code: String) -> String:
	for action in bindings:
		if code in bindings[action]:
			return action
	return ""


## A wheel notch has no held state. Check both sides of a swap so moving
## a wheel binding onto Fire indirectly cannot break automatic weapons.
func _compatible(action: String, code: String) -> bool:
	if code not in ["m4", "m5", "m6", "m7"]:
		return true
	return action not in ["fire", "ads", "move_forward", "move_back", "move_left",
		"move_right", "sprint", "crouch", "scoreboard", "team_ping"]


func can_assign(action: String, column: int, code: String) -> bool:
	if not bindings.has(action) or column < 0 or column > 2:
		return false
	if _decode(code) == null or is_pad(code) != (column == 2) or not _compatible(action, code):
		return false
	var other := conflict(code)
	return other == "" or _compatible(other, bindings[action][column])


## Called after the player confirms a conflict. An empty destination moves
## the input, otherwise exchange the two inputs in one operation.
func assign(action: String, column: int, code: String) -> bool:
	if not can_assign(action, column, code):
		return false
	var other := conflict(code)
	if other != "":
		bindings[other][bindings[other].find(code)] = bindings[action][column]
	bindings[action][column] = code
	_apply()
	return true


func label(action: String, pad := false) -> String:
	var row: Array = bindings[action]
	return display(row[2] if pad else (row[0] if row[0] != "" else row[1]))


func display(code: String) -> String:
	if code == "":
		return "—"
	var id := code.substr(1).to_int()
	match code[0]:
		"m": return MOUSE_NAMES[id]
		"b": return PAD_NAMES[id]
		"t": return "LT" if id == JOY_AXIS_TRIGGER_LEFT else "RT"
	return OS.get_keycode_string(id)


func movement(pad: bool) -> String:
	if pad:
		return "Left stick"
	return " ".join([label("move_forward"), label("move_left"), label("move_back"), label("move_right")])


# A conflict move preserves the number of bindings on each device, even
# when the empty slot moves from Team Ping to a different action.
func _binding_counts(layout: Dictionary) -> Vector2i:
	var counts := Vector2i.ZERO
	for action in ACTIONS:
		var row: Array = layout[action]
		counts.x += int(row[0] != "") + int(row[1] != "")
		counts.y += int(row[2] != "")
	return counts


func write_config(cfg: ConfigFile) -> void:
	cfg.set_value("controls", "binding_counts", _binding_counts(bindings))
	cfg.set_value("controls", "bindings", bindings.duplicate(true))
	for key in options:
		cfg.set_value("controls", key, options[key])


func read_config(cfg: ConfigFile) -> void:
	reset()
	for key in DEFAULTS:
		var value: Variant = cfg.get_value("controls", key, DEFAULTS[key])
		if DEFAULTS[key] is bool:
			if value is bool:
				options[key] = value
		elif (value is float or value is int) and is_finite(value) and value >= 0.1 and value <= 2.0:
			options[key] = float(value)
	# Validate the entire layout before applying any swaps.
	var saved: Variant = cfg.get_value("controls", "bindings", {})
	if not saved is Dictionary:
		return
	# Pre-trials layouts may already use T or R3. Keep those assignments.
	var migrating: bool = not saved.has("team_ping")
	if migrating:
		saved = saved.duplicate(true)
		var ping: Array = _defaults.team_ping.duplicate()
		for row in saved.values():
			if row is Array:
				for i in [0, 2]:
					if ping[i] in row:
						ping[i] = ""
		saved.team_ping = ping
	var seen := {}
	for action in ACTIONS:
		var row: Variant = saved.get(action)
		if not row is Array or row.size() != 3:
			return
		for i in 3:
			var code: Variant = row[i]
			if code is not String:
				return
			if code == "":
				continue
			if seen.has(code) or is_pad(code) != (i == 2) or _decode(code) == null or not _compatible(action, code):
				return
			seen[code] = true
	# Older profiles have no recorded counts. They must still contain at
	# least the pre-Ping layout on each device. New saves also detect any
	# deleted binding, including extras added after migration.
	var counts := _binding_counts(saved)
	var minimum := _binding_counts(_defaults) - Vector2i.ONE
	if not cfg.has_section_key("controls", "binding_counts"):
		# Count free defaults added on upgrade. Earlier trial builds also
		# saved layouts without counts after players moved a conflicting key.
		minimum.x += int(saved.team_ping[0] == _defaults.team_ping[0])
		minimum.y += int(saved.team_ping[2] == _defaults.team_ping[2])
	elif migrating:
		# Only pre-trials profiles can legitimately omit the whole row.
		return
	if counts.x < minimum.x or counts.y < minimum.y:
		return
	var recorded: Variant = cfg.get_value("controls", "binding_counts", counts)
	if not recorded is Vector2i or recorded != counts:
		return
	for action in ACTIONS:
		bindings[action] = saved[action].duplicate()
	_apply()


func legend(pad: bool) -> String:
	var lines := [
		"[%s] Move  [%s] Sprint  [%s] Jump  [%s] Crouch" % [
			movement(pad), label("sprint", pad), label("jump", pad), label("crouch", pad)],
		"[%s] Fire  [%s] ADS  [%s] Reload  [%s] Light  [%s] Scores" % [
			label("fire", pad), label("ads", pad), label("reload", pad),
			label("toggle_flashlight", pad), label("scoreboard", pad)],
		"[%s/%s] Cycle  [%s] Last gun  [%s] Frag  [%s] Flash  [%s] Smoke" % [
			label("weapon_prev", pad), label("weapon_next", pad), label("last_firearm", pad),
			label("quick_frag", pad), label("quick_flash", pad), label("quick_smoke", pad)],
	]
	if GameConfig.support_enabled(GameConfig.SupportTrial.ARC):
		lines[2] = lines[2].replace(" Frag ", " Arc ")
	if GameConfig.field_trial() == GameConfig.SoloSession.ECHO:
		lines[2] = lines[2].replace(" Flash ", " Echo ")
	if GameConfig.is_signal_theft():
		lines[0] += "  [%s] Ping" % label("team_ping", pad)
	if not pad:
		var guns := PackedStringArray()
		for action in ["slot_1", "slot_2", "slot_3", "slot_4", "slot_7", "slot_8", "slot_9"]:
			if action == "slot_1" and GameConfig.field_trial() == GameConfig.SoloSession.R6:
				guns.append("[%s] R-6" % label(action))
				continue
			guns.append("[%s] %s" % [label(action), ACTIONS[action]])
		lines.append("  ".join(guns))
	return "\n".join(lines)
