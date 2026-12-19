extends RefCounted
## Local presentation only. The window, 2D HUD and input coordinates stay at
## display resolution, even when Godot renders the 3D world at a smaller size.

signal visuals_changed

const EFFECTS := ["grain_strength", "fringe_strength", "vignette_strength"]
const MIN_SCALE := 40
const PRESETS := ["Performance", "Balanced", "Quality"]
const SCALES := [50, 67, 100]
const SAMPLES := [Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X]

var scale_percent := 100
var msaa := Viewport.MSAA_4X
var show_fps := false
var grain_strength := 100
var fringe_strength := 100
var vignette_strength := 100
var bath_shadows := true


## Only seed a brand-new profile. Retina fullscreen has substantially more
## pixels than the menu window, even on a laptop with a small display.
func set_new_profile_defaults(is_mac: bool, screen_scale: float) -> void:
	if is_mac and screen_scale >= 2.0:
		scale_percent = 40
		msaa = Viewport.MSAA_2X


func select_preset(index: int) -> void:
	scale_percent = SCALES[index]
	msaa = SAMPLES[index]


## Derive the name so manual adjustments never leave a stale preset selected.
func preset_index() -> int:
	for i in PRESETS.size():
		if scale_percent == SCALES[i] and msaa == SAMPLES[i]:
			return i
	return -1


func read_config(cfg: ConfigFile) -> void:
	# Older profiles get the original native resolution and 4x MSAA.
	var scale: Variant = cfg.get_value("graphics", "scale_percent", 100)
	var samples: Variant = cfg.get_value("graphics", "msaa", Viewport.MSAA_4X)
	var fps: Variant = cfg.get_value("graphics", "show_fps", false)
	scale_percent = clampi(scale, MIN_SCALE, 100) if scale is int else 100
	msaa = samples if samples is int and samples in [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X] else Viewport.MSAA_4X
	show_fps = fps if fps is bool else false
	for key in EFFECTS:
		var value: Variant = cfg.get_value("graphics", key, 100)
		set(key, clampi(value, 0, 100) if value is int else 100)
	var shadows: Variant = cfg.get_value("graphics", "bath_shadows", true)
	bath_shadows = shadows if shadows is bool else true
	visuals_changed.emit()


func write_config(cfg: ConfigFile) -> void:
	cfg.set_value("graphics", "scale_percent", scale_percent)
	cfg.set_value("graphics", "msaa", msaa)
	cfg.set_value("graphics", "show_fps", show_fps)
	for key in EFFECTS:
		cfg.set_value("graphics", key, get(key))
	cfg.set_value("graphics", "bath_shadows", bath_shadows)


func apply(view: Viewport) -> void:
	if DisplayServer.get_name() == "headless":
		return
	view.msaa_3d = msaa
	view.scaling_3d_scale = scale_percent / 100.0


func apply_bodycam(material: ShaderMaterial) -> void:
	for key in EFFECTS:
		material.set_shader_parameter(key, get(key) / 100.0)
