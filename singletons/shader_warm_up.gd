extends Node

# The Compatibility renderer (the web build) compiles each shader the first time it draws
# with it, and in browsers on Windows, level 1's froze the game for about 2.5 s as the level
# started. So on that renderer, while the menu opens on white, this draws level 1 a few times
# offscreen, without its scripts and sounds and with a molotov burning in it: the freeze
# moves to the menu's opening, and the level starts at once (WEB.md).

const LEVEL := "res://levels/level_1.tscn"
const MOLOTOV := "res://molotov/molotov.tscn"
# The only scripts kept: they change how the level looks on that renderer, and nothing else.
# UI/transition.gd builds the result screens' words, which are drawn below.
const KEPT_SCRIPTS := ["res://levels/world_environment.gd", "res://levels/wall.gd", "res://UI/transition.gd"]
# Offscreen frames drawn with the molotov, as in the level's first frames, then without it.
const FRAMES := 5

## Emitted when the warm-up is over and the game runs again. The menu keeps "Loading..."
## up until then (MainMenu.gd).
signal finished

## True once the warm-up is over, and on renderers that need none.
var done := false

# Kept loaded with their materials and shaders, so that the programs compiled for them are
# still there when the level starts.
var _level_scene: PackedScene
var _molotov_scene: PackedScene


func _ready():
	if not State.is_compat:
		done = true
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_level_scene = load(LEVEL)
	_molotov_scene = load(MOLOTOV)
	# The menu's first frames, all white, stay on screen during the freeze.
	for i in 2:
		await get_tree().process_frame
	# Paused, the menu stays white, and the long frame does not cut its reveal short.
	get_tree().paused = true
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 180)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var level := _level_scene.instantiate()
	_make_inert(level)
	level.process_mode = Node.PROCESS_MODE_DISABLED
	viewport.add_child(level)
	var player := level.get_node_or_null("Player") as Node3D
	var molotov := _burning_molotov(player.position if player else Vector3.ZERO)
	viewport.add_child(molotov)
	add_child(viewport)
	# The result screens' words, tiny in front of the camera for two frames, as each level
	# does at its start (testing/camera.gd): their meshes and materials are shared by every
	# level, so they are made and compiled here, once.
	var camera := level.get_node_or_null("Camera3D") as Camera3D
	if camera != null:
		for words in camera.get_children():
			if words.has_method("warm_up"):
				words.warm_up(camera)
	# Lights select different shaders: with the molotov's, then with the level's alone.
	for i in FRAMES:
		await get_tree().process_frame
	molotov.queue_free()
	for i in FRAMES:
		await get_tree().process_frame
	viewport.queue_free()
	await get_tree().process_frame
	get_tree().paused = false
	done = true
	finished.emit()


# Takes the level's scripts out, but those in KEPT_SCRIPTS, and silences it. Its particles
# keep running, for their shaders.
func _make_inert(node: Node):
	var script: Script = node.get_script()
	if script and script.resource_path not in KEPT_SCRIPTS:
		node.set_script(null)
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.autoplay = false
	if node is GPUParticles3D or node is GPUParticles2D:
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	for child in node.get_children():
		_make_inert(child)


# A molotov burning under the player and the floor, for the shaders of a throw: the same as
# player.gd's _warm_up_throw() burns at the start of each level, lights and all.
func _burning_molotov(at: Vector3) -> Node3D:
	var molotov: RigidBody3D = _molotov_scene.instantiate()
	molotov.set_script(null)
	molotov.freeze = true
	molotov.contact_monitor = false
	molotov.collision_layer = 0
	molotov.collision_mask = 0
	var area: Area3D = molotov.get_node("Area3D")
	area.monitoring = false
	area.collision_layer = 0
	area.collision_mask = 0
	for light in [molotov.get_node("OmniLight3D"), molotov.get_node("SpotLight3D"), molotov.get_node("Fire/OmniLight3D")]:
		light.light_energy = 0.001
	# Copies of the bottle's lights shine on the player and the floor, as on a real throw.
	for light in [molotov.get_node("OmniLight3D"), molotov.get_node("SpotLight3D")]:
		var copy: Light3D = light.duplicate()
		copy.position.y += 3.3
		molotov.add_child(copy)
	molotov.position = Vector3(at.x, -2.8, at.z)
	var fire: GPUParticles3D = molotov.get_node("Fire/GPUParticles3D")
	fire.speed_scale = 0.001
	fire.emitting = true
	# The impact rings run at full speed to compile their particle shader, on a tiny ring.
	var impact: GPUParticles3D = molotov.get_node("Impact/GPUParticles3D")
	var ring = impact.draw_pass_1.duplicate()
	ring.inner_radius = 0.0005
	ring.outer_radius = 0.001
	impact.draw_pass_1 = ring
	impact.emitting = true
	return molotov
