extends Area3D
## Walk into it to save your respawn point. After "falling asleep deeper" you wake
## up here, facing the way the checkpoint faces (its blue -Z arrow in the editor).
## Look: a candle on a stone drum. Dim violet until active, then gold, with a
## flickering flame and a ring of light on the ground.

const INACTIVE_COLOR := Color(0.45, 0.35, 0.6)
const ACTIVE_COLOR := Color(1.0, 0.78, 0.4)
const WallTorch := preload("res://scenes/props/wall_torch.gd")

@onready var flame: Node3D = $Flame
## The two glowing particle layers; their process materials are made unique per
## checkpoint in _ready so each one can be tinted on its own.
@onready var _fire_layers: Array[GPUParticles3D] = [$Flame/Core, $Flame/Tongues]
@onready var light: OmniLight3D = $Light
@onready var ring: MeshInstance3D = $Ring

var _ring_material := StandardMaterial3D.new()
var _light_energy := 0.3
var _time := randf() * 10.0
var _flame_scale := 1.0


func _ready() -> void:
	# The debug menu lists every checkpoint in the area for teleporting.
	add_to_group("checkpoint")
	# Same teardrop as the wall torches; the material is shared, so set it once.
	if WallTorch._flame_tex == null:
		WallTorch._flame_tex = WallTorch._make_flame_texture()
	var fire_mat := _fire_layers[0].draw_pass_1.surface_get_material(0) as StandardMaterial3D
	fire_mat.albedo_texture = WallTorch._flame_tex
	for layer in _fire_layers:
		layer.process_material = layer.process_material.duplicate()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = _ring_material
	body_entered.connect(_on_body_entered)
	GameState.checkpoint_set.connect(_on_checkpoint_set)
	_set_active(false)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player") or _is_current():
		return
	GameState.set_checkpoint(global_position, global_rotation.y)
	GameState.show_message("Checkpoint")
	AudioManager.play_sound("checkpoint")


func _is_current() -> bool:
	return GameState.checkpoint_position.is_equal_approx(global_position)


func _on_checkpoint_set(_area: String, _position: Vector3) -> void:
	_set_active(_is_current())


func _set_active(active: bool) -> void:
	var color := ACTIVE_COLOR if active else INACTIVE_COLOR
	# Inactive: a small, dim violet flame. Active: a full gold one.
	for layer in _fire_layers:
		(layer.process_material as ParticleProcessMaterial).color = Color(color, 1.0 if active else 0.6)
	flame.scale = Vector3.ONE * (1.0 if active else 0.8)
	_flame_scale = flame.scale.x
	light.light_color = color
	_light_energy = 1.6 if active else 0.3
	_ring_material.albedo_color = Color(color, 0.8 if active else 0.15)


## Candle flicker: the flame and its light waver a little.
func _process(delta: float) -> void:
	_time += delta
	var wave := sin(_time * 9.0) * 0.5 + sin(_time * 23.0) * 0.3
	light.light_energy = _light_energy * (1.0 + wave * 0.12)
	flame.scale = Vector3(1.0, 1.0 + wave * 0.12, 1.0) * _flame_scale
