extends WorldEnvironment

# The Compatibility renderer (the web build) has no SDFGI, SSIL or SSR, and its glow works
# on a much narrower brightness range. Unchanged, the floors render black and the enemies'
# eyes barely glow. There, the camera's navy light (testing/camera.gd) lights the floors, a
# dim navy ambient light keeps the walls' sides and the enemies out of pure black, and
# stronger glow brings back the halos (WEB.md). Desktop and Android keep assets/sky.tres.
func _ready():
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
