extends CanvasLayer

## What is drawn over the burning words of a result (testing/camera.gd and UI/transition.gd
## draw the words): the next level's title on a win, the reason and Try again / Menu on a
## loss, and the thanks, credits and Play again / Menu at the end of the game.
##
## Seconds after the result is locked:
## - 0.0: the camera starts its climb; this layer waits.
## - 0.33: the words appear (and the menu's start sound plays).
## - 0.6: these lines fade in over 0.2 s, and input counts from here.
## - 3.6: the next level, or the same level after a loss, loads by itself.
## The ending has no timer, and ignores input for its first second.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const MenuNav = preload("res://UI/menu_nav.gd")
const RESULT_SOUND = preload("res://assets/sfx/kill.wav")

enum Kind { WIN, LOSE, ENDING }

const WORDS_AT = 0.33
const SHOW_AT = 0.6
const FADE_IN = 0.2
const AUTO_AT = 3.6
const ENDING_INPUT_AT = 1.0
const MODIFIERS = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]

const REASONS = {
	0: "You ran out of oxygen.", # State.Cause.OXYGEN
	1: "A creature got you.", # State.Cause.CREATURE
	2: "Burned by your own fire.", # State.Cause.FIRE
}

var kind := Kind.WIN
var _elapsed := 0.0
var _last_frame_usec := 0
var _sounded := false
var _leaving := false
var _counting := true
var _root: Control
var _time_bar: Control
var _hint: Label
var _prompt: Label
var _nav: MenuNav
var _buttons: Array = []
# The side the left stick leans past 0.5 (-1, 0 or 1), tracked from the moment the screen opens.
var _stick_direction := 0
var _background_down := false


func _init(result_kind: Kind):
	kind = result_kind


func _ready():
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_counting = kind != Kind.ENDING
	# A stick held through the death is not a new tilt.
	for device in Input.get_connected_joypads():
		var value := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
		if absf(value) > 0.5:
			_stick_direction = 1 if value > 0.0 else -1
	_build()
	_root.visible = false
	_root.modulate.a = 0.0
	State.result_input = _on_input
	State.input_mode_changed.connect(_build)


func _exit_tree():
	if State.result_input == Callable(self, "_on_input"):
		State.result_input = Callable()


func _build():
	var shown := _root != null and _root.visible
	var alpha := _root.modulate.a if _root else 0.0
	var selected := 0
	if _nav and _nav.selected:
		selected = maxi(_buttons.find(_nav.selected), 0)
	if _root:
		_root.queue_free()
	if _nav:
		_nav.queue_free()
		_nav = null
	_buttons = []
	_time_bar = null
	_hint = null
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = shown
	_root.modulate.a = alpha
	add_child(_root)
	match kind:
		Kind.WIN:
			_build_win()
		Kind.LOSE:
			_build_lose()
		Kind.ENDING:
			_build_ending()
	if not _buttons.is_empty():
		_nav = MenuNav.new()
		if kind != Kind.LOSE:
			_nav.active = _elapsed >= ENDING_INPUT_AT
		_nav.cancelled.connect(_go_to_menu)
		add_child(_nav)
		if kind == Kind.LOSE:
			# Keys and gamepad buttons are read in _on_input; the menu only tracks the selection
			# (and the mouse's hover). Set after add_child: MenuNav's _ready() makes it always
			# process, and its own ui_left and ui_right, which A and D are in, moved the focus.
			_nav.process_mode = Node.PROCESS_MODE_DISABLED
		_nav.set_buttons(_buttons, _buttons[mini(selected, _buttons.size() - 1)])


func _build_win():
	var column := UIKit.vbox(0)
	UIKit.anchor_top_centre(column, 0.705)
	_root.add_child(column)
	var next_title := State.level_title(State.current_level + 1).replace("\n", " ")
	var next := UIKit.make_label("Next: " + next_title, UIKit.display_font(), 40, UIKit.TEXT)
	next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_outline(next, 6)
	column.add_child(next)
	column.add_child(UIKit.spacer(12))
	_time_bar = _make_time_bar()
	column.add_child(_time_bar)
	column.add_child(UIKit.spacer(10))
	var prompt := "Press any key to continue"
	if State.input_mode == State.InputMode.TOUCH:
		prompt = "Tap to continue"
	elif State.input_mode == State.InputMode.GAMEPAD:
		prompt = "Press any button to continue"
	_prompt = UIKit.make_label(prompt, UIKit.plain_font(), 22, UIKit.TEXT_2)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_shadow(_prompt)
	column.add_child(_prompt)


