extends Control
## Paper map drawn on the commander's table (rendered into a SubViewport).

var game: Node  # Game
var _t := 0.0

const PAPER := Color(0.78, 0.71, 0.55)
const INK := Color(0.22, 0.16, 0.1)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _to_map(p: Vector2) -> Vector2:
	# world x in [-150,150], z in [70,-640] -> map, north up
	var mx := remap(p.x, -150, 150, 18, size.x - 18)
	var my := remap(p.y, -640, 70, 14, size.y - 14)
	return Vector2(mx, my)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for i in 40:
		var y := fmod(i * 37.3, size.y)
		draw_line(Vector2(0, y), Vector2(size.x, y + 3), Color(0.7, 0.62, 0.48), 1)
	if game == null or game.city == null:
		return
	var city: City = game.city
	# hills, shaded by height
	for j in 24:
		for i in 11:
			var w := Vector2(-150 + i * 27.3, 70 - j * 29.6)
			var h := City.ground(w.x + 13, w.y - 15)
			var a := _to_map(w)
			var b := _to_map(w + Vector2(27.3, -29.6))
			draw_rect(Rect2(Vector2(a.x, b.y), Vector2(b.x - a.x, a.y - b.y)), Color(0.35, 0.24, 0.12, clampf(h / 70.0, 0.0, 0.5)))
	for bl in city.blocks:
		var r: Rect2 = bl.rect
		var a := _to_map(r.position)
		var b := _to_map(r.end)
		var col := Color(0.45, 0.38, 0.28) if bl.kind != "ruin" else Color(0.38, 0.28, 0.22)
		draw_rect(Rect2(a, b - a), col)
	for seg in city.blocked:
		var m := _to_map((seg[0] + seg[1]) * 0.5)
		draw_line(m - Vector2(4, 4), m + Vector2(4, 4), Color(0.6, 0.05, 0.03), 2)
		draw_line(m - Vector2(4, -4), m + Vector2(4, -4), Color(0.6, 0.05, 0.03), 2)
	for s in city.supply_spots:
		var m := _to_map(Vector2(s.x, s.z))
		draw_rect(Rect2(m - Vector2(4, 3), Vector2(8, 6)), Color(0.2, 0.35, 0.12))
	# goal
	var g := _to_map(Vector2(0, City.GOAL_Z))
	draw_rect(Rect2(Vector2(18, 4), Vector2(size.x - 36, g.y - 4)), Color(0.55, 0.12, 0.08, 0.35))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(size.x * 0.5 - 52, 18), "ESTAÇÃO NORTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# commander marks
	for m in game.marks:
		var p := _to_map(Vector2(m[0], m[1]))
		draw_circle(p, 5, Color(0.7, 0.05, 0.03))
		draw_circle(p, 2, PAPER)
	# tank arrow
	var tp := _to_map(Vector2(game.tank_pos.x, game.tank_pos.z))
	var f := Vector2(-sin(game.tank_yaw), -cos(game.tank_yaw))
	var r := f.orthogonal()
	var pts := PackedVector2Array([tp + f * 9, tp - f * 6 + r * 5, tp - f * 3, tp - f * 6 - r * 5])
	draw_colored_polygon(pts, Color(0.1, 0.07, 0.05))
	if fmod(_t, 1.0) < 0.5:
		draw_arc(tp, 12, 0, TAU, 16, Color(0.1, 0.07, 0.05), 1)
	# turret line
	var ty: float = game.tank_yaw + game.turret_yaw
	draw_line(tp, tp + Vector2(-sin(ty), -cos(ty)) * 22, Color(0.5, 0.06, 0.03), 1)
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), INK, false, 2)
