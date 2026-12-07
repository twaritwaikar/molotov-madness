extends Control

## When no creature is on screen, a chevron at the screen's edge points to the nearest one.
## It stays clear of the HUD plate and the corner buttons.

const UIKit = preload("res://UI/ui_kit.gd")

const SIZE = 28.0
const INSET = 40.0
# The top band where the plate and the corner buttons are.
const TOP_BAND = 110.0

var enemies: Node
var player: Node3D
var camera: Camera3D
var _position := Vector2.ZERO
var _direction := Vector2.ZERO
var _shown := false


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta):
	var was_shown := _shown
	_shown = _update()
	if _shown or was_shown:
		queue_redraw()


func _update() -> bool:
	if not State.playing or State.result_locked:
		return false
	if not is_instance_valid(enemies) or not is_instance_valid(camera) or not is_instance_valid(player):
		return false
	var screen := Rect2(Vector2.ZERO, size)
	var from := camera.unproject_position(player.global_position)
	var nearest: Node3D = null
	var nearest_distance := INF
	for enemy in enemies.get_children():
		if not enemy is Node3D or enemy.is_queued_for_deletion():
			continue
		if camera.is_position_in_frustum(enemy.global_position) and screen.has_point(camera.unproject_position(enemy.global_position)):
			return false
		var distance: float = player.global_position.distance_squared_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	if nearest == null:
		return false
	var target := camera.unproject_position(nearest.global_position)
	_direction = (target - from).normalized()
	if _direction == Vector2.ZERO:
		return false
	# Where the line from the player towards the creature leaves the inset screen.
	var inner := screen.grow(-INSET)
	var t := INF
	if _direction.x > 0.0:
		t = minf(t, (inner.end.x - from.x) / _direction.x)
	elif _direction.x < 0.0:
		t = minf(t, (inner.position.x - from.x) / _direction.x)
	if _direction.y > 0.0:
		t = minf(t, (inner.end.y - from.y) / _direction.y)
	elif _direction.y < 0.0:
		t = minf(t, (inner.position.y - from.y) / _direction.y)
	_position = from + _direction * maxf(t, 0.0)
	_position.x = clampf(_position.x, inner.position.x, inner.end.x)
	_position.y = clampf(_position.y, maxf(inner.position.y, UIKit.top_margin(14.0) + TOP_BAND - INSET), inner.end.y)
	return true


func _draw():
	if not _shown:
		return
	var d := _direction
	var side := Vector2(-d.y, d.x)
	var half := SIZE * 0.5
	var points := PackedVector2Array([
		_position + d * half,
		_position - d * half + side * half,
		_position - d * half * 0.2,
		_position - d * half - side * half,
	])
	draw_colored_polygon(points, UIKit.FOCUS)
	points.append(points[0])
	draw_polyline(points, UIKit.INK, 3.0, true)
