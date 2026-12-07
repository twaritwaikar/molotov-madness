extends Node

## Moves the selection between a screen's buttons with the keyboard and the gamepad, and
## picks the selected one: ui_up, ui_down, ui_left and ui_right move (arrows, WASD, d-pad
## and left stick), ui_accept and the start action pick (Enter, Space, gamepad A and Start),
## ui_cancel backs out (Esc, gamepad B). Moves follow the buttons' places on screen, with no
## wrap-around. Hovering a button with the mouse selects it. Locked buttons are skipped.

const GameButton = preload("res://UI/game_button.gd")

signal cancelled

var buttons: Array = []
var selected: GameButton
var active := true:
	set(value):
		active = value
		_armed_frame = Engine.get_process_frames()
## Also pick with the start action (Enter and gamepad Start).
var pick_with_start := true
var _armed_frame := 0


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	_armed_frame = Engine.get_process_frames()


func set_buttons(list: Array, first: GameButton = null):
	for button in buttons:
		if is_instance_valid(button) and button.hovered.is_connected(_on_hovered):
			button.hovered.disconnect(_on_hovered)
	buttons = list
	for button in buttons:
		button.hovered.connect(_on_hovered.bind(button))
	select(first if first != null else _first_open())
	_armed_frame = Engine.get_process_frames()


func select(button: GameButton):
	if button != null and button.locked:
		return
	selected = button
	for other in buttons:
		other.selected = other == selected


func _first_open() -> GameButton:
	for button in buttons:
		if not button.locked:
			return button
	return null


func _on_hovered(button: GameButton):
	if active:
		select(button)


## True when the menu takes input: it is active and was not opened on this frame or the last
## (input on the frames the menu opened belongs to whatever opened it).
func is_armed() -> bool:
	return active and Engine.get_process_frames() > _armed_frame + 1


func _process(_delta):
	if not is_armed():
		return
	var parent := get_parent()
	if parent is CanvasItem and not parent.is_visible_in_tree():
		return
	var direction := Vector2.ZERO
	if Input.is_action_just_pressed("ui_left"):
		direction = Vector2.LEFT
	elif Input.is_action_just_pressed("ui_right"):
		direction = Vector2.RIGHT
	elif Input.is_action_just_pressed("ui_up"):
		direction = Vector2.UP
	elif Input.is_action_just_pressed("ui_down"):
		direction = Vector2.DOWN
	if direction != Vector2.ZERO:
		move(direction)
	if Input.is_action_just_pressed("ui_accept") or (pick_with_start and Input.is_action_just_pressed("start")):
		if selected != null and is_instance_valid(selected):
			selected.activate()
	elif Input.is_action_just_pressed("ui_cancel"):
		cancelled.emit()


## Selects the nearest open button in a direction, if there is one.
func move(direction: Vector2):
	if selected == null:
		select(_first_open())
		return
	var from := selected.get_global_rect().get_center()
	var best: GameButton = null
	var best_score := INF
	for button in buttons:
		if button == selected or button.locked or not button.is_visible_in_tree():
			continue
		var offset: Vector2 = button.get_global_rect().get_center() - from
		var along := offset.dot(direction)
		if along <= 1.0:
			continue
		var across := absf(offset.dot(Vector2(-direction.y, direction.x)))
		# Prefer buttons straight ahead: sideways distance counts double.
		var score := along + across * 2.0
		if score < best_score:
			best_score = score
			best = button
	if best != null:
		select(best)
