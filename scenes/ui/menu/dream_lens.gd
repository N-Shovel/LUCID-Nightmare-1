extends Control
## The Dream Lens on the main menu: a brass lens that follows the mouse over the
## town on the right (FOLLOW_AREA). Through it
## the dream town shows what is real: the same town awake at dawn, with "WAKE UP"
## written across the sky. When the mouse rests, or the player uses the keyboard or
## a gamepad, the lens drifts over the town on its own.

const DreamTown := preload("res://scenes/ui/menu/dream_town.gd")
## Lens radius, as a share of the screen width.
const RADIUS := 0.11
## Seconds without mouse movement before the lens starts drifting by itself.
const IDLE_TIME := 2.5
## The lens only follows the mouse inside this part of the screen (shares of the
## screen size): the town on the right, clear of the title and the menu items.
const FOLLOW_AREA := Rect2(0.5, 0.03, 0.48, 0.8)
const BRASS := Color("b8915a")
const BRASS_LIGHT := Color("f3d08a")
const OUTLINE := Color("2a1a10")
## The handle points down and to the right at this angle (degrees below
## horizontal), in line with the centre of the lens.
const HANDLE_ANGLE := 55.0
## Handle parts as [distance past the rim, half width] pairs, in 1% of the screen width.
const NECK := [[-0.4, 0.42], [1.6, 0.42]]
const COLLAR := [[1.4, 0.5], [2.1, 1.12], [3.8, 1.12]]
const GRIP := [[3.6, 1.0], [4.1, 0.9], [4.5, 0.9], [4.8, 1.04], [5.1, 0.92], [7.5, 1.06], [11.0, 1.26],
	[14.0, 1.3], [16.0, 1.22], [16.8, 1.1],
	[17.06, 1.06], [17.3, 0.95], [17.51, 0.78], [17.67, 0.55], [17.77, 0.28], [17.8, 0.08]]  # rounded end
## Rings cut into the collar and the grip: [distance past the rim, half width].
const GROOVES := [[2.7, 1.12], [3.3, 1.12], [4.5, 0.9], [5.1, 0.92]]
## Shades across a round bar, from its lit upper edge to its shadowed edge, and
## where each sits across the bar (1 = lit edge, -1 = shadowed edge).
const BRASS_SHADES := [Color("d6ad66"), Color("f6dc9c"), Color("b8915a"), Color("7a5a2c"), Color("4a3416")]
const WOOD_SHADES := [Color("7a4c2a"), Color("b27a46"), Color("6a4026"), Color("3a2414"), Color("22140a")]
const SHADE_AT := [1.0, 0.45, 0.0, -0.55, -1.0]

var lens_pos := Vector2.ZERO
var _target := Vector2.ZERO
var _last_mouse := Vector2.INF
var _idle := IDLE_TIME
var _time := 0.0
var _mask: Control
var _ring: Control
var _scrawl: Label


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	# Made here, not where they are declared: a menu that is loaded but never shown would leak them.
	_mask = Control.new()
	_ring = Control.new()
	_scrawl = Label.new()
	# Of the mask's children, only the part inside the circle it draws is shown.
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_fill(_mask)
	_mask.draw.connect(func() -> void: _mask.draw_circle(lens_pos, _radius(), Color.WHITE))
	add_child(_mask)

	var town := DreamTown.new()
	town.dawn = true
	_fill(town)
	_mask.add_child(town)

	var spaced := FontVariation.new()
	spaced.base_font = preload("res://assets/fonts/Cinzel-SemiBold.ttf")
	spaced.spacing_glyph = 12
	_scrawl.text = "WAKE UP"
	_scrawl.label_settings = LabelSettings.new()
	_scrawl.label_settings.font = spaced
	_scrawl.label_settings.font_color = Color("a3202c", 0.75)
	_scrawl.rotation = deg_to_rad(-5.0)
	_scrawl.mouse_filter = MOUSE_FILTER_IGNORE
	_mask.add_child(_scrawl)

	_fill(_ring)
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	resized.connect(_layout)
	_layout()


func _process(delta: float) -> void:
	_time += delta
	var mouse := get_local_mouse_position()
	if _last_mouse == Vector2.INF:
		_last_mouse = mouse
	_idle = 0.0 if mouse.distance_to(_last_mouse) > 0.5 else _idle + delta
	_last_mouse = mouse
	var area := Rect2(FOLLOW_AREA.position * size, FOLLOW_AREA.size * size)
	if _idle < IDLE_TIME and area.has_point(mouse):
		_target = mouse
	else:  # a slow figure-of-eight over the clock tower
		_target = size * Vector2(0.68 + sin(_time / 2.6) * 0.14, 0.42 + sin(_time / 1.7) * 0.12)
	lens_pos = lens_pos.lerp(_target, 1.0 - exp(-delta * 7.5))
	_mask.queue_redraw()
	_ring.queue_redraw()


