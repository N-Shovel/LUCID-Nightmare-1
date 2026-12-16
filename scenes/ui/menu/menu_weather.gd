extends Control
## Foreground mist and a passing breeze, behind the lens and menu.

const Mist := preload("res://scenes/props/mist.gd")
const HIT_TIME := 2.0
const SETTLE_TIME := 4.5
const WIND_COLOR := Color("ffe7bb")

@onready var bracket: TextureRect = %SignBracket
@onready var sign: TextureRect = %TownSign

var _wisps := Mist.wisp_texture()
var _path := Curve2D.new()
var _gust := -2.5
var _strength := 1.0
var _drift := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	bracket.draw.connect(_draw_chains)
	# A loose curl through the open sky, then down towards the sign.
	_path.add_point(Vector2(1970, 335), Vector2.ZERO, Vector2(-340, -190))
	_path.add_point(Vector2(1090, 410), Vector2(315, 0), Vector2(-255, 0))
	_path.add_point(Vector2(1010, 263), Vector2(-105, 0), Vector2(160, 0))
	_path.add_point(Vector2(770, 480), Vector2(160, 0), Vector2(-220, 0))
	_path.add_point(Vector2(60, 400), Vector2(220, -30))
	bracket.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_gust += delta
	var wind := smoothstep(0.0, HIT_TIME, _gust) * (1.0 - smoothstep(HIT_TIME, 3.8, _gust))
	_drift += delta * (0.012 + 0.046 * wind * _strength)
	var t := _gust - HIT_TIME
	if t >= 0.0:
		# A soft push followed by a damped pendulum swing. Return exactly to rest.
		var sway := sin(4.8 * t) * exp(-1.05 * t) * (1.0 - exp(-9.0 * t)) * _strength
		if t >= SETTLE_TIME:
			sway = 0.0
			_gust = -_rng.randf_range(3.0, 8.0)
			_strength = _rng.randf_range(0.8, 1.15)
		sign.rotation = deg_to_rad(2.1 * sway)
		sign.position.x = -9.0 * sway
		bracket.queue_redraw()
	queue_redraw()


## Keep each upper hook fixed and aim its lower link at the moving bolt.
func _draw_chains() -> void:
	for x in [200.0, 570.0]:
		var hook := Vector2(x, 46)
		var span := sign.get_transform() * Vector2(x, 109) - hook
		_draw_link(hook, span)
	bracket.draw_set_transform(Vector2.ZERO)


func _draw_link(hook: Vector2, span: Vector2) -> void:
	var angle := Vector2.DOWN.angle_to(span)
	var ink := Color("120e1b")
	var brass := Color("dba664")
	bracket.draw_set_transform(hook + span * 0.48, angle, Vector2(1.0, 1.65))
	bracket.draw_arc(Vector2.ZERO, 8, 0, TAU, 24, ink, 9, true)
	bracket.draw_arc(Vector2.ZERO, 8, 0, TAU, 24, brass, 4, true)
	bracket.draw_set_transform(hook, angle)
	for ends in [Vector2(0, 24), Vector2(36, span.length())]:
		bracket.draw_line(Vector2.DOWN * ends.x, Vector2.DOWN * ends.y, ink, 10, true)
		bracket.draw_line(Vector2.DOWN * ends.x, Vector2.DOWN * ends.y, brass, 4, true)


func _draw() -> void:
	_draw_mist()
	if _gust > 0.0 and _gust < 3.6:
		_draw_trail(_gust, 0.0, 0.33)
		_draw_trail(_gust - 0.14, 22.0, 0.16)


func _draw_mist() -> void:
	var tint := Color("c9b8eb")
	var top := size.y * 0.82
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), size, Vector2(0, size.y)]),
		PackedColorArray([Color(tint, 0), Color(tint, 0), Color(tint, 0.32), Color(tint, 0.32)]))
	# Wrap out of sight. Stagger the banks so their tapered ends never line up.
	var frame := Vector2(Mist.FRAME_W, Mist.FRAME_H)
	for layer in 3:
		for i in 6:
			var x := fposmod(i * 0.28 + layer * 0.17 - _drift * (1.0 + 0.42 * layer), 1.68) - 0.34
			var y := 0.868 + 0.058 * layer + 0.018 * sin(_time * 0.43 + i * 2.3 + layer)
			var extent := size * Vector2(0.58, 0.25 - layer * 0.035)
			var rect := Rect2(Vector2(x, y) * size - extent * 0.5, extent)
			var index := (i + layer) % 4
			var src := Rect2(Vector2(index % 2, index >> 1) * frame, frame)
			draw_texture_rect_region(_wisps, rect, src, Color(tint, 0.22 + 0.04 * layer))


func _draw_trail(age: float, offset: float, opacity: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var length := _path.get_baked_length()
	var head := age * length / 2.65
	for i in 81:
		var distance := head - i * 9.0
		if distance < 0.0 or distance > length:
			continue
		var point := _path.sample_baked(distance)
		point.y += offset + 32.0 * sin(distance * 0.005) * (_strength - 1.0)
		points.append(point * size / Vector2(1920, 1080))
		var fade := sin(PI * i / 80.0) * smoothstep(0.0, 300.0, length - distance)
		colors.append(Color(WIND_COLOR, opacity * fade * _strength))
	if points.size() > 1:
		draw_polyline_colors(points, colors, 2.5, true)
