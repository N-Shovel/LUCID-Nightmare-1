extends StaticBody3D
## The mailbox's shadow points toward the lamp until Ren notices it through
## the Dream Lens. During the green flash, it turns to point away.

@onready var normal_shadow: MeshInstance3D = $NormalShadow
@onready var wrong_shadow: MeshInstance3D = $Shadow


func _ready() -> void:
	# The long post, rounded letterbox and raised flag give the cast shadow
	# a recognizable direction on the cobbles. Both poses use the same outline.
	var outline := PackedVector2Array([
		Vector2(0, -0.12), Vector2(0.13, -0.14), Vector2(0.23, -0.065),
		Vector2(1.65, -0.08), Vector2(1.69, -0.29), Vector2(2.33, -0.30),
		Vector2(2.47, -0.24), Vector2(2.55, -0.1), Vector2(2.55, 0.13),
		Vector2(2.46, 0.22), Vector2(2.58, 0.23), Vector2(2.58, 0.39),
		Vector2(2.38, 0.4), Vector2(2.38, 0.29), Vector2(1.69, 0.29),
		Vector2(1.65, 0.08), Vector2(0.23, 0.065), Vector2(0.13, 0.14), Vector2(0, 0.12)
	])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in Geometry2D.triangulate_polygon(outline):
		var point := outline[index]
		surface.set_normal(Vector3.UP)
		surface.add_vertex(Vector3(point.x, 0, point.y))
	normal_shadow.mesh = surface.commit()
	wrong_shadow.mesh = normal_shadow.mesh
	for part: MeshInstance3D in $Mailbox.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Called by DreamError at the peak of the flash.
func restore_normal() -> void:
	normal_shadow.show()
	wrong_shadow.hide()
