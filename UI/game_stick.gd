extends "res://addons/virtual_joystick/virtual_joystick.gd"

## A virtual stick of the HUD (touch only). At rest it shows its base faintly at
## `rest_centre`, so players see where to put their thumbs, and it moves to the thumb as
## before. While a panel, the level 1 card or a result screen is up it is disabled: it reads
## no touches, so they reach the buttons.

const DISC = preload("res://addons/virtual_joystick/textures/joystick_tip.png")

## Ring and disc strength at rest and while held.
const RING_ALPHA = 0.34
const RING_HELD_ALPHA = 0.70
const DISC_ALPHA = 0.30
const DISC_HELD_ALPHA = 0.62

var enabled := true
## Where the base's centre rests, in the stick's own coordinates.
var rest_centre := Vector2.ZERO


func _ready():
	super._ready()
	_tip.texture = DISC
	pressed_color = Color(1, 1, 1, DISC_HELD_ALPHA)
	_default_color = Color(1, 1, 1, DISC_ALPHA)
	_tip.modulate = _default_color
	_base.modulate.a = RING_ALPHA


func _input(event: InputEvent):
	if enabled:
		super._input(event)


func set_enabled(on: bool):
	enabled = on
	_reset()


func set_rest_centre(centre: Vector2):
	rest_centre = centre
	_base_default_position = centre - _base.size * 0.5
	if _touch_index == -1:
		_base.position = _base_default_position


func _process(_delta):
	_base.modulate.a = RING_HELD_ALPHA if _touch_index != -1 else RING_ALPHA
