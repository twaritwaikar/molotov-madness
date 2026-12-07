extends Node

const FadeLayer = preload("res://UI/fade_layer.gd")

const LEVEL_COUNT = 8
var levels = [
	preload("res://levels/level_1.tscn"),
	preload("res://levels/level_2.tscn"),
	preload("res://levels/level_3.tscn"),
	preload("res://levels/level_4.tscn"),
	preload("res://levels/level_5.tscn"),
	preload("res://levels/level_6.tscn"),
	preload("res://levels/level_7.tscn"),
	preload("res://levels/level_8.tscn"),
]
var main_menu = preload("res://MainMenu.tscn")
# Index into levels: 0 is level 1.
var current_level = 0

# Each level's title as the jam game wrote it, for keyboard and mouse, touch and gamepad.
# Levels 1 and 2 teach the controls, so their titles name the device in use.
const LEVEL_TITLES = [
	["WASD? Click!", "Left thumb?\nRight thumb!", "Left stick?\nRight stick!"],
	["Clickhold", "Thumbhold", "Stickhold"],
	["Fast AF boiiiiiii"],
	["Border Control"],
	["No Man's Land"],
	["L for ?"],
	["Scared?"],
	["Unbeatable"],
]

var health
var molotovs
var oxygen = 100.0
var oxygenFinish
var throw_is_pressed = false
var throw_vector = Vector3.ZERO
var is_android = false
# Phones, tablets and touch laptops (native Android or a mobile browser): they get the
# virtual twin sticks. Other devices use keyboard, mouse and gamepad only.
var is_touch = false
# True on the Compatibility renderer (the web build), which has no SDFGI, SSIL, SSR or
# volumetric fog. The menu, the levels' WorldEnvironment and the rotating lights use it to
# light the scenes differently there, while desktop and Android keep their look. The
# player uses it to compile the throw's shaders early.
var is_compat = false

enum InputMode { KEYBOARD_MOUSE, TOUCH, GAMEPAD }
# The kind of device used last. Touch and gamepad players face where they walk; mouse
# players face the cursor. Prompts, hints and button sizes follow it.
var input_mode = InputMode.KEYBOARD_MOUSE

# What took the player's health: the lose screen names it.
enum Cause { OXYGEN, CREATURE, FIRE }
var last_cause = Cause.CREATURE

# True while a level runs: after its first frames (and the level 1 card) and before its
# result. Oxygen drains only then.
var playing = false
# The first of a win or a loss locks the level's result, so a win cannot turn into a loss
# (oxygen kept draining on the win screen) or a loss into a win (the last enemy burning to
# death after the player).
var result_locked = false
var result_success = false
# The result screen takes the input that State sees first (window_input) while this is set.
var result_input := Callable()
# The player has moved and thrown in this level: levels 1 and 2 keep their title until then.
var has_moved = false
var has_thrown = false

# Saved progress (user://progress.cfg).
const SAVE_PATH = "user://progress.cfg"
var unlocked = 1 # highest level the player may start, 1 to 8
var finished = false # has seen the ending
var sound_on = true
var seen_goal_card = false

# Safe areas of notched phones, in canvas units (0 on desktops). web/shell.html reports
# them in CSS pixels.
var safe_left = 0.0
var safe_right = 0.0
var safe_top = 0.0
var safe_bottom = 0.0
var _safe_px = [0.0, 0.0, 0.0, 0.0, 0.0]

# The menu reveals its title from white fog the first time only.
var menu_revealed = false

var fader: FadeLayer
var _js_callback = null
var _suffocation_sound_in = 0.0

signal camera_shake(intensity, time)
signal player_hit
signal turn_transition_on(success)
signal throw()
signal input_mode_changed
signal safe_area_changed
# Pause the level: the page left full screen, the tab or window lost focus, a phone was
# turned upright, or the gamepad in use was disconnected.
signal pause_requested
# Once a second while the player has no air.
signal suffocating

# Called when the node enters the scene tree for the first time.
func _ready():
	if OS.get_name() == "Android":
		is_android = true
	is_touch = is_android or OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()
	is_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if is_touch:
		input_mode = InputMode.TOUCH
	# window_input sees every event before any node can mark it as handled.
	get_tree().root.window_input.connect(_on_window_input)
	get_tree().root.size_changed.connect(_update_safe_area)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	load_progress()
	_apply_sound()
	fader = FadeLayer.new()
	add_child(fader)
	if OS.has_feature("web"):
		_connect_page()
	reset_variables()

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pause_requested.emit()

func _on_window_input(event: InputEvent):
	var mode = input_mode
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		mode = InputMode.TOUCH
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		mode = InputMode.GAMEPAD
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		mode = InputMode.KEYBOARD_MOUSE
	if mode != input_mode:
		input_mode = mode
		input_mode_changed.emit()
	if result_input.is_valid():
		result_input.call(event)

func _on_joy_connection_changed(_device: int, connected: bool):
	if not connected and input_mode == InputMode.GAMEPAD:
		pause_requested.emit()

func is_touch_mode() -> bool:
	return input_mode == InputMode.TOUCH

func reset_variables():
	health = 100
	molotovs = 0
	oxygen = 100.0
	oxygenFinish = false
	playing = false
	result_locked = false
	result_success = false
	result_input = Callable()
	last_cause = Cause.CREATURE
	has_moved = false
	has_thrown = false
	throw_is_pressed = false
	throw_vector = Vector3.ZERO
	_suffocation_sound_in = 0.0

