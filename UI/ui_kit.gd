extends RefCounted

## Colours, fonts and small helpers shared by every screen. Sizes are canvas units (u): the
## 2D canvas is at least 1152 x 648 units and grows with the window's aspect ratio
## (stretch mode canvas_items, aspect expand).

const INK = Color("060a1c")
const PLATE = Color(0.0235, 0.0392, 0.1098, 0.80)
const PANEL = Color(0.0235, 0.0392, 0.1098, 0.92)
const DIM = Color(0.0118, 0.0196, 0.0627, 0.62)
const EDGE = Color(0.4314, 0.7843, 1.0, 0.38)
const NEON = Color("36c0ff")
const BUTTON_FILL = Color(0.0471, 0.0784, 0.2118, 0.92)
const FOCUS = Color("ffc04d")
const FOCUS_FILL_TOP = Color(0.4706, 0.1725, 0.0235, 0.96)
const FOCUS_FILL_BOTTOM = Color(0.2745, 0.0706, 0.0157, 0.96)
const FOCUS_LABEL = Color("fff6dc")
const LOCKED_BORDER = Color(0.4706, 0.549, 0.7843, 0.35)
const LOCKED_FILL = Color(0.0314, 0.0471, 0.1255, 0.9)
const OXYGEN = Color("00a4eb")
const HEALTH = Color("ff583f")
const WARNING = Color("ffb020")
const DANGER = Color("ff3b30")
const BAR_EMPTY = Color("2b3048")
const CREAM = Color("ffe9b8")
const TEXT = Color("ffffff")
const TEXT_2 = Color("c9d4f0")
const EMBER = Color("e0260b")
const NO_AIR = Color("ffd0cb")

const DISPLAY_FONT = preload("res://assets/fonts/display_font.tres")

static var _plain_bold: FontVariation


## Metal Mania: 3D words, titles, headings, HUD labels and button labels. Never for numbers
## or sentences, and never under 28u.
static func display_font() -> Font:
	return DISPLAY_FONT


## The engine's built-in font (Open Sans SemiBold): sentences, numbers, hints and credits.
static func plain_font() -> Font:
	return ThemeDB.fallback_font


## A heavier copy of the plain font, for the level picker's numbers and key caps.
static func plain_bold_font() -> Font:
	if _plain_bold == null:
		_plain_bold = FontVariation.new()
		_plain_bold.base_font = ThemeDB.fallback_font
		_plain_bold.variation_embolden = 0.7
	return _plain_bold


static func make_label(text: String, font: Font, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A dark outline around a label, for text drawn straight over the game.
static func add_outline(label: Label, size: int, color := Color(0.0235, 0.0392, 0.1098, 0.9)):
	label.add_theme_constant_override("outline_size", size)
	label.add_theme_color_override("font_outline_color", color)


static func add_shadow(label: Label, color := Color(0, 0, 0, 0.85), outline := 4):
	label.add_theme_color_override("font_shadow_color", color)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", outline)


## A soft orange glow behind a heading.
static func add_glow(label: Label):
	label.add_theme_color_override("font_shadow_color", Color(1.0, 0.43, 0.08, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_constant_override("shadow_outline_size", 14)


static func box(fill: Color, border: Color, border_width: float, radius: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(int(round(border_width)))
	style.set_corner_radius_all(int(round(radius)))
	style.anti_aliasing = true
	style.corner_detail = 8
	return style


## A panel for menus and cards: Panel fill, 2u Edge border, 18u corners.
static func make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", box(PANEL, EDGE, 2, 18))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	return panel


## A full-screen dim layer that takes every click and tap behind a panel.
static func make_dim(alpha := 0.62) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(DIM.r, DIM.g, DIM.b, alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	return dim


static func margin_box(left: float, top: float, right: float, bottom: float) -> MarginContainer:
	var box_ := MarginContainer.new()
	box_.add_theme_constant_override("margin_left", int(left))
	box_.add_theme_constant_override("margin_top", int(top))
	box_.add_theme_constant_override("margin_right", int(right))
	box_.add_theme_constant_override("margin_bottom", int(bottom))
	box_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box_


static func vbox(separation: int) -> VBoxContainer:
	var box_ := VBoxContainer.new()
	box_.add_theme_constant_override("separation", separation)
	box_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box_


static func hbox(separation: int) -> HBoxContainer:
	var box_ := HBoxContainer.new()
	box_.add_theme_constant_override("separation", separation)
	box_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box_


static func spacer(height: float) -> Control:
	var space := Control.new()
	space.custom_minimum_size = Vector2(0, height)
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return space


## Keeps a control's centre at a point given as shares of its parent's size; it grows
## around that point to its minimum size.
static func anchor_centre(control: Control, x_fraction: float, y_fraction: float):
	control.anchor_left = x_fraction
	control.anchor_right = x_fraction
	control.anchor_top = y_fraction
	control.anchor_bottom = y_fraction
	control.offset_left = 0
	control.offset_right = 0
	control.offset_top = 0
	control.offset_bottom = 0
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BOTH


## Centres a control horizontally with its top edge at a share of its parent's height.
static func anchor_top_centre(control: Control, y_fraction: float, offset := 0.0):
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.anchor_top = y_fraction
	control.anchor_bottom = y_fraction
	control.offset_left = 0
	control.offset_right = 0
	control.offset_top = offset
	control.offset_bottom = offset
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_END


## Smallest plain text size for the input mode in use: 22u on touch, else `size`.
static func plain_size(size: int) -> int:
	return maxi(size, 22) if State.is_touch_mode() else size


## Distance of an element from the left edge: its normal margin, or more on notched phones.
static func left_margin(normal: float) -> float:
	return maxf(normal, State.safe_left + 12.0)


static func right_margin(normal: float) -> float:
	return maxf(normal, State.safe_right + 12.0)


static func top_margin(normal: float) -> float:
	return maxf(normal, State.safe_top + 8.0)


static func bottom_margin(normal: float) -> float:
	return maxf(normal, State.safe_bottom + 8.0)
