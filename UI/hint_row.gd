extends HBoxContainer

## A row of key caps and words under a menu, such as "[up] [down] choose  [Enter] pick".
## Items in brackets are key caps ("[Enter]", "[A]"; "[up]", "[down]", "[left]" and "[right]"
## draw arrows); other items are words. The row shows the keyboard items or the gamepad items
## for the device in use, follows it live, and hides on touch.

const UIKit = preload("res://UI/ui_kit.gd")
const KeyCap = preload("res://UI/key_cap.gd")

var keyboard_items: Array = []
var gamepad_items: Array = []
var font_size := 20
## Extra space before a key cap that follows a word, between pairs such as "choose  [Enter]".
## 0 for a sentence such as "Smash [Enter] or click".
var group_gap := 12
var _mode := -1


func _init(keyboard: Array = [], gamepad: Array = [], size := 20):
	keyboard_items = keyboard
	gamepad_items = gamepad
	font_size = size
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)


func _ready():
	State.input_mode_changed.connect(_update)
	_update()


func set_items(keyboard: Array, gamepad: Array):
	keyboard_items = keyboard
	gamepad_items = gamepad
	_mode = -1
	_update()


func _update():
	if State.input_mode == _mode:
		return
	_mode = State.input_mode
	for child in get_children():
		child.queue_free()
	var items: Array = gamepad_items if _mode == State.InputMode.GAMEPAD else keyboard_items
	# Hidden on touch, and when there is nothing to say; it keeps its height so the layout does not jump.
	modulate.a = 0.0 if _mode == State.InputMode.TOUCH or items.is_empty() else 1.0
	if _mode == State.InputMode.TOUCH:
		items = keyboard_items if not keyboard_items.is_empty() else gamepad_items
	var previous_was_word := false
	for item in items:
		var text := str(item)
		if text.begins_with("[") and text.ends_with("]"):
			if previous_was_word and group_gap > 0:
				add_child(UIKit.spacer(0))
				get_child(get_child_count() - 1).custom_minimum_size.x = group_gap
			add_child(KeyCap.new(text.substr(1, text.length() - 2), font_size - 2))
			previous_was_word = false
		else:
			add_child(UIKit.make_label(text, UIKit.plain_font(), font_size, UIKit.TEXT_2))
			previous_was_word = true
