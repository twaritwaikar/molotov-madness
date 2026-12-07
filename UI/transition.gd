extends Node3D

## The burning words of a result screen: "AreA CleareD", "YoU DieD", and the ending's
## "YoU BurneD TheM AlL". testing/camera.gd places them above the camera when the level's
## result is locked and climbs to them.
##
## The node lies flat (rotated -90 degrees about X), so its text faces up at the camera and
## reads the right way round. Every line is one TextMesh with no depth, drawn in layers from
## the far side to the camera side:
## - a dark smoky backdrop (a radial gradient on a quad),
## - flames: the line's text, a little larger, in the fire shader,
## - the letter core: the line's text in a solid gradient, which hides the flames behind it,
##   so they show only around the letters,
## - licks: thin fire over the core.

const FONT = preload("res://assets/fonts/display_font.tres")
const FIRE_SHADER = preload("res://misc/fire.gdshader")

# Godot cannot mesh some Metal Mania letters (A, d, h, K, v, X, ?) below a font size of
# about 80 and leaves them out, so the text is meshed large and drawn small: font size 128
# at this pixel size is the size of font size 40 at 0.01.
const FONT_SIZE = 128
const PIXEL_SIZE = 0.003125
const LINE_GAP = 0.5
const BACKDROP_OFFSET = -0.35
const FLAMES_OFFSET = -0.06
const LICKS_OFFSET = 0.05
# Transparent layers draw after the level's own fire, in this order.
const BACKDROP_PRIORITY = 125
const FLAMES_PRIORITY = 126
const LICKS_PRIORITY = 127

# A constructor, not an array literal: with a literal default, the web export dropped the
# other words' lines from levels/camera_3d.tscn, so a loss read "AreA CleareD".
@export var lines := PackedStringArray(["AreA", "CleareD"])
## How far above the words the camera stops.
@export var base_distance := 2.8
## Where the middle of the lines sits, as a share of the screen height from the top.
@export var centre_fraction := 0.40
## On touch screens the ending moves up to make room for larger buttons (0: no change).
@export var touch_base_distance := 0.0
@export var touch_centre_fraction := 0.0
@export var core_colors := PackedColorArray([Color("fff7dc"), Color("ffe9b8"), Color("ffc04d"), Color("ff8a1e")])
@export var core_offsets := PackedFloat32Array([0.0, 0.38, 0.72, 1.0])
@export var flame_root := Color(1.0, 0.5, 0.08)
@export var flame_tip := Color(0.9, 0.05, 0.0)
@export var lick_root := Color(1.0, 0.75, 0.3)
@export var lick_tip := Color(1.0, 0.03, 0.001)
@export var backdrop_alphas := PackedFloat32Array([0.93, 0.90, 0.52])
@export var backdrop_offsets := PackedFloat32Array([0.0, 0.31, 0.625])

# Bezier curves are cut into steps this long, in pixels of the font size above. The engine's
# 0.5 is far finer than the words are drawn, and meshing them took most of a level's start
# on the web build.
const CURVE_STEP = 2.0

# Made once and shared by every level's words: the lines' meshes, the fire's noise, and one
# set of materials for each look. In the web build, making them again for each level cost
# about half a second at its start, and materials that stay alive keep their compiled
# shaders (singletons/shader_warm_up.gd draws the words while the game opens).
static var _meshes := {}
static var _noise: NoiseTexture2D
static var _material_sets := {}

var _line_meshes: Array[TextMesh] = []
var _letters: Node3D
var _backdrop: MeshInstance3D
var _backdrop_material: StandardMaterial3D
var _camera: Camera3D


func _ready():
	rotation_degrees = Vector3(-90, 0, 0)
	_build()
	visible = false


func _build():
	var materials := _materials()
	_letters = Node3D.new()
	add_child(_letters)
	for i in lines.size():
		var mesh := _line_mesh(lines[i])
		_line_meshes.append(mesh)
		var y := (lines.size() - 1) * LINE_GAP * 0.5 - i * LINE_GAP
		_add_layer(mesh, materials.flames, Vector3(0, y + 0.035, FLAMES_OFFSET), Vector3(1.03, 1.2, 1))
		_add_layer(mesh, materials.core, Vector3(0, y, 0), Vector3.ONE)
		_add_layer(mesh, materials.licks, Vector3(0, y, LICKS_OFFSET), Vector3.ONE)

	_backdrop_material = materials.backdrop
	_backdrop_material.albedo_color = Color(1, 1, 1, 0)
	_backdrop = MeshInstance3D.new()
	_backdrop.mesh = QuadMesh.new()
	_backdrop.material_override = _backdrop_material
	_backdrop.position.z = BACKDROP_OFFSET
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_backdrop)


func _line_mesh(text: String) -> TextMesh:
	if not _meshes.has(text):
		var mesh := TextMesh.new()
		mesh.text = text
		mesh.font = FONT
		mesh.font_size = FONT_SIZE
		mesh.pixel_size = PIXEL_SIZE
		mesh.curve_step = CURVE_STEP
		mesh.depth = 0.0
		_meshes[text] = mesh
	return _meshes[text]