func _process(delta):
	if not playing or result_locked:
		return
	# A frame that waited for a shader compile must not take a big bite of oxygen.
	delta = minf(delta, 0.1)
	oxygen = maxf(oxygen - (3.5 + 5.0 * molotovs) * delta, 0.0)
	if oxygen < 10.0:
		decrease_health_by(delta * 5.0, Cause.OXYGEN)
		_suffocation_sound_in -= delta
		if _suffocation_sound_in <= 0.0:
			_suffocation_sound_in = 1.0
			suffocating.emit()
	else:
		_suffocation_sound_in = 0.0

func increase_molotovs():
	molotovs += 1

func decrease_molotovs():
	molotovs -= 1

func finish_oxygen():
	oxygenFinish = true

func is_oxygen_finished():
	return oxygenFinish

## Takes health from the player. A creature's or a fire's damage is a hit (player_hit);
## running out of air is not.
func decrease_health_by(value, cause = Cause.CREATURE):
	if result_locked:
		return
	health -= value
	last_cause = cause
	if cause != Cause.OXYGEN:
		player_hit.emit()
	if health < 0:
		_lock_result(false)

func success():
	_lock_result(true)

func _lock_result(won: bool):
	if result_locked:
		return
	result_locked = true
	result_success = won
	playing = false
	throw_is_pressed = false
	if won:
		var number = current_level + 1
		unlocked = maxi(unlocked, mini(number + 1, LEVEL_COUNT))
		if number == LEVEL_COUNT:
			finished = true
		save_progress()
	turn_transition_on.emit(won)

func is_last_level() -> bool:
	return current_level == LEVEL_COUNT - 1

## Every way into a level goes through here: Play, Continue, New game, the level picker,
## Try again and Play again.
func start_level(index: int, fade_time := 0.15):
	current_level = clampi(index, 0, LEVEL_COUNT - 1)
	fader.change_scene(levels[current_level], fade_time, reset_variables)

func go_to_menu():
	fader.change_scene(main_menu, 0.15, reset_variables)

## A level scene starts (its HUD calls this). The level number comes from the scene, so a
## level started from the editor counts right too.
func begin_level(scene_path: String):
	for i in levels.size():
		if levels[i].resource_path == scene_path:
			current_level = i
	reset_variables()

## The title of a level (0 is level 1) for an input mode; titles of two lines keep their line break.
func level_title(index: int, mode = -1) -> String:
	if index < 0 or index >= LEVEL_COUNT:
		return ""
	if mode < 0:
		mode = input_mode
	var titles = LEVEL_TITLES[index]
	return titles[mode] if mode < titles.size() else titles[0]

## The level the menu's Continue starts: the highest open one (0 is level 1).
func continue_level() -> int:
	return clampi(unlocked, 1, LEVEL_COUNT) - 1

func is_level_cleared(index: int) -> bool:
	return index + 1 < unlocked or (index == LEVEL_COUNT - 1 and finished)

func set_sound(on: bool):
	sound_on = on
	_apply_sound()
	save_progress()

func _apply_sound():
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not sound_on)

func set_goal_card_seen():
	seen_goal_card = true
	save_progress()

func load_progress():
	var file = ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return
	unlocked = clampi(int(file.get_value("progress", "unlocked", 1)), 1, LEVEL_COUNT)
	finished = bool(file.get_value("progress", "finished", false))
	sound_on = bool(file.get_value("settings", "sound", true))
	seen_goal_card = bool(file.get_value("seen", "goal_card", false))

func save_progress():
	# Some private browser windows keep no files: play on without saving.
	if not OS.is_userfs_persistent():
		return
	var file = ConfigFile.new()
	file.set_value("progress", "unlocked", unlocked)
	file.set_value("progress", "finished", finished)
	file.set_value("settings", "sound", sound_on)
	file.set_value("seen", "goal_card", seen_goal_card)
	file.save(SAVE_PATH)

func molotov_hit_ground():
	camera_shake.emit(1.0, 0.3)

func call_throw(throw_vector):
	throw.emit()

# web/shell.html reports the page's safe areas and asks the game to pause when the page
# leaves full screen, the tab is hidden or the phone is turned upright.
func _connect_page():
	var bridge = JavaScriptBridge.get_interface("molotovPage")
	if bridge == null:
		return
	_js_callback = JavaScriptBridge.create_callback(_on_page_message)
	bridge.listen(_js_callback)

func _on_page_message(args: Array):
	if args.is_empty():
		return
	match str(args[0]):
		"pause":
			pause_requested.emit()
		"safe-area":
			if args.size() >= 6:
				for i in 5:
					_safe_px[i] = float(args[i + 1])
				_update_safe_area()

func _update_safe_area():
	var page_height = _safe_px[4]
	if page_height <= 0.0:
		return
	var units_per_px = get_tree().root.get_visible_rect().size.y / page_height
	safe_left = _safe_px[0] * units_per_px
	safe_top = _safe_px[1] * units_per_px
	safe_right = _safe_px[2] * units_per_px
	safe_bottom = _safe_px[3] * units_per_px
	safe_area_changed.emit()
