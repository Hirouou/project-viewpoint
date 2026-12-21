class_name City
extends RefCounted
## Procedural frozen city. Same seed => same city on every phone.
## Blocks are solid obstacles; the tank drives in the streets between them.

const CELL := 36.0
const BLOCK := 24.0
const IMIN := -3
const IMAX := 3
const JMIN := -15
const JMAX := 0
const X_LIMIT := 150.0
const GOAL_Z := -590.0
const START := Vector3(18, 0, 48)

var rng := RandomNumberGenerator.new()
var obstacles: Array[Rect2] = []  # x/z rectangles
var blocks := []  # {rect: Rect2, kind: String}
var blocked := []  # [Vector2 a, Vector2 b] street segments closed by barricades
var turret_spots := []  # [Vector3 pos]
var supply_spots := []  # [Vector3 pos]
var street_nodes := []  # Vector2 intersections
var cars := []


func _init(seed_: int) -> void:
	rng.seed = seed_
	_plan()


static func node_pos(ix: int, jz: int) -> Vector2:
	return Vector2((ix + 0.5) * CELL, (jz + 0.5) * CELL)


func _plan() -> void:
	for ix in range(IMIN - 1, IMAX + 1):
		for jz in range(JMIN - 1, JMAX + 1):
			street_nodes.append(node_pos(ix, jz))
	# blocks
	for i in range(IMIN, IMAX + 1):
		for j in range(JMIN, JMAX + 1):
			var c := Vector2(i * CELL, j * CELL)
			var r := Rect2(c - Vector2(BLOCK, BLOCK) * 0.5, Vector2(BLOCK, BLOCK))
			var roll := rng.randf()
			var kind := "panel"
			if roll < 0.28:
				kind = "ruin"
			elif roll < 0.42:
				kind = "houses"
			elif roll < 0.52:
				kind = "yard"
			elif roll < 0.56:
				kind = "tower"
			blocks.append({"rect": r, "kind": kind, "i": i, "j": j})
			obstacles.append(r)
	# street closures, keeping a path from start to the north edge
	var segs := []
	for ix in range(IMIN - 1, IMAX + 1):
		for jz in range(JMIN - 1, JMAX + 1):
			if ix < IMAX:
				segs.append([Vector2i(ix, jz), Vector2i(ix + 1, jz)])
			if jz < JMAX:
				segs.append([Vector2i(ix, jz), Vector2i(ix, jz + 1)])
	segs.shuffle()
	var closed := {}
	var want := 30
	for s in segs:
		if closed.size() >= want:
			break
		var a: Vector2i = s[0]
		var b: Vector2i = s[1]
		if a.y >= JMAX - 1 and b.y >= JMAX - 1:
			continue  # keep the start area open
		if a.y <= JMIN and b.y <= JMIN:
			continue  # keep the last avenue open
		var key := "%s-%s" % [a, b]
		closed[key] = true
		if not _connected(closed):
			closed.erase(key)
		else:
			blocked.append([node_pos(a.x, a.y), node_pos(b.x, b.y)])
	for seg in blocked:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var mid := (a + b) * 0.5
		var size := Vector2(14, 5) if absf(a.y - b.y) < 1.0 else Vector2(5, 14)
		if absf(a.y - b.y) < 1.0:
			size = Vector2(5, 14)
		else:
			size = Vector2(14, 5)
		obstacles.append(Rect2(mid - size * 0.5, size))
	# turrets on block corners, spread over the route
	var cand := []
	for bl in blocks:
		if bl.j <= JMAX - 2:
			cand.append(bl)
	cand.shuffle()
	var per_row := {}
	for bl in cand:
		if turret_spots.size() >= 14:
			break
		if per_row.get(bl.j, 0) >= 1:
			continue
		per_row[bl.j] = per_row.get(bl.j, 0) + 1
		var r: Rect2 = bl.rect
		var corner := Vector2(r.position.x + (0.0 if rng.randf() < 0.5 else r.size.x), r.position.y + r.size.y)
		corner += (r.get_center() - corner).normalized() * 3.0
		turret_spots.append(Vector3(corner.x, 0, corner.y))
	# ammo caches in intersections
	for jz in [-4, -8, -12]:
		var ix := rng.randi_range(IMIN - 1, IMAX)
		var p := node_pos(ix, jz)
		supply_spots.append(Vector3(p.x, 0, p.y))
	# wrecked cars along streets (small obstacles)
	for k in 26:
		var ix := rng.randi_range(IMIN - 1, IMAX)
		var jz := rng.randi_range(JMIN - 1, JMAX - 1)
		var p := node_pos(ix, jz)
		var vertical := rng.randf() < 0.5
		var off := rng.randf_range(10, 26) * (1 if rng.randf() < 0.5 else -1)
		var side := 4.2 * (1 if rng.randf() < 0.5 else -1)
		var pos := p + (Vector2(side, off) if vertical else Vector2(off, side))
		var rot := (0.0 if vertical else PI * 0.5) + rng.randf_range(-0.3, 0.3)
		cars.append({"pos": pos, "rot": rot})
		var ext := Vector2(2.4, 2.4)
		obstacles.append(Rect2(pos - ext * 0.5, ext))
	# world bounds
	obstacles.append(Rect2(-400, -800, 400 - X_LIMIT, 1000))
	obstacles.append(Rect2(X_LIMIT, -800, 400, 1000))
	obstacles.append(Rect2(-400, 70, 800, 200))
	obstacles.append(Rect2(-400, -900, 800, 240))


