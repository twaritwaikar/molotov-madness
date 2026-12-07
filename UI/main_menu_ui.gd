extends CanvasLayer

## The main menu's buttons, under the burning title.
## - New player (nothing saved, or only level 1 open): "Play". A click or tap anywhere, Enter
##   or Start plays too, as in the jam game.
## - Returning player: "Continue" (the highest open level), "New game" and "Levels".
## - After the ending: "Levels" and "New game".
## "New game" starts level 1 and keeps every level open, so it asks nothing. Sound can be
## turned off at the bottom left, or with the speaker button at the top left on touch.
## Enter and gamepad A pick the selected button; gamepad Start picks the first one (Play,
## Continue, or Levels after the ending) wherever the selection is.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const MenuNav = preload("res://UI/menu_nav.gd")
const HintRow = preload("res://UI/hint_row.gd")
const LevelPicker = preload("res://UI/level_picker.gd")

## Start a level (0 is level 1).
signal start_requested(index: int)

var _nav: MenuNav
var _root: Control
var _row: BoxContainer
var _row_buttons: Array = []
var _sound_button: GameButton
var _picker: LevelPicker
var _starting := false
var _catcher_down := false
## How much of the buttons shows, for the first reveal (fade_in).
var reveal := 1.0:
	set(value):
		reveal = value
		if _root:
			_root.modulate.a = value


func _ready():
	layer = 2
	_nav = MenuNav.new()
	_nav.pick_with_start = false
	add_child(_nav)
	State.input_mode_changed.connect(_build)
	State.safe_area_changed.connect(_build)
	get_viewport().size_changed.connect(_fit_row)
	_build()


## Fades the buttons in after a wait. They take input all along: Enter still starts at once.
func fade_in(delay: float, time: float):
	reveal = 0.0
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(self, "reveal", 1.0, time)


func _is_new_player() -> bool:
	return State.unlocked <= 1 and not State.finished


func _build():
	var selected_text := ""
	if _nav.selected != null and is_instance_valid(_nav.selected):
		selected_text = _nav.selected.get_text()
	if _root:
		_root.queue_free()
	var touch := State.is_touch_mode()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = reveal
	_root.visible = _picker == null
	add_child(_root)
	_row = null

	if _is_new_player():
		var catcher := Control.new()
		catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		catcher.mouse_filter = Control.MOUSE_FILTER_STOP
		catcher.gui_input.connect(_on_catcher_input)
		_root.add_child(catcher)

	var height := GameButton.TOUCH_HEIGHT if touch else GameButton.HEIGHT
	_row_buttons = []
	if _is_new_player():
		var play := GameButton.new("Play", height)
		play.min_width = 340
		play.pressed.connect(_start.bind(0))
		_row_buttons = [play]
	else:
		var levels := GameButton.new("Levels", height)
		levels.pressed.connect(_open_picker)
		var new_game := GameButton.new("New game", height)
		new_game.pressed.connect(_start.bind(0))
		if State.finished:
			_row_buttons = [levels, new_game]
		else:
			var continue_button := GameButton.new("Continue", height)
			continue_button.set_sub_text("Level %d" % (State.continue_level() + 1))
			continue_button.pressed.connect(func(): _start(State.continue_level()))
			_row_buttons = [continue_button, new_game, levels]
	_fit_row()

	var hint: HintRow
	if _is_new_player():
		hint = HintRow.new(["Smash", "[Enter]", "or click"], ["Smash", "[Start]"], 22)
		hint.group_gap = 0
	else:
		hint = HintRow.new(["[left]", "[right]", "choose", "[Enter]", "play"], ["[A]", "play"], 22)
	UIKit.anchor_top_centre(hint, 0.905)
	_root.add_child(hint)

	if touch:
		_sound_button = GameButton.new("", GameButton.TOUCH_HEIGHT)
		_sound_button.plain_style = true
		_sound_button.radius = 16
		_sound_button.min_width = GameButton.TOUCH_HEIGHT
		_sound_button.size = Vector2(GameButton.TOUCH_HEIGHT, GameButton.TOUCH_HEIGHT)
		_sound_button.position = Vector2(UIKit.left_margin(22.0), UIKit.top_margin(18.0))
	else:
		_sound_button = GameButton.new("Sound", 48, 28)
		_sound_button.min_width = 0
		_sound_button.padding = 18
		_sound_button.anchor_top = 1.0
		_sound_button.anchor_bottom = 1.0
		_sound_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_sound_button.offset_left = UIKit.left_margin(24.0)
		_sound_button.offset_bottom = -UIKit.bottom_margin(20.0)
		_sound_button.offset_top = _sound_button.offset_bottom - 48
	_sound_button.pressed.connect(_toggle_sound)
	_root.add_child(_sound_button)
	_update_sound_button()

	var buttons: Array = _row_buttons.duplicate()
	if not touch:
		buttons.append(_sound_button)
	var first: GameButton = _row_buttons[0]
	for button in buttons:
		if button.get_text() == selected_text and not selected_text.is_empty():
			first = button
	_nav.set_buttons(buttons, first)
	_nav.active = _picker == null and not _starting


## One row of buttons, 18u apart, with its top edge at 79% of the height (80.5% on touch);
## a column if the row is wider than the screen less 48u.
func _fit_row():
	if _root == null or _row_buttons.is_empty():
		return
	var width := -18.0
	for button in _row_buttons:
		width += button.get_combined_minimum_size().x + 18.0
	var screen := get_viewport().get_visible_rect().size
	var stacked := width > screen.x - 48.0
	if _row != null and (_row is VBoxContainer) == stacked:
		return
	if _row != null:
		for button in _row_buttons:
			_row.remove_child(button)
		_row.queue_free()
	_row = UIKit.vbox(12) if stacked else UIKit.hbox(18)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for button in _row_buttons:
		_row.add_child(button)
	var top := 0.805 if State.is_touch_mode() else 0.79
	if stacked:
		top = 0.62
	UIKit.anchor_top_centre(_row, top)
	_root.add_child(_row)


func _update_sound_button():
	if State.is_touch_mode():
		_sound_button.icon = GameButton.Icon.SOUND_ON if State.sound_on else GameButton.Icon.SOUND_OFF
	else:
		_sound_button.set_text("Sound: On" if State.sound_on else "Sound: Off")


func _toggle_sound():
	State.set_sound(not State.sound_on)
	_update_sound_button()


func _input(event: InputEvent):
	var start: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	if not start or _picker != null or _starting or not _nav.is_armed() or _row_buttons.is_empty():
		return
	get_viewport().set_input_as_handled()
	_row_buttons[0].activate()


func _on_catcher_input(event: InputEvent):
	var touch := event is InputEventScreenTouch
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not (touch or click) or _picker != null:
		return
	if event.pressed:
		_catcher_down = true
	elif _catcher_down:
		_catcher_down = false
		_start(0)


func _open_picker():
	if _picker != null or _starting:
		return
	_nav.active = false
	# The menu's buttons and hints would show around the picker's panel.
	_root.visible = false
	_picker = LevelPicker.new()
	_picker.picked.connect(_start)
	_picker.closed.connect(_on_picker_closed)
	add_child(_picker)


func _on_picker_closed():
	_picker = null
	_root.visible = true
	_nav.active = true


func _start(index: int):
	if _starting:
		return
	_starting = true
	_nav.active = false
	start_requested.emit(index)
