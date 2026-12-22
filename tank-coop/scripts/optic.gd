class_name Optic
extends Control
## What you see when your eye is pressed to a sight: a dark mask with a
## glowing amber compass ruler. mode: "" (hidden), "visor", "scope", "peri",
## "port" (slot over the bow gun), "bino", or "coax"/"rifle" with open sights.

const AMBER := Color(1.0, 0.66, 0.18)

var mode := "":
	set(v):
		mode = v
		visible = v != ""
		queue_redraw()
var heading := 0.0  # radians, 0 = north, clockwise
var dist := 0.0
var elev := 0.0
var pressure := 0.6
var _font: Font = preload("res://fonts/VT323.ttf")


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func _text(p: Vector2, t: String, s: int, c := AMBER) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	for o in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
		draw_string(_font, p + o - Vector2(w / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(c.r, c.g * 0.6, 0, 0.16))
	draw_string(_font, p - Vector2(w / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, c)


func _draw() -> void:
	match mode:
		"visor", "port":
			_slit()
		"bino":
			_twin()
		"coax", "rifle":
			_open_sight()
		_:
			_round()
	_ruler()


func _shade(ring_out: PackedVector2Array, ring_in: PackedVector2Array, c_out: Color, c_in: Color) -> void:
	var n := ring_out.size()
	for i in n:
		var j := (i + 1) % n
		draw_polygon(PackedVector2Array([ring_out[i], ring_out[j], ring_in[j], ring_in[i]]), PackedColorArray([c_out, c_out, c_in, c_in]))


func _ring(c: Vector2, rx: float, ry: float, pw: float, jag := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72
		var ca := cos(a)
		var sa := sin(a)
		var j := 1.0 + jag * sin(i * 12.9898) * cos(i * 4.1)
		pts.append(c + Vector2(signf(ca) * pow(absf(ca), pw) * rx, signf(sa) * pow(absf(sa), pw) * ry) * j)
	return pts


func _slit() -> void:
	var c := size * Vector2(0.5, 0.47)
	var rx := size.x * (0.46 if mode == "visor" else 0.30)
	var ry := size.y * (0.30 if mode == "visor" else 0.33)
	var far := _ring(c, size.x * 1.6, size.y * 2.2, 0.18)
	var rim := _ring(c, rx * 1.05, ry * 1.12, 0.18)
	var hole := _ring(c, rx, ry, 0.18, 0.004)
	_shade(far, rim, Color(0.008, 0.005, 0.004), Color(0.012, 0.008, 0.006))
	_shade(rim, hole, Color(0.05, 0.034, 0.024), Color(0.008, 0.006, 0.005))
	_shade(hole, _ring(c, rx * 0.93, ry * 0.84, 0.25), Color(0, 0, 0, 0.9), Color(0, 0, 0, 0))
	for s in [-1, 1]:
		for y in [-0.6, 0.0, 0.6]:
			var p := c + Vector2(s * rx * 1.065, y * ry)
			draw_circle(p, size.y * 0.017, Color(0.11, 0.075, 0.05))
			draw_circle(p - Vector2(1, 2), size.y * 0.011, Color(0.20, 0.14, 0.09))


## Nothing between the eye and the gun but a faint aiming mark.
func _open_sight() -> void:
	var c := size * 0.5
	var ink := Color(1.0, 0.80, 0.45, 0.75)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(c + d * 12, c + d * 24, ink, 2)
	draw_circle(c, 2.0, ink)


## Binoculars: two circles run together, with mil marks.
func _twin() -> void:
	var c := size * Vector2(0.5, 0.47)
	var r := size.y * 0.42
	var off := r * 0.62
	var pts := PackedVector2Array()
	var a0 := acos(off / r)
	for i in 36:
		var a := lerpf(-(PI - a0), PI - a0, i / 35.0)
		pts.append(c + Vector2(off + cos(a) * r, sin(a) * r))
	for i in 36:
		var a := lerpf(a0, TAU - a0, i / 35.0)
		pts.append(c + Vector2(-off + cos(a) * r, sin(a) * r))
	var far := PackedVector2Array()
	var soft := PackedVector2Array()
	for q in pts:
		far.append(c + (q - c).normalized() * size.x * 1.5)
		soft.append(c + (q - c) * 0.90)
	_shade(far, pts, Color(0.004, 0.003, 0.003), Color(0.006, 0.005, 0.004))
	_shade(pts, soft, Color(0, 0, 0, 0.95), Color(0, 0, 0, 0))
	var ink := Color(0.01, 0.01, 0.01, 0.85)
	draw_line(c + Vector2(-r * 0.6, 0), c + Vector2(r * 0.6, 0), ink, 2)
	for i in range(-5, 6):
		var h := r * (0.07 if i % 5 == 0 else 0.035)
		draw_line(c + Vector2(i * r * 0.12, -h), c + Vector2(i * r * 0.12, h), ink, 2)


func _round() -> void:
	var c := size * Vector2(0.5, 0.47)
	var r := size.y * 0.43
	var hole := _ring(c, r, r, 1.0, 0.003)
	_shade(_ring(c, size.x * 1.5, size.x * 1.5, 1.0), _ring(c, r * 1.10, r * 1.10, 1.0), Color(0.006, 0.004, 0.003), Color(0.010, 0.007, 0.005))
	_shade(_ring(c, r * 1.10, r * 1.10, 1.0), hole, Color(0.07, 0.047, 0.032), Color(0.012, 0.008, 0.006))
	_shade(hole, _ring(c, r * 0.80, r * 0.80, 1.0), Color(0, 0, 0, 0.92), Color(0, 0, 0, 0))
	var ink := Color(0.01, 0.01, 0.01, 0.9)
	if mode == "scope":
		draw_line(c + Vector2(-r * 0.92, 0), c + Vector2(-r * 0.10, 0), ink, 2)
		draw_line(c + Vector2(r * 0.10, 0), c + Vector2(r * 0.92, 0), ink, 2)
		draw_line(c + Vector2(0, r * 0.08), c + Vector2(0, r * 0.92), ink, 2)
		draw_polyline(PackedVector2Array([c + Vector2(-r * 0.05, r * 0.05), c, c + Vector2(r * 0.05, r * 0.05)]), ink, 2)
		for i in 5:
			var y := r * (0.17 + i * 0.14)
			var w := r * (0.09 - i * 0.012)
			draw_line(c + Vector2(-w, y), c + Vector2(w, y), ink, 2)
			draw_string(_font, c + Vector2(w + 7, y + 6), str((i + 1) * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)
	else:
		for i in range(-4, 5):
			if i != 0:
				draw_line(c + Vector2(i * r * 0.18, -r * 0.03), c + Vector2(i * r * 0.18, r * 0.03), ink, 2)
		draw_line(c + Vector2(0, -r * 0.07), c + Vector2(0, r * 0.07), ink, 2)


func _ruler() -> void:
	var y := size.y * 0.925
	var w := size.x * 0.30
	var cx := size.x * 0.5
	var deg := fposmod(rad_to_deg(heading), 360.0)
	var px := w / 45.0
	for d in range(int(deg) - 45, int(deg) + 46):
		var x := (d - deg) * px
		if d % 5 != 0 or absf(x) > w:
			continue
		var f := 1.0 - pow(absf(x) / w, 2)
		var big := d % 15 == 0
		draw_line(Vector2(cx + x, y), Vector2(cx + x, y - (15 if big else 8)), Color(AMBER, f), 2)
		if big:
			var lab := posmod(d, 360)
			var names := {0: "N", 90: "L", 180: "S", 270: "O"}
			_text(Vector2(cx + x, y + 23), names.get(lab, str(lab)), 24, Color(AMBER, f))
	draw_colored_polygon(PackedVector2Array([Vector2(cx, y - 18), Vector2(cx - 7, y - 30), Vector2(cx + 7, y - 30)]), Color(1.0, 0.25, 0.08))
	_text(Vector2(size.x * 0.11, y + 6), "RUMO %03d" % int(deg), 32)
	if mode in ["visor", "port"]:
		_text(Vector2(size.x * 0.89, y + 6), "PRESSÃO %d%%" % int(pressure * 100), 32)
	else:
		_text(Vector2(size.x * 0.89, y + 6), "DIST %03d m" % int(dist), 32)
