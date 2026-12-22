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


## True inside a building block. Constant time, used by all sight tests.
static func block_at(x: float, z: float, grow := 0.0) -> bool:
	var i := roundi(x / CELL)
	var j := roundi(z / CELL)
	if i < IMIN or i > IMAX or j < JMIN or j > JMAX:
		return false
	var h := BLOCK * 0.5 + grow
	return absf(x - i * CELL) < h and absf(z - j * CELL) < h


## Clear straight line between two ground points (buildings only).
static func sees(a: Vector2, b: Vector2, grow := 0.0) -> bool:
	var l := a.distance_to(b)
	var n := int(l / 2.0)
	for s in range(1, n):
		var p := a.lerp(b, float(s) / n)
		if block_at(p.x, p.y, grow):
			return false
	return true


## Seeded shuffle: every phone must build the same streets.
func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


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
	_shuffle(segs)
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
	_shuffle(cand)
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


## Every crossing must stay reachable: missions may send the crew to any.
func _connected(closed: Dictionary) -> bool:
	var start := Vector2i(0, JMAX)
	var seen := {start: true}
	var q := [start]
	while q.size() > 0:
		var n: Vector2i = q.pop_back()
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
	return seen.size() == (IMAX - IMIN + 2) * (JMAX - JMIN + 2)


# ------------------------------------------------------------------ building
const FAR := 185.0  # everything past this is lost in the haze


func build(root: Node3D, only_near := 0.0) -> void:
	for bl in blocks:
		if only_near > 0.0 and bl.rect.get_center().distance_to(Vector2(START.x, START.z)) > only_near:
			continue
		var k := Kit.new(bl.j * 31 + bl.i * 7 + 5, Kit.T_CONCRETE, 0.3, 0.05)
		var g := Kit.new(bl.j * 17 + bl.i + 3)
		k.snow_tops = true
		k.grime_h = 3.5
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
		_place(root, k, g)
	_streets(root)
	var props := Kit.new(99, Kit.T_CONCRETE, 0.2, 0.08)
	props.snow_tops = true
	var glow := Kit.new(98)
	_backdrop(props)
	_station(props, glow, root)
	props.instance(root)
	glow.instance(root, true)
	_ground(root)


func _place(root: Node3D, k: Kit, g: Kit) -> void:
	for a in [k, g]:
		if not a.empty():
			var mi: MeshInstance3D = a.instance(root, a == g)
			mi.visibility_range_end = FAR


func _sub(t: Transform3D, p: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return t * Kit.xf(p, rot)


## One window: recessed dark glass, sill, and signs of life or damage.
func _window(k: Kit, g: Kit, t: Transform3D, w: float, h: float, wall: Color) -> void:
	# t: on the wall face, +Z outwards
	var roll := rng.randf()
	k.tex = Kit.T_PLAIN
	if roll < 0.022:
		g.box(_sub(t, Vector3(0, 0, 0.0)), Vector3(w, h, 0.05), Color(0.85, 0.50, 0.20))
	elif roll < 0.16:
		k.tex = Kit.T_WOOD
		for i in 3:
			k.box(_sub(t, Vector3(0, (i - 1) * h * 0.32, 0.05), Vector3(0, 0, rng.randf_range(-0.16, 0.16))), Vector3(w * 1.1, h * 0.24, 0.05), Kit.WOOD * rng.randf_range(0.55, 0.9))
	else:
		var c := Color(0.10, 0.12, 0.14) if roll < 0.6 else Color(0.025, 0.025, 0.03)
		k.face([t * Vector3(-w / 2, -h / 2, 0.02), t * Vector3(w / 2, -h / 2, 0.02), t * Vector3(w / 2, h / 2, 0.02), t * Vector3(-w / 2, h / 2, 0.02)], t.basis.z, c)
		if roll < 0.6:
			k.tex = Kit.T_WOOD
			k.box(_sub(t, Vector3(w * 0.12, 0, 0.04)), Vector3(0.07, h, 0.05), Color(0.42, 0.40, 0.36))
			k.box(_sub(t, Vector3(0, h * 0.22, 0.04)), Vector3(w, 0.06, 0.05), Color(0.42, 0.40, 0.36))
		elif roll > 0.88:
			# soot licking up the wall from a burnt-out flat
			k.tex = Kit.T_COAL
			k.face([t * Vector3(-w * 0.55, h * 0.5, 0.015), t * Vector3(w * 0.55, h * 0.5, 0.015), t * Vector3(w * 0.75, h * 1.0, 0.015), t * Vector3(w * 0.1, h * 1.45, 0.015), t * Vector3(-w * 0.6, h * 0.95, 0.015)], t.basis.z, wall * 0.30)
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, -h / 2 - 0.05, 0.09)), Vector3(w * 1.15, 0.10, 0.2), wall * 0.95)


