extends Control
## The dream town behind the main menu: sky, stars, moon, drifting clouds, rising
## sky lanterns, and three rows of houses with lit windows, mist and the clock tower.
## It is all drawn in code from a fixed seed, so two copies with different palettes
## line up exactly: the Dream Lens shows the "awake" copy (dawn = true) through a
## round hole on top of the night copy. The house rows shift a little with the
## mouse, which gives the scene depth.

## false: the dream at night. true: the waking town at dawn, seen through the Dream Lens.
@export var dawn := false

const SEED := 7
## The town is drawn in "town units": 600 tall, filling the bottom 62% of the screen.
const TOWN_H := 600.0
const TOWN_SHARE := 0.62
## House rows, far to near: [min width, max width, min height, max height, share of windows lit].
const ROWS := [[60.0, 130.0, 170.0, 330.0, 0.0], [90.0, 190.0, 120.0, 260.0, 0.2], [130.0, 280.0, 60.0, 170.0, 0.3]]
## How far each row slides with the mouse, as a share of the screen width.
const PARALLAX := [Vector2(0.006, 0.0), Vector2(0.014, 0.003), Vector2(0.026, 0.006)]
## Mist in front of each row: [height as a share of the screen, strength].
const FOG := [[0.55, 0.5], [0.35, 0.35], [0.15, 0.2]]
## The clock tower stands this far across the screen.
const TOWER_X := 0.66
const HANDS := Color("2a1a14")
const STAR_SIDES := 16

var _pal: Dictionary
var _stars: Array = []     # [position (share of screen), radius (share of width), alpha, phase]
var _star_points := PackedVector2Array()   # every star's circle, STAR_SIDES corners each
var _star_indices := PackedInt32Array()
var _clouds: Array = []    # [height (share), width (share), seconds per crossing, phase]
var _lanterns: Array = []  # [start position (share), scale, seconds to rise, phase]
var _rows: Array = []      # per row: {"points", "indices": triangles of every house, "lit": [Rect2], "off": [Rect2], "flicker": [[Rect2, phase]]}
var _tower_x := 0.0        # left edge of the tower, in town units
var _time := 0.0
var _parallax := Vector2.ZERO


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_pal = _palette()
	resized.connect(_build)
	_build()


