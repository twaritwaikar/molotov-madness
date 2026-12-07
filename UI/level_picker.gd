extends CanvasLayer

## The menu's level picker: 8 tiles with the levels' numbers and titles. A level opens when
## the one before it is cleared; locked tiles cannot be picked or selected. The selection
## starts on the highest open level.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const MenuNav = preload("res://UI/menu_nav.gd")
const HintRow = preload("res://UI/hint_row.gd")

signal picked(index: int)
signal closed

const TILE_SIZE = Vector2(176, 116)
# On touch the titles are 22u, and level 1's takes two lines: its tile needs 8u more.
const TOUCH_TILE_EXTRA = 8.0
const TILE_GAP = 14

var _nav: MenuNav
var _root: Control
var _done := false


func _ready():
	layer = 4
	_nav = MenuNav.new()
	_nav.cancelled.connect(close)
	add_child(_nav)
	State.input_mode_changed.connect(_build)
	_build()


func _build():
	var selected_index := State.continue_level()
	if _nav.selected != null and is_instance_valid(_nav.selected):
		selected_index = _nav.buttons.find(_nav.selected)
	if _root:
		_root.queue_free()
	var touch := State.is_touch_mode()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.add_child(UIKit.make_dim())

	var panel := UIKit.make_panel()
	_root.add_child(panel)
	var margins := UIKit.margin_box(26 if touch else 30, 18 if touch else 24, 26 if touch else 30, 18 if touch else 24)
	panel.add_child(margins)
	var column := UIKit.vbox(0)
	margins.add_child(column)
	var heading := UIKit.make_label("Levels", UIKit.display_font(), 54 if touch else 64, UIKit.CREAM)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_glow(heading)
	column.add_child(heading)
	var second := UIKit.make_label("Clear a level to open the next one.", UIKit.plain_font(), 22, UIKit.TEXT_2)
	second.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(second)
	column.add_child(UIKit.spacer(10 if touch else 14))

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(grid)
	var tiles: Array = []
	for index in State.LEVEL_COUNT:
		var tile := _make_tile(index)
		grid.add_child(tile)
		tiles.append(tile)
	column.add_child(UIKit.spacer(14 if touch else 18))
	if touch:
		var back := GameButton.new("Back", GameButton.TOUCH_HEIGHT)
		back.min_width = 300
		back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		back.pressed.connect(close)
		column.add_child(back)
		tiles.append(back)
	else:
		column.add_child(HintRow.new(["[left]", "[right]", "[up]", "[down]", "choose", "[Enter]", "play", "[Esc]", "back"],
				["[A]", "play", "[B]", "back"]))
	var first: GameButton = tiles[clampi(selected_index, 0, tiles.size() - 1)]
	if first.locked:
		first = tiles[State.continue_level()]
	_nav.set_buttons(tiles, first)
	UIKit.anchor_centre(panel, 0.5, 0.5)


func _make_tile(index: int) -> GameButton:
	var tile := GameButton.new("", TILE_SIZE.y + (TOUCH_TILE_EXTRA if State.is_touch_mode() else 0.0))
	tile.min_width = TILE_SIZE.x
	tile.padding = 6.0
	var open := index < State.unlocked or State.finished
	var title := State.level_title(index)
	var two_lines := title.contains("\n")
	var number := UIKit.make_label(str(index + 1), UIKit.plain_bold_font(), 40 if two_lines else 50, UIKit.TEXT)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var items: Array[Control] = [number]
	if open:
		var name_label := UIKit.make_label(title, UIKit.plain_font(), UIKit.plain_size(20), UIKit.TEXT_2)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_constant_override("line_spacing", -4)
		items.append(name_label)
	else:
		var lock := Control.new()
		lock.custom_minimum_size = Vector2(26, 28)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.draw.connect(func(): GameButton.draw_lock(lock, lock.size * 0.5 + Vector2(0, 2), 24.0, Color(0.788, 0.831, 0.941, 0.55)))
		items.append(lock)
	tile.set_column(items)
	tile.locked = not open
	tile.flame_dot = State.is_level_cleared(index)
	if open:
		tile.pressed.connect(_pick.bind(index))
	return tile


func _pick(index: int):
	if _done:
		return
	_done = true
	_nav.active = false
	picked.emit(index)


func close():
	if _done:
		return
	_done = true
	closed.emit()
	queue_free()
