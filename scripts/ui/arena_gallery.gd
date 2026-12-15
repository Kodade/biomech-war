extends Control
## Static captures from the four arenas. Swapping the background never
## starts a match, spawns a player or creates a second arena in memory.
const Registry := preload("res://scripts/map_registry.gd")
const BACKDROPS := {
	"sector7_ruins": preload("res://assets/arenas/sector7_ruins.jpg"),
	"foundry_09": preload("res://assets/arenas/foundry_09.png"),
	"bio_vault": preload("res://assets/arenas/bio_vault.png"),
	"deadlock_bridge": preload("res://assets/arenas/deadlock_bridge.jpg"),
}
const ICE := Color("8cd9ff")
var _arena := TextureRect.new()
var _cards: Array[Button] = []
var _index := Label.new()


func build(selector: OptionButton, mono: Font) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arena.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arena.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://scripts/ui/arena_backdrop.gdshader")
	_arena.material = fade
	add_child(_arena)
	_arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_index.position = Vector2(48, 444)
	_index.add_theme_font_size_override("font_size", 13)
	_index.add_theme_color_override("font_color", ICE)
	if mono:
		_index.add_theme_font_override("font", mono)
	add_child(_index)

	# These pointer shortcuts mirror the keyboard/controller dropdown.
	for i in Registry.MAPS.size():
		var entry: Dictionary = Registry.MAPS[i]
		var card := Button.new()
		card.name = entry.id
		card.tooltip_text = entry.name
		card.position = Vector2(48 + i * 98, 590)
		card.size = Vector2(90, 58)
		card.focus_mode = Control.FOCUS_NONE
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.pressed.connect(_select.bind(selector, i))
		add_child(card)
		_cards.append(card)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var frame := StyleBoxFlat.new()
			frame.bg_color = Color("0b1321")
			frame.set_border_width_all(2)
			frame.border_color = Color("35465a") if state in ["normal", "disabled"] else Color.WHITE
			card.add_theme_stylebox_override(state, frame)
		var photo := TextureRect.new()
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.texture = BACKDROPS.get(entry.id)
		photo.position = Vector2(3, 3)
		photo.size = card.size - Vector2(6, 6)
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(photo)


func _select(selector: OptionButton, index: int) -> void:
	if selector.disabled:
		return
	selector.select(index)
	selector.item_selected.emit(index)


func refresh(selector: OptionButton) -> void:
	var selected := maxi(selector.selected, 0)
	_arena.texture = BACKDROPS.get(Registry.MAPS[selected].id, BACKDROPS.sector7_ruins)
	_index.text = "ARENA   %02d  /  %02d" % [selected + 1, _cards.size()]
	for i in _cards.size():
		var card := _cards[i]
		card.disabled = selector.disabled
		card.mouse_default_cursor_shape = (
			Control.CURSOR_ARROW if selector.disabled else Control.CURSOR_POINTING_HAND
		)
		card.get_child(0).modulate = Color.WHITE if selected == i else Color("9babbf")
		for state in ["normal", "disabled"]:
			var frame := card.get_theme_stylebox(state) as StyleBoxFlat
			frame.border_color = ICE if selected == i else Color("35465a")