func _process(delta: float) -> void:
	_time += delta
	if size.x > 0.0 and size.y > 0.0:
		var mouse := (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
		_parallax = _parallax.lerp(mouse, 1.0 - exp(-delta * 4.0))
	queue_redraw()


func _palette() -> Dictionary:
	if dawn:
		return {"sky": [Color("8ec0ee"), Color("f7cfa6"), Color("ffb27e")], "horizon": Color("fff0c8"),
			"rows": [Color("d4a8ae"), Color("a8727e"), Color("6e4458")],
			"fog": Color("ffe6c8"), "lit": Color("fff6d8"), "off": Color("8a5a6a")}
	return {"sky": [Color("0a0c22"), Color("2a1a48"), Color("6a3a6c")], "horizon": Color("d07a86"),
		"rows": [Color("4a3566"), Color("2a1d44"), Color("130c22")],
		"fog": Color("c98ab4"), "lit": Color("ffc46b"), "off": Color("2e2444")}


func _scale() -> float:
	return size.y * TOWN_SHARE / TOWN_H


## Lays out everything. Both copies draw the same random numbers in the same order,
## so their houses match even though only one of them shows stars and lanterns.
func _build() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_stars.clear()
	_star_points.clear()
	_star_indices.clear()
	_clouds.clear()
	_lanterns.clear()
	_rows.clear()
	for i in 90:
		_stars.append([Vector2(rng.randf(), rng.randf_range(0.0, 0.55)), rng.randf_range(0.0005, 0.0015), rng.randf_range(0.4, 1.0), rng.randf_range(0.0, 3.0)])
		var circle := PackedVector2Array()
		for j in STAR_SIDES:
			circle.append(_stars[i][0] * size + Vector2.from_angle(TAU * j / STAR_SIDES) * _stars[i][1] * size.x)
		_add_shape(_star_points, _star_indices, circle)
	for i in 5:
		_clouds.append([rng.randf_range(0.08, 0.45), rng.randf_range(0.18, 0.4), rng.randf_range(90.0, 160.0), rng.randf_range(0.0, 160.0)])
	for i in 9:
		_lanterns.append([Vector2(rng.randf_range(0.05, 0.95), rng.randf_range(0.6, 0.95)), rng.randf_range(0.5, 1.3), rng.randf_range(28.0, 50.0), rng.randf_range(0.0, 50.0)])

	var k := _scale()
	var margin := size.x * 0.04 / k + 60.0  # room for the parallax slide
	_tower_x = TOWER_X * size.x / k - 65.0
	for d in ROWS.size():
		var spec: Array = ROWS[d]
		var shapes: Array[PackedVector2Array] = []
		var row := {"points": PackedVector2Array(), "indices": PackedInt32Array(), "lit": [], "off": [], "flicker": []}
		var x := -margin
		while x < size.x / k + margin:
			var w := rng.randf_range(spec[0], spec[1])
			var top := TOWN_H - rng.randf_range(spec[2], spec[3])
			var roof := rng.randf()
			shapes.append(_rect(x, top, w, TOWN_H - top))
			if roof < 0.45:  # pitched roof
				var peak := top - w * rng.randf_range(0.3, 0.55)
				shapes.append(PackedVector2Array([Vector2(x - 6.0, top), Vector2(x + w / 2.0, peak), Vector2(x + w + 6.0, top)]))
			elif roof < 0.62:  # steep spire
				shapes.append(PackedVector2Array([Vector2(x + w * 0.2, top), Vector2(x + w / 2.0, top - w * 1.1), Vector2(x + w * 0.8, top)]))
			if rng.randf() < 0.5:  # chimney
				var chimney_x := x + rng.randf_range(0.15, 0.7) * w
				var chimney_h := rng.randf_range(25.0, 45.0)
				shapes.append(_rect(chimney_x, top - chimney_h, 14.0, chimney_h + 10.0))
			if d > 0:  # windows; the far row is too far away to show any
				var wy := top + 18.0
				while wy < TOWN_H - 30.0:
					var wx := x + 12.0
					while wx < x + w - 20.0:
						var roll := rng.randf()
						var pane := Rect2(wx, wy, 10.0, 15.0)
						if roll < spec[4] * 0.25:
							row["flicker"].append([pane, rng.randf_range(0.0, 3.0)])
						elif roll < spec[4]:
							row["lit"].append(pane)
						else:
							row["off"].append(pane)
						wx += 24.0
					wy += 34.0
			x += w + rng.randf_range(-10.0, 14.0)
		if d == 1:  # the clock tower: shaft, belfry, roof and spire
			var t := _tower_x
			shapes.append_array([_rect(t, 200.0, 130.0, 400.0), _rect(t - 10.0, 150.0, 150.0, 50.0), _rect(t, 110.0, 130.0, 40.0),
				PackedVector2Array([Vector2(t - 6.0, 110.0), Vector2(t + 65.0, 5.0), Vector2(t + 136.0, 110.0)])])
		for shape in shapes:
			_add_shape(row["points"], row["indices"], shape)
		_rows.append(row)


func _draw() -> void:
	if _rows.is_empty():
		return
	var w := size.x
	var h := size.y
	_draw_sky(w, h)
	var k := _scale()
	for d in _rows.size():
		var row: Dictionary = _rows[d]
		var slide: Vector2 = PARALLAX[d]
		var shift := -slide * w * _parallax
		draw_set_transform(Vector2(shift.x, h - TOWN_H * k + shift.y), 0.0, Vector2(k, k))
		var color: Color = _pal["rows"][d]
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), row["indices"], row["points"], PackedColorArray([color]))
		for pane in row["off"]:
			draw_rect(pane, _pal["off"])
		for pane in row["lit"]:
			draw_rect(pane, _pal["lit"])
		for item in row["flicker"]:
			draw_rect(item[0], _flicker(_pal["lit"], item[1]))
		if d == 1:
			_draw_tower_lights()
		draw_set_transform(Vector2.ZERO)
		_draw_fog(w, h, FOG[d][0], FOG[d][1])