func _connected(closed: Dictionary) -> bool:
	var start := Vector2i(0, JMAX)
	var seen := {start: true}
	var q := [start]
	while q.size() > 0:
		var n: Vector2i = q.pop_back()
		if n.y == JMIN - 1:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = n + d
			if m.x < IMIN - 1 or m.x > IMAX or m.y < JMIN - 1 or m.y > JMAX:
				continue
			if seen.has(m):
				continue
			var a := n if (n.x < m.x or n.y < m.y) else m
			var b := m if a == n else n
			if closed.has("%s-%s" % [a, b]):
				continue
			seen[m] = true
			q.append(m)
	return false


# ------------------------------------------------------------------ building
func build(root: Node3D) -> void:
	var rows := {}
	for bl in blocks:
		var row: int = bl.j
		if not rows.has(row):
			rows[row] = [Kit.new(row * 31 + 5), Kit.new(row * 17 + 3)]
			rows[row][0].snow_tops = true
			rows[row][0].grime_h = 3.0
		var k: Kit = rows[row][0]
		var g: Kit = rows[row][1]
		match bl.kind:
			"panel":
				_panel_block(k, g, bl.rect)
			"ruin":
				_ruin_block(k, g, bl.rect)
			"houses":
				_houses(k, g, bl.rect)
			"yard":
				_yard(k, g, bl.rect)
			"tower":
				_tower(k, g, bl.rect)
	for row in rows:
		rows[row][0].instance(root)
		if not rows[row][1].empty():
			rows[row][1].instance(root, true)
	var props := Kit.new(99)
	props.snow_tops = true
	var glow := Kit.new(98)
	_streets(props, glow)
	_backdrop(props)
	_station(props, glow, root)
	props.instance(root)
	glow.instance(root, true)
	_ground(root)


func _window_rows(k: Kit, g: Kit, t: Transform3D, w: float, floors: int, depth: float, dark: Color) -> void:
	var cols := int(w / 3.1)
	for f in floors:
		for c in cols:
			var x := -w * 0.5 + 1.55 + c * 3.1
			var y := 1.8 + f * 3.0
			for side in [-1, 1]:
				var p := t * Vector3(x, y, side * (depth * 0.5 + 0.03))
				var lit := rng.randf() < 0.035
				var broken := rng.randf() < 0.25
				var col := dark if not broken else Color(0.03, 0.03, 0.03)
				var tw := Transform3D(t.basis, p)
				if lit:
					g.box(tw, Vector3(1.2, 1.4, 0.06), Color(1.0, 0.66, 0.3))
				else:
					k.box(tw, Vector3(1.2, 1.4, 0.06), col)
				if rng.randf() < 0.12 and f > 0:
					k.box(Transform3D(t.basis, t * Vector3(x, y - 1.0, side * (depth * 0.5 + 0.6))), Vector3(2.4, 0.15, 1.2), Kit.CONCRETE * 0.9)
					k.box(Transform3D(t.basis, t * Vector3(x, y - 0.5, side * (depth * 0.5 + 1.15))), Vector3(2.4, 0.9, 0.08), Kit.RUST)


