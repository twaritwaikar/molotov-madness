extends Control

## The level's title, word for word from the jam game, for the device in use.
## Keyboard and gamepad: bottom left, under a small "Level 7 of 8"; after 4 s it fades to 35%.
## Touch: bottom centre, between the two stick zones; after 4 s it fades out.
## Levels 1 and 2 teach the controls: their title stays until the player has moved and thrown.

const UIKit = preload("res://UI/ui_kit.gd")

const SHOW_TIME = 4.0

var _column: VBoxContainer
var _small: Label
var _title: Label
var _time := 0.0
var _faded := false
var _fade_tween: Tween


func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column = UIKit.vbox(0)
	add_child(_column)
	# White with a dark outline, like the title: it often sits on a wall's neon top.
	_small = UIKit.make_label("", UIKit.plain_font(), 20, UIKit.TEXT)
	UIKit.add_outline(_small, 4)
	_column.add_child(_small)
	_title = UIKit.make_label("", UIKit.display_font(), 48, UIKit.TEXT)
	UIKit.add_outline(_title, 7)
	_column.add_child(_title)
	State.input_mode_changed.connect(layout)
	State.safe_area_changed.connect(layout)
	resized.connect(layout)
	layout()


func layout():
	if _column == null:
		return
	var touch := State.is_touch_mode()
	var index: int = State.current_level
	var title := State.level_title(index)
	_title.text = title
	_title.add_theme_font_size_override("font_size", 44 if touch or title.contains("\n") else 48)
	_small.text = "Level %d of %d" % [index + 1, State.LEVEL_COUNT]
	_small.visible = not touch
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if touch else HORIZONTAL_ALIGNMENT_LEFT
	_column.size = Vector2.ZERO
	_column.reset_size()
	var column_size := _column.get_combined_minimum_size()
	if touch:
		_column.position = Vector2((size.x - column_size.x) * 0.5, size.y - UIKit.bottom_margin(26.0) - column_size.y)
	else:
		_column.position = Vector2(UIKit.left_margin(24.0), size.y - UIKit.bottom_margin(18.0) - column_size.y)
	if _faded:
		modulate.a = _faded_alpha()


func _faded_alpha() -> float:
	return 0.0 if State.is_touch_mode() else 0.35


func _process(delta):
	if _faded or not State.playing:
		return
	if State.current_level <= 1 and not (State.has_moved and State.has_thrown):
		return
	_time += delta
	if _time >= SHOW_TIME:
		_faded = true
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", _faded_alpha(), 0.5)
