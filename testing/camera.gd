extends Camera3D

@export var camera_height = 30.0
@export var speed_fear_modifier = 0.1

@export var stickiness_x = 0.05
@export var stickiness_y = 0.05

# How the camera climbs to the result words: from where it is to above the words in 0.6 s.
const CLIMB_TIME = 0.6
const WORDS_ABOVE_CAMERA = 16.0

var shake_until = 0
var shake_intensity = 0
var shaken_total = Vector3(0, 0, 0)

var transition = false

func _ready():
	# The blue light shining down from the camera lights the floors where the renderer has no
	# global illumination: on Android, and in navy on the Compatibility renderer (the web
	# build), whose floors were otherwise black until a molotov burned. It is dim there, so
	# that the fire still lights the floor warmly (WEB.md).
	if State.is_compat:
		$DirectionalLight3D.light_color = Color(0.06, 0.2, 0.46)
		$DirectionalLight3D.light_energy = 0.8
	elif(OS.get_name() != "Android"):
		$DirectionalLight3D.queue_free()
	State.turn_transition_on.connect(enable_transition)
	State.camera_shake.connect(shake)
	# The result words' materials compile with the level's (WEB.md, shader compile stalls).
	for words in [$SucessTransition, $FailureTransition, $EndingTransition]:
		words.warm_up(self)

func _process(delta):
	if(transition):
		# The climb is a tween (enable_transition): no following, zooming or shaking.
		return
	# Follow player on X-Z plane
	var player = get_parent().get_node_or_null("Player")
	if player != null:
		self.position.x = lerp(self.position.x, player.position.x, stickiness_x)
		self.position.z = lerp(self.position.z, player.position.z, stickiness_y)

		# Speed zoom out effect in Y axis
		var speed_fear = player.velocity.length() * speed_fear_modifier
		var target_camera_height = camera_height * (1 + speed_fear)
		self.position.y = lerp(self.position.y, target_camera_height, 0.1)

	if(shake_until > 0):
		#var shake_by = randf_range(0, PI/50)*shake_intensity
		var shake_by = Vector3(shake_intensity*shake_until*randi_range(-1, 1), 0, shake_intensity*shake_until*randi_range(-1, 1))
		translate(shake_by)
		shaken_total += shake_by
		shake_until -= delta
		shake_intensity = -shake_intensity
	else:
		translate(-shaken_total*0.1)
		shaken_total -= shaken_total*0.1
		shaken_total = Vector3(0, 0, 0)

func shake(intensity, time):
	shake_until = time
	shake_intensity = intensity

## The level's result is locked: climb to the burning words in CLIMB_TIME. The words wait
## WORDS_ABOVE_CAMERA above the camera, offset so that their middle sits at their
## centre_fraction of the screen height, and the camera stops the words' distance above them,
## farther on narrow screens so that the widest line fits with a margin.
func enable_transition(success):
	transition = true
	translate(-shaken_total)
	shaken_total = Vector3.ZERO
	var words = $SucessTransition
	if not success:
		words = $FailureTransition
	elif State.is_last_level():
		words = $EndingTransition
	var touch = State.is_touch_mode()
	var view_per_unit = 2.0 * tan(deg_to_rad(fov) * 0.5)
	var aspect = get_viewport().get_visible_rect().size.aspect()
	var distance = maxf(words.distance_for(touch), 1.15 * words.widest_line() / (view_per_unit * aspect))
	words.global_position = Vector3(
			global_position.x,
			global_position.y + WORDS_ABOVE_CAMERA,
			global_position.z - (0.5 - words.centre_for(touch)) * view_per_unit * distance)
	words.start(self, distance)
	create_tween().tween_property(self, "position:y", words.global_position.y + distance, CLIMB_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# The web build's levels glow strongly (levels/world_environment.gd), which smears bright
	# text: turn it down for the words. The next scene sets its own glow.
	var environment = get_world_3d().environment
	if State.is_compat and environment != null:
		var glow = create_tween().set_parallel()
		glow.tween_property(environment, "glow_intensity", 1.0, 0.4)
		glow.tween_property(environment, "glow_bloom", 0.05, 0.4)