func _panel(k: Kit, g: Kit, t: Transform3D, w: float, d: float, floors: int) -> void:
	var h := floors * 3.0 + 0.6
	var tint := rng.randf_range(0.85, 1.1)
	var wall := Color(0.52 * tint, 0.5 * tint, 0.47 * tint)
	if rng.randf() < 0.3:
		wall = Color(0.55, 0.47, 0.38) * tint
	k.box(Transform3D(t.basis, t * Vector3(0, h * 0.5, 0)), Vector3(w, h, d), wall)
	for f in floors:
		k.box(Transform3D(t.basis, t * Vector3(0, 0.3 + f * 3.0, 0)), Vector3(w + 0.15, 0.18, d + 0.15), wall * 0.8)
	k.box(Transform3D(t.basis, t * Vector3(0, h + 0.25, 0)), Vector3(w + 0.3, 0.5, d + 0.3), wall * 0.75)
	_window_rows(k, g, t, w, floors, d, Color(0.07, 0.08, 0.09))
	# entrance + rooftop junk
	k.box(Transform3D(t.basis, t * Vector3(0, 1.2, d * 0.5 + 0.3)), Vector3(2.0, 2.4, 0.6), Color(0.1, 0.09, 0.08))
	k.box(Transform3D(t.basis, t * Vector3(0, 2.6, d * 0.5 + 1.0)), Vector3(3.0, 0.2, 2.0), wall * 0.7)
	if rng.randf() < 0.6:
		k.box(Transform3D(t.basis, t * Vector3(rng.randf_range(-w * 0.3, w * 0.3), h + 1.2, 0)), Vector3(2.5, 1.8, 2.5), wall * 0.8)
	if rng.randf() < 0.5:
		var ax := rng.randf_range(-w * 0.4, w * 0.4)
		k.rod(t * Vector3(ax, h, 0), t * Vector3(ax, h + 4.0, 0), 0.12, Kit.IRON)
		k.rod(t * Vector3(ax - 1.2, h + 3.5, 0), t * Vector3(ax + 1.2, h + 3.5, 0), 0.08, Kit.IRON)


