extends Control

## The HUD's plate at the top centre: oxygen above health, each a label and a bar.
## Oxygen at 30 or less turns amber and its fill pulses; under 10 it turns red, the label
## reads "No air!" and the plate glows red. When a hit takes health, the lost part of the
## bar stays white for 0.4 s, then shrinks away over 0.3 s.

const UIKit = preload("res://UI/ui_kit.gd")

const WIDTH = 440.0
const HEIGHT = 66.0
const PAD_LEFT = 12.0
const PAD_RIGHT = 16.0
const PAD_TOP = 8.0
const ROW = 22.0
const ROW_GAP = 6.0
const LABEL_COLUMN = 86.0
const LABEL_GAP = 12.0
const BAR_HEIGHT = 14.0
const WARNING_AT = 30.0
const DANGER_UNDER = 10.0

var oxygen_shown := 100.0
var health_shown := 100.0
## The right end of the white "lost health" part of the health bar.
var lag := 100.0
var _lag_tween: Tween
var _oxygen_label: Label
var _health_label: Label
var _time := 0.0


func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	size = custom_minimum_size
	_oxygen_label = _make_label("Oxygen", 0)
	_health_label = _make_label("Health", 1)
	oxygen_shown = State.oxygen
	health_shown = maxf(State.health, 0.0)
	lag = health_shown
	State.player_hit.connect(_on_hit)


func _make_label(text: String, row: int) -> Label:
	var label := UIKit.make_label(text, UIKit.display_font(), 30, UIKit.TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(LABEL_COLUMN + 24.0, 40.0)
	# Centred on its row; Metal Mania's capitals sit high in the line, hence the extra 2u.
	label.position = Vector2(PAD_LEFT + LABEL_COLUMN - label.size.x, _row_top(row) + ROW * 0.5 - 20.0 + 2.0)
	add_child(label)
	return label


func _row_top(row: int) -> float:
	return PAD_TOP + row * (ROW + ROW_GAP)


func _bar_rect(row: int) -> Rect2:
	var x := PAD_LEFT + LABEL_COLUMN + LABEL_GAP
	return Rect2(x, _row_top(row) + (ROW - BAR_HEIGHT) * 0.5, WIDTH - PAD_RIGHT - x, BAR_HEIGHT)


func _on_hit():
	# The bar holds the health from before the hit for 0.4 s, then shrinks to the new value.
	lag = maxf(lag, health_shown)
	if _lag_tween:
		_lag_tween.kill()
	_lag_tween = create_tween()
	_lag_tween.tween_interval(0.4)
	_lag_tween.tween_method(_shrink_lag.bind(lag), 0.0, 1.0, 0.3)


func _shrink_lag(t: float, from: float):
	lag = lerpf(from, maxf(State.health, 0.0), t)


func _process(delta):
	_time += delta
	var k := 1.0 - exp(-8.0 * delta)
	oxygen_shown = lerpf(oxygen_shown, State.oxygen, k)
	var health := maxf(State.health, 0.0)
	health_shown = lerpf(health_shown, health, k)
	if _lag_tween == null or not _lag_tween.is_running():
		lag = health_shown
	var no_air: bool = State.oxygen < DANGER_UNDER
	_oxygen_label.text = "No air!" if no_air else "Oxygen"
	_oxygen_label.add_theme_color_override("font_color", UIKit.NO_AIR if no_air else UIKit.TEXT)
	queue_redraw()


func _draw():
	var border := UIKit.EDGE
	if State.oxygen < DANGER_UNDER:
		border = UIKit.DANGER
	elif State.oxygen <= WARNING_AT:
		border = UIKit.WARNING
	var plate := UIKit.box(UIKit.PLATE, border, 1.5, 12)
	if State.oxygen < DANGER_UNDER:
		plate.shadow_color = Color(1.0, 0.23, 0.19, 0.55)
		plate.shadow_size = 18
	draw_style_box(plate, Rect2(Vector2.ZERO, size))

	var oxygen_rect := _bar_rect(0)
	var oxygen_color := UIKit.OXYGEN
	if State.oxygen < DANGER_UNDER:
		oxygen_color = UIKit.DANGER
	elif State.oxygen <= WARNING_AT:
		# Fades between 100% and 60% once a second.
		oxygen_color = UIKit.WARNING
		oxygen_color.a = 0.8 + 0.2 * cos(TAU * _time)
	_draw_bar(oxygen_rect, oxygen_shown / 100.0, oxygen_color)

	var health_rect := _bar_rect(1)
	_draw_bar(health_rect, 0.0, UIKit.HEALTH)
	if lag > health_shown + 0.1:
		_draw_fill(health_rect, lag / 100.0, Color.WHITE)
	_draw_fill(health_rect, health_shown / 100.0, UIKit.HEALTH)


func _draw_bar(rect: Rect2, fraction: float, color: Color):
	draw_style_box(UIKit.box(UIKit.BAR_EMPTY, UIKit.BAR_EMPTY, 0, 3), rect)
	_draw_fill(rect, fraction, color)


func _draw_fill(rect: Rect2, fraction: float, color: Color):
	fraction = clampf(fraction, 0.0, 1.0)
	if fraction <= 0.0:
		return
	var fill := Rect2(rect.position, Vector2(maxf(rect.size.x * fraction, 6.0), rect.size.y))
	draw_style_box(UIKit.box(color, color, 0, 3), fill)
