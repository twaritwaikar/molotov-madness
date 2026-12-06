extends Node

var levels =  [
	preload("res://levels/level_1.tscn"),
	preload("res://levels/level_2.tscn"),
	preload("res://levels/level_3.tscn"),
	preload("res://levels/level_4.tscn"),
	preload("res://levels/level_5.tscn"),
	preload("res://levels/level_6.tscn"),
	preload("res://levels/level_7.tscn"),
	preload("res://levels/level_8.tscn"),
	preload("res://MainMenu.tscn")
]
var current_level = 0

var health
var molotovs
var oxygenFinish
var time_until_switch
var switch_queued = true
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
# players face the cursor. The main menu shows the matching start prompt.
var input_mode = InputMode.KEYBOARD_MOUSE

signal camera_shake(intensity, time)
signal player_hit
signal turn_transition_on(success)
signal throw()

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
	reset_variables()
	pass # Replace with function body.

func _on_window_input(event: InputEvent):
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		input_mode = InputMode.TOUCH
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		input_mode = InputMode.GAMEPAD
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		input_mode = InputMode.KEYBOARD_MOUSE

func reset_variables():
	health = 100
	molotovs = 0
	oxygenFinish = false
	time_until_switch = 5
	switch_queued = false
	
func _process(delta):
	if switch_queued:
		time_until_switch -= delta
	if time_until_switch <= 0:
		reset_variables()
		get_tree().change_scene_to_packed(levels[current_level])
	
func increase_molotovs():
	molotovs += 1
	
func decrease_molotovs():
	molotovs -= 1
	
func finish_oxygen():
	oxygenFinish = true

func is_oxygen_finished():
	return oxygenFinish
	
func decrease_health_by(value):
	player_hit.emit()
	health -= value
	if health < 0:
		turn_transition_on.emit(false)
		switch_queued = true

func success():
	current_level += 1
	turn_transition_on.emit(true)
	switch_queued = true

func molotov_hit_ground():
	camera_shake.emit(1.0, 0.3)

func call_throw(throw_vector):
	throw.emit()
