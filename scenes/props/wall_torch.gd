extends Node3D
## Wall torch: an iron sconce holding a burning torch (assets/town/wall_torch.glb).
## The fire is three particle layers (hot core, flame tongues, embers) plus smoke,
## all Godot particles (works in the web build). The light flickers and sways.
## The node's origin sits on the wall surface; +Z points out of the wall.

@export var light_energy := 1.4
@export var light_range := 10.0
@export var light_color := Color(1, 0.72, 0.45)

## The flame tongue: a soft teardrop, pointed at the top. Made once, shared.
static var _flame_tex: ImageTexture

var _noise := FastNoiseLite.new()
var _time := 0.0
var _light_rest: Vector3

@onready var _light: OmniLight3D = $Light


func _ready() -> void:
	_light.light_color = light_color
	_light.omni_range = light_range
	_light.light_energy = light_energy
	_light_rest = _light.position
	_noise.seed = randi()
	_noise.frequency = 1.0
	# Torches never flicker in step with each other.
	_time = randf() * 100.0
	$Crackle.play(randf() * $Crackle.stream.get_length())
	if _flame_tex == null:
		_flame_tex = _make_flame_texture()
	# The core and tongue materials are shared by every torch, so this runs cheaply.
	for layer: GPUParticles3D in [$Core, $Flame]:
		(layer.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_texture = _flame_tex


func _process(delta: float) -> void:
	_time += delta
	var n := _noise.get_noise_1d(_time * 7.0)
	_light.light_energy = light_energy * (1.0 + 0.22 * n)
	# The light wobbles a few centimetres with the flame, so shadows and highlights move.
	_light.position = _light_rest + Vector3(_noise.get_noise_1d(_time * 3.0 + 40.0), 0.0,
			_noise.get_noise_1d(_time * 3.0 + 80.0)) * 0.04


static func _make_flame_texture() -> ImageTexture:
	const W := 48
	const H := 96
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		# t: 0 at the tip (top), 1 at the base; widest about two thirds down.
		var t := (y + 0.5) / H
		var half_width := 0.46 * sin(PI * pow(t, 1.6))
		for x in W:
			var d := absf((x + 0.5) / W - 0.5)
			var a := 0.0
			if half_width > 0.001:
				a = 1.0 - smoothstep(half_width * 0.35, half_width, d)
			# Hotter (whiter) toward the middle of the base.
			var heat := clampf(1.0 - d / maxf(half_width, 0.001), 0.0, 1.0) * t
			img.set_pixel(x, y, Color(1.0, 0.85 + 0.15 * heat, 0.7 + 0.3 * heat, a * a))
	return ImageTexture.create_from_image(img)
