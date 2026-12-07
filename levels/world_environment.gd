extends WorldEnvironment

# On Forward+ (desktop), only SDFGI's light from the sky lit the floors. Godot 4.4 made SDFGI
# turn the sky by the environment's sky rotation, which here puts a dark part of the nebula
# above the levels, so the floors that were navy in the jam build (Godot 4.2) went near black
# until a molotov burned. A navy light shining straight down, like the camera's light on
# Android, brings back the jam's floors (WEB.md).
const FLOOR_LIGHT_COLOR = Color(0.0, 0.12, 0.3)
const FLOOR_LIGHT_ENERGY = 4.0

# The Compatibility renderer (the web build) has no SDFGI, SSIL or SSR, and its glow works
# on a much narrower brightness range. Unchanged, the floors render black and the enemies'
# eyes barely glow. There, the camera's navy light (testing/camera.gd) lights the floors, a
# dim navy ambient light keeps the walls' sides and the enemies out of pure black, and
# stronger glow brings back the halos (WEB.md). Desktop and Android keep assets/sky.tres.
func _ready():
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_add_floor_light()
	if not State.is_compat:
		return
	environment = environment.duplicate()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.25, 0.35, 0.65)
	environment.ambient_light_energy = 0.15
	environment.glow_intensity = 3.0
	environment.glow_bloom = 0.25
	environment.glow_hdr_threshold = 0.8
	environment.set_glow_level(3, 1.0)
	environment.set_glow_level(5, 1.0)

func _add_floor_light():
	var light = DirectionalLight3D.new()
	light.name = "FloorLight"
	light.rotation.x = -PI / 2
	light.light_color = FLOOR_LIGHT_COLOR
	light.light_energy = FLOOR_LIGHT_ENERGY
	light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(light)
