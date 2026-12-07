extends Node3D

# Distance from the camera to the title, used to fade the sky with the fog fallback.
const TITLE_DISTANCE = 5.7

var time_to_reveal = 1
var time_to_close = 2
var is_closing = false
var basic_global_position_1
var basic_global_position_2
var prompt_mode = -1
var fog_density = 1.0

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
	$MeshInstance3D3.show()
	$MESH.show()
	$MESH2.show()

func _process(delta):
	_update_prompt()
	time_to_reveal -= delta

	if time_to_reveal < 0:
		_set_fog_density(time_to_reveal, delta)

	$WorldEnvironment.environment.sky_custom_fov += delta

	$MESH/MeshInstance3D.global_position.x = basic_global_position_1.x + 0.02 * sin(time_to_reveal)
	$MESH/MeshInstance3D.global_position.y = basic_global_position_1.y + 0.02 * cos(time_to_reveal)
	$MESH/MeshInstance3D2.global_position.x = basic_global_position_2.x + 0.02 * cos(time_to_reveal)
	$MESH/MeshInstance3D2.global_position.y = basic_global_position_2.y + 0.02 * sin(time_to_reveal)

	if(Input.is_action_just_pressed("start")):
		_start()

	if is_closing:
		time_to_close -= delta
		_set_fog_density(1.0 - pow(time_to_close, 2.0), delta)

	if time_to_close < 0:
		get_tree().change_scene_to_file("res://levels/level_1.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_start()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_start()

func _start():
	if !is_closing and !$AudioStreamPlayer2.is_playing():
		$AudioStreamPlayer2.play()
	is_closing = true

func _update_prompt():
	if State.input_mode == prompt_mode:
		return
	prompt_mode = State.input_mode
	var prompt = "SMASH ENTER OR CLICK TO CONTINUE"
	if prompt_mode == State.InputMode.TOUCH:
		prompt = "Touch to start"
	elif prompt_mode == State.InputMode.GAMEPAD:
		prompt = "SMASH START TO CONTINUE"
	$MeshInstance3D3.mesh.text = "\n\n\n" + prompt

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
