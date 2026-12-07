extends CharacterBody3D

@export var throw_power = 10

const default_footstep_time = 0.5 # seconds for 1 footstep
var footstep_time = default_footstep_time
const SPEED = 5.0
var aiming = false
var hold_duration = 0.0 # seconds
const MAX_HOLD = 1.0 # seconds
var molotov_scene = preload("res://molotov/molotov.tscn")
@onready var camera = get_parent().get_node("Camera3D")
# Where the mouse was last seen: the player faces it every frame, also while walking with
# the mouse still.
var mouse_position = null

func _ready():
	State.player_hit.connect(_get_hit)
	State.suffocating.connect(_get_hit)
	State.turn_transition_on.connect(_enable_transition)
	State.throw.connect(end_aiming)
	State.pause_requested.connect(cancel_aiming)
	if State.is_compat:
		_warm_up_throw()

# The Compatibility renderer (the web build) compiles each shader the first time it draws
# with it, and in browsers on Windows that froze the game for a second or two on the first
# throw. So on the level's first frames, which compile the level's own shaders anyway, an
# inert molotov burns under the player and the floor, its lights turned down and its
# flames slowed so that nothing shows.
func _warm_up_throw():
	var molotov = molotov_scene.instantiate()
	molotov.set_script(null)
	molotov.freeze = true
	molotov.contact_monitor = false
	molotov.collision_layer = 0
	molotov.collision_mask = 0
	var area = molotov.get_node("Area3D")
	area.monitoring = false
	area.collision_layer = 0
	area.collision_mask = 0
	for light in [molotov.get_node("OmniLight3D"), molotov.get_node("SpotLight3D"), molotov.get_node("Fire/OmniLight3D")]:
		light.light_energy = 0.001
	# Copies of the bottle's lights shine on the player and the floor, as on a real throw.
	for light in [molotov.get_node("OmniLight3D"), molotov.get_node("SpotLight3D")]:
		var copy = light.duplicate()
		copy.position.y += 3.3
		molotov.add_child(copy)
	# Every level's floor ends at y = -1 or higher, and the flames reach 1.75 above
	# y = -2.8. As a top-level node, the molotov stays there when the player turns or moves.
	molotov.top_level = true
	molotov.position = Vector3(global_position.x, -2.8, global_position.z)
	# Slowed down, the flames barely rise.
	var fire = molotov.get_node("Fire/GPUParticles3D")
	fire.speed_scale = 0.001
	fire.emitting = true
	# The impact rings must run at full speed to compile their particle shader, so they get
	# a tiny copy of their mesh (with the same material) instead.
	var impact = molotov.get_node("Impact/GPUParticles3D")
	var ring = impact.draw_pass_1.duplicate()
	ring.inner_radius = 0.0005
	ring.outer_radius = 0.001
	impact.draw_pass_1 = ring
	impact.emitting = true
	add_child(molotov)
	for i in 5:
		await get_tree().process_frame
	molotov.queue_free()

func _get_hit():
	$HurtAudioStream.play()

func _enable_transition(alive):
	cancel_aiming()
	if not alive:
		queue_free()

## Drops a throw being charged: when the game pauses, and when the level's result is locked.
func cancel_aiming():
	aiming = false
	hold_duration = 0.0
	State.throw_is_pressed = false

func _physics_process(delta):
	#var input_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var input_dir := Vector2.ZERO
	if not State.result_locked:
		input_dir.x = Input.get_axis("ui_left", "ui_right")
		input_dir.y = Input.get_axis("ui_up", "ui_down")
	if input_dir != Vector2.ZERO:
		State.has_moved = true
	var direction = (Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		
	#var throw_dir = Input.get_vector("throw_left", "throw_right", "throw_up", "throw_down")
	#var throw_dir := Vector2.ZERO
	#throw_dir.x = Input.get_axis("throw_left", "throw_right")
	#throw_dir.y = Input.get_axis("throw_up", "throw_down")
	#var throw_direction = (Vector3(throw_dir.x, 1.2, throw_dir.y)).normalized()
	if State.throw_vector:
		self.look_at((State.throw_vector*10 + position))# - Vector3(camera.position.x, 0.0, camera.position.z))*10)
		#print("throw", State.throw_vector ))
	elif direction and State.input_mode != State.InputMode.KEYBOARD_MOUSE:
		self.look_at(direction*10 + position)
	elif State.input_mode == State.InputMode.KEYBOARD_MOUSE and mouse_position != null:
		_face_mouse()
	move_and_slide()

# Faces the point of the player's own height plane under the cursor, so that a throw
# lands on the line from the player to the cursor.
func _face_mouse():
	var from = camera.project_ray_origin(mouse_position)
	var dir = camera.project_ray_normal(mouse_position)
	var hit = Plane(Vector3.UP, global_position.y).intersects_ray(from, dir)
	if hit != null and not hit.is_equal_approx(global_position):
		look_at(Vector3(hit.x, global_position.y, hit.z))

func _input(event):
	if State.result_locked:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not aiming and event.pressed:
			start_aiming()
		if aiming and not event.pressed:
			end_aiming()

	# Always look towards the mouse
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		mouse_position = event.position

func _process(delta):
	footstep_time -= delta
	if footstep_time < 0 and !$WalkingAudioStream.is_playing() and !velocity.is_equal_approx(Vector3.ZERO):
		$WalkingAudioStream.play()
		footstep_time = default_footstep_time
	
	# Mouse throws set aiming; the touch and gamepad sticks set State.throw_is_pressed.
	# Holding stops adding power after MAX_HOLD.
	if aiming or State.throw_is_pressed:
		hold_duration += delta
		hold_duration = clampf(hold_duration, 0.0, MAX_HOLD)

func start_aiming():
	aiming = true

func end_aiming():
	if State.result_locked:
		cancel_aiming()
		return
	var applied_power = hold_duration / MAX_HOLD
	_throw_molotov(transform.basis * Vector3.FORWARD + Vector3.UP * 3.0, throw_power * applied_power)
	State.has_thrown = true

	aiming = false
	hold_duration = 0.0

func _throw_molotov(direction: Vector3, power: float):
	var molotov_instance = molotov_scene.instantiate()
	get_parent().add_child(molotov_instance)
	molotov_instance.position = transform.origin + get_parent().position
	molotov_instance.position.y = 3.5
	
	molotov_instance.linear_velocity = direction.normalized() * power * 5.0
	molotov_instance.linear_velocity.y = 1.0
	molotov_instance.apply_impulse(direction * power)
	$GruntAudioStream.play()