func _panel(k: Kit, g: Kit, t: Transform3D, w: float, d: float, floors: int) -> void:
	var fh := 3.0
	var h := floors * fh + 0.6
	var wall: Color = [Color(0.50, 0.49, 0.47), Color(0.46, 0.45, 0.45), Color(0.54, 0.48, 0.42), Color(0.42, 0.45, 0.46)][rng.randi() % 4] * rng.randf_range(0.85, 1.05)
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, h * 0.5, 0)), Vector3(w, h, d), wall)
	k.box(_sub(t, Vector3(0, 0.4, 0)), Vector3(w + 0.3, 0.8, d + 0.3), wall * 0.6)
	k.box(_sub(t, Vector3(0, h + 0.2, 0)), Vector3(w + 0.5, 0.45, d + 0.5), wall * 0.7)
	var cols := int(w / 3.1)
	for side in [1, -1]:
		var st := t * Transform3D(Basis(Vector3.UP, 0.0 if side > 0 else PI), Vector3.ZERO) * Kit.xf(Vector3(0, 0, d * 0.5))
		k.tex = Kit.T_CONCRETE
		for f in floors:
			k.box(_sub(st, Vector3(0, 0.62 + f * fh, 0.03)), Vector3(w, 0.10, 0.08), wall * 0.72)
		for c in cols + 1:
			k.box(_sub(st, Vector3(-w * 0.5 + c * w / cols, h * 0.5, 0.03)), Vector3(0.10, h, 0.07), wall * 0.72)
		# a shell hole eats part of the facade
		var hc := Vector2(rng.randf_range(-w * 0.35, w * 0.35), rng.randf_range(3.5, h - 2.0))
		var hr := rng.randf_range(1.6, 3.2) if rng.randf() < 0.4 else 0.0
		if hr > 0.0:
			_shell_hole(k, st, hc, hr, wall)
		var stack := rng.randi() % cols
		for f in floors:
			for c in cols:
				var x := -w * 0.5 + (c + 0.5) * w / cols
				var y := 2.0 + f * fh
				if hr > 0.0 and Vector2(x, y).distance_to(hc) < hr + 0.5:
					continue
				if f == 0 and side > 0 and c == cols / 2:
					k.tex = Kit.T_RUST
					k.box(_sub(st, Vector3(x, 1.15, 0.05)), Vector3(1.5, 2.3, 0.1), Kit.RUST_DARK * 0.6)
					k.tex = Kit.T_CONCRETE
					k.box(_sub(st, Vector3(x, 2.6, 0.9)), Vector3(2.8, 0.2, 1.8), wall * 0.7)
					k.boxp(st * Vector3(x, 0.1, 0.9), Vector3(2.4, 0.3, 2.4), wall * 0.6)
					continue
				_window(k, g, _sub(st, Vector3(x, y, 0.02)), 1.3, 1.45, wall)
				if f > 0 and (c == stack or c == (stack + 3) % cols) and rng.randf() < 0.85:
					_balcony(k, _sub(st, Vector3(x, y - 1.0, 0)), wall)
		# downpipe with icicles at the gutter
		k.tex = Kit.T_IRON
		k.pipe([st * Vector3(w * 0.5 - 0.4, h, 0.14), st * Vector3(w * 0.5 - 0.4, 0.5, 0.14)], 0.07, Kit.RUST_DARK, 5)
		k.tex = Kit.T_SNOW
		for i in 9:
			var ix := rng.randf_range(-w * 0.5, w * 0.5)
			k.pipe([st * Vector3(ix, h, 0.22), st * Vector3(ix, h - rng.randf_range(0.4, 1.3), 0.22)], 0.06, Kit.SNOW * 0.9, 4, 0.005)
	# roof clutter
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(rng.randf_range(-w * 0.3, w * 0.3), h + 1.3, 0)), Vector3(2.6, 2.0, 2.6), wall * 0.75)
	for i in 3:
		k.tex = Kit.T_BRICK
		k.box(_sub(t, Vector3(rng.randf_range(-w * 0.42, w * 0.42), h + 0.9, rng.randf_range(-2.5, 2.5))), Vector3(0.7, 1.5, 0.7), Color(0.46, 0.34, 0.29))
	k.tex = Kit.T_IRON
	for i in 2:
		var ax := rng.randf_range(-w * 0.4, w * 0.4)
		var top := t * Vector3(ax + rng.randf_range(-0.5, 0.5), h + rng.randf_range(3.0, 5.0), 0)
		k.pipe([t * Vector3(ax, h, 0), top], 0.05, Kit.IRON, 4)
		for a in 3:
			k.box(Transform3D(t.basis, top - Vector3(0, a * 0.45, 0)), Vector3(1.8 - a * 0.3, 0.05, 0.05), Kit.IRON)


