extends Control

## A key or a gamepad button drawn as a small cap: "Enter", "Esc", "A", or an arrow key
## (drawn as a shape, so it needs no arrow characters in the font).

const UIKit = preload("res://UI/ui_kit.gd")

const ARROWS = {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}

var text := ""
var font_size := 18
var color := Color.WHITE
var border_color := Color(1, 1, 1, 0.65)
var _arrow := Vector2.ZERO


func _init(key := "", size := 18, text_color := Color.WHITE, border := Color(1, 1, 1, 0.65)):
	text = key
	_arrow = ARROWS.get(key, Vector2.ZERO)
	font_size = size
	color = text_color
	border_color = border
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _get_minimum_size() -> Vector2:
	var height := font_size + 11.0
	if _arrow != Vector2.ZERO:
		return Vector2(height, height)
	var width := UIKit.plain_bold_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return Vector2(maxf(width + 17.0, height), height)


func _draw():
	draw_style_box(UIKit.box(Color(0, 0, 0, 0.25), border_color, 1.5, 5), Rect2(Vector2.ZERO, size))
	var centre := size * 0.5
	if _arrow != Vector2.ZERO:
		var length := font_size * 0.62
		var head := font_size * 0.32
		var tip := centre + _arrow * length * 0.5
		var tail := centre - _arrow * length * 0.5
		var side := Vector2(-_arrow.y, _arrow.x)
		draw_line(tail, tip - _arrow * head * 0.6, color, maxf(2.0, font_size * 0.12), true)
		draw_colored_polygon(PackedVector2Array([tip, tip - _arrow * head + side * head * 0.75,
				tip - _arrow * head - side * head * 0.75]), color)
		return
	var font := UIKit.plain_bold_font()
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	var baseline := (size.y - ascent - descent) * 0.5 + ascent
	draw_string(font, Vector2(0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
