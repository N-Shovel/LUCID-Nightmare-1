class_name LightZone
extends Node3D
## A pool of lantern light on the ground. Drowsers can't enter it, and their yawns
## can't reach a player standing inside it (Ch. 1 light puzzle).
##
## Place it at GROUND level (a child of a lantern, so it moves when the lantern is
## Bent). It draws nothing: the lantern's own light shows roughly where it is safe.
## The light is a vertical cylinder: `radius` across, `height` tall.

@export var radius := 4.5
@export var height := 4.0
@export var lit := true


func _ready() -> void:
	add_to_group("light_zone")


func contains(point: Vector3) -> bool:
	if not lit:
		return false
	var offset := point - global_position
	if offset.y < -1.0 or offset.y > height:
		return false
	return Vector2(offset.x, offset.z).length() <= radius


## True if any lit LightZone in the scene covers `point`.
static func is_lit(tree: SceneTree, point: Vector3) -> bool:
	return lit_zone_at(tree, point) != null


## The first lit LightZone covering `point`, or null.
static func lit_zone_at(tree: SceneTree, point: Vector3) -> LightZone:
	for zone in tree.get_nodes_in_group("light_zone"):
		if zone.contains(point):
			return zone
	return null
