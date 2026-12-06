extends RichTextLabel

## A level's control hint, such as "WASD? Click!". Like the main menu's start prompt, it
## follows the device used last (State.input_mode), so it changes during the level when the
## player switches devices. The scene's text is the keyboard and mouse hint.

@export_multiline var touch_text := ""
@export_multiline var gamepad_text := ""

var _keyboard_mouse_text := ""
var _one_line_top := 0.0
var _mode := -1


func _ready():
	_keyboard_mouse_text = text
	_one_line_top = offset_top
	_update_hint()


func _process(_delta):
	_update_hint()


func _update_hint():
	if State.input_mode == _mode:
		return
	_mode = State.input_mode
	var hint := _keyboard_mouse_text
	if _mode == State.InputMode.TOUCH and not touch_text.is_empty():
		hint = touch_text
	elif _mode == State.InputMode.GAMEPAD and not gamepad_text.is_empty():
		hint = gamepad_text
	text = hint
	# More lines stack upwards, so the last line stays where a one-line hint sits.
	var line_height := get_theme_font("normal_font").get_height(get_theme_font_size("normal_font_size")) \
			+ get_theme_constant("line_separation")
	offset_top = _one_line_top - hint.count("\n") * line_height
