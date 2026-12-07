extends Node3D

## The web build's renderer (Compatibility) compiles each shader the first time it draws with
## it, and a level's first throws froze the picture for up to half a second: as the molotov
## left the hand, as it flew and landed and as creatures caught fire. So the first time a
## level starts in a visit, UI/HUD.gd adds this node under the level's "Loading..." ink and
## keeps the ink up for FRAMES frames. In them it draws:
## - frames 0 and 1: a molotov in flight where a throw leaves the hand, a molotov burning on
##   the floor and a creature burning beside it, and beside each kind of thing in the level
##   (the player, the creatures, walls, their tops, floors) two of the bottle's omni lights
##   and its spot light.
## - frames 5 and 6: the spot light alone beside each kind of thing. The renderer draws an
##   object's first shadowed light, omni lights first, in its own shader variant, and a throw
##   often lights things with the spot alone. Until frame 5 the player's own warm-up
##   (_warm_up_throw() in player/player.gd) keeps an omni light on the player.
## - frame 7: the level with its own lights alone.
## Until finish(), called just before the ink lifts, the camera sees the whole level, so all
## of it is drawn. Everything drawn here is inert: no scripts, sounds or collisions. The
## player and the creatures wait while it runs, and oxygen drains only once the level plays
## (WEB.md).

const MOLOTOV_SCENE := preload("res://molotov/molotov.tscn")
const CREATURE_SCENE := preload("res://enemies/defaultEnemy.tscn")
## The frames the ink stays up for when this runs (UI/HUD.gd).
const FRAMES := 8
# The frame the spot lights alone come in, and how long each set of lights is drawn.
const SPOT_ONLY_FROM := 5
const LIGHT_FRAMES := 2
# Where a throw leaves the hand (player/player.gd).
const THROW_HEIGHT := 3.5
# How far from what they light the lights stand.
const OMNI_DISTANCES := [0.5, 0.9]
const SPOT_DISTANCE := 1.5

# Levels warmed in this visit. Their shaders stay compiled: State keeps every level loaded.
static var _warmed := {}

var _level: Node
var _camera: Camera3D
var _fov := 0.0
# The player and the creatures, with their process modes from before the warm-up.
var _waiting := {}
var _drawn: Array[Node3D] = []
# A hidden molotov whose lights are copied.
var _template: RigidBody3D


## False on other renderers, and for a level already warmed in this visit.
static func is_needed(level: Node) -> bool:
	return State.is_compat and level != null and not _warmed.has(level.scene_file_path)


func _init(level: Node):
	_level = level
	name = "LevelWarmUp"


func _ready():
	_warmed[_level.scene_file_path] = true
	var player := _level.get_node_or_null("Player") as Node3D
	var creatures := _level.get_node_or_null("Enemies")
	_camera = _level.get_node_or_null("Camera3D") as Camera3D
	for node in [player, creatures]:
		if node != null:
			_waiting[node] = node.process_mode
			node.process_mode = Node.PROCESS_MODE_DISABLED
	_template = _inert_molotov()
	_template.visible = false
	add_child(_template)
	var start := player.global_position if player != null else Vector3.ZERO
	var hand := Vector3(start.x, THROW_HEIGHT, start.z)

	# A molotov in flight where a throw leaves the hand. The bottle spins in flight, so its
	# spot light is aimed down at the player and the floor.
	var flying := _inert_molotov()
	_draw(flying, hand)
	_aim(flying.get_node("SpotLight3D"), start)

	# A creature burning where the creature nearest the player stands, and a molotov burning
	# on the floor beside it, its spot light on the creature.
	var model := _nearest_creature(creatures, start)
	var creature := _inert_creature(model)
	_draw(creature, model.global_position if model != null else start + Vector3(3.0, 1.0, 0.0))
	var burning := _inert_molotov()
	(burning.get_node("Fire/GPUParticles3D") as GPUParticles3D).emitting = true
	(burning.get_node("Impact/GPUParticles3D") as GPUParticles3D).emitting = true
	_draw(burning, Vector3(creature.global_position.x + 1.0, start.y - 0.5, creature.global_position.z))
	_aim(burning.get_node("SpotLight3D"), creature.global_position)

	# Two omni lights and the spot light beside the nearest thing of each kind, as a throw can
	# bring them to any of them.
	var targets := []
	for kind in _kinds(hand):
		var point := _nearest_point(kind, hand)
		var away := hand - point
		away = away.normalized() if away.length() > 0.01 else Vector3.UP
		targets.append([point, away])
		for distance in OMNI_DISTANCES:
			_draw(_light("OmniLight3D"), point + away * distance)
		_spot(point, away)

	_widen_view()
	await _frames(LIGHT_FRAMES)
	_clear()
	await _frames(SPOT_ONLY_FROM - LIGHT_FRAMES)
	# The spot light alone beside each of them, and the fire's light, which reaches the whole
	# level while a molotov burns.
	_draw(_light("Fire/OmniLight3D"), hand)
	for target in targets:
		_spot(target[0], target[1])
	await _frames(LIGHT_FRAMES)
	_clear()