func _shell_hole(k: Kit, st: Transform3D, c: Vector2, r: float, wall: Color) -> void:
	var pts := PackedVector2Array()
	for i in 11:
		var a := TAU * i / 11
		pts.append(c + Vector2(cos(a), sin(a) * 0.8) * r * rng.randf_range(0.72, 1.1))
	k.tex = Kit.T_COAL
	k.extrude(_sub(st, Vector3(0, 0, 0.02)), pts, 0.14, Color(0.045, 0.043, 0.045))
	k.tex = Kit.T_CONCRETE
	for i in 11:
		var p := pts[i]
		k.box(_sub(st, Vector3(p.x, p.y, 0.05), Vector3(rng.randf(), rng.randf(), rng.randf() * 3)), Vector3(0.7, 0.5, 0.35) * rng.randf_range(0.6, 1.2), wall * rng.randf_range(0.6, 0.9))
	# floor slab edge and bent rebar inside
	k.box(_sub(st, Vector3(c.x, c.y - r * 0.15, 0.08)), Vector3(r * 1.5, 0.22, 0.12), wall * 0.55)
	k.tex = Kit.T_RUST
	for i in 7:
		var p: Vector2 = pts[rng.randi() % 11]
		var q := p.lerp(c, 0.45)
		k.pipe([st * Vector3(p.x, p.y, 0.1), st * Vector3(q.x, q.y, 0.35), st * Vector3(q.x + rng.randf_range(-0.4, 0.4), q.y - 0.5, 0.7)], 0.025, Kit.RUST_DARK, 3)


func _balcony(k: Kit, t: Transform3D, wall: Color) -> void:
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, 0, 0.6)), Vector3(2.3, 0.14, 1.2), wall * 0.8)
	if rng.randf() < 0.5:
		k.tex = Kit.T_RUST
		k.box(_sub(t, Vector3(0, 0.5, 1.15), Vector3(rng.randf_range(-0.05, 0.12), 0, 0)), Vector3(2.3, 0.85, 0.05), Kit.RUST * 0.9)
	else:
		k.tex = Kit.T_IRON
		for i in 6:
			k.box(_sub(t, Vector3(-1.05 + i * 0.42, 0.5, 1.15)), Vector3(0.04, 0.9, 0.04), Kit.IRON)
		k.box(_sub(t, Vector3(0, 0.95, 1.15)), Vector3(2.3, 0.06, 0.06), Kit.IRON)


