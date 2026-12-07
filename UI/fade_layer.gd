extends CanvasLayer

## Fades to ink with "Loading..." between scenes. State owns it, so it lives through scene
## changes. Leaving a scene: the ink fades in, the label shows, and after two frames (so
## that they are on screen) the next scene loads. The new scene calls reveal() once its
## first frames, which compile its shaders, are done; the ink then fades out.

const UIKit = preload("res://UI/ui_kit.gd")

const FADE_OUT_TIME = 0.25
# A scene that never calls reveal() is shown after this many frames anyway.
const REVEAL_AFTER_FRAMES = 90

var busy := false
var _rect: ColorRect
var _label: Label
var _tween: Tween
var _covered_frames := -1


func _ready():
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.color = UIKit.INK
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.modulate.a = 0.0
	add_child(_rect)
	_label = UIKit.make_label("Loading...", UIKit.display_font(), 44, UIKit.CREAM)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.visible = false
	_rect.add_child(_label)
	visible = false


## Fades to ink over `fade_time`, then loads `scene`. `before_change` runs just before the
## scene changes.
func change_scene(scene: PackedScene, fade_time := 0.15, before_change := Callable()):
	if busy:
		return
	busy = true
	visible = true
	# While the ink covers the screen, it takes every click and tap.
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_rect, "modulate:a", 1.0, fade_time * (1.0 - _rect.modulate.a))
	await _tween.finished
	_label.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().paused = false
	if before_change.is_valid():
		before_change.call()
	get_tree().change_scene_to_packed(scene)
	_covered_frames = 0


## The new scene is ready to be seen.
func reveal():
	if _covered_frames < 0:
		return
	_covered_frames = -1
	busy = false
	_label.visible = false
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_rect, "modulate:a", 0.0, FADE_OUT_TIME)
	_tween.tween_callback(_hide_if_clear)


func is_covering() -> bool:
	return busy or (visible and _rect.modulate.a > 0.0)


func _hide_if_clear():
	if not busy:
		visible = false
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta):
	if _covered_frames >= 0:
		_covered_frames += 1
		if _covered_frames > REVEAL_AFTER_FRAMES:
			reveal()
