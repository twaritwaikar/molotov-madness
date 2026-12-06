extends CanvasLayer

signal start_game

# The gamepad's right stick aims like the touch stick: hold to aim, release to throw.
const GAMEPAD_AIM_DEADZONE = 0.5

@onready var RightJoyStick = $VirtualJoyStickThrow

var throw_vector = Vector2.ZERO
var throw_was_pressed = false
# Called when the node enters the scene tree for the first time.
func _ready():
	if not State.is_touch:
		# Keyboard, mouse and gamepad only: keep the virtual sticks hidden and inert.
		for stick in [$VirtualJoyStickMove, $VirtualJoyStickThrow]:
			stick.hide()
			stick.process_mode = Node.PROCESS_MODE_DISABLED


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	var aim = RightJoyStick.output
	if not RightJoyStick.is_pressed:
		aim = Input.get_vector("throw_left", "throw_right", "throw_up", "throw_down", GAMEPAD_AIM_DEADZONE)
	var is_aiming = RightJoyStick.is_pressed or aim != Vector2.ZERO
	if is_aiming:
		throw_was_pressed = true
	else:
		if throw_was_pressed:
			throw_was_pressed = false
			State.call_throw(throw_vector)
	State.throw_is_pressed = is_aiming

	var throw_direction = (Vector3(aim.x, 0, aim.y)).normalized()
	#print(throw_direction)
	State.throw_vector = throw_direction
	#print(throw_direction)
