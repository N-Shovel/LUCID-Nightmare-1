@tool
extends StaticBody3D
## Modular town building with timber framing, glazed casements and a shop canopy.
## Its size, colors and shop sign can be previewed in the Inspector.
## The origin is the center of the building's FOOTPRINT on the ground. The door
## is on the +Z side. A flat roof can be walked on.

@export var size := Vector3(6, 4.5, 6):
	set(value):
		size = value
		_rebuild()
@export var flat_roof := false:
	set(value):
		flat_roof = value
		_rebuild()
@export var wall_color := Color(0.55, 0.45, 0.5):
	set(value):
		wall_color = value
		_rebuild()
@export var roof_color := Color(0.35, 0.2, 0.3):
	set(value):
		roof_color = value
		_rebuild()
## Text over the door, e.g. "BAKERY". Empty = no sign.
@export var sign_text := "":
	set(value):
		sign_text = value
		_rebuild()
## Warm light in the windows. The Lamplighter can turn these off.
@export var windows_lit := true:
	set(value):
		windows_lit = value
		_update_windows()

## Photo-real surfaces (surface.gdshader). Each house gets copies in its own colours.
const PLASTER := preload("res://scenes/props/materials/surfaces/plaster.tres")
const ROOF_TILES := preload("res://scenes/props/materials/surfaces/roof_tiles.tres")
const TIMBER := preload("res://scenes/props/materials/surfaces/timber.tres")
const STONE := preload("res://scenes/props/materials/surfaces/stone_wall.tres")

const WINDOW_LIT := Color(1.0, 0.76, 0.46)
const WINDOW_DARK := Color(0.08, 0.07, 0.12)

var _window_material := StandardMaterial3D.new()
var _dark_glass := _material(WINDOW_DARK)
## Window and door-lamp lights; shown only while windows_lit.
var _lights: Array[OmniLight3D] = []
var _trim_boxes: Dictionary[Color, Array] = {}
var _generated: Node3D
var _collision: CollisionShape3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _generated:
		_generated.free()
		_collision.free()
	_lights.clear()
	# Everything built here has no owner, so it's never saved into the .tscn.
	# The visuals go under one node that's thrown away on rebuild. The collision
	# shape can't: it only works as a DIRECT child of the StaticBody3D.
	_generated = Node3D.new()
	add_child(_generated)

	_collision = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	_collision.shape = box
	_collision.position.y = size.y / 2.0
	add_child(_collision)

	var walls := BoxMesh.new()
	walls.size = size
	_add_mesh(walls, _surface(PLASTER, wall_color), Vector3(0, size.y / 2.0, 0))

	if flat_roof:
		var rim := BoxMesh.new()
		rim.size = Vector3(size.x + 0.3, 0.25, size.z + 0.3)
		_add_mesh(rim, _surface(ROOF_TILES, roof_color), Vector3(0, size.y + 0.125, 0))
	else:
		# PrismMesh is a triangular prism: a simple pointed roof.
		var roof := PrismMesh.new()
		roof.size = Vector3(size.x + 0.6, size.x * 0.45, size.z + 0.6)
		_add_mesh(roof, _surface(ROOF_TILES, roof_color), Vector3(0, size.y + roof.size.y / 2.0, 0))

	_build_facade()
	_update_windows()


