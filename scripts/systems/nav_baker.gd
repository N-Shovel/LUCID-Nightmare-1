class_name NavBaker
extends RefCounted
## Builds a NavigationRegion3D's navigation mesh (where enemies can walk) when an
## area loads, so editing a level never needs a manual "Bake" click.
##
## Why not just call region.bake_navigation_mesh()? For CSG shapes, Godot would
## read their meshes back from the graphics card, which is slow. Our levels are
## made of boxes, so this builds the same input straight from the box sizes:
## - every CSGBox3D under the region (except ones that subtract),
## - every solid CSGCylinder3D (round floors; hollow ones with a subtracting
##   child, like the boss arena's parapet ring, are skipped), and
## - every BoxShape3D collision shape on a StaticBody3D in the world layer (houses).
## Anything else (lanterns, enemies, props) is ignored.

const WORLD_LAYER := 1


static func bake(region: NavigationRegion3D) -> void:
	var source := NavigationMeshSourceGeometryData3D.new()
	_collect(region, source)
	NavigationServer3D.bake_from_source_geometry_data(region.navigation_mesh, source)
	# Re-assign so the region picks up the freshly baked polygons.
	region.navigation_mesh = region.navigation_mesh


static func _collect(node: Node, source: NavigationMeshSourceGeometryData3D) -> void:
	if node is CSGBox3D and node.operation != CSGShape3D.OPERATION_SUBTRACTION:
		source.add_faces(_box_faces(node.size), node.global_transform)
	elif node is CSGCylinder3D and node.operation != CSGShape3D.OPERATION_SUBTRACTION and not _is_hollow(node):
		source.add_faces(_cylinder_faces(node.radius, node.height, node.sides), node.global_transform)
	elif node is CollisionShape3D and node.shape is BoxShape3D:
		var body := node.get_parent() as StaticBody3D
		if body and body.collision_layer & WORLD_LAYER:
			source.add_faces(_box_faces(node.shape.size), node.global_transform)
	for child in node.get_children():
		_collect(child, source)


static func _is_hollow(shape: CSGShape3D) -> bool:
	for child in shape.get_children():
		if child is CSGShape3D and child.operation == CSGShape3D.OPERATION_SUBTRACTION:
			return true
	return false


## A cylinder centered on the origin as triangles: top, bottom and sides.
static func _cylinder_faces(radius: float, height: float, sides: int) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var top := Vector3(0, height / 2.0, 0)
	var bottom := -top
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		# Same winding as _box_faces (it decides which way each face points).
		faces.append_array([top, top + p0, top + p1])
		faces.append_array([bottom, bottom + p1, bottom + p0])
		faces.append_array([bottom + p0, top + p1, top + p0, bottom + p0, bottom + p1, top + p1])
	return faces


## The 12 triangles (36 corners) of a box centered on the origin.
static func _box_faces(size: Vector3) -> PackedVector3Array:
	var h := size / 2.0
	var c := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	# Each face as two triangles, listed by corner index.
	var quads := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	var faces := PackedVector3Array()
	for quad in quads:
		faces.append_array([c[quad[0]], c[quad[1]], c[quad[2]], c[quad[0]], c[quad[2]], c[quad[3]]])
	return faces
