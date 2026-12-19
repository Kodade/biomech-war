extends VBoxContainer

const Maps := preload("res://scripts/map_registry.gd")
var buttons: Array[Button] = []
var status := Label.new()
var series = NetworkManager.rotation
var ballot_id: int
var actions: Array[Button] = []


func open(rematch: Button, leave: Button) -> void:
	ballot_id = series.round_id
	if not rematch.disabled:
		actions.append(rematch)
	actions.append(leave)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color("ffc759"))
	add_child(status)
	var row := HBoxContainer.new()
	add_child(row)
	for i in 2:
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
		button.pressed.connect(series.cast.bind(ballot_id, i))
		row.add_child(button)
		buttons.append(button)
	series.tally_changed.connect(_refresh)
	_refresh()
	buttons[0].call_deferred("grab_focus")


func _refresh() -> void:
	if series.round_id != ballot_id:
		return
	var mine: int = series.votes.get(multiplayer.get_unique_id(), -1)
	status.text = ("VOTE ONCE" if mine < 0 else "VOTE LOCKED") + "   /   Ties go left   ·   Host can return anytime"
	for i in 2:
		buttons[i].text = "%s%s   ·   %d" % ["VOTED  ·  " if mine == i else "",
				Maps.get_display_name(series.choices[i]), series.count(i)]
		buttons[i].disabled = mine >= 0
		buttons[i].add_theme_color_override("font_disabled_color", Color("8cd9ff") if mine == i else Color("a6b4c8"))
	var chain := actions if mine >= 0 else buttons + actions
	for i in chain.size():
		var item: Button = chain[i]
		item.focus_previous = item.get_path_to(chain[i - 1])
		item.focus_next = item.get_path_to(chain[(i + 1) % chain.size()])
	_wire_row(actions, actions if mine >= 0 else buttons)
	if mine < 0:
		_wire_row(buttons, actions)
	elif get_viewport().gui_get_focus_owner() not in actions:
		actions[0].grab_focus()


# Guests have only one action below the ballot. Both choices lead to it.
func _wire_row(row: Array[Button], other: Array[Button]) -> void:
	for i in row.size():
		var item := row[i]
		var across := item.get_path_to(row[row.size() - 1 - i])
		var vertical := item.get_path_to(other[mini(i, other.size() - 1)])
		item.focus_neighbor_left = across
		item.focus_neighbor_right = across
		item.focus_neighbor_top = vertical
		item.focus_neighbor_bottom = vertical
