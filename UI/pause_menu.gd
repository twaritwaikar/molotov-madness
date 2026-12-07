extends CanvasLayer

## The pause menu: Resume, Restart level, Sound on or off, Quit to menu. The game is paused
## (get_tree().paused) while it is open, and the music keeps playing. Esc, P, gamepad Start
## and gamepad B resume too. A tap outside the panel does nothing.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const MenuNav = preload("res://UI/menu_nav.gd")
const HintRow = preload("res://UI/hint_row.gd")

signal resumed

var _nav: MenuNav
var _root: Control
var _sound_button: GameButton
var _opened_frame := 0


func _ready():
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_nav = MenuNav.new()
	_nav.pick_with_start = false
	_nav.cancelled.connect(resume)
	add_child(_nav)
	State.input_mode_changed.connect(_build)
	_opened_frame = Engine.get_process_frames()
	_build()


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
	add_child(_root)
	_root.add_child(UIKit.make_dim())

	var panel := UIKit.make_panel()
	var width := 700.0 if touch else 480.0
	panel.custom_minimum_size = Vector2(width, 0)
	_root.add_child(panel)
	var margins := UIKit.margin_box(28 if touch else 30, 22, 28 if touch else 30, 22)
	panel.add_child(margins)
	var column := UIKit.vbox(0)
	margins.add_child(column)

	var heading := UIKit.make_label("Paused", UIKit.display_font(), 64, UIKit.CREAM)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_glow(heading)
	column.add_child(heading)
	var title := State.level_title(State.current_level).replace("\n", " ")
	var second := UIKit.make_label("Level %d of %d · %s" % [State.current_level + 1, State.LEVEL_COUNT, title],
			UIKit.plain_font(), 22, UIKit.TEXT_2)
	second.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(second)
	column.add_child(UIKit.spacer(18))

	var height := GameButton.TOUCH_HEIGHT if touch else GameButton.HEIGHT
	var resume_button := GameButton.new("Resume", height)
	var restart_button := GameButton.new("Restart level", height)
	_sound_button = GameButton.new(_sound_text(), height)
	var quit_button := GameButton.new("Quit to menu", height)
	var buttons: Array = [resume_button, restart_button, _sound_button, quit_button]
	if touch:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 14)
		grid.add_theme_constant_override("v_separation", 14)
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for button in buttons:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.min_width = 0.0
			grid.add_child(button)
		column.add_child(grid)
	else:
		var stack := UIKit.vbox(12)
		for button in buttons:
			stack.add_child(button)
		column.add_child(stack)
		column.add_child(UIKit.spacer(16))
		column.add_child(HintRow.new(["[up]", "[down]", "choose", "[Enter]", "pick", "[Esc]", "resume"],
				["[A]", "pick", "[B]", "resume"]))
	resume_button.pressed.connect(resume)
	restart_button.pressed.connect(_restart)
	_sound_button.pressed.connect(_toggle_sound)
	quit_button.pressed.connect(_quit)

	var first: GameButton = resume_button
	for button in buttons:
		if button.get_text() == selected_text:
			first = button
	_nav.set_buttons(buttons, first)
	UIKit.anchor_centre(panel, 0.5, 0.5 if touch else 0.54)


func _sound_text() -> String:
	return "Sound: On" if State.sound_on else "Sound: Off"


func _toggle_sound():
	State.set_sound(not State.sound_on)
	_sound_button.set_text(_sound_text())


func _input(event: InputEvent):
	if Engine.get_process_frames() <= _opened_frame + 1:
		return
	var resume_key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P
	var start_button: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	if resume_key or start_button:
		get_viewport().set_input_as_handled()
		resume()


func resume():
	if State.fader.is_covering():
		return
	get_tree().paused = false
	resumed.emit()
	queue_free()


func _restart():
	_nav.active = false
	State.start_level(State.current_level)


func _quit():
	_nav.active = false
	State.go_to_menu()