func _layout() -> void:
	if lens_pos == Vector2.ZERO:
		lens_pos = size * Vector2(0.68, 0.42)
	_scrawl.label_settings.font_size = maxi(1, int(size.x * 0.06))
	_scrawl.position = size * Vector2(0.54, 0.3)


func _radius() -> float:
	return size.x * RADIUS


func _fill(control: Control) -> void:
	control.mouse_filter = MOUSE_FILTER_IGNORE
	control.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _draw_ring() -> void:
	var c := lens_pos
	var r := _radius()
	var u := size.x * 0.01  # 1% of the screen width
	var glass := r - 0.7 * u
	# warm light around the lens, then light caught inside the glass near the rim
	_band(c, r, r + 4.0 * u, Color(1.0, 0.82, 0.48, 0.3), Color(1.0, 0.82, 0.48, 0.0))
	_band(c, glass - 3.0 * u, glass, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.3))
	_draw_glare(c, glass * 0.92)
	_draw_handle(c, r, u)
	# the brass rim: dark outline, brass, a bright edge, and the glass edge
	_ring.draw_arc(c, r + 0.1 * u, 0.0, TAU, 96, OUTLINE, 0.3 * u, true)
	_ring.draw_arc(c, r - 0.35 * u, 0.0, TAU, 96, BRASS, 0.7 * u, true)
	_ring.draw_arc(c, r - 0.15 * u, PI * 1.05, PI * 1.7, 32, Color(BRASS_LIGHT, 0.7), 0.15 * u, true)
	_ring.draw_arc(c, glass, 0.0, TAU, 96, Color(1, 1, 1, 0.4), 0.15 * u, true)


## A pale sheen across the upper left of the glass.
func _draw_glare(c: Vector2, r: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var corner := c - Vector2(r, r)
	for i in 48:
		var p := c + Vector2.from_angle(TAU * i / 48.0) * r
		var t := (p - corner).dot(Vector2.ONE) / (4.0 * r)  # 0 top-left, 1 bottom-right
		points.append(p)
		colors.append(Color(1, 1, 1, 0.22 * clampf(1.0 - t / 0.35, 0.0, 1.0)))
	_ring.draw_polygon(points, colors)


## The handle, in line with the centre of the lens: a brass neck and collar, then
## a turned wooden grip. Drawn before the rim, which hides where the neck joins it.
func _draw_handle(c: Vector2, r: float, u: float) -> void:
	var dir := Vector2.from_angle(deg_to_rad(HANDLE_ANGLE))
	var rim := c + dir * r
	_bar(rim, dir, u, GRIP, WOOD_SHADES)
	_bar(rim, dir, u, NECK, BRASS_SHADES)
	_bar(rim, dir, u, COLLAR, BRASS_SHADES)
	for groove in GROOVES:
		var p: Vector2 = rim + dir * float(groove[0]) * u
		var across: Vector2 = dir.orthogonal() * float(groove[1]) * u
		_ring.draw_line(p + across, p - across, Color(OUTLINE, 0.6), 0.14 * u, true)


## A round bar from `start` along `dir`, shaded like a cylinder lit from above.
## `profile` lists [distance along the bar, half width] pairs, in units of `u`.
func _bar(start: Vector2, dir: Vector2, u: float, profile: Array, shades: Array) -> void:
	var side := dir.orthogonal() * u  # towards the lit, upper edge
	var lit_edge := PackedVector2Array()
	var dark_edge := PackedVector2Array()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in profile.size():
		var p: Vector2 = start + dir * float(profile[i][0]) * u
		var w: float = profile[i][1]
		lit_edge.append(p + side * w)
		dark_edge.append(p - side * w)
		if i == 0:
			continue
		var q: Vector2 = start + dir * float(profile[i - 1][0]) * u
		var v: float = profile[i - 1][1]
		for j in SHADE_AT.size() - 1:
			var a: float = SHADE_AT[j]
			var b: float = SHADE_AT[j + 1]
			DreamTown._add_shape(points, indices, PackedVector2Array([q + side * v * a, p + side * w * a, p + side * w * b, q + side * v * b]))
			colors.append_array([shades[j], shades[j], shades[j + 1], shades[j + 1]])
	RenderingServer.canvas_item_add_triangle_array(_ring.get_canvas_item(), indices, points, colors)
	dark_edge.reverse()
	lit_edge.append_array(dark_edge)
	lit_edge.append(lit_edge[0])
	_ring.draw_polyline(lit_edge, OUTLINE, 0.2 * u, true)


func _band(c: Vector2, r_in: float, r_out: float, inside: Color, outside: Color) -> void:
	DreamTown.soft_ring(_ring.get_canvas_item(), c, r_in, r_out, inside, outside, 64)