func _panel_block(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var floors := rng.randi_range(4, 7)
	if rng.randf() < 0.5:
		_panel(k, g, Kit.xf(Vector3(c.x, 0, c.y - 6.5)), 22, 10, floors)
		_panel(k, g, Kit.xf(Vector3(c.x, 0, c.y + 6.5), Vector3(0, PI, 0)), 22, 10, rng.randi_range(4, 7))
	else:
		_panel(k, g, Kit.xf(Vector3(c.x - 6.5, 0, c.y), Vector3(0, PI * 0.5, 0)), 22, 10, floors)
		_panel(k, g, Kit.xf(Vector3(c.x + 6.5, 0, c.y), Vector3(0, -PI * 0.5, 0)), 22, 10, rng.randi_range(3, 6))
	_rubble(k, c, 10.0, 6)


func _ruin_block(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var rot := 0.0 if rng.randf() < 0.5 else PI * 0.5
	var t := Kit.xf(Vector3(c.x, 0, c.y), Vector3(0, rot, 0))
	var w := 22.0
	var d := 12.0
	var cols := 7
	var burnt := rng.randf() < 0.5
	var wall := Color(0.46, 0.45, 0.43) if not burnt else Color(0.2, 0.18, 0.17)
	for ci in cols:
		var x := -w * 0.5 + w / cols * (ci + 0.5)
		var floors := rng.randi_range(0, 5)
		var hh := floors * 3.0 + rng.randf_range(0.5, 2.5)
		if hh < 0.8:
			continue
		k.box(Transform3D(t.basis, t * Vector3(x, hh * 0.5, -d * 0.5 + 0.3)), Vector3(w / cols, hh, 0.6), wall * rng.randf_range(0.85, 1.1))
		if rng.randf() < 0.7:
			k.box(Transform3D(t.basis, t * Vector3(x, hh * 0.4, d * 0.5 - 0.3)), Vector3(w / cols, hh * 0.8, 0.6), wall * rng.randf_range(0.85, 1.1))
		for f in floors:
			if rng.randf() < 0.6:
				k.box(Transform3D(t.basis, t * Vector3(x, 3.0 * (f + 1), 0)), Vector3(w / cols, 0.25, d - 1.2), wall * 0.7)
			k.box(Transform3D(t.basis, t * Vector3(x, 1.8 + f * 3.0, -d * 0.5)), Vector3(1.1, 1.3, 0.1), Color(0.03, 0.03, 0.03))
		for b in 3:
			var bx := x + rng.randf_range(-1.2, 1.2)
			k.rod(t * Vector3(bx, hh, -d * 0.5 + 0.3), t * Vector3(bx + rng.randf_range(-0.6, 0.6), hh + rng.randf_range(0.6, 1.8), -d * 0.5 + 0.3), 0.06, Kit.RUST_DARK)
	_rubble(k, c, 11.0, 22)
	if burnt and rng.randf() < 0.5:
		g.box(Kit.xf(Vector3(c.x + rng.randf_range(-5, 5), 0.3, c.y + rng.randf_range(-3, 3))), Vector3(1.4, 0.4, 1.0), Color(1.0, 0.35, 0.08))


func _rubble(k: Kit, c: Vector2, rad: float, n: int) -> void:
	for i in n:
		var p := c + Vector2(rng.randf_range(-rad, rad), rng.randf_range(-rad, rad))
		var s := rng.randf_range(0.6, 2.2)
		k.boxp(Vector3(p.x, s * 0.3, p.y), Vector3(s, s * 0.6, s * rng.randf_range(0.6, 1.4)), Kit.CONCRETE * rng.randf_range(0.6, 1.0), Vector3(rng.randf_range(-0.5, 0.5), rng.randf(), rng.randf_range(-0.5, 0.5)))


func _house(k: Kit, pos: Vector3, rot: float) -> void:
	var t := Kit.xf(pos, Vector3(0, rot, 0))
	var wall := Kit.WOOD * rng.randf_range(0.7, 1.2)
	if rng.randf() < 0.4:
		wall = Color(0.36, 0.42, 0.4) * rng.randf_range(0.7, 1.1)
	k.box(Transform3D(t.basis, t * Vector3(0, 1.5, 0)), Vector3(6, 3, 5), wall)
	var roof := PackedVector2Array([Vector2(-3.6, 0), Vector2(3.6, 0), Vector2(0, 2.4)])
	k.extrude(Transform3D(t.basis, t * Vector3(0, 3.0, 0)), roof, 5.6, Color(0.22, 0.2, 0.2))
	k.box(Transform3D(t.basis, t * Vector3(-1.5, 1.6, 2.52)), Vector3(1.0, 1.0, 0.08), Color(0.05, 0.05, 0.05))
	k.box(Transform3D(t.basis, t * Vector3(1.2, 1.1, 2.52)), Vector3(1.0, 2.2, 0.08), Color(0.15, 0.1, 0.07))
	k.box(Transform3D(t.basis, t * Vector3(1.8, 4.4, -1.0)), Vector3(0.6, 1.6, 0.6), Color(0.3, 0.2, 0.17))


func _houses(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	for dx in [-6.0, 6.0]:
		for dz in [-6.0, 6.0]:
			if rng.randf() < 0.85:
				_house(k, Vector3(c.x + dx, 0, c.y + dz), (PI if dz < 0 else 0.0) + rng.randf_range(-0.1, 0.1))
	_fence(k, r)
	if rng.randf() < 0.3:
		g.box(Kit.xf(Vector3(c.x - 7.5, 1.6, c.y + 8.55)), Vector3(1.0, 1.0, 0.06), Color(1.0, 0.7, 0.35))


func _fence(k: Kit, r: Rect2) -> void:
	var p := r.position
	var s := r.size
	var corners := [p, p + Vector2(s.x, 0), p + s, p + Vector2(0, s.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := int(a.distance_to(b) / 2.0)
		for j in n:
			if rng.randf() < 0.15:
				continue
			var q := a.lerp(b, (j + 0.5) / n)
			k.boxp(Vector3(q.x, 0.7, q.y), Vector3(0.15, 1.4, 0.15), Kit.WOOD * 0.7, Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15)))
		k.rod(Vector3(a.x, 1.0, a.y), Vector3(b.x, 1.0, b.y), 0.08, Kit.WOOD * 0.6)


func _dead_tree(k: Kit, pos: Vector3) -> void:
	var h := rng.randf_range(4, 8)
	k.cyl(Kit.xf(pos + Vector3(0, h * 0.5, 0)), 0.25, 0.08, h, 5, Color(0.15, 0.12, 0.1))
	for b in 5:
		var y := rng.randf_range(h * 0.35, h * 0.9)
		var a := rng.randf() * TAU
		var l := rng.randf_range(1.0, 2.5)
		k.rod(pos + Vector3(0, y, 0), pos + Vector3(cos(a) * l, y + l * 0.6, sin(a) * l), 0.08, Color(0.15, 0.12, 0.1))


func _yard(k: Kit, _g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	_fence(k, r)
	for i in 5:
		_dead_tree(k, Vector3(c.x + rng.randf_range(-9, 9), 0, c.y + rng.randf_range(-9, 9)))
	for i in 10:
		var p := Vector3(c.x + rng.randf_range(-8, 8), 0, c.y + rng.randf_range(-8, 8))
		var tilt := Vector3(rng.randf_range(-0.2, 0.2), rng.randf(), rng.randf_range(-0.2, 0.2))
		k.boxp(p + Vector3(0, 0.8, 0), Vector3(0.18, 1.6, 0.18), Kit.WOOD * 0.6, tilt)
		k.boxp(p + Vector3(0, 1.15, 0), Vector3(0.9, 0.16, 0.18), Kit.WOOD * 0.6, tilt)
	for i in 6:
		var p := Vector3(c.x + rng.randf_range(-9, 9), 0.2, c.y + rng.randf_range(-9, 9))
		k.boxp(p, Vector3(rng.randf_range(1.5, 4), 0.6, rng.randf_range(1.5, 3)), Kit.SNOW, Vector3(0, rng.randf(), 0))


func _tower(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var base := Vector3(c.x, 0, c.y)
	for a in 4:
		var ang := a * PI * 0.5 + PI * 0.25
		var foot := base + Vector3(cos(ang) * 4.0, 0, sin(ang) * 4.0)
		k.rod(foot, base + Vector3(cos(ang) * 2.2, 18, sin(ang) * 2.2), 0.4, Kit.IRON)
	for y in [5.0, 10.0, 15.0]:
		k.cyl(Kit.xf(base + Vector3(0, y, 0)), 3.6 - y * 0.09, 3.6 - y * 0.09, 0.3, 8, Kit.RUST)
	k.cyl(Kit.xf(base + Vector3(0, 21, 0)), 4.2, 4.2, 6, 10, Kit.RUST * 1.1)
	k.cyl(Kit.xf(base + Vector3(0, 25, 0)), 4.4, 0.2, 2.2, 10, Kit.RUST_DARK)
	g.box(Kit.xf(base + Vector3(0, 26.4, 0)), Vector3(0.3, 0.3, 0.3), Color(1, 0.1, 0.05))
	_yard(k, g, r)


func _hedgehog(k: Kit, p: Vector3) -> void:
	var rot := rng.randf() * TAU
	for a in 3:
		var dir := Basis.from_euler(Vector3(0, rot + a * TAU / 3.0, 0.8)) * Vector3.UP
		k.rod(p - dir * 1.3 + Vector3(0, 0.9, 0), p + dir * 1.3 + Vector3(0, 0.9, 0), 0.22, Kit.RUST_DARK)


func _streets(k: Kit, g: Kit) -> void:
	# barricades
	for seg in blocked:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var mid := (a + b) * 0.5
		var across := Vector2(1, 0) if absf(a.x - b.x) < 1.0 else Vector2(0, 1)
		for i in 9:
			var q := mid + across * rng.randf_range(-6.5, 6.5) + across.orthogonal() * rng.randf_range(-1.8, 1.8)
			var s := rng.randf_range(1.0, 2.8)
			k.boxp(Vector3(q.x, s * 0.35, q.y), Vector3(s, s * 0.7, s), Kit.CONCRETE * rng.randf_range(0.5, 0.9), Vector3(rng.randf_range(-0.4, 0.4), rng.randf(), 0))
		for i in 3:
			var q := mid + across * (i - 1) * 4.5
			_hedgehog(k, Vector3(q.x, 0, q.y))
		for i in 6:
			var q := mid + across * (i - 2.5) * 2.4 + across.orthogonal() * 2.6
			k.boxp(Vector3(q.x, 0.3, q.y), Vector3(1.2, 0.5, 0.6), Color(0.36, 0.33, 0.24), Vector3(0, rng.randf_range(-0.2, 0.2), 0))
		var w1 := mid - across * 7.0
		var w2 := mid + across * 7.0
		k.cable(Vector3(w1.x, 1.0, w1.y), Vector3(w2.x, 1.0, w2.y), 0.3, 0.04, Kit.IRON, 8)
	# poles, lamps and wires along the north-south streets
	for ix in range(IMIN - 1, IMAX + 1):
		var x := (ix + 0.5) * CELL
		var prev := Vector3.ZERO
		var z := 60.0
		while z > -580.0:
			var p := Vector3(x + 6.4, 0, z)
			var lean := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08))
			k.boxp(p + Vector3(0, 4.5, 0), Vector3(0.3, 9, 0.3), Color(0.25, 0.2, 0.16), lean)
			k.boxp(p + Vector3(0, 8.3, 0), Vector3(2.2, 0.2, 0.2), Color(0.25, 0.2, 0.16), lean)
			var top := p + Vector3(0, 8.4, 0)
			if prev != Vector3.ZERO:
				k.cable(prev + Vector3(-0.9, 0, 0), top + Vector3(-0.9, 0, 0), 1.4, 0.05, Kit.IRON)
				k.cable(prev + Vector3(0.9, 0, 0), top + Vector3(0.9, 0, 0), 1.1, 0.05, Kit.IRON)
				if rng.randf() < 0.12:
					var hang := prev.lerp(top, 0.5) + Vector3(0, -1.2, 0)
					for c in 6:
						k.boxp(hang + Vector3(0, -c * 0.35, 0), Vector3(0.12, 0.3, 0.06), Kit.IRON, Vector3(0, c * 0.9, 0))
			prev = top
			if rng.randf() < 0.35:
				var lp := Vector3(x - 6.4, 0, z + 9)
				k.boxp(lp + Vector3(0, 3.2, 0), Vector3(0.18, 6.4, 0.18), Kit.IRON)
				k.rod(lp + Vector3(0, 6.3, 0), lp + Vector3(1.5, 6.6, 0), 0.12, Kit.IRON)
				k.boxp(lp + Vector3(1.6, 6.5, 0), Vector3(0.6, 0.25, 0.4), Kit.IRON)
				if rng.randf() < 0.45:
					g.box(Kit.xf(lp + Vector3(1.6, 6.33, 0)), Vector3(0.4, 0.08, 0.3), Color(1.0, 0.8, 0.5))
			z -= 18.0 + rng.randf_range(-2, 2)
	# wrecked cars
	for car in cars:
		var t := Kit.xf(Vector3(car.pos.x, 0, car.pos.y), Vector3(0, car.rot, 0))
		var body := Color(0.18, 0.13, 0.1) if rng.randf() < 0.6 else Color(0.25, 0.3, 0.33)
		k.box(Transform3D(t.basis, t * Vector3(0, 0.75, 0)), Vector3(1.8, 0.8, 4.2), body)
		k.box(Transform3D(t.basis, t * Vector3(0, 1.4, -0.2)), Vector3(1.6, 0.6, 2.0), body * 0.8)
		for wx in [-0.85, 0.85]:
			for wz in [-1.3, 1.3]:
				k.cyl(Kit.xf(t * Vector3(wx, 0.35, wz), Vector3(0, car.rot, PI * 0.5)), 0.35, 0.35, 0.25, 6, Kit.IRON)
	# ammo caches
	for s in supply_spots:
		for i in 4:
			k.boxp(s + Vector3(rng.randf_range(-2, 2), 0.4 + i * 0.05, rng.randf_range(-2, 2)), Vector3(1.4, 0.8, 0.9), Color(0.3, 0.32, 0.2), Vector3(0, rng.randf(), 0))
		k.boxp(s + Vector3(0, 2.5, 0), Vector3(0.12, 5, 0.12), Kit.WOOD)
		g.box(Kit.xf(s + Vector3(0.6, 4.4, 0)), Vector3(1.0, 0.7, 0.05), Color(0.95, 0.75, 0.2))
	# snow drifts and craters
	for i in 220:
		var n: Vector2 = street_nodes[rng.randi() % street_nodes.size()]
		var p := n + Vector2(rng.randf_range(-16, 16), rng.randf_range(-16, 16))
		if rng.randf() < 0.5:
			k.boxp(Vector3(p.x, 0.05, p.y), Vector3(rng.randf_range(1, 4), 0.35, rng.randf_range(1, 3)), Kit.SNOW, Vector3(0, rng.randf(), 0))
		else:
			k.cyl(Kit.xf(Vector3(p.x, 0.02, p.y)), 1.8, 1.3, 0.06, 7, Color(0.12, 0.1, 0.09))


func _backdrop(k: Kit) -> void:
	# tall silhouettes beyond the playable limits
	for side in [-1, 1]:
		var z := 80.0
		while z > -720.0:
			var h := rng.randf_range(14, 40)
			var w := rng.randf_range(14, 26)
			var x = side * (X_LIMIT + 14 + rng.randf_range(0, 20))
			k.boxp(Vector3(x, h * 0.5, z), Vector3(w, h, 22), Color(0.3, 0.3, 0.31))
			z -= 24.0
	for x in range(-180, 200, 24):
		k.boxp(Vector3(x, 10, 95), Vector3(22, 20 + (x % 7), 20), Color(0.3, 0.3, 0.31))


func _station(k: Kit, g: Kit, root: Node3D) -> void:
	var c := Vector3(0, 0, -640)
	var wall := Color(0.45, 0.42, 0.38)
	k.boxp(c + Vector3(0, 9, 0), Vector3(90, 18, 30), wall)
	k.boxp(c + Vector3(0, 19, 0), Vector3(94, 2, 34), wall * 0.7)
	k.boxp(c + Vector3(0, 26, 0), Vector3(16, 14, 16), wall * 0.9)
	k.cyl(Kit.xf(c + Vector3(0, 36, 0), Vector3.ZERO), 9, 0.5, 8, 8, Color(0.25, 0.32, 0.28))
	g.cyl(Kit.xf(c + Vector3(0, 27, 8.1), Vector3(PI * 0.5, 0, 0)), 3.5, 3.5, 0.2, 12, Color(0.95, 0.88, 0.6))
	for x in [-30, -15, 15, 30]:
		k.boxp(c + Vector3(x, 6, 15.2), Vector3(8, 12, 0.6), Color(0.04, 0.04, 0.05))
	k.boxp(c + Vector3(0, 5, 15.2), Vector3(14, 10, 0.6), Color(0.02, 0.02, 0.02))
	for x in [-36, -22, -8, 8, 22, 36]:
		g.box(Kit.xf(c + Vector3(x, 14, 15.3)), Vector3(3, 1.2, 0.1), Color(1.0, 0.55, 0.2))
	# flares marking the goal
	for x in [-24, -8, 8, 24]:
		g.box(Kit.xf(Vector3(x, 0.6, GOAL_Z + 6)), Vector3(0.3, 1.2, 0.3), Color(1, 0.12, 0.05))
		var l := OmniLight3D.new()
		l.light_color = Color(1, 0.2, 0.08)
		l.omni_range = 14
		l.light_energy = 1.4
		l.layers = 1
		root.add_child(l)
		l.position = Vector3(x, 2, GOAL_Z + 6)
	var lbl := Label3D.new()
	lbl.text = "ESTAÇÃO NORTE"
	lbl.font_size = 220
	lbl.modulate = Color(0.95, 0.75, 0.4)
	lbl.outline_size = 0
	lbl.shaded = false
	root.add_child(lbl)
	lbl.position = c + Vector3(0, 21.5, 17.2)
	# train wagons on the platform
	for i in 4:
		k.boxp(c + Vector3(-30 + i * 17, 2.4, 22), Vector3(15, 3.6, 3.4), Color(0.25, 0.28, 0.22))
		k.boxp(c + Vector3(-30 + i * 17, 4.4, 22), Vector3(15.4, 0.4, 3.8), Kit.RUST_DARK)


func _ground(root: Node3D) -> void:
	var k := Kit.new(77)
	k.var_amt = 0.05
	var step := 8.0
	var x0 := -230.0
	var x1 := 230.0
	var z0 := 110.0
	var z1 := -760.0
	var x := x0
	while x < x1:
		var z := z0
		while z > z1:
			var inside_block := false
			var p := Vector2(x + step * 0.5, z - step * 0.5)
			for bl in blocks:
				if bl.rect.has_point(p):
					inside_block = true
					break
			var col := Kit.SNOW * rng.randf_range(0.92, 1.02)
			if not inside_block and absf(p.x) < X_LIMIT and p.y < 70 and p.y > GOAL_Z - 40:
				col = Color(0.47, 0.46, 0.46).lerp(Kit.SNOW, rng.randf_range(0.0, 0.45))
			var a := Vector3(x, 0, z)
			var b := Vector3(x + step, 0, z)
			var c := Vector3(x + step, 0, z - step)
			var d := Vector3(x, 0, z - step)
			k.face([a, b, c, d], Vector3.UP, col)
			z -= step
		x += step
	k.instance(root)
