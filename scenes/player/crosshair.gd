extends Control
## The dot in the middle of the screen, plus rings that fill up:
## - pale blue: noticing a dream error
## - gold: holding E to Bend
## - a quick expanding circle when Pulse fires

const NOTICE_COLOR := Color(0.7, 0.85, 1.0, 0.9)
const BEND_COLOR := Color(1.0, 0.75, 0.35, 0.95)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)

var notice_ratio := 0.0:
	set(v):
		notice_ratio = clampf(v, 0.0, 1.0)
		queue_redraw()
var bend_ratio := 0.0:
	set(v):
		bend_ratio = clampf(v, 0.0, 1.0)
		queue_redraw()
## True when aiming at something usable; makes the dot bigger.
var active := false:
	set(v):
		active = v
		queue_redraw()

var _flash := 0.0


func flash_pulse() -> void:
	_flash = 1.0


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 3.5, 0.0)
		queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	draw_circle(center, 4.0 if active else 2.5, Color(1, 1, 1, 0.85))
	# Arcs start at the top (-90 degrees) and go clockwise. A dark ring is drawn
	# underneath each one so it stays readable on bright surfaces.
	if notice_ratio > 0.0:
		draw_arc(center, 14.0, 0.0, TAU, 48, SHADOW_COLOR, 6.0, true)
		draw_arc(center, 14.0, -PI / 2.0, -PI / 2.0 + TAU * notice_ratio, 48, NOTICE_COLOR, 3.0, true)
	if bend_ratio > 0.0:
		draw_arc(center, 21.0, 0.0, TAU, 48, SHADOW_COLOR, 7.0, true)
		draw_arc(center, 21.0, -PI / 2.0, -PI / 2.0 + TAU * bend_ratio, 48, BEND_COLOR, 4.0, true)
	if _flash > 0.0:
		var radius := lerpf(10.0, 60.0, 1.0 - _flash)
		draw_arc(center, radius, 0.0, TAU, 48, Color(1, 1, 1, _flash * 0.6), 2.0, true)