func _panel_block(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var floors := rng.randi_range(4, 7)
	if rng.randf() < 0.5:
		_panel(k, g, Kit.xf(Vector3(c.x, 0, c.y - 6.5)), 22, 10, floors)
		_panel(k, g, Kit.xf(Vector3(c.x, 0, c.y + 6.5), Vector3(0, PI, 0)), 22, 10, rng.randi_range(4, 7))
	else:
		_panel(k, g, Kit.xf(Vector3(c.x - 6.5, 0, c.y), Vector3(0, PI * 0.5, 0)), 22, 10, floors)
		_panel(k, g, Kit.xf(Vector3(c.x + 6.5, 0, c.y), Vector3(0, -PI * 0.5, 0)), 22, 10, rng.randi_range(3, 6))
	_rubble(k, c, 11.5, 12)


func _ruin_block(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var t := Kit.xf(Vector3(c.x, 0, c.y), Vector3(0, 0.0 if rng.randf() < 0.5 else PI * 0.5, 0))
	var w := 22.0
	var d := 14.0
	var cols := 7
	var cw := w / cols
	var burnt := rng.randf() < 0.5
	var brick := rng.randf() < 0.5
	var wt := Kit.T_BRICK if brick else Kit.T_CONCRETE
	var wall := Color(0.50, 0.38, 0.33) if brick else Color(0.48, 0.47, 0.45)
	if burnt:
		wall *= 0.55
	var hts := []
	var cur := rng.randi_range(2, 5)
	for i in cols:
		cur = clampi(cur + rng.randi_range(-2, 2), 0, 6)
		hts.append(cur)
	for ci in cols:
		var x := -w * 0.5 + cw * (ci + 0.5)
		for side in [-1, 1]:
			var floors: int = hts[ci] if side < 0 else maxi(hts[cols - 1 - ci] - 1, 0)
			var z: float = side * (d * 0.5 - 0.3)
			for f in floors + 1:
				var y := f * 3.0
				var last := f == floors
				# piers and spandrels leave real, see-through window openings
				k.tex = wt
				var ph := 3.0 if not last else rng.randf_range(0.4, 2.6)
				for s in [-1, 1]:
					var hh := ph if not last else ph * rng.randf_range(0.4, 1.0)
					k.box(_sub(t, Vector3(x + s * cw * 0.36, y + hh * 0.5, z)), Vector3(cw * 0.285, hh, 0.6), wall)
				k.box(_sub(t, Vector3(x, y + 0.5, z)), Vector3(cw * 0.46, 1.0, 0.5), wall * 0.9)
				if not last:
					k.box(_sub(t, Vector3(x, y + 2.78, z)), Vector3(cw * 0.46, 0.44, 0.5), wall * 0.9)
					if side < 0 and rng.randf() < 0.55:
						k.tex = Kit.T_CONCRETE
						k.box(_sub(t, Vector3(x, y + 3.0, -d * 0.18), Vector3(rng.randf_range(-0.06, 0.16), 0, 0)), Vector3(cw, 0.24, d * rng.randf_range(0.35, 0.6)), Kit.CONCRETE * 0.7)
				else:
					k.tex = Kit.T_RUST
					for b in 3:
						var p := t * Vector3(x + rng.randf_range(-1.3, 1.3), y + ph * 0.4, z)
						k.pipe([p, p + Vector3(rng.randf_range(-0.2, 0.2), ph * 0.6 + 0.5, 0), p + Vector3(rng.randf_range(-0.8, 0.8), ph * 0.6 + rng.randf_range(0.8, 1.6), rng.randf_range(-0.5, 0.5))], 0.03, Kit.RUST_DARK, 3)
	# leaning beams and a rubble slope
	for i in 5:
		k.tex = Kit.T_WOOD if i % 2 else Kit.T_RUST
		var a := t * Vector3(rng.randf_range(-9, 9), 0.2, rng.randf_range(-3, 7))
		k.rod(a, a + Vector3(rng.randf_range(-4, 4), rng.randf_range(2, 6), rng.randf_range(-3, 3)), 0.24, Kit.RUST_DARK if i % 2 == 0 else Kit.WOOD * 0.5)
	_rubble(k, c, 11.5, 46)
	if burnt and rng.randf() < 0.6:
		var p := Vector3(c.x + rng.randf_range(-5, 5), 0.5, c.y + rng.randf_range(-3, 3))
		for i in 8:
			g.ball(Kit.xf(p + Vector3(rng.randf_range(-0.8, 0.8), rng.randf() * 0.3, rng.randf_range(-0.8, 0.8))), Vector3(0.3, 0.2, 0.3), Color(1.0, rng.randf_range(0.2, 0.5), 0.06), 5, 3)


func _rock(k: Kit, p: Vector3, s: float, col: Color) -> void:
	var sh := Vector3(s * rng.randf_range(0.4, 0.7), s * rng.randf_range(0.2, 0.42), s * rng.randf_range(0.35, 0.6))
	if rng.randf() < 0.5:
		k.box(Kit.xf(p, Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * 3, rng.randf_range(-0.6, 0.6))), sh * 1.6, col)
	else:
		k.ball(Kit.xf(p, Vector3(rng.randf() * 3, rng.randf() * 3, 0)), sh, col, 5, 3)


func _rubble(k: Kit, c: Vector2, rad: float, n: int) -> void:
	for i in n:
		var p := c + Vector2(rng.randf_range(-rad, rad), rng.randf_range(-rad, rad))
		var s := rng.randf_range(0.5, 2.0)
		k.tex = Kit.T_BRICK if rng.randf() < 0.25 else Kit.T_CONCRETE
		_rock(k, Vector3(p.x, s * 0.14, p.y), s, Kit.CONCRETE * rng.randf_range(0.6, 0.95))


func _house(k: Kit, g: Kit, pos: Vector3, rot: float) -> void:
	var t := Kit.xf(pos, Vector3(0, rot, 0))
	var wall: Color = [Color(0.40, 0.30, 0.21), Color(0.34, 0.40, 0.38), Color(0.44, 0.40, 0.33)][rng.randi() % 3] * rng.randf_range(0.7, 1.05)
	k.tex = Kit.T_WOOD
	for i in 7:
		k.box(_sub(t, Vector3(0, 0.35 + i * 0.41, 0)), Vector3(6.0 + (i % 2) * 0.12, 0.40, 5.0 + (i % 2) * 0.12), wall)
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, 0.1, 0)), Vector3(6.4, 0.4, 5.4), Kit.CONCRETE * 0.6)
	k.tex = Kit.T_WOOD
	k.extrude(_sub(t, Vector3(0, 2.98, 0)), PackedVector2Array([Vector2(-3.0, 0), Vector2(3.0, 0), Vector2(0, 2.2)]), 5.0, wall * 0.8)
	var sag := rng.randf_range(0.0, 0.14)
	for s in [-1, 1]:
		k.tex = Kit.T_RUST
		k.box(_sub(t, Vector3(s * 1.75, 4.0 - sag, 0), Vector3(0, 0, -s * (0.63 + sag))), Vector3(4.3, 0.10, 6.0), Kit.RUST_DARK * 0.8)
	_window(k, g, _sub(t, Vector3(-1.6, 1.8, 2.60)), 1.1, 1.1, wall)
	_window(k, g, _sub(t, Vector3(0.2, 3.9, 2.55)), 0.7, 0.7, wall)
	_window(k, g, _sub(t, Vector3(3.10, 1.8, 0.5), Vector3(0, PI * 0.5, 0)), 1.1, 1.1, wall)
	k.tex = Kit.T_WOOD
	k.box(_sub(t, Vector3(1.3, 1.25, 2.60)), Vector3(1.0, 2.1, 0.08), wall * 0.5)
	k.box(_sub(t, Vector3(1.3, 2.55, 3.1), Vector3(0.3, 0, 0)), Vector3(1.9, 0.08, 1.3), wall * 0.6)
	k.tex = Kit.T_BRICK
	k.box(_sub(t, Vector3(1.5, 4.6, -1.2)), Vector3(0.7, 2.4, 0.7), Color(0.48, 0.35, 0.30))