## The materials for this node's look: flames, licks, core and backdrop. Only one of a
## level's words shows at a time, so words with the same look can share the backdrop, whose
## opacity changes as the camera climbs.
func _materials() -> Dictionary:
	var look := var_to_str([core_colors, core_offsets, flame_root, flame_tip, lick_root, lick_tip, backdrop_alphas, backdrop_offsets])
	if _material_sets.has(look):
		return _material_sets[look]
	if _noise == null:
		_noise = NoiseTexture2D.new()
		_noise.noise = FastNoiseLite.new()

	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.disable_fog = true
	var gradient := Gradient.new()
	gradient.offsets = core_offsets
	gradient.colors = core_colors
	var core_texture := GradientTexture2D.new()
	core_texture.gradient = gradient
	core_texture.width = 4
	core_texture.height = 64
	core_texture.fill_from = Vector2(0, 0)
	core_texture.fill_to = Vector2(0, 1)
	core.albedo_texture = core_texture

	var backdrop := StandardMaterial3D.new()
	backdrop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	backdrop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	backdrop.disable_fog = true
	backdrop.render_priority = BACKDROP_PRIORITY
	var smoke := Gradient.new()
	smoke.offsets = backdrop_offsets
	var colors := PackedColorArray()
	for alpha in backdrop_alphas:
		colors.append(Color(0.0118, 0.0157, 0.0471, alpha))
	smoke.colors = colors
	var smoke_texture := GradientTexture2D.new()
	smoke_texture.gradient = smoke
	smoke_texture.fill = GradientTexture2D.FILL_RADIAL
	smoke_texture.fill_from = Vector2(0.5, 0.5)
	smoke_texture.fill_to = Vector2(1.0, 0.5)
	smoke_texture.width = 256
	smoke_texture.height = 256
	backdrop.albedo_texture = smoke_texture

	var materials := {
		"flames": _fire_material(_noise, flame_root, flame_tip, 1.0, 0.12, FLAMES_PRIORITY),
		"licks": _fire_material(_noise, lick_root, lick_tip, 0.35, 0.22, LICKS_PRIORITY),
		"core": core,
		"backdrop": backdrop,
	}
	_material_sets[look] = materials
	return materials


func _fire_material(noise: Texture2D, root: Color, tip: Color, alpha: float, aperture: float, priority: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FIRE_SHADER
	material.render_priority = priority
	material.set_shader_parameter("noise_tex", noise)
	material.set_shader_parameter("root_color", Vector4(root.r, root.g, root.b, 1.0))
	material.set_shader_parameter("tip_color", Vector4(tip.r, tip.g, tip.b, 1.0))
	material.set_shader_parameter("fire_alpha", alpha)
	material.set_shader_parameter("fire_speed", Vector2(0, 1))
	material.set_shader_parameter("fire_aperture", aperture)
	return material


func _add_layer(mesh: TextMesh, material: Material, offset: Vector3, layer_scale: Vector3):
	var layer := MeshInstance3D.new()
	layer.mesh = mesh
	layer.material_override = material
	layer.position = offset
	layer.scale = layer_scale
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_letters.add_child(layer)


func distance_for(touch: bool) -> float:
	return touch_base_distance if touch and touch_base_distance > 0.0 else base_distance


func centre_for(touch: bool) -> float:
	return touch_centre_fraction if touch and touch_centre_fraction > 0.0 else centre_fraction


## Width of the widest line, in world units.
func widest_line() -> float:
	var widest := 0.0
	for mesh in _line_meshes:
		widest = maxf(widest, mesh.get_aabb().size.x)
	return widest


## Shows the words for a camera that will stop `distance` above them. The backdrop covers
## 1.6 times the camera's view there. The letters stay hidden until the camera is 1.0 above
## them, so they arrive large and settle, and the camera never passes through a letter.
func start(camera: Camera3D, distance: float):
	_camera = camera
	var view_per_unit := 2.0 * tan(deg_to_rad(camera.fov) * 0.5)
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var height := 1.6 * view_per_unit * (distance - BACKDROP_OFFSET)
	(_backdrop.mesh as QuadMesh).size = Vector2(height * aspect, height)
	_letters.visible = false
	_backdrop_material.albedo_color.a = 0.0
	visible = true


## Draws every layer for two frames, tiny and in front of the camera, so that their shaders
## compile while the level starts rather than when the words first show.
func warm_up(camera: Camera3D):
	var place := global_transform
	global_position = camera.global_position - camera.global_basis.z * 2.0
	scale = Vector3.ONE * 0.002
	_letters.visible = true
	_backdrop_material.albedo_color.a = 0.01
	visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	if _camera == null:
		visible = false
		global_transform = place
		_backdrop_material.albedo_color.a = 0.0


func _process(_delta):
	if _camera == null or not visible:
		return
	var above := _camera.global_position.y - global_position.y
	_letters.visible = above >= 1.0
	# The backdrop fades in as the camera rises past it, so the screen darkens smoothly.
	_backdrop_material.albedo_color.a = clampf(above - BACKDROP_OFFSET, 0.0, 1.0)
