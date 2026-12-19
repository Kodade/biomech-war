extends VBoxContainer
## Inline in the lobby's focus-following scroll area.
signal edited

const Maps := preload("res://scripts/map_registry.gd")
var toggle := Button.new()
var slots: Array[OptionButton] = []
var save := Button.new()
var hint := Label.new()
var order: Array
var series = NetworkManager.rotation


func _ready() -> void:
	add_child(toggle)
	toggle.pressed.connect(_toggle)
	for i in 3:
		var slot := OptionButton.new()
		for id in series.CORE:
			slot.add_item("%d   /   %s" % [i + 1, Maps.get_display_name(id)])
		slot.item_selected.connect(_choose.bind(i))
		slots.append(slot)
		add_child(slot)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("8cd9ff"))
	add_child(hint)
	save.text = "SAVE & ENABLE ROTATION"
	save.pressed.connect(_save)
	add_child(save)


func refresh(host: bool) -> void:
	visible = host and series.supports(NetworkManager.game_mode)
	if not visible:
		order = []
	var active: bool = not series.itinerary.is_empty()
	toggle.text = "STOP ROTATION   ·   %d / 3" % (series.index + 1) if active else (
			"CANCEL EDIT" if order else "SET UP ROTATION   ·   3 MATCHES")
	for i in 3:
		slots[i].visible = not order.is_empty()
		if order:
			slots[i].select(series.CORE.find(order[i]))
	save.visible = not order.is_empty()
	hint.visible = save.visible or active
	if active:
		hint.text = "Final match" if series.index == 2 else "Next vote  ·  " + Maps.get_display_name(series.itinerary[series.index + 1]) + " or alternate"


func _toggle() -> void:
	if not series.itinerary.is_empty():
		series.reset()
	elif order:
		order = []
	else:
		order = ProfileManager.load_rotation()
		hint.text = "Repeats swap places. Ties keep order."
	edited.emit()
	if order:
		slots[0].grab_focus()


func _choose(selection: int, i: int) -> void:
	var id: String = series.CORE[selection]
	var other := order.find(id)
	if other >= 0:
		order[other] = order[i]
	order[i] = id
	refresh(true)


func _save() -> void:
	if ProfileManager.save_rotation(order) != OK:
		hint.text = "Could not save rotation. Check local storage."
		return
	series.start(order)
	order = []
	edited.emit()
	toggle.grab_focus()
