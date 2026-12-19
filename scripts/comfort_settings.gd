extends RefCounted
## Local presentation only. Bus trims match default_bus_layout.tres at 100%.
const TRIMS := {"Ambience": -6.0, "Feedback": 0.0, "UI": 0.0}
const COLORS := [Color(0.85, 0.95, 1.0, 0.88), Color("#63ffbd"), Color("#ffcc52"), Color("#ff83de")]
const COLOR_NAMES := ["Ice", "Mint", "Amber", "Pink"]
const HIP_GAP := 8.0

var levels := {"Ambience": 100, "Feedback": 100, "UI": 100}
var reticle := 0
var bold := false
var large_text := false
var dark_flash := false


func read_config(cfg: ConfigFile) -> void:
	for bus in levels:
		levels[bus] = _number(cfg, bus, 100, 100)
	reticle = _number(cfg, "reticle", 0, COLORS.size() - 1)
	for key in ["bold", "large_text", "dark_flash"]:
		var value: Variant = cfg.get_value("comfort", key, false)
		set(key, value is bool and value)
	apply_audio()


func _number(cfg: ConfigFile, key: String, fallback: int, maximum: int) -> int:
	var value: Variant = cfg.get_value("comfort", key, fallback)
	return clampi(value, 0, maximum) if value is int else fallback


func write_config(cfg: ConfigFile) -> void:
	for bus in levels:
		cfg.set_value("comfort", bus, levels[bus])
	for key in ["reticle", "bold", "large_text", "dark_flash"]:
		cfg.set_value("comfort", key, get(key))


func apply_audio() -> void:
	for bus in levels:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var percent: int = levels[bus]
		AudioServer.set_bus_mute(index, percent == 0)
		if percent > 0:
			AudioServer.set_bus_volume_db(index, TRIMS[bus] + linear_to_db(percent / 100.0))


func text_size(pixels: int) -> int:
	return roundi(pixels * 1.2) if large_text else pixels


func flash_color(alpha: float) -> Color:
	return Color(0.03, 0.045, 0.07, alpha) if dark_flash else Color(0.95, 0.98, 1.0, alpha)


## Both the preview and the live HUD use these dimensions. Leave the gap
## alone so ADS and firing bloom always communicate the same information.
func bar_size() -> Vector2:
	return Vector2(4, 14) if bold else Vector2(2, 10)
