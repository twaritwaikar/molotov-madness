extends StaticBody3D

# On the Compatibility renderer (the web build), a soft blue glow on the floor along each
# side of the wall stands in for the neon light that global illumination bounces there on
# desktop. It lies on the floors only: each side gets strips clipped to the floors under
# it. Desktop and Android draw no strips.

const HALF_LENGTH := 30.0 # The wall's mesh is 60 x 10 x 1 wall units.
const HALF_THICKNESS := 0.5
const GLOW_WIDTH := 4.0 # How far the glow reaches from the wall, in wall units.
const LIFT := 0.02 # Above the floor, against z-fighting.

## The glow's material (levels/wall_glow.gdshader), shared by every wall.
@export var glow_material: Material


func _ready():
	if State.is_compat:
		_add_floor_glow()


func _add_floor_glow():
	# The level that the wall is part of: its topmost ancestor below the root.
	var level: Node = self
	while level.get_parent() != get_tree().root:
		level = level.get_parent()
	var to_wall := global_transform.affine_inverse()
	# Per side of the wall: the stretches of floor along it, as [x_min, x_max, y, z_a, z_b].
	var sides := {-1.0: [], 1.0: []}
	for floor_node in level.find_children("*", "StaticBody3D", true, false):
		if not floor_node.get_meta("is_floor", false):
			continue
		# The floor's top face (a 60 x 2 x 60 box) in wall units. Levels turn walls and floors
		# about the vertical axis only, so it stays a rectangle.
		var to_local: Transform3D = to_wall * floor_node.global_transform
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for corner in [Vector3(-30, 1, -30), Vector3(30, 1, -30), Vector3(-30, 1, 30), Vector3(30, 1, 30)]:
			var p: Vector3 = to_local * corner
			lo = lo.min(p)
			hi = hi.max(p)
		# Only floors that the wall stands out of (its mesh is 10 wall units high).
		if hi.y < -0.5 or hi.y > 9.0:
			continue
		var x_min := maxf(-HALF_LENGTH, lo.x)
		var x_max := minf(HALF_LENGTH, hi.x)
		if x_max - x_min < 0.01:
			continue
		for side in sides:
			# The glow's band on this side, cut to the floor (which may stop short of the wall).
			var z_a := maxf(minf(side * HALF_THICKNESS, side * (HALF_THICKNESS + GLOW_WIDTH)), lo.z)
			var z_b := minf(maxf(side * HALF_THICKNESS, side * (HALF_THICKNESS + GLOW_WIDTH)), hi.z)
			if z_b - z_a < 0.01:
				continue
			sides[side].append([x_min, x_max, hi.y + LIFT, z_a, z_b])
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	for side in sides:
		for s in _merge(sides[side]):
			# UV.y: the distance from the wall's face, as a share of the glow's width.
			var v_a := (absf(s[3]) - HALF_THICKNESS) / GLOW_WIDTH
			var v_b := (absf(s[4]) - HALF_THICKNESS) / GLOW_WIDTH
			var a := Vector3(s[0], s[2], s[3])
			var b := Vector3(s[1], s[2], s[3])
			var c := Vector3(s[1], s[2], s[4])
			var d := Vector3(s[0], s[2], s[4])
			vertices.append_array([a, b, c, a, c, d])
			uvs.append_array([Vector2(0, v_a), Vector2(1, v_a), Vector2(1, v_b), Vector2(0, v_a), Vector2(1, v_b), Vector2(0, v_b)])
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var glow := MeshInstance3D.new()
	glow.name = "FloorGlow"
	glow.mesh = mesh
	glow.material_override = glow_material
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)


# Joins overlapping stretches with the same height and band, so that floors that overlap
# beside a wall do not double its glow.
static func _merge(stretches: Array) -> Array:
	stretches.sort_custom(func(a, b): return a[0] < b[0])
	var merged := []
	for s in stretches:
		var last = merged.back() if not merged.is_empty() else null
		if last != null and s[0] <= last[1] and is_equal_approx(s[2], last[2]) \
				and is_equal_approx(s[3], last[3]) and is_equal_approx(s[4], last[4]):
			last[1] = maxf(last[1], s[1])
		else:
			merged.append(s.duplicate())
	return merged
