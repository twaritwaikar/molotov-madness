extends CanvasLayer

## Level 1's card: the goal, what oxygen does, and the controls. It holds the game (the tree
## is paused, so oxygen waits) until "Got it", and is shown once: State saves that it was seen.
## It closes on Enter, Space, gamepad A or Start, or the button, not on other keys, so a
## player holding W does not skip it; input in its first 0.4 s is ignored.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const MenuNav = preload("res://UI/menu_nav.gd")
const KeyCap = preload("res://UI/key_cap.gd")

signal closed

const IGNORE_INPUT_FOR = 0.4

var _nav: MenuNav
var _root: Control
var _button: GameButton
var _age := 0.0
var _closing := false


func _ready():
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_nav = MenuNav.new()
	_nav.active = false
	add_child(_nav)
	State.input_mode_changed.connect(_build)
	_build()


func _build():
	if _root:
		_root.queue_free()
	var touch := State.is_touch_mode()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.add_child(UIKit.make_dim(0.5))

	var panel := UIKit.make_panel()
	panel.custom_minimum_size = Vector2(860 if touch else 620, 0)
	_root.add_child(panel)
	# Room for "Burn every creature to clear the area." on one line at 620u (471u of text).
	var margins := UIKit.margin_box(26, 24, 26, 24)
	panel.add_child(margins)
	var column := UIKit.vbox(0)
	margins.add_child(column)

	var heading := UIKit.make_label("Burn them all", UIKit.display_font(), 54 if touch else 66, UIKit.CREAM)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.add_glow(heading)
	column.add_child(heading)
	column.add_child(UIKit.spacer(6))
	var rows := UIKit.vbox(10)
	column.add_child(rows)
	rows.add_child(_row("flame", "Burn every creature to clear the area."))
	rows.add_child(_row("oxygen", "Your oxygen keeps dropping. Every fire burns it faster."))
	rows.add_child(_row("health", "Out of oxygen? Then you lose health."))
	column.add_child(UIKit.spacer(14))
	var line := ColorRect.new()
	line.color = Color(0.4314, 0.7843, 1.0, 0.25)
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(line)
	column.add_child(UIKit.spacer(12))
	column.add_child(_controls())
	column.add_child(UIKit.spacer(16))

	_button = GameButton.new("Got it", GameButton.TOUCH_HEIGHT if touch else GameButton.HEIGHT)
	_button.min_width = 300
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if State.input_mode == State.InputMode.KEYBOARD_MOUSE:
		_button.set_key("Enter")
	_button.pressed.connect(close)
	if _age < IGNORE_INPUT_FOR:
		_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_button)
	_nav.set_buttons([_button], _button)
	_nav.active = _age >= IGNORE_INPUT_FOR
	UIKit.anchor_centre(panel, 0.5, 0.55 if touch else 0.53)


func _row(picture: String, text: String) -> Control:
	var row := UIKit.hbox(12)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(74, 34)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.draw.connect(_draw_picture.bind(icon, picture))
	row.add_child(icon)
	var label := UIKit.make_label(text, UIKit.plain_font(), 26, UIKit.TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 100
	row.add_child(label)
	return row


func _draw_picture(icon: Control, picture: String):
	var c := icon.size * 0.5
	match picture:
		"flame":
			# The mockup's flame: a 24-unit drawing shown 40u tall.
			var unit := 40.0 / 24.0
			var origin := c - Vector2(12, 12) * unit
			var outer := _path(Vector2(12, 2), [
				[Vector2(13, 6), Vector2(17, 7.5), Vector2(17, 13)],
				[Vector2(12, 13), 5.0, Vector2(7, 13)],
				[Vector2(7, 11), Vector2(8, 9.5), Vector2(9, 8.5)],
				[Vector2(9.2, 10.5), Vector2(10, 11.5), Vector2(11, 11.5)],
				[Vector2(11, 8.5), Vector2(10, 5.5), Vector2(12, 2)],
			])
			var inner := _path(Vector2(12, 12), [
				[Vector2(12.6, 13.8), Vector2(14, 14.5), Vector2(14, 16.3)],
				[Vector2(12, 16.3), 2.0, Vector2(10, 16.3)],
				[Vector2(10, 14.7), Vector2(11.2, 13.9), Vector2(12, 12)],
			])
			icon.draw_colored_polygon(Transform2D(0.0, Vector2(unit, unit), 0.0, origin) * outer, Color("ff8a1e"))
			icon.draw_colored_polygon(Transform2D(0.0, Vector2(unit, unit), 0.0, origin) * inner, Color("ffe9b8"))
		"oxygen", "health":
			var bar := Rect2(0, c.y - 6, icon.size.x, 12)
			icon.draw_style_box(UIKit.box(UIKit.BAR_EMPTY, UIKit.BAR_EMPTY, 0, 3), bar)
			var fill_color := UIKit.OXYGEN if picture == "oxygen" else UIKit.HEALTH
			icon.draw_style_box(UIKit.box(fill_color, fill_color, 0, 3), Rect2(bar.position, Vector2(bar.size.x * 0.6, bar.size.y)))


## Points along a path of cubic curves ([control 1, control 2, end]) and half circles
## ([centre, radius, end], clockwise on screen), from a start point.
static func _path(start: Vector2, segments: Array) -> PackedVector2Array:
	var points := PackedVector2Array([start])
	var at := start
	for segment in segments:
		if segment[1] is float:
			var centre: Vector2 = segment[0]
			var from_angle := (at - centre).angle()
			for i in range(1, 13):
				points.append(centre + Vector2.from_angle(from_angle + PI * i / 12.0) * float(segment[1]))
		else:
			for i in range(1, 9):
				var t := i / 8.0
				points.append(at.bezier_interpolate(segment[0], segment[1], segment[2], t))
		at = segment[2]
	points.remove_at(points.size() - 1) # the end is the start
	return points


func _controls() -> Control:
	var size := UIKit.plain_size(21)
	match State.input_mode:
		State.InputMode.TOUCH:
			return _centred_text("Left thumb moves · right thumb aims · let go to throw", size)
		State.InputMode.GAMEPAD:
			return _centred_text("Left stick moves · right stick aims · let go to throw · Start pauses", size)
	# "W A S D move · mouse aims · click to throw · Esc pause", the keys drawn as key caps.
	# It wraps between its parts when the card is narrow.
	# The dots sit in the middle of an 18u box, so the gaps either side of them match.
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 6)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in [["[W]", "[A]", "[S]", "[D]", "move", "·"], ["mouse aims", "·"], ["click to throw", "·"], ["[Esc]", "pause"]]:
		var group := UIKit.hbox(4)
		for item in part:
			if item.begins_with("["):
				group.add_child(KeyCap.new(item.substr(1, item.length() - 2), 18, UIKit.TEXT, Color(1, 1, 1, 0.65)))
			else:
				var words := UIKit.make_label(item, UIKit.plain_font(), size, UIKit.TEXT_2)
				if item == "·":
					words.custom_minimum_size.x = 18
					words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				group.add_child(words)
		flow.add_child(group)
	return flow


func _centred_text(text: String, size: int) -> Label:
	var label := UIKit.make_label(text, UIKit.plain_font(), size, UIKit.TEXT_2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 100
	return label


func _process(delta):
	_age += delta
	if _age >= IGNORE_INPUT_FOR and not _nav.active and not _closing:
		_nav.active = true
		_button.mouse_filter = Control.MOUSE_FILTER_STOP


func close():
	if _closing or _age < IGNORE_INPUT_FOR:
		return
	_closing = true
	_nav.active = false
	State.set_goal_card_seen()
	closed.emit()
	queue_free()
