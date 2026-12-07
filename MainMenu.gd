extends Node3D

const MainMenuUI = preload("res://UI/main_menu_ui.gd")

# Distance from the camera to the title, used to fade the sky with the fog fallback.
const TITLE_DISTANCE = 5.7
# Starting a level fades to Ink over this long, with "Loading..." (UI/fade_layer.gd).
const START_FADE = 0.6

var time_to_reveal = 1
var is_closing = false
var basic_global_position_1
var basic_global_position_2
var fog_density = 1.0
var ui: MainMenuUI

func _ready():
	basic_global_position_1 = $MESH/MeshInstance3D.global_position
	basic_global_position_2 = $MESH/MeshInstance3D2.global_position

	$WorldEnvironment.environment.volumetric_fog_enabled = true
	if State.is_compat:
		# The Compatibility renderer's glow takes in much more of the image than Forward+'s:
		# with as much bloom, it blurred the title into a yellow-white blaze and lit up the sky.
		$WorldEnvironment.environment.glow_bloom = 0.2
	_set_fog_density(1.0, 0.0)
	$MeshInstance2D.hide()

	$MESH/MeshInstance3D.show()
	$MESH/MeshInstance3D2.show()
	$MESH.show()
	$MESH2.show()

	ui = MainMenuUI.new()
	ui.start_requested.connect(_start)
	add_child(ui)
	# The white reveal plays when the game opens, with the buttons fading in as it clears.
	# Back from a level, the title is there as soon as the fade from a level lifts.
	if State.menu_revealed:
		time_to_reveal = 0
		_set_fog_density(0.0, 0.0)
	else:
		ui.fade_in(time_to_reveal, 0.6)
	State.menu_revealed = true
	# On the web, level 1's shaders compile while the game opens, and the opening's first
	# frames stay on screen meanwhile (singletons/shader_warm_up.gd): the ink covers them,
	# with "Loading...", until the warm-up is over. Then the white reveal plays.
	var warm_up = get_node_or_null("/root/ShaderWarmUp")
	var warming_up: bool = warm_up != null and not warm_up.done
	if warming_up:
		State.fader.cover_launch()
	await get_tree().process_frame
	await get_tree().process_frame
	if warming_up and is_instance_valid(warm_up) and not warm_up.done:
		await warm_up.finished
	State.fader.reveal()

func _process(delta):
	time_to_reveal -= delta

	if time_to_reveal < 0:
		_set_fog_density(time_to_reveal, delta)

	$WorldEnvironment.environment.sky_custom_fov += delta

	$MESH/MeshInstance3D.global_position.x = basic_global_position_1.x + 0.02 * sin(time_to_reveal)
	$MESH/MeshInstance3D.global_position.y = basic_global_position_1.y + 0.02 * cos(time_to_reveal)
	$MESH/MeshInstance3D2.global_position.x = basic_global_position_2.x + 0.02 * cos(time_to_reveal)
	$MESH/MeshInstance3D2.global_position.y = basic_global_position_2.y + 0.02 * sin(time_to_reveal)

## Starts a level (0 is level 1) from a menu button: the start sound, then a fade to Ink.
func _start(index: int):
	if is_closing:
		return
	is_closing = true
	$AudioStreamPlayer2.play()
	State.start_level(index, START_FADE)

# The white reveal and fade-out use volumetric fog. The Compatibility renderer (web) has
# none, so there white depth fog follows the same density, eased like the volumetric
# fog's temporal blending.
func _set_fog_density(density: float, delta: float):
	var env: Environment = $WorldEnvironment.environment
	env.volumetric_fog_density = density
	if not State.is_compat:
		return
	if delta == 0.0:
		fog_density = maxf(density, 0.0)
	else:
		fog_density = lerpf(fog_density, maxf(density, 0.0), 1.0 - exp(-6.0 * delta))
	var amount = 1.0 - exp(-fog_density * TITLE_DISTANCE)
	env.fog_enabled = amount > 0.002
	env.fog_light_color = Color.WHITE
	env.fog_density = fog_density
	# Sky fog ignores density, so fade the sky by the amount of fog at the title.
	env.fog_sky_affect = amount