func _build_lose():
	var touch := State.is_touch_mode()
	# A click or tap away from the buttons tries again.
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(_on_background_input)
	_root.add_child(catcher)

	var column := UIKit.vbox(0)
	UIKit.anchor_top_centre(column, 0.615)
	_root.add_child(column)
	var reason := UIKit.make_label(REASONS.get(State.last_cause, REASONS[1]), UIKit.plain_font(), 26, UIKit.TEXT)
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_shadow(reason)
	column.add_child(reason)
	column.add_child(UIKit.spacer(14))
	var row := UIKit.hbox(18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	var height := GameButton.TOUCH_HEIGHT if touch else GameButton.HEIGHT
	var again := GameButton.new("Try again", height)
	var menu := GameButton.new("Menu", height)
	if State.input_mode == State.InputMode.KEYBOARD_MOUSE:
		if _counting:
			again.set_key("Enter")
		menu.set_key("Esc")
	again.pressed.connect(_try_again)
	menu.pressed.connect(_go_to_menu)
	row.add_child(again)
	row.add_child(menu)
	_buttons = [again, menu]
	column.add_child(UIKit.spacer(14))
	_time_bar = _make_time_bar()
	_time_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_time_bar)
	column.add_child(UIKit.spacer(8))
	_hint = UIKit.make_label(_lose_hint(), UIKit.plain_font(), UIKit.plain_size(20), UIKit.TEXT_2)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_shadow(_hint)
	column.add_child(_hint)


func _lose_hint() -> String:
	match State.input_mode:
		State.InputMode.TOUCH:
			return "Tap anywhere to try again"
		State.InputMode.GAMEPAD:
			return "Any button tries again. B goes to the menu." if _counting else "A picks. B goes to the menu."
	return "Any key tries again. It starts by itself in 3 seconds." if _counting else "Enter picks. Esc goes to the menu."


func _build_ending():
	var touch := State.is_touch_mode()
	var thanks := UIKit.make_label("All 8 levels cleared. Thanks for playing.", UIKit.plain_font(), 26, UIKit.TEXT)
	thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.anchor_top_centre(thanks, 0.38 if touch else 0.425)
	_root.add_child(thanks)

	var credits := UIKit.vbox(2)
	UIKit.anchor_top_centre(credits, 0.445 if touch else 0.50)
	_root.add_child(credits)
	var main_size := UIKit.plain_size(21)
	var small_size := UIKit.plain_size(20)
	var white := "[color=#ffffff]%s[/color]"
	credits.add_child(_credit_line(white % "Molotov Madness", 26))
	for line in [
		"by %s, %s and %s" % [white % "Twarit Waikar", white % "Angad Kambli", white % "Nishanth"],
		"Design by %s" % (white % "Nitya Meshram"),
		"Made for the WTF x IGDC Game Jam 2024 with the Godot Engine",
	]:
		credits.add_child(_credit_line(line, main_size))
	credits.add_child(UIKit.spacer(8))
	for line in [
		"Music: \"Metal Dark Matter\" and \"Brostep Metal Fusion with Polyrhythmic Elements\" (Pixabay)",
		"Fire shader by Yui Kinomoto (@arlez80) · Virtual Joystick by Marco Fazio · Font: Metal Mania",
	]:
		credits.add_child(_credit_line(line, small_size))

	var row := UIKit.hbox(18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	UIKit.anchor_top_centre(row, 0.79 if touch else 0.845)
	_root.add_child(row)
	var height := GameButton.TOUCH_HEIGHT if touch else GameButton.HEIGHT
	var again := GameButton.new("Play again", height)
	var menu := GameButton.new("Menu", height)
	if State.input_mode == State.InputMode.KEYBOARD_MOUSE:
		again.set_key("Enter")
		menu.set_key("Esc")
	again.pressed.connect(_play_again)
	menu.pressed.connect(_go_to_menu)
	row.add_child(again)
	row.add_child(menu)
	_buttons = [again, menu]


func _credit_line(bbcode: String, font_size: int) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", UIKit.plain_font())
	line.add_theme_font_size_override("normal_font_size", font_size)
	line.add_theme_color_override("default_color", UIKit.TEXT_2)
	line.text = "[center]%s[/center]" % bbcode
	# Wide enough for the longest line; the parent column centres it.
	line.custom_minimum_size.x = UIKit.plain_font().get_string_size(_strip_tags(bbcode), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 8.0
	return line


static func _strip_tags(bbcode: String) -> String:
	var regex := RegEx.create_from_string("\\[[^\\]]*\\]")
	return regex.sub(bbcode, "", true)


func _make_time_bar() -> Control:
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(280, 6)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_time_bar.bind(bar))
	return bar


func _draw_time_bar(bar: Control):
	# Once the countdown stops, the bar draws nothing but keeps its place, so the hint stays put.
	if not _counting:
		return
	var rect := Rect2(Vector2.ZERO, bar.size)
	bar.draw_style_box(UIKit.box(Color(1, 1, 1, 0.18), Color(0, 0, 0, 0), 0, 3), rect)
	var left := clampf((AUTO_AT - maxf(_elapsed, SHOW_AT)) / (AUTO_AT - SHOW_AT), 0.0, 1.0)
	if left <= 0.0:
		return
	var width := maxf(rect.size.x * left, 6.0)
	var points := PackedVector2Array([Vector2(0, 0), Vector2(width, 0), Vector2(width, rect.size.y), Vector2(0, rect.size.y)])
	var colors := PackedColorArray([UIKit.EMBER, UIKit.FOCUS, UIKit.FOCUS, UIKit.EMBER])
	bar.draw_polygon(points, colors)


func _process(delta):
	# Godot counts at most 8 physics steps' time (about 0.13 s) for one frame, so long frames
	# (shader compiles on the web, slow phones) made the screen run late. Count each frame's
	# real time, up to 0.5 s, so a hidden tab's pause does not count.
	var now := Time.get_ticks_usec()
	if _last_frame_usec > 0:
		delta = clampf((now - _last_frame_usec) / 1000000.0, delta, 0.5)
	_last_frame_usec = now
	_elapsed += delta
	if not _sounded and _elapsed >= WORDS_AT:
		_sounded = true
		var sound := AudioStreamPlayer.new()
		sound.stream = RESULT_SOUND
		add_child(sound)
		sound.play()
	if _elapsed >= SHOW_AT and not _root.visible:
		_root.visible = true
		create_tween().tween_property(_root, "modulate:a", 1.0, FADE_IN)
	if kind == Kind.ENDING and _nav and not _nav.active and _elapsed >= ENDING_INPUT_AT:
		_nav.active = true
	if _time_bar:
		_time_bar.queue_redraw()
	if _counting and _elapsed >= AUTO_AT:
		if kind == Kind.WIN:
			_next_level()
		else:
			_try_again()


## Every input event, before anything else sees it (State's window_input).
func _on_input(event: InputEvent):
	var tilt := _stick_tilt(event)
	if _leaving or _elapsed < SHOW_AT:
		return
	match kind:
		Kind.WIN:
			if _is_new_press(event):
				_next_level()
		Kind.LOSE:
			if tilt != 0:
				_move_focus(tilt)
			else:
				_lose_input(event)


func _is_new_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and not event.keycode in MODIFIERS
	if event is InputEventMouseButton:
		# Not the wheel.
		return event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	if event is InputEventJoypadButton or event is InputEventScreenTouch:
		return event.pressed
	return false


## A new tilt of the left stick past 0.5 (-1 or 1), or 0. A tilt counts only once the stick
## has been back inside 0.5 since the last one, or since the screen opened.
func _stick_tilt(event: InputEvent) -> int:
	if not (event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X):
		return 0
	var side := 0
	if absf(event.axis_value) > 0.5:
		side = 1 if event.axis_value > 0.0 else -1
	var tilt := side if _stick_direction == 0 else 0
	_stick_direction = side
	return tilt


## Keys and gamepad buttons on the lose screen. Until the player moves the focus, any of them
## tries again, even with the mouse over Menu; after that only Enter, Space and gamepad A pick.
## The left and right arrow keys, Tab and the d-pad move the focus, not A and D, which players
## still steering press.
func _lose_input(event: InputEvent):
	# Clicks and taps go to the buttons and the background (_on_background_input).
	if not (event is InputEventKey or event is InputEventJoypadButton) or not _is_new_press(event):
		return
	if _nav == null or _nav.selected == null:
		return
	var key: Key = event.keycode if event is InputEventKey else KEY_NONE
	var button: JoyButton = event.button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if event.is_action_pressed("ui_cancel"):
		_go_to_menu()
	elif key == KEY_LEFT or button == JOY_BUTTON_DPAD_LEFT:
		_move_focus(-1)
	elif key == KEY_RIGHT or button == JOY_BUTTON_DPAD_RIGHT:
		_move_focus(1)
	elif key == KEY_TAB:
		_move_focus(1 if _nav.selected == _buttons[0] else -1)
	elif _counting:
		# What the hint says, whatever is selected: passing the mouse over Menu selects it.
		_try_again()
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] or button == JOY_BUTTON_A:
		_nav.selected.activate()