func _draw_sky(w: float, h: float) -> void:
	var sky: Array = _pal["sky"]
	var mid := h * 0.55
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, mid), Vector2(0, mid)]), PackedColorArray([sky[0], sky[0], sky[1], sky[1]]))
	draw_polygon(PackedVector2Array([Vector2(0, mid), Vector2(w, mid), Vector2(w, h), Vector2(0, h)]), PackedColorArray([sky[1], sky[1], sky[2], sky[2]]))
	var horizon: Color = _pal["horizon"]
	_fan(Vector2(w * 0.5, h), Vector2(w * 0.49, h * 0.315), PI, TAU, horizon, Color(horizon, 0.0))
	if dawn:
		_draw_sun(w, h)
	else:
		var colors := PackedColorArray()
		for star in _stars:
			var color := Color(1, 1, 1, star[2] * _twinkle(star[3]))
			for i in STAR_SIDES:
				colors.append(color)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _star_indices, _star_points, colors)
		_draw_moon(w, h)
	var tint := Color(sky[2], 0.35)
	for cloud in _clouds:
		var t: float = fposmod(_time + cloud[3], cloud[2]) / cloud[2]
		var cloud_w: float = cloud[1] * w
		var center := Vector2((-0.4 + 1.8 * t) * w + cloud_w * 0.5, cloud[0] * h + w * 0.02)
		_fan(center, Vector2(cloud_w * 0.5 + w * 0.012, w * 0.032), 0.0, TAU, tint, Color(tint, 0.0))
	if not dawn:
		for lantern in _lanterns:
			_draw_lantern(lantern, w, h)


func _draw_moon(w: float, h: float) -> void:
	var r := w * 0.045
	var c := Vector2(w * 0.785 - w * 0.003 * _parallax.x, h * 0.11 + r)
	var moon := Color("fbe9c6")
	_ring(c, r, r + w * 0.12, Color(moon, 0.2), Color(moon, 0.0))
	_ring(c, r, r + w * 0.03, Color(moon, 0.5), Color(moon, 0.0))
	draw_circle(c, r, moon)
	var crater := Color("c8b08a")
	draw_arc(c + Vector2(0.12, -0.1) * 2.0 * r, w * 0.013, 0.0, TAU, 32, Color(crater, 0.3), w * 0.004, true)
	draw_arc(c + Vector2(-0.15, 0.16) * 2.0 * r, w * 0.0095, 0.0, TAU, 32, Color(crater, 0.35), w * 0.003, true)
	var shadow := _crescent(c, r, Vector2(-w * 0.022, -w * 0.006))
	if shadow.size() >= 3:
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.33))


func _draw_sun(w: float, h: float) -> void:
	var r := w * 0.05
	var c := Vector2(w * 0.79, h * 0.13 + r)
	_ring(c, r, r + w * 0.26, Color("ffd59a", 0.5), Color("ffd59a", 0.0))
	_ring(c, r, r + w * 0.08, Color("fff0c0", 0.9), Color("fff0c0", 0.0))
	draw_circle(c, r, Color("fff8e0"))


## A paper sky lantern rising slowly out of the town, fading in then out.
func _draw_lantern(lantern: Array, w: float, h: float) -> void:
	var t: float = fposmod(_time + lantern[3], lantern[2]) / lantern[2]
	var alpha := t / 0.1 if t < 0.1 else 1.0 - (t - 0.1) / 0.9
	var s: float = lantern[1] * w
	var c: Vector2 = lantern[0] * Vector2(w, h) + Vector2(0.06, -0.7) * t * w
	var glow := Color(1.0, 0.7, 0.28)
	_fan(c, Vector2.ONE * s * 0.05, 0.0, TAU, Color(glow, 0.2 * alpha), Color(glow, 0.0), 16)
	_fan(c, Vector2.ONE * s * 0.017, 0.0, TAU, Color(glow, 0.55 * alpha), Color(glow, 0.0), 16)
	var body := Rect2(c - Vector2(0.0055, 0.0075) * s, Vector2(0.011, 0.015) * s)
	draw_rect(body, Color(0.79, 0.38, 0.16, alpha))
	draw_rect(body.grow_individual(-body.size.x * 0.15, -body.size.y * 0.2, -body.size.x * 0.15, -body.size.y * 0.1), Color(1.0, 0.72, 0.33, alpha))
	draw_rect(Rect2(body.position + body.size * Vector2(0.3, 0.6), body.size * Vector2(0.4, 0.3)), Color(1.0, 0.96, 0.78, alpha))


