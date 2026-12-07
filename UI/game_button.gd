extends Control

## The one button of every screen. It draws itself (fill, border, focus ring and glow) and
## holds its label, an optional small second label ("Level 4") and an optional key cap.
## It takes no engine focus: menus (UI/menu_nav.gd) move `selected` with the keyboard and
## gamepad, and the mouse selects by hovering. The project does not turn touches into mouse
## clicks (that would fire the mouse-aim code), so touches are handled here too: a finger
## lifted inside the button presses it.

const UIKit = preload("res://UI/ui_kit.gd")
const KeyCap = preload("res://UI/key_cap.gd")

signal pressed
signal hovered

enum Icon { NONE, PAUSE, SOUND_ON, SOUND_OFF, LOCK }

## Keyboard, mouse and gamepad: 64u tall. Touch: 84u.
const HEIGHT = 64.0
const TOUCH_HEIGHT = 84.0
const MIN_WIDTH = 250.0
const PADDING = 28.0
const RADIUS = 12.0

var selected := false:
	set(value):
		if selected != value:
			selected = value
			_restyle()
var locked := false:
	set(value):
		locked = value
		_restyle()
## Round corner buttons (the pause and sound buttons on touch): Plate fill and Edge border.
var plain_style := false
var icon := Icon.NONE:
	set(value):
		icon = value
		queue_redraw()
## A small flame at the top right: a level tile of a cleared level.
var flame_dot := false
var radius := RADIUS
var min_width := MIN_WIDTH
## Space on each side of the content.
var padding := PADDING

var _content: BoxContainer
var _label: Label
var _sub_label: Label
var _key_cap: Control
var _touch_down := false
var _mouse_down := false
var _scale_tween: Tween
var _extra_labels: Array[Label] = []


func _init(text := "", height := HEIGHT, label_size := 40):
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, height)
	_content = UIKit.hbox(12)
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	if not text.is_empty():
		_label = UIKit.make_label(text, UIKit.display_font(), label_size, UIKit.TEXT)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# Metal Mania sits a little high in its line: nudge the label down to look centred.
		_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_content.add_child(_label)
	mouse_entered.connect(_on_mouse_entered)
	resized.connect(func(): pivot_offset = size * 0.5)
	_restyle()


func set_text(text: String):
	if _label:
		_label.text = text
		update_minimum_size()


func get_text() -> String:
	return _label.text if _label else ""


## A small second label beside the main one, in the plain font ("Level 4"): 20u, 22u on touch.
func set_sub_text(text: String):
	if _sub_label == null:
		_sub_label = UIKit.make_label("", UIKit.plain_font(), UIKit.plain_size(20), UIKit.TEXT_2)
		_sub_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_content.add_child(_sub_label)
	_sub_label.text = text
	_sub_label.visible = not text.is_empty()
	update_minimum_size()


## A key cap after the label ("Enter"), or none for an empty key.
func set_key(key: String):
	if _key_cap:
		# Out of the row at once, so the label is centred again on the frame the cap goes.
		_content.remove_child(_key_cap)
		_key_cap.queue_free()
		_key_cap = null
	if not key.is_empty():
		_key_cap = KeyCap.new(key, 18, UIKit.TEXT_2, Color(0.788, 0.831, 0.941, 0.6))
		_content.add_child(_key_cap)
	update_minimum_size()


## Takes the key cap away but keeps the button as wide as it is, so the buttons beside it stay
## where they are.
func remove_key_keep_width():
	custom_minimum_size.x = size.x
	set_key("")


## Replaces the content with a column (a level tile: its number above its title).
func set_column(items: Array[Control]):
	for child in _content.get_children():
		child.queue_free()
	_label = null
	_sub_label = null
	_key_cap = null
	var column := UIKit.vbox(4)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for item in items:
		column.add_child(item)
		if item is Label:
			_extra_labels.append(item)
	_content.add_child(column)
	_restyle()


func set_height(height: float):
	custom_minimum_size.y = height
	update_minimum_size()


func _get_minimum_size() -> Vector2:
	var width := min_width
	if icon == Icon.NONE:
		width = maxf(width, _content.get_combined_minimum_size().x + padding * 2.0)
	return Vector2(width, custom_minimum_size.y)


## Presses the button: the pressed look, then the `pressed` signal.
func activate():
	if locked:
		return
	if _scale_tween:
		_scale_tween.kill()
	pivot_offset = size * 0.5
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.04)
	_scale_tween.tween_property(self, "scale", Vector2.ONE, 0.04)
	pressed.emit()


func _on_mouse_entered():
	if not locked and State.input_mode == State.InputMode.KEYBOARD_MOUSE:
		hovered.emit()


func _gui_input(event: InputEvent):
	if locked:
		if event is InputEventScreenTouch or event is InputEventMouseButton:
			accept_event()
		return
	var inside := false
	if event is InputEventScreenTouch:
		inside = Rect2(Vector2.ZERO, size).has_point(event.position)
		if event.pressed:
			_touch_down = true
			_press_look(true)
		elif _touch_down:
			_touch_down = false
			_press_look(false)
			if inside:
				activate()
		accept_event()
	elif event is InputEventScreenDrag:
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		inside = Rect2(Vector2.ZERO, size).has_point(event.position)
		if event.pressed:
			_mouse_down = true
			_press_look(true)
		elif _mouse_down:
			_mouse_down = false
			_press_look(false)
			if inside:
				activate()
		accept_event()


func _press_look(down: bool):
	if _scale_tween:
		_scale_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2(0.97, 0.97) if down else Vector2.ONE