func _move_focus(direction: int):
	if _nav == null:
		return
	_nav.select(_buttons[1] if direction > 0 else _buttons[0])
	if _counting:
		# Choosing stops the countdown for good. Enter now picks whichever button is selected,
		# so "Try again" loses its Enter cap, but not its width: the buttons stay put.
		_counting = false
		_hint.text = _lose_hint()
		_buttons[0].remove_key_keep_width()


func _on_background_input(event: InputEvent):
	if _leaving or _elapsed < SHOW_AT:
		return
	var touch := event is InputEventScreenTouch
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not (touch or click):
		return
	# Only a press that started here counts, not the release of a throw held through the death.
	if event.pressed:
		_background_down = true
	elif _background_down:
		_background_down = false
		_try_again()


func _leave():
	_leaving = true
	if _nav:
		_nav.active = false
	State.result_input = Callable()


func _next_level():
	if _leaving:
		return
	_leave()
	State.start_level(State.current_level + 1)


func _try_again():
	if _leaving:
		return
	_leave()
	State.start_level(State.current_level)


func _play_again():
	if _leaving:
		return
	_leave()
	State.start_level(0)


func _go_to_menu():
	if _leaving or (kind == Kind.ENDING and _elapsed < ENDING_INPUT_AT) or _elapsed < SHOW_AT:
		return
	_leave()
	State.go_to_menu()
