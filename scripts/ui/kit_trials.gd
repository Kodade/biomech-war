extends "res://scripts/route_panel.gd"
## Temporary launcher. The shared Field Trials menu can reuse add_trials().
func open(menu: Control, back: Button) -> void:
	menu.add_child(self)
	caption("FIELD TRIALS    /    SOLO", 28, ICE)
	caption("Offline only   •   No career stats   •   Return to restore your setup")
	add_trials(menu)
	button("Back", _close.bind(back))
	wire(_close.bind(back))


func add_trials(menu: Control) -> void:
	var trial: Callable = menu.launch_field_trial
	button("ECHO PUCK    /    Sector 7", _launch.bind(trial.bind(GameConfig.SoloSession.ECHO)))
	caption("Quick Flash  •  %s    /    Lure bots with footsteps and a reload.\nShoot the blinking puck or wait for the click." % _flash_hint(), 16)
	button("R-6 CARBINE    /    Sector 7", _launch.bind(trial.bind(GameConfig.SoloSession.R6)))
	caption("Replaces the AR-15. Tap to fire up to four shots per second.\n12 rounds   •   42 damage   •   Aim for a tighter view", 16)
	caption("Both kit trials end at 10 kills or 4 minutes.", 16, AMBER)
	button("WEEKLY ROUTE    /    Sector 7", _launch.bind(menu.open_local_challenge.bind(menu._open_field_trials)))
	caption("Race the clock, share a route code and earn a local plate.", 16)
	button("LAST SIGNAL    /    Bio-Vault", _launch.bind(menu.launch_last_signal))
	caption("Copy iris data, choose a route and defend the relay.\nCarry the core with your 1911. Recover it if you fall.", 16)


func _flash_hint() -> String:
	# The controls menu owns display names once custom bindings are available.
	if "controls" in GameConfig:
		var settings = GameConfig.get("controls")
		return "%s or %s" % [settings.label("quick_flash"), settings.label("quick_flash", true)]
	return "Q or D-pad left"


func _launch(action: Callable) -> void:
	queue_free()
	action.call()


func _close(back: Button) -> void:
	queue_free()
	back.grab_focus()
