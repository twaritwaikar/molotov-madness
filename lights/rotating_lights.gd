extends Node3D

@export var speed = 10
## The beam's material (lights/searchlight_beam.gdshader), drawn on the Compatibility renderer.
@export var beam_material: Material

# The beam's length, and its width as a share of the light's cone: a searchlight's bright core.
const BEAM_LENGTH = 16.0
const BEAM_WIDTH = 0.3

# Called when the node enters the scene tree for the first time.
func _ready():
	if State.is_compat:
		# The Compatibility renderer (web) shows shadow acne on the walls with the default bias.
		$SpotLight3D.shadow_normal_bias = 4.0
		# There, each shadowed light draws the level once more, and level 4's four of them cost
		# phones about a quarter of the frame. Without shadows, their red sweeps through the
		# walls (WEB.md).
		if State.is_touch:
			$SpotLight3D.shadow_enabled = false
		_add_beam()
	pass # Replace with function body.


# On the web, a soft red cone shows the light's beam through the air (the Compatibility
# renderer has no volumetric fog). It opens along the light, from the light outwards.
func _add_beam():
	var light: SpotLight3D = $SpotLight3D
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = BEAM_LENGTH * tan(deg_to_rad(light.spot_angle)) * BEAM_WIDTH
	cone.height = BEAM_LENGTH
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 32
	cone.rings = 1
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	beam.mesh = cone
	beam.material_override = beam_material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The cone's tip at the light: turned from +Y to -Z, along which the light shines.
	beam.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -BEAM_LENGTH / 2))
	light.add_child(beam)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	rotate_y(10*delta)
	pass