## The glowing clock face (with its 13th hour) and the two belfry windows.
func _draw_tower_lights() -> void:
	var c := Vector2(_tower_x + 65.0, 250.0)
	var lit: Color = _pal["lit"]
	_ring(c, 40.0, 56.0, Color(lit, 0.8), Color(lit, 0.0))
	draw_circle(c, 40.0, lit)
	draw_line(c, c + Vector2(0, -28), HANDS, 5.0)
	draw_line(c, c + Vector2(20, 12), HANDS, 5.0)
	for i in 2:
		var left := _tower_x + 22.0 + i * 64.0
		var arch := PackedVector2Array([Vector2(left, 146.0)])
		for j in 13:
			arch.append(Vector2(left + 11.0, 127.0) + Vector2.from_angle(PI + PI * j / 12.0) * 11.0)
		arch.append(Vector2(left + 22.0, 146.0))
		draw_colored_polygon(arch, _flicker(lit, i * 1.4))


func _draw_fog(w: float, h: float, share: float, strength: float) -> void:
	var fog: Color = _pal["fog"]
	var top := h * (1.0 - share)
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(w, top), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(fog, 0.0), Color(fog, 0.0), Color(fog, strength), Color(fog, strength)]))


## The shadowed edge of the moon: inside the disc but outside a copy shifted by offset.
func _crescent(c: Vector2, r: float, offset: Vector2) -> PackedVector2Array:
	var away := (-offset).angle()
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 97:
		var p := c + Vector2.from_angle(away - PI + TAU * i / 96.0) * r
		if p.distance_to(c + offset) >= r:
			outer.append(p)
		var q := c + offset + Vector2.from_angle(away + PI - TAU * i / 96.0) * r
		if q.distance_to(c) < r:
			inner.append(q)
	outer.append_array(inner)
	return outer


func _flicker(color: Color, phase: float) -> Color:
	return Color(color, 0.7 + 0.3 * cos(TAU * (_time + phase) / 3.0))


func _twinkle(phase: float) -> float:
	return 0.7 + 0.3 * cos(TAU * (_time + phase) / 3.0)


static func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


## Adds a convex shape to one list of triangles. Drawing a whole list at once is a
## single draw call; hundreds of separate polygons bring the web build to 6 fps.
static func _add_shape(points: PackedVector2Array, indices: PackedInt32Array, shape: PackedVector2Array) -> void:
	var first := points.size()
	points.append_array(shape)
	for i in range(1, shape.size() - 1):
		indices.append_array([first, first + i, first + i + 1])


## A soft ellipse (or part of one): solid in the middle, fading out to the edge.
func _fan(c: Vector2, radii: Vector2, start: float, end: float, inside: Color, outside: Color, steps := 40) -> void:
	var points := PackedVector2Array([c])
	var colors := PackedColorArray([inside])
	var indices := PackedInt32Array()
	for i in steps + 1:
		points.append(c + Vector2.from_angle(start + (end - start) * i / steps) * radii)
		colors.append(outside)
		if i > 0:
			indices.append_array([0, i, i + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)


func _ring(c: Vector2, r_in: float, r_out: float, inside: Color, outside: Color) -> void:
	soft_ring(get_canvas_item(), c, r_in, r_out, inside, outside, 48)


## A soft glow band around a circle, from r_in (inside colour) to r_out (outside colour).
static func soft_ring(item: RID, c: Vector2, r_in: float, r_out: float, inside: Color, outside: Color, steps: int) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in steps + 1:
		var a := Vector2.from_angle(TAU * i / steps)
		points.append_array([c + a * r_in, c + a * r_out])
		colors.append_array([inside, outside])
		if i > 0:
			var k := i * 2
			indices.append_array([k - 2, k - 1, k + 1, k - 2, k + 1, k])
	RenderingServer.canvas_item_add_triangle_array(item, indices, points, colors)
