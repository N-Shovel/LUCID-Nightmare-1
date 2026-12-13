extends Node3D
## Fireflies that wander inside a box and light up what's around them.
## Each one is a tiny glowing dot plus a real OmniLight3D, so keep `count` low.

@export var count := 8
## Half-size of the box they wander in, around this node.
@export var extents := Vector3(8, 2.5, 5)
@export var color := Color(1, 0.85, 0.45)
@export var light_energy := 1.2
@export var light_range := 2.5

var _flies: Array[OmniLight3D] = []
## Per fly: wander speeds (xyz), phases (xyz), blink speed. Random, set once.
var _params: Array[PackedFloat32Array] = []
var _t := 0.0


func _ready() -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.06
	dot.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	dot.material = mat
	for i in count:
		var fly := OmniLight3D.new()
		fly.light_color = color
		fly.omni_range = light_range
		fly.shadow_enabled = false
		var mesh := MeshInstance3D.new()
		mesh.mesh = dot
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fly.add_child(mesh)
		add_child(fly)
		_flies.append(fly)
		var p := PackedFloat32Array()
		for k in 3:
			p.append(randf_range(0.08, 0.25))
		for k in 3:
			p.append(randf() * TAU)
		p.append(randf_range(0.6, 1.4))
		_params.append(p)
	_process(0.0)


func _process(delta: float) -> void:
	_t += delta
	for i in _flies.size():
		var p := _params[i]
		_flies[i].position = Vector3(
			sin(_t * p[0] + p[3]) * extents.x,
			sin(_t * p[1] + p[4]) * extents.y,
			sin(_t * p[2] + p[5]) * extents.z)
		# Slow pulse, never fully dark.
		var glow := 0.55 + 0.45 * sin(_t * p[6] + p[3])
		_flies[i].light_energy = light_energy * glow