func _restyle():
	var label_color := UIKit.TEXT
	if locked:
		label_color = Color(1, 1, 1, 0.28)
	elif selected and not plain_style:
		label_color = UIKit.FOCUS_LABEL
	if _label:
		_label.add_theme_color_override("font_color", label_color)
	for label in _extra_labels:
		if is_instance_valid(label):
			label.modulate = Color(1, 1, 1, 0.45) if locked else Color.WHITE
	queue_redraw()


func _draw():
	var rect := Rect2(Vector2.ZERO, size)
	if plain_style:
		var style := UIKit.box(UIKit.PLATE, UIKit.FOCUS if selected else UIKit.EDGE, 2 if selected else 1.5, radius)
		draw_style_box(style, rect)
	elif locked:
		draw_style_box(UIKit.box(UIKit.LOCKED_FILL, UIKit.LOCKED_BORDER, 2, radius), rect)
	elif selected:
		# Glow, a 3u ring of Focus at 35%, the focus fill from top to bottom, and the border.
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(0, 0, 0, 0)
		glow.set_corner_radius_all(int(radius))
		glow.shadow_color = Color(1.0, 0.47, 0.08, 0.6)
		glow.shadow_size = 22
		draw_style_box(glow, rect)
		var ring := UIKit.box(Color(0, 0, 0, 0), Color(UIKit.FOCUS, 0.35), 3, radius + 3)
		ring.draw_center = false
		ring.set_expand_margin_all(3)
		draw_style_box(ring, rect)
		_draw_vertical_gradient(rect, radius, UIKit.FOCUS_FILL_TOP, UIKit.FOCUS_FILL_BOTTOM)
		var border := UIKit.box(Color(0, 0, 0, 0), UIKit.FOCUS, 2, radius)
		border.draw_center = false
		draw_style_box(border, rect)
	else:
		draw_style_box(UIKit.box(UIKit.BUTTON_FILL, UIKit.NEON, 2, radius), rect)
	if flame_dot and not locked:
		var dot := Vector2(size.x - 16.0, 16.0)
		draw_circle(dot, 11.0, Color(1.0, 0.47, 0.08, 0.35))
		draw_circle(dot, 7.0, Color("ff4a1c"))
		draw_circle(dot, 5.0, Color("ffb04a"))
		draw_circle(dot + Vector2(0, 1), 2.0, Color("fff3c4"))
	_draw_icon()


func _draw_vertical_gradient(rect: Rect2, r: float, top: Color, bottom: Color):
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var corners := [
		[Vector2(rect.position.x + r, rect.position.y + r), PI],
		[Vector2(rect.end.x - r, rect.position.y + r), PI * 1.5],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5],
	]
	for corner in corners:
		for i in 7:
			var angle: float = corner[1] + PI * 0.5 * i / 6.0
			var p: Vector2 = corner[0] + Vector2(cos(angle), sin(angle)) * r
			points.append(p)
			colors.append(top.lerp(bottom, clampf((p.y - rect.position.y) / rect.size.y, 0.0, 1.0)))
	draw_polygon(points, colors)


func _draw_icon():
	var c := size * 0.5
	var white := Color(1, 1, 1, 0.28) if locked else Color.WHITE
	match icon:
		Icon.PAUSE:
			# Two bars, 37u tall.
			var h := 37.0
			var w := h * 5.0 / 16.0
			var gap := h * 4.0 / 16.0
			draw_style_box(UIKit.box(white, white, 0, 2), Rect2(c.x - gap * 0.5 - w, c.y - h * 0.5, w, h))
			draw_style_box(UIKit.box(white, white, 0, 2), Rect2(c.x + gap * 0.5, c.y - h * 0.5, w, h))
		Icon.SOUND_ON, Icon.SOUND_OFF:
			var s := 38.0 / 24.0
			var o := c - Vector2(12, 12) * s
			var speaker := PackedVector2Array([Vector2(3, 9), Vector2(7, 9), Vector2(12, 4.5), Vector2(12, 19.5),
					Vector2(7, 15), Vector2(3, 15)])
			for i in speaker.size():
				speaker[i] = o + speaker[i] * s
			draw_colored_polygon(speaker, white)
			if icon == Icon.SOUND_ON:
				draw_arc(o + Vector2(12, 12) * s, 4.5 * s, -0.9, 0.9, 12, white, 2.2 * s * 0.55, true)
				draw_arc(o + Vector2(12, 12) * s, 8.0 * s, -0.9, 0.9, 16, white, 2.2 * s * 0.55, true)
			else:
				draw_line(o + Vector2(15.5, 9) * s, o + Vector2(21.5, 15) * s, white, 2.2 * s * 0.6, true)
				draw_line(o + Vector2(21.5, 9) * s, o + Vector2(15.5, 15) * s, white, 2.2 * s * 0.6, true)
		Icon.LOCK:
			pass


## A padlock, `height` tall, centred on `centre`: for locked level tiles.
static func draw_lock(canvas: CanvasItem, centre: Vector2, height: float, color: Color):
	var body := Rect2(centre.x - height * 0.4, centre.y - height * 0.1, height * 0.8, height * 0.6)
	canvas.draw_style_box(UIKit.box(color, color, 0, height * 0.1), body)
	canvas.draw_arc(Vector2(centre.x, centre.y - height * 0.1), height * 0.26, PI, TAU, 16, color, height * 0.12, true)
	canvas.draw_line(Vector2(centre.x - height * 0.26, centre.y - height * 0.1), Vector2(centre.x - height * 0.26, centre.y - height * 0.02), color, height * 0.12)
	canvas.draw_line(Vector2(centre.x + height * 0.26, centre.y - height * 0.1), Vector2(centre.x + height * 0.26, centre.y - height * 0.02), color, height * 0.12)
