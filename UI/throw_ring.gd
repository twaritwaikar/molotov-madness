extends Control

## While a throw is charged, a ring around the player sweeps from nothing to a full circle
## over the second it takes to reach full power, from amber to red.

const RADIUS = 34.0
const WIDTH = 5.0
const FROM = Color("ffc04d")
const TO = Color("ff583f")

var player: Node3D
var camera: Camera3D


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta):
	queue_redraw()


func _draw():
	if not is_instance_valid(player) or not is_instance_valid(camera) or State.result_locked:
		return
	if not (player.aiming or State.throw_is_pressed):
		return
	# The player reaches full power after a one-second hold (MAX_HOLD in player/player.gd).
	var power := clampf(player.hold_duration / 1.0, 0.0, 1.0)
	if power <= 0.0:
		return
	var centre := camera.unproject_position(player.global_position)
	draw_arc(centre, RADIUS + 1.5, 0, TAU, 48, Color(0.0235, 0.0392, 0.1098, 0.45), WIDTH + 3.0, true)
	draw_arc(centre, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * power, maxi(4, int(48 * power)), FROM.lerp(TO, power), WIDTH, true)
