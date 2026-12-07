extends CanvasLayer

## A level's HUD: the oxygen and health plate, the level title, the red screen edges of low
## oxygen and of hits, the throw power ring and the arrow to the nearest creature, and on
## touch screens the virtual sticks and the pause button. It also starts the level once its
## first frames are drawn, and opens the level 1 card, the pause menu and the result screens.

const UIKit = preload("res://UI/ui_kit.gd")
const GameButton = preload("res://UI/game_button.gd")
const HudPlate = preload("res://UI/hud_plate.gd")
const LevelTitle = preload("res://UI/level_title.gd")
const GameStick = preload("res://UI/game_stick.gd")
const ThrowRing = preload("res://UI/throw_ring.gd")
const EnemyArrow = preload("res://UI/enemy_arrow.gd")
const PauseMenu = preload("res://UI/pause_menu.gd")
const ResultScreen = preload("res://UI/result_screen.gd")
const GoalCard = preload("res://UI/goal_card.gd")
const LevelWarmUp = preload("res://levels/level_warm_up.gd")
const STICK_SCENE = preload("res://addons/virtual_joystick/virtual_joystick_scene.tscn")

# The gamepad's right stick aims like the touch stick: hold to aim, release to throw.
const GAMEPAD_AIM_DEADZONE = 0.5
# The level shows after this many frames, which compile its shaders. On the web build
# _warm_up_throw() in player/player.gd needs five. The first time a level starts in a visit,
# levels/level_warm_up.gd needs LevelWarmUp.FRAMES.
const WARM_UP_FRAMES_COMPAT = 6
const WARM_UP_FRAMES = 2
# The stick zones leave the top of the screen to the HUD. At rest the sticks show their
# base this far from the sides and the top.
const STICK_ZONE_TOP = 104.0
const STICK_ZONE_WIDTH = 450.0
const STICK_REST_SIDE = 215.0
const STICK_REST_TOP = 470.0

var throw_vector = Vector2.ZERO
var throw_was_pressed = false

var _hud: Control
var _plate: HudPlate
var _title: LevelTitle
var _vignette: TextureRect
var _pause_button: GameButton
var _move_stick: GameStick
var _throw_stick: GameStick
var _pause_menu: PauseMenu
var _card: GoalCard
var _result: ResultScreen
var _flash := 0.0
var _time := 0.0


func _ready():
	layer = 1
	var level: Node = owner if owner != null else get_tree().current_scene
	State.begin_level(level.scene_file_path if level != null else "")

	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	_vignette = _make_vignette()
	_hud.add_child(_vignette)
	if State.is_touch:
		_move_stick = _make_stick(false)
		_throw_stick = _make_stick(true)
	_title = LevelTitle.new()
	_hud.add_child(_title)
	var ring := ThrowRing.new()
	var arrow := EnemyArrow.new()
	if level != null:
		ring.player = level.get_node_or_null("Player")
		ring.camera = level.get_node_or_null("Camera3D")
		arrow.player = ring.player
		arrow.camera = ring.camera
		arrow.enemies = level.get_node_or_null("Enemies")
		# The level's music keeps playing in the pause menu.
		var music := level.get_node_or_null("AudioStreamPlayer")
		if music != null:
			music.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.add_child(ring)
	_hud.add_child(arrow)
	_plate = HudPlate.new()
	_hud.add_child(_plate)
	# Touch only, as tall as the touch buttons.
	_pause_button = GameButton.new("", GameButton.TOUCH_HEIGHT)
	_pause_button.plain_style = true
	_pause_button.radius = 16
	_pause_button.min_width = GameButton.TOUCH_HEIGHT
	_pause_button.icon = GameButton.Icon.PAUSE
	_pause_button.size = Vector2(GameButton.TOUCH_HEIGHT, GameButton.TOUCH_HEIGHT)
	_pause_button.pressed.connect(State.pause_requested.emit)
	_hud.add_child(_pause_button)
	arrow.keep_clear = [_plate, _pause_button]

	State.turn_transition_on.connect(_on_result)
	State.player_hit.connect(_on_hit)
	State.pause_requested.connect(_on_pause_requested)
	State.input_mode_changed.connect(_layout)
	State.safe_area_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_start()


## Shows the level once its first frames, which compile its shaders, are drawn. Level 1
## first shows its card to new players.
func _start():
	# The card is made at once, so that it is first drawn under the loading ink, with the
	# level's first frames, and does not stall when the ink lifts.
	var show_card := State.current_level == 0 and not State.seen_goal_card
	if show_card:
		_card = GoalCard.new()
		_card.closed.connect(_on_card_closed)
		add_child(_card)
		_set_sticks_enabled(false)
		_layout()
	# On the web build, the first time a level starts in a visit, its throws, fires and
	# burning creatures are drawn under the ink too (levels/level_warm_up.gd), and so is the
	# hit flash.
	var level: Node = owner if owner != null else get_tree().current_scene
	var warm_up: LevelWarmUp = null
	var frames := WARM_UP_FRAMES_COMPAT if State.is_compat else WARM_UP_FRAMES
	if LevelWarmUp.is_needed(level):
		if not level.is_node_ready():
			await level.ready
		warm_up = LevelWarmUp.new(level)
		level.add_child(warm_up)
		frames = LevelWarmUp.FRAMES
		_flash = 0.35
		_vignette.modulate.a = _flash
	for i in frames:
		await get_tree().process_frame
	if is_instance_valid(warm_up):
		warm_up.finish()
		_flash = 0.0
		_vignette.modulate.a = 0.0
	if not is_inside_tree() or State.result_locked:
		return
	# (A key can close the card under the ink; then the level just starts.)
	if _card != null:
		get_tree().paused = true
	else:
		State.playing = true
	State.fader.reveal()