func _build_facade() -> void:
	var timber := Color("#49383c")
	var stone := Color("#ab8f82")
	var wood := Color("#755047")
	var brass := Color("#d5a166")
	var front := size.z * 0.5
	var half_width := size.x * 0.5
	_box(stone, Vector3(size.x + 0.14, 0.37, size.z + 0.14), Vector3(0, 0.185, 0))
	_box(timber, Vector3(size.x + 0.27, 0.2, size.z + 0.27), Vector3(0, size.y - 0.1, 0))
	for x: float in [-half_width + 0.1, half_width - 0.1]:
		for z: float in [-front, front]:
			_box(timber, Vector3(0.21, size.y, 0.17), Vector3(x, size.y * 0.5, z))
	if not flat_roof:
		# The contrasting gable boards and the chimney break up the roof silhouette.
		var rise := half_width * 0.9
		var slope := atan2(rise, half_width)
		for side: float in [-1.0, 1.0]:
			var rake := Vector3(half_width, rise, 0).length()
			_box(wood, Vector3(rake, 0.16, 0.16),
					Vector3(side * half_width * 0.5, size.y + rise * 0.5, front + 0.33), -side * slope)
		_box(timber, Vector3(0.19, rise, 0.15), Vector3(0, size.y + rise * 0.5, front + 0.33))
		var chimney_base := Vector3(-half_width * 0.53, size.y + rise * 0.48, -front * 0.47)
		_box(wood, Vector3(0.65, 1.65, 0.75), chimney_base + Vector3.UP * 0.65)
		_box(stone, Vector3(0.83, 0.18, 0.92), chimney_base + Vector3.UP * 1.52)

	_box(timber, Vector3(1.40, 2.23, 0.12), Vector3(0, 1.115, front + 0.08))
	_box(wood, Vector3(1.16, 2.09, 0.09), Vector3(0, 1.045, front + 0.16))
	_box(brass, Vector3(0.08, 0.15, 0.06), Vector3(0.41, 1.0, front + 0.23))
	_box(stone, Vector3(1.58, 0.16, 0.22), Vector3(0, 2.26, front + 0.13))
	_door_lamp(Vector3(0.98, 2.15, front), timber)

	var floors := maxi(1, int(size.y / 2.5))
	var pane := BoxMesh.new()
	pane.size = Vector3(0.97, 1.1, 0.08)
	for floor_index in floors:
		var y := 1.55 + floor_index * 2.5
		if floor_index > 0:
			_box(wood, Vector3(size.x + 0.15, 0.16, size.z + 0.15), Vector3(0, y - 0.98, 0))
		if floor_index > 0 or size.x >= 5.0:
			for side: float in [-1.0, 1.0]:
				_window(pane, Vector3(side * size.x * 0.30, y, front), 0.0, timber, stone)
		for side: float in [-1.0, 1.0]:
			_window(pane, Vector3(side * half_width, y, 0), side * PI / 2.0, timber, stone)

	if not sign_text.is_empty():
		_box(timber, Vector3(3.3, 0.60, 0.16), Vector3(0, 3.18, front + 0.12))
		var label := Label3D.new()
		label.text = sign_text
		label.font_size = 80
		label.outline_size = 4
		label.modulate = Color("#ffe2ad")
		label.position = Vector3(0, 3.18, front + 0.22)
		_generated.add_child(label)
		var stripe_width := size.x * 0.80 / 11.0
		for stripe in 11:
			var x := (stripe - 5) * stripe_width
			var cloth := Color("#a44d47") if stripe % 2 == 0 else Color("#e3bf8a")
			_box(cloth, Vector3(stripe_width, 0.1, 0.91),
					Vector3(x, 2.65, front + 0.46), 0.0, 0.17)
			_box(cloth, Vector3(stripe_width, 0.16, 0.07), Vector3(x, 2.52, front + 0.89))

	# All trim of one color shares one draw call, including window frames and sills.
	# Timber, door wood and stone get photo textures; brass and awning cloth stay plain.
	var textured := {timber: TIMBER, wood: TIMBER, stone: STONE}
	for tint: Color in _trim_boxes:
		var transforms: Array = _trim_boxes[tint]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = BoxMesh.new()
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var trim := MultiMeshInstance3D.new()
		trim.multimesh = batch
		trim.material_override = _surface(textured[tint], tint) if textured.has(tint) else _material(tint)
		_generated.add_child(trim)
	_trim_boxes.clear()


func _window(pane: Mesh, at: Vector3, yaw: float, timber: Color, stone: Color) -> void:
	var facing := Basis(Vector3.UP, yaw)
	# Windows stay dark; only the lanterns give off light.
	var glass := _add_mesh(pane, _dark_glass, at + facing.z * 0.11)
	glass.basis = facing
	# Horizontal and vertical bars sit in front of the glass. The backing acts as a casing.
	for part: Array in [
		[Vector3(1.16, 1.28, 0.12), Vector3(0, 0, 0.04), timber],
		[Vector3(0.065, 1.12, 0.06), Vector3(0, 0, 0.16), timber],
		[Vector3(0.98, 0.065, 0.06), Vector3(0, 0.13, 0.16), timber],
		[Vector3(1.28, 0.12, 0.26), Vector3(0, -0.64, 0.09), stone],
	]:
		_queue_box(part[2], facing.scaled_local(part[0]), at + facing * part[1])


## A small lantern on an iron bracket beside the door; it lights the street in front.
func _door_lamp(at: Vector3, iron: Color) -> void:
	_box(iron, Vector3(0.06, 0.06, 0.42), at + Vector3(0, 0.25, 0.21))
	_box(iron, Vector3(0.26, 0.05, 0.26), at + Vector3(0, 0.22, 0.42))
	_box(iron, Vector3(0.3, 0.05, 0.3), at + Vector3(0, -0.12, 0.42))
	var glass := BoxMesh.new()
	glass.size = Vector3(0.2, 0.3, 0.2)
	var lamp := _add_mesh(glass, _window_material, at + Vector3(0, 0.05, 0.42))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_light(at + Vector3(0, 0.05, 0.6), 2.2, 8.0)


func _add_light(at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.4
	# shortcut: no shadows and fades out past 45 m, so a whole street of houses stays cheap.
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 35.0
	light.distance_fade_length = 10.0
	_generated.add_child(light)
	_lights.append(light)


func _box(tint: Color, dimensions: Vector3, center: Vector3, roll := 0.0, pitch := 0.0) -> void:
	var rotation_basis := Basis.from_euler(Vector3(pitch, 0, roll))
	_queue_box(tint, rotation_basis.scaled_local(dimensions), center)


func _queue_box(tint: Color, box_basis: Basis, center: Vector3) -> void:
	if not _trim_boxes.has(tint):
		_trim_boxes[tint] = []
	_trim_boxes[tint].append(Transform3D(box_basis, center))


func _update_windows() -> void:
	_window_material.emission = WINDOW_LIT
	_window_material.albedo_color = WINDOW_LIT if windows_lit else WINDOW_DARK
	_window_material.emission_enabled = windows_lit
	_window_material.emission_energy_multiplier = 1.6
	for light in _lights:
		light.visible = windows_lit


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


## A copy of a shared surface material whose floor, wall and ceiling slots all average to
## `color` (the photo adds detail; the house keeps its colour and brightness).
func _surface(base: ShaderMaterial, color: Color) -> ShaderMaterial:
	var material := base.duplicate() as ShaderMaterial
	for slot: String in ["floor", "wall", "ceil"]:
		material.set_shader_parameter(slot + "_color", color)
	return material


func _add_mesh(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	_generated.add_child(instance)
	return instance