func _houses(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	for dx in [-6.0, 6.0]:
		for dz in [-6.0, 6.0]:
			if rng.randf() < 0.85:
				_house(k, g, Vector3(c.x + dx, 0, c.y + dz), (PI if dz < 0 else 0.0) + rng.randf_range(-0.1, 0.1))
	_fence(k, r)
	_dead_tree(k, Vector3(c.x, 0, c.y))


func _fence(k: Kit, r: Rect2) -> void:
	k.tex = Kit.T_WOOD
	var p := r.position
	var s := r.size
	var corners := [p, p + Vector2(s.x, 0), p + s, p + Vector2(0, s.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var yaw := 0.0 if i % 2 == 0 else PI * 0.5
		var n := int(a.distance_to(b) / 0.5)
		var gap := rng.randi() % n
		for j in n:
			if absi(j - gap) < 4 or rng.randf() < 0.12:
				continue
			var q := a.lerp(b, (j + 0.5) / n)
			k.boxp(Vector3(q.x, 0.8, q.y), Vector3(0.36, rng.randf_range(1.3, 1.8), 0.05), Kit.WOOD * rng.randf_range(0.5, 0.75), Vector3(rng.randf_range(-0.08, 0.08), yaw, rng.randf_range(-0.09, 0.09)))


func _dead_tree(k: Kit, pos: Vector3) -> void:
	k.tex = Kit.T_WOOD
	var h := rng.randf_range(5, 9)
	var col := Color(0.20, 0.17, 0.15)
	var top := pos + Vector3(rng.randf_range(-1, 1), h, rng.randf_range(-1, 1))
	var mid := pos.lerp(top, 0.5) + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
	k.pipe([pos, mid, top], 0.26, col, 6, 0.05)
	for b in 7:
		var f := rng.randf_range(0.35, 0.95)
		var p := pos.lerp(mid, f * 2) if f < 0.5 else mid.lerp(top, f * 2 - 1)
		var a := rng.randf() * TAU
		var l := rng.randf_range(1.2, 2.8) * (1.2 - f * 0.6)
		var e := p + Vector3(cos(a) * l, l * 0.5, sin(a) * l)
		k.pipe([p, p.lerp(e, 0.5) + Vector3(0, -0.15, 0), e], 0.09, col, 4, 0.02)
		for tw in 2:
			var a2 := a + rng.randf_range(-1, 1)
			k.pipe([p.lerp(e, 0.55 + tw * 0.2), e + Vector3(cos(a2), rng.randf_range(0.2, 0.9), sin(a2)) * 0.9], 0.03, col, 3, 0.008)


func _yard(k: Kit, _g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	_fence(k, r)
	for i in 6:
		_dead_tree(k, Vector3(c.x + rng.randf_range(-9, 9), 0, c.y + rng.randf_range(-9, 9)))
	k.tex = Kit.T_WOOD
	for i in 12:
		var p := Vector3(c.x + rng.randf_range(-8, 8), 0, c.y + rng.randf_range(-8, 8))
		var tilt := Vector3(rng.randf_range(-0.2, 0.2), rng.randf(), rng.randf_range(-0.2, 0.2))
		k.boxp(p + Vector3(0, 0.8, 0), Vector3(0.16, 1.7, 0.12), Kit.WOOD * 0.6, tilt)
		k.boxp(p + Vector3(0, 1.2, 0), Vector3(0.85, 0.14, 0.1), Kit.WOOD * 0.6, tilt)
	k.tex = Kit.T_SNOW
	for i in 9:
		k.ball(Kit.xf(Vector3(c.x + rng.randf_range(-9, 9), 0.0, c.y + rng.randf_range(-9, 9)), Vector3(0, rng.randf() * 3, 0)), Vector3(rng.randf_range(1, 2.6), 0.5, rng.randf_range(0.9, 1.8)), Kit.SNOW, 9, 5)


func _tower(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var base := Vector3(c.x, 0, c.y)
	k.tex = Kit.T_IRON
	var foot := func(a: int, y: float) -> Vector3:
		var ang := a * PI * 0.5 + PI * 0.25
		var rr := lerpf(4.2, 2.4, y / 18.0)
		return base + Vector3(cos(ang) * rr, y, sin(ang) * rr)
	for a in 4:
		k.rod(foot.call(a, 0.0), foot.call(a, 18.0), 0.36, Kit.IRON)
		for i in 4:
			var y0 := i * 4.5
			k.rod(foot.call(a, y0), foot.call(a + 1, y0 + 4.5), 0.12, Kit.RUST_DARK)
			k.rod(foot.call(a + 1, y0), foot.call(a, y0 + 4.5), 0.12, Kit.RUST_DARK)
			k.rod(foot.call(a, y0 + 4.5), foot.call(a + 1, y0 + 4.5), 0.18, Kit.IRON)
	k.tex = Kit.T_RUST
	k.lathe(Kit.xf(base), [Vector2(0.6, 16.5), Vector2(3.4, 17.8), Vector2(4.1, 18.4), Vector2(4.1, 20.2), Vector2(4.25, 20.25), Vector2(4.25, 20.5), Vector2(4.1, 20.55), Vector2(4.1, 23.5), Vector2(4.5, 23.6), Vector2(2.2, 25.2), Vector2(0.2, 25.8)], 14, Kit.RUST)
	k.pipe([base + Vector3(0, 17, 0), base], 0.35, Kit.RUST_DARK, 8)
	g.ball(Kit.xf(base + Vector3(0, 26.1, 0)), Vector3.ONE * 0.22, Color(1, 0.1, 0.05), 6, 4)
	_yard(k, g, r)


func _hedgehog(k: Kit, p: Vector3) -> void:
	k.tex = Kit.T_RUST
	var rot := rng.randf() * TAU
	for a in 3:
		var dir := Basis.from_euler(Vector3(0, rot + a * TAU / 3.0, 0.8)) * Vector3.UP
		k.rod(p - dir * 1.3 + Vector3(0, 0.9, 0), p + dir * 1.3 + Vector3(0, 0.9, 0), 0.2, Kit.RUST_DARK)


func _car(k: Kit, t: Transform3D) -> void:
	var c: Color = [Color(0.40, 0.33, 0.28), Color(0.30, 0.36, 0.38), Color(0.42, 0.24, 0.20)][rng.randi() % 3]
	k.tex = Kit.T_RUST if rng.randf() < 0.6 else Kit.T_PAINT
	var side := _sub(t, Vector3.ZERO, Vector3(0, PI * 0.5, 0))
	k.extrude(side, PackedVector2Array([Vector2(-2.1, 0.35), Vector2(2.1, 0.35), Vector2(2.15, 0.8), Vector2(1.9, 0.98), Vector2(-2.0, 0.92), Vector2(-2.15, 0.7)]), 1.7, c)
	k.extrude(side, PackedVector2Array([Vector2(-0.75, 0.94), Vector2(1.45, 0.96), Vector2(1.05, 1.5), Vector2(-0.25, 1.48)]), 1.45, c * 0.9)
	k.tex = Kit.T_PLAIN
	k.extrude(side, PackedVector2Array([Vector2(-0.52, 1.0), Vector2(1.2, 1.0), Vector2(0.95, 1.4), Vector2(-0.18, 1.4)]), 1.47, Color(0.03, 0.03, 0.035))
	k.box(_sub(t, Vector3(0, 1.22, 0.50), Vector3(0.75, 0, 0)), Vector3(1.25, 0.5, 0.03), Color(0.05, 0.055, 0.06))
	k.tex = Kit.T_IRON
	for x in [-0.82, 0.82]:
		for z in [-1.3, 1.35]:
			k.lathe(_sub(t, Vector3(x, 0.32, z), Vector3(0, 0, PI * 0.5)), [Vector2(0.33, -0.1), Vector2(0.33, 0.1)], 9, Kit.BLACK * 2)
	k.tex = Kit.T_SNOW
	k.ball(_sub(t, Vector3(0, 1.49, -0.4)), Vector3(0.7, 0.12, 0.65), Kit.SNOW, 8, 5)
	k.ball(_sub(t, Vector3(0.1, 0.93, 1.5)), Vector3(0.75, 0.10, 0.5), Kit.SNOW, 8, 5)


func _streets(root: Node3D) -> void:
	# chunked by row so distant ones can be dropped
	var ks := {}
	var gs := {}
	var at := func(z: float) -> Kit:
		var c := int(floor(z / 60.0))
		if not ks.has(c):
			ks[c] = Kit.new(c + 900, Kit.T_CONCRETE, 0.4, 0.04)
			ks[c].snow_tops = true
			gs[c] = Kit.new(c + 800)
		return ks[c]
	for seg in blocked:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var mid := (a + b) * 0.5
		var k: Kit = at.call(mid.y)
		var across := Vector2(1, 0) if absf(a.x - b.x) < 1.0 else Vector2(0, 1)
		for i in 30:
			var q := mid + across * rng.randf_range(-6.8, 6.8) + across.orthogonal() * rng.randf_range(-2.0, 2.0)
			k.tex = [Kit.T_CONCRETE, Kit.T_BRICK, Kit.T_RUST][rng.randi() % 3]
			_rock(k, Vector3(q.x, rng.randf_range(0.1, 1.1), q.y), rng.randf_range(1.0, 2.6), Kit.CONCRETE * rng.randf_range(0.5, 0.9))
		for i in 3:
			var q := mid + across * (i - 1) * 4.5 + across.orthogonal() * 2.0
			_hedgehog(k, Vector3(q.x, 0, q.y))
		k.tex = Kit.T_CLOTH
		for row in 3:
			for i in 9 - row:
				var q := mid + across * (i - 4 + row * 0.5) * 1.25 + across.orthogonal() * 3.0
				k.ball(Kit.xf(Vector3(q.x, 0.22 + row * 0.36, q.y), Vector3(0, (0.0 if across.x > 0 else PI * 0.5) + rng.randf_range(-0.15, 0.15), 0)), Vector3(0.68, 0.24, 0.36), Color(0.44, 0.40, 0.32) * rng.randf_range(0.8, 1.05), 8, 5)
		k.tex = Kit.T_IRON
		var w1 := mid - across * 7.0 + across.orthogonal() * 3.4
		var turns := []
		for i in 97:
			var f := i / 96.0
			var q := w1 + across * 14.0 * f
			var o := across.orthogonal() * cos(f * TAU * 16) * 0.35
			turns.append(Vector3(q.x + o.x, 1.5 + sin(f * TAU * 16) * 0.35, q.y + o.y))
		k.pipe(turns, 0.018, Kit.STEEL * 0.8, 3)
	# poles, lamps and wires along the north-south streets
	for ix in range(IMIN - 1, IMAX + 1):
		var x := (ix + 0.5) * CELL
		var prev := Vector3.ZERO
		var z := 60.0
		while z > -580.0:
			var k: Kit = at.call(z)
			var g: Kit = gs[int(floor(z / 60.0))]
			var p := Vector3(x + 6.4, 0, z)
			var top := p + Vector3(rng.randf_range(-0.6, 0.6), 8.6, rng.randf_range(-0.6, 0.6))
			k.tex = Kit.T_WOOD
			k.pipe([p, top], 0.17, Color(0.30, 0.25, 0.21), 6, 0.11)
			k.boxp(top - Vector3(0, 0.4, 0), Vector3(2.4, 0.16, 0.16), Color(0.30, 0.25, 0.21), Vector3(0, 0, rng.randf_range(-0.1, 0.1)))
			k.tex = Kit.T_IRON
			if prev != Vector3.ZERO:
				for s in [-1.0, -0.4, 0.5, 1.0]:
					if rng.randf() < 0.8:
						k.cable(prev + Vector3(s, -0.25, 0), top + Vector3(s, -0.25, 0), rng.randf_range(0.8, 2.2), 0.035, Kit.BLACK * 2)
					else:
						k.pipe([prev + Vector3(s, -0.25, 0), prev + Vector3(s * 1.3, -4, -0.8), prev + Vector3(s * 1.6, -7.8, -2.5)], 0.02, Kit.BLACK * 2, 3)
			prev = top
			if rng.randf() < 0.4:
				var lp := Vector3(x - 6.4, 0, z + 9)
				k.tex = Kit.T_IRON
				k.lathe(Kit.xf(lp), [Vector2(0.2, 0), Vector2(0.16, 0.8), Vector2(0.09, 0.9), Vector2(0.07, 6.2)], 7, Kit.IRON)
				k.bent_pipe([lp + Vector3(0, 6.1, 0), lp + Vector3(0.1, 6.9, 0), lp + Vector3(1.6, 6.9, 0)], 0.05, Kit.IRON, 0.3, 5)
				k.lathe(Kit.xf(lp + Vector3(1.6, 6.6, 0)), [Vector2(0.34, 0), Vector2(0.26, 0.12), Vector2(0.08, 0.3)], 9, Kit.IRON)
				if rng.randf() < 0.5:
					g.ball(Kit.xf(lp + Vector3(1.6, 6.56, 0)), Vector3(0.16, 0.12, 0.16), Color(1.0, 0.72, 0.38), 7, 4)
					var h := Kit.halo(root, lp + Vector3(1.6, 6.4, 0), 5.0, Color(1.0, 0.62, 0.28, 0.40))
					h.visibility_range_end = FAR
			z -= 18.0 + rng.randf_range(-2, 2)
	for car in cars:
		_car(at.call(car.pos.y), Kit.xf(Vector3(car.pos.x, 0, car.pos.y), Vector3(0, car.rot, rng.randf_range(-0.05, 0.05))))
	for s in supply_spots:
		var k: Kit = at.call(s.z)
		var g: Kit = gs[int(floor(s.z / 60.0))]
		for i in 5:
			var t := Kit.xf(s + Vector3(rng.randf_range(-2, 2), 0.35 + (i / 4) * 0.7, rng.randf_range(-2, 2)), Vector3(0, rng.randf() * 3, 0))
			k.tex = Kit.T_PAINT
			k.box(t, Vector3(1.4, 0.7, 0.8), Color(0.38, 0.40, 0.28))
			k.tex = Kit.T_IRON
			for x in [-0.45, 0.45]:
				k.box(t * Kit.xf(Vector3(x, 0, 0)), Vector3(0.08, 0.74, 0.84), Kit.IRON)
		k.tex = Kit.T_WOOD
		k.pipe([s, s + Vector3(0, 5.2, 0)], 0.07, Kit.WOOD * 0.7, 5)
		g.box(Kit.xf(s + Vector3(0, 5.3, 0)), Vector3(0.12, 0.4, 0.12), Color(1.0, 0.75, 0.2))
		Kit.halo(root, s + Vector3(0, 5.3, 0), 6.0, Color(1.0, 0.65, 0.15, 0.6))
	# drifts, rutted slush and craters
	for i in 420:
		var n: Vector2 = street_nodes[rng.randi() % street_nodes.size()]
		var p := n + Vector2(rng.randf_range(-17, 17), rng.randf_range(-17, 17))
		var k: Kit = at.call(p.y)
		k.snow_tops = false
		if rng.randf() < 0.6:
			k.tex = Kit.T_SNOW
			k.ball(Kit.xf(Vector3(p.x, -0.03, p.y), Vector3(0, rng.randf() * 3, 0)), Vector3(rng.randf_range(0.8, 3), rng.randf_range(0.12, 0.4), rng.randf_range(0.7, 1.7)), Kit.SNOW * rng.randf_range(0.7, 0.95), 9, 5)
		elif rng.randf() < 0.5:
			var cr := rng.randf_range(1.2, 2.4)
			k.tex = Kit.T_ROAD
			k.lathe(Kit.xf(Vector3(p.x, 0, p.y)), [Vector2(cr * 1.35, 0.0), Vector2(cr, 0.24), Vector2(cr * 0.7, 0.05), Vector2(0.1, 0.02)], 11, Color(0.24, 0.23, 0.23), false)
		else:
			k.tex = Kit.T_CONCRETE
			for j in 5:
				_rock(k, Vector3(p.x + rng.randf_range(-1.5, 1.5), 0.08, p.y + rng.randf_range(-1.5, 1.5)), rng.randf_range(0.2, 0.7), Kit.CONCRETE * 0.7)
		k.snow_tops = true
	for c in ks:
		_place(root, ks[c], gs[c])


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
	var step := 6.0
	var z := 108.0
	while z > -756.0:
		var k := Kit.new(int(z) + 7000, Kit.T_ROAD, 0.16, 0.0)
		k.var_amt = 0.05
		k.uv_lock = true
		for zi in 12:
			var x := -228.0
			while x < 228.0:
				var c := Vector2(x + step * 0.5, z - step * 0.5)
				var street := false
				if absf(c.x) < X_LIMIT and c.y < 70 and c.y > GOAL_Z - 40:
					var fx := absf(fposmod(c.x + CELL * 0.5, CELL) - CELL * 0.5)
					var fz := absf(fposmod(c.y + CELL * 0.5, CELL) - CELL * 0.5)
					street = fx > BLOCK * 0.5 or fz > BLOCK * 0.5
				k.tex = Kit.T_ROAD if street else Kit.T_SNOW
				k.face([Vector3(x, 0, z), Vector3(x + step, 0, z), Vector3(x + step, 0, z - step), Vector3(x, 0, z - step)], Vector3.UP, Color(0.40, 0.41, 0.43) if street else Kit.SNOW * 0.9)
				x += step
			z -= step
		var mi := k.instance(root)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
