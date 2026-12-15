extends CanvasLayer
## Keep a visible frame across the menu -> arena scene change, including
## the driver's first draw. Headless tests and servers never wait for a GPU.

var _message: Label


func _ready() -> void:
	hide()
	if DisplayServer.get_name() == "headless":
		return
	layer = 100
	var background := ColorRect.new()
	background.color = Color("#0A0F1A")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message = Label.new()
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Load the imported resource at runtime, after a clean checkout has imported fonts.
	var font := load("res://assets/fonts/chakra-petch-latin-700-normal.woff2") as Font
	if font != null:
		_message.add_theme_font_override("font", font)
	_message.add_theme_font_size_override("font_size", 28)
	_message.add_theme_color_override("font_color", Color("#8CB8FF"))
	background.add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func begin(arena_name: String) -> void:
	if _message == null:
		return
	_message.text = "DEPLOYING  /  " + arena_name.to_upper()
	show()
	await RenderingServer.frame_post_draw
	await get_tree().process_frame


func waiting_for_players() -> void:
	if _message != null:
		_message.text = "WAITING FOR PLAYERS"


func finish() -> void:
	if visible:
		await RenderingServer.frame_post_draw
		hide()