func _on_card_closed():
	_card = null
	get_tree().paused = false
	State.playing = true
	_set_sticks_enabled(true)
	_layout()


func _make_vignette() -> TextureRect:
	# Red screen edges: clear in the middle 55%, Danger at the corners. Its strength is the
	# node's alpha: a pulse while there is no air, a flash on a hit.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(UIKit.DANGER, 0.0), Color(UIKit.DANGER, 0.0), UIKit.DANGER])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	texture.width = 128
	texture.height = 128
	var vignette := TextureRect.new()
	vignette.texture = texture
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate.a = 0.0
	return vignette


func _make_stick(right: bool) -> GameStick:
	var stick = STICK_SCENE.instantiate()
	stick.set_script(GameStick)
	stick.joystick_mode = 1 # dynamic: the stick moves to the thumb
	stick.visibility_mode = 0 # this script shows and hides it
	if right:
		stick.action_left = "throw_left"
		stick.action_right = "throw_right"
		stick.action_up = "throw_up"
		stick.action_down = "throw_down"
	_hud.add_child(stick)
	stick.anchor_top = 0.0
	stick.anchor_bottom = 1.0
	stick.anchor_left = 1.0 if right else 0.0
	stick.anchor_right = stick.anchor_left
	stick.offset_left = -STICK_ZONE_WIDTH if right else 0.0
	stick.offset_right = 0.0 if right else STICK_ZONE_WIDTH
	stick.offset_top = STICK_ZONE_TOP
	stick.offset_bottom = 0.0
	return stick


func _layout():
	if _plate == null:
		return
	var touch := State.is_touch_mode()
	var screen := _hud.size
	_plate.position = Vector2(round((screen.x - HudPlate.WIDTH) * 0.5), UIKit.top_margin(14.0))
	_pause_button.position = Vector2(UIKit.left_margin(22.0), UIKit.top_margin(14.0))
	_pause_button.visible = touch and not State.result_locked
	# On touch the title sits at the bottom centre, where level 1's card covers half of it.
	_title.visible = not (touch and _card != null)
	for stick in [_move_stick, _throw_stick]:
		if stick != null:
			stick.visible = touch
	if _move_stick != null:
		_move_stick.set_rest_centre(Vector2(STICK_REST_SIDE, STICK_REST_TOP - STICK_ZONE_TOP))
		_throw_stick.set_rest_centre(Vector2(STICK_ZONE_WIDTH - STICK_REST_SIDE, STICK_REST_TOP - STICK_ZONE_TOP))


func _set_sticks_enabled(on: bool):
	for stick in [_move_stick, _throw_stick]:
		if stick != null:
			stick.set_enabled(on)
	throw_was_pressed = false
	State.throw_is_pressed = false
	State.throw_vector = Vector3.ZERO


func _input(event: InputEvent):
	# Esc and P pause; so does the gamepad's Start button (not the start action, which also
	# holds Enter).
	var key: bool = event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P)
	var start: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	if (key or start) and State.playing and not State.result_locked:
		get_viewport().set_input_as_handled()
		State.pause_requested.emit()


func _on_pause_requested():
	if get_tree().paused or _pause_menu != null or _card != null or _result != null:
		return
	if not State.playing or State.result_locked or State.fader.is_covering():
		return
	_pause_menu = PauseMenu.new()
	_pause_menu.resumed.connect(_on_resumed)
	add_child(_pause_menu)
	get_tree().paused = true
	_set_sticks_enabled(false)


func _on_resumed():
	_pause_menu = null
	_set_sticks_enabled(true)


func _on_hit():
	_flash = 0.35
	State.camera_shake.emit(0.6, 0.2)


func _on_result(won: bool):
	_set_sticks_enabled(false)
	_pause_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	create_tween().tween_property(_hud, "modulate:a", 0.0, 0.2)
	var kind := ResultScreen.Kind.LOSE
	if won:
		kind = ResultScreen.Kind.ENDING if State.is_last_level() else ResultScreen.Kind.WIN
	_result = ResultScreen.new(kind)
	add_child(_result)


func _process(delta):
	_time += delta
	var pulse := 0.0
	if State.oxygen < 10.0 and State.playing:
		# Pulses between 25% and 42% once a second.
		pulse = lerpf(0.25, 0.42, 0.5 + 0.5 * sin(TAU * _time))
	_flash = maxf(_flash - delta * 0.35 / 0.3, 0.0)
	_vignette.modulate.a = maxf(pulse, _flash)

	if State.result_locked or not State.playing:
		return
	var aim := Vector2.ZERO
	var touch_aiming := _throw_stick != null and _throw_stick.is_pressed
	if touch_aiming:
		aim = _throw_stick.output
	else:
		aim = Input.get_vector("throw_left", "throw_right", "throw_up", "throw_down", GAMEPAD_AIM_DEADZONE)
	var is_aiming = touch_aiming or aim != Vector2.ZERO
	if is_aiming:
		throw_was_pressed = true
	else:
		if throw_was_pressed:
			throw_was_pressed = false
			State.call_throw(throw_vector)
	State.throw_is_pressed = is_aiming

	var throw_direction = (Vector3(aim.x, 0, aim.y)).normalized()
	State.throw_vector = throw_direction