## Called by UI/HUD.gd just before the ink lifts: the camera, the player and the creatures go
## back to how they were.
func finish():
	if is_instance_valid(_camera):
		_camera.fov = _fov
	for node in _waiting:
		if is_instance_valid(node):
			node.process_mode = _waiting[node]
	queue_free()


func _frames(count: int):
	for i in count:
		await get_tree().process_frame


func _draw(node: Node3D, at: Vector3):
	add_child(node)
	node.global_position = at
	_drawn.append(node)


func _clear():
	for node in _drawn:
		if is_instance_valid(node):
			node.queue_free()
	_drawn.clear()


# A copy of one of the bottle's lights.
func _light(path: String) -> Light3D:
	var light: Light3D = _template.get_node(path).duplicate()
	light.visible = true
	return light


func _spot(point: Vector3, away: Vector3):
	var light := _light("SpotLight3D")
	_draw(light, point + away * SPOT_DISTANCE)
	_aim(light, point)


# A molotov without its script (so no sound, and it counts for nothing) and collisions.
func _inert_molotov() -> RigidBody3D:
	var molotov: RigidBody3D = MOLOTOV_SCENE.instantiate()
	molotov.set_script(null)
	molotov.freeze = true
	molotov.contact_monitor = false
	molotov.collision_layer = 0
	molotov.collision_mask = 0
	var area: Area3D = molotov.get_node("Area3D")
	area.monitoring = false
	area.monitorable = false
	area.collision_layer = 0
	area.collision_mask = 0
	return molotov


# A burning creature like `model`, without its script and collisions. It is not one of the
# level's creatures (they are the children of its Enemies node), so it counts for nothing.
func _inert_creature(model: Node) -> Node3D:
	var scene := CREATURE_SCENE
	if model != null and not model.scene_file_path.is_empty():
		scene = load(model.scene_file_path)
	var creature: Node3D = scene.instantiate()
	creature.set_script(null)
	var bodies := creature.find_children("*", "CollisionObject3D", true, false)
	bodies.append(creature)
	for node in bodies:
		if node is CollisionObject3D:
			node.collision_layer = 0
			node.collision_mask = 0
		if node is Area3D:
			node.monitoring = false
			node.monitorable = false
	# As enemies/defaultEnemy.gd does: the creatures' own light is for Android only.
	var light := creature.get_node_or_null("OmniLight3D")
	if light != null and OS.get_name() != "Android":
		light.free()
	var fire := creature.get_node_or_null("Fire/GPUParticles3D") as GPUParticles3D
	if fire != null:
		fire.emitting = true
	return creature


static func _nearest_creature(creatures: Node, to: Vector3) -> Node3D:
	var nearest: Node3D = null
	if creatures == null:
		return nearest
	for node in creatures.get_children():
		if node is Node3D and (nearest == null or node.global_position.distance_to(to) < nearest.global_position.distance_to(to)):
			nearest = node
	return nearest


# One mesh of each kind in the level (the same part of the same scene, so the same
# materials), the one nearest `near`. Not particles, and nothing from a molotov or hanging
# from the camera: the molotovs above draw those.
func _kinds(near: Vector3) -> Array:
	var nearest := {}
	var distances := {}
	for node in _level.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or node is GPUParticles3D or _is_skipped(node):
			continue
		var key := str(node.name)
		if node.owner != null:
			key = node.owner.scene_file_path + ":" + str(node.owner.get_path_to(node))
		var distance := _nearest_point(node, near).distance_to(near)
		if not nearest.has(key) or distance < distances[key]:
			nearest[key] = node
			distances[key] = distance
	return nearest.values()


func _is_skipped(node: Node) -> bool:
	var parent := node
	while parent != null and parent != _level:
		if parent == self or parent == _camera or parent.scene_file_path == MOLOTOV_SCENE.resource_path:
			return true
		parent = parent.get_parent()
	return false


# The point of `node`'s bounds (turned and scaled with it, as walls are) nearest to `to`.
static func _nearest_point(node: GeometryInstance3D, to: Vector3) -> Vector3:
	var box := node.get_aabb()
	var local := node.global_transform.affine_inverse() * to
	return node.global_transform * local.clamp(box.position, box.end)


# Turns a light where it stands to shine at `target`.
static func _aim(light: Node3D, target: Vector3):
	var direction := target - light.global_position
	if direction.length() < 0.01:
		return
	var up := Vector3.UP if absf(direction.normalized().y) < 0.99 else Vector3.FORWARD
	light.global_basis = Basis.looking_at(direction, up)


# Widens the camera's view to the whole level (everything but what hangs from the camera).
func _widen_view():
	if _camera == null:
		return
	_fov = _camera.fov
	var to_camera := _camera.global_transform.affine_inverse()
	var aspect := _camera.get_viewport().get_visible_rect().size.aspect()
	var half := tan(deg_to_rad(_fov) * 0.5)
	for node in _level.find_children("*", "GeometryInstance3D", true, false):
		if _camera.is_ancestor_of(node):
			continue
		var box: AABB = node.global_transform * node.get_aabb()
		for i in 8:
			var p := to_camera * box.get_endpoint(i)
			if -p.z > 0.5:
				half = maxf(half, maxf(absf(p.y), absf(p.x) / aspect) / -p.z)
	_camera.fov = minf(rad_to_deg(2.0 * atan(half * 1.1)), 170.0)
