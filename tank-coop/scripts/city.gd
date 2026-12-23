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


# Open country: each mission is a profile of heights along the way north, plus
# the few places that are built up. [i0, i1, j0, j1, share of cells built].
const MAPS := [
	{"high": [[66, 31], [48, 29], [-95, 2], [-240, 0], [-325, 10], [-400, 3], [-560, 4]], "towns": [[-3, -1, -6, -5, 0.8], [-3, 1, -13, -12, 0.6]], "church": [-2, -12]},
	{"high": [[66, 21], [20, 24], [-26, 25], [-135, 4], [-260, 1], [-380, 14], [-470, 3], [-560, 4]], "towns": [[-3, -2, -9, -7, 0.55], [2, 3, -12, -10, 0.5]]},
	{"high": [[66, 25], [48, 23.5], [-80, 3], [-215, 13], [-300, 2], [-420, 11], [-520, 4]], "towns": [[-3, -1, -9, -7, 0.55], [2, 3, -13, -12, 0.7]], "tower": [-2, -6]},
	{"high": [[66, 17], [48, 16], [-70, 1], [-230, 6], [-330, 1], [-560, 3]], "towns": [[-2, 1, -12, -10, 0.7], [2, 3, -8, -6, 0.6]]},
	{"high": [[62, 3], [0, 3], [-110, 14], [-255, 36], [-300, 35], [-450, 4], [-560, 4]], "towns": [[0, 3, -8, -7, 0.55], [-3, -1, -14, -12, 0.45]], "church": [1, -8]},
	{"high": [[66, 27], [48, 25.5], [-90, 2], [-260, 1], [-345, 14], [-440, 3], [-560, 3]], "towns": [[-3, -1, -9, -8, 0.7], [1, 3, -6, -4, 0.35]], "tower": [2, -11]},
	{"high": [[66, 23], [48, 22], [-80, 2], [-200, 16], [-320, 3], [-480, 22], [-560, 20]], "towns": [[-3, -2, -9, -7, 0.6], [0, 2, -5, -4, 0.45]], "tower": [2, -13]},
	{"high": [[66, 29], [48, 27.5], [-95, 0], [-260, 0], [-370, 18], [-470, 4], [-560, 4]], "towns": [[-3, -1, -8, -7, 0.5], [1, 3, -13, -12, 0.55]]},
	{"high": [[66, 31], [48, 29], [-100, 2], [-300, 6], [-390, 12], [-500, 3], [-560, 3]], "towns": [[-3, -1, -6, -4, 0.45], [-3, 3, -14, -12, 0.45]], "church": [2, -9]},
]
const HS := 6.0  # height grid; block edges fall on its lines
const HX := 48  # columns either side of x = 0
const HZ0 := 150.0
const HROWS := 156
const HW := HX * 2 + 1
const TOPS := {"panel": 14.0, "ruin": 7.0, "houses": 5.0, "church": 9.0, "yard": 0.9, "tower": 0.9}

static var _h := PackedFloat32Array()  # empty: the old flat city
static var _top := {}  # Vector2i(i, j) -> height of what stands there

var layout := {}
var props := []  # {kind, pos: Vector2, rot, s}


func _init(seed_: int, map := -1) -> void:
	rng.seed = seed_
	_h = PackedFloat32Array()
	_top = {}
	if map >= 0:
		layout = MAPS[map % MAPS.size()]
	_plan()
	if map >= 0:
		_raise(seed_)
		_scatter()
		for a in [turret_spots, supply_spots]:
			for i in a.size():
				a[i] = at(a[i].x, a[i].z)


## Height of the ground, exactly as the mesh is drawn.
static func ground(x: float, z: float) -> float:
	if _h.is_empty():
		return 0.0
	var u := clampf(x / HS + HX, 0.0, HW - 1.001)
	var v := clampf((HZ0 - z) / HS, 0.0, HROWS - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * HW + i
	if u + v < 1.0:
		return _h[k] + (_h[k + 1] - _h[k]) * u + (_h[k + HW] - _h[k]) * v
	return _h[k + HW + 1] + (_h[k + HW] - _h[k + HW + 1]) * (1.0 - u) + (_h[k + 1] - _h[k + HW + 1]) * (1.0 - v)


## A point standing on the ground, y metres up.
static func at(x: float, z: float, y := 0.0) -> Vector3:
	return Vector3(x, ground(x, z) + y, z)


## Inside the earth or a building: stops shells, bullets and rays.
static func solid(p: Vector3) -> bool:
	var g := ground(p.x, p.z)
	if p.y <= g:
		return true
	return p.y < g + 14.0 and p.y < g + top_at(p.x, p.z)


static func top_at(x: float, z: float) -> float:
	var i := roundi(x / CELL)
	var j := roundi(z / CELL)
	if absf(x - i * CELL) >= BLOCK * 0.5 or absf(z - j * CELL) >= BLOCK * 0.5:
		return 0.0
	return _top.get(Vector2i(i, j), 0.0)


static func built(i: int, j: int) -> bool:
	return _top.has(Vector2i(i, j))


func _high(z: float) -> float:
	var l: Array = layout.high
	if z >= l[0][0]:
		return l[0][1]
	for i in range(1, l.size()):
		if z >= l[i][0]:
			return lerpf(l[i][1], l[i - 1][1], smoothstep(0.0, 1.0, (z - l[i][0]) / float(l[i - 1][0] - l[i][0])))
	return l[-1][1]


func _raise(seed_: int) -> void:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.011
	n.fractal_octaves = 2
	var raw := func(x: float, z: float) -> float:
		var y := _high(z + 14.0 * n.get_noise_1d(x * 1.4))
		var side := absf(x) - 14.0 * n.get_noise_2d(z * 0.8, 300.0)
		y += smoothstep(100.0, 200.0, side) * (24.0 + 26.0 * n.get_noise_2d(z, x * 0.3 + 900.0))
		# rolling fields, calm at the start and at the station
		var calm := smoothstep(0.0, 40.0, absf(z - 48.0) + absf(x - 18.0)) * smoothstep(-600.0, -540.0, z)
		return y + 7.0 * n.get_noise_2d(x, z) * calm
	var h := PackedFloat32Array()
	h.resize(HW * HROWS)
	for j in HROWS:
		var z := HZ0 - j * HS
		for i in HW:
			var x := (i - HX) * HS
			# every building stands on its own level terrace
			var bi := roundi(x / CELL)
			var bj := roundi(z / CELL)
			if built(bi, bj) and absf(x - bi * CELL) <= 12.1 and absf(z - bj * CELL) <= 12.1:
				h[j * HW + i] = raw.call(bi * CELL, bj * CELL)
			else:
				h[j * HW + i] = raw.call(x, z)
	# ease the banks between the terraces so the tank does not tip off them
	for pass_ in 3:
		var o := h.duplicate()
		for j in range(1, HROWS - 1):
			for i in range(1, HW - 1):
				if not block_at((i - HX) * HS, HZ0 - j * HS, 0.1):
					h[j * HW + i] = (o[j * HW + i] * 2.0 + o[j * HW + i - 1] + o[j * HW + i + 1] + o[(j - 1) * HW + i] + o[(j + 1) * HW + i]) / 6.0
	_h = h


## The dirt road north: wanders over open country, runs straight in town.
func road_x(z: float) -> float:
	var w := 1.0
	for i in [0, 1]:
		for j in range(roundi(z / CELL) - 1, roundi(z / CELL) + 2):
			if built(i, j):
				w = minf(w, clampf(absf(z - j * CELL) / 14.0 - 1.0, 0.0, 1.0))
	return 18.0 + 11.0 * sin((z - 48.0) * 0.021) * w * smoothstep(48.0, 0.0, z)


func _free(p: Vector2, r: float) -> bool:
	if absf(p.x - road_x(p.y)) < 5.0 + r or absf(p.x) > X_LIMIT + 60.0:
		return false
	if block_at(p.x, p.y, 3.0 + r):
		return false
	var nx := (roundi(p.x / CELL - 0.5) + 0.5) * CELL
	var nz := (roundi(p.y / CELL - 0.5) + 0.5) * CELL
	# every line between crossings stays drivable
	if absf(p.x - nx) < 2.8 + r or absf(p.y - nz) < 2.8 + r:
		return false
	return Vector2(nx, nz).distance_to(p) > 6.0 + r and p.distance_to(Vector2(START.x, START.z)) > 16.0


## Woods, rocks, wrecks, hay and fences over the open country.
func _scatter() -> void:
	for c in 34:
		var o := Vector2(rng.randf_range(-190, 190), rng.randf_range(80, -580))
		# keep the slope below the start clear: that is the view
		if absf(o.x - 18.0) < 62.0 and o.y > -120.0:
			o.x = 18.0 + signf(o.x - 18.0) * rng.randf_range(66, 150)
		for i in rng.randi_range(4, 10):
			var p := o + Vector2(rng.randfn(0, 9), rng.randfn(0, 9))
			if _free(p, 1.0):
				props.append({"kind": "pine" if rng.randf() < 0.75 else "tree", "pos": p, "rot": rng.randf() * TAU, "s": rng.randf_range(0.7, 1.35)})
				obstacles.append(Rect2(p - Vector2(0.6, 0.6), Vector2(1.2, 1.2)))
	for i in 60:
		var kind: String = ["rock", "rock", "wreck", "hay", "hay", "fence", "fence", "crater", "crater", "trench"][i % 10]
		var p := Vector2(rng.randf_range(-140, 140), rng.randf_range(20, -570))
		if not _free(p, 4.0):
			continue
		props.append({"kind": kind, "pos": p, "rot": rng.randf() * TAU, "s": rng.randf_range(0.8, 1.4)})
		if kind in ["rock", "wreck", "hay"]:
			var w: float = {"rock": 3.0, "wreck": 3.9, "hay": 2.4}[kind]
			obstacles.append(Rect2(p - Vector2(w, w) * 0.5, Vector2(w, w)))


## True inside a building block. Constant time, used by all sight tests.
static func block_at(x: float, z: float, grow := 0.0) -> bool:
	var i := roundi(x / CELL)
	var j := roundi(z / CELL)
	if i < IMIN or i > IMAX or j < JMIN or j > JMAX:
		return false
	var h := BLOCK * 0.5 + grow
	return absf(x - i * CELL) < h and absf(z - j * CELL) < h and built(i, j)


## Clear way on foot or on tracks between two ground points.
static func sees(a: Vector2, b: Vector2, grow := 0.0, ha := 2.4, hb := 2.0) -> bool:
	if grow <= 0.0:
		return looks(a, b, ha, hb)
	var l := a.distance_to(b)
	var n := int(l / 2.0)
	for s in range(1, n):
		var p := a.lerp(b, float(s) / n)
		if block_at(p.x, p.y, grow):
			return false
	return true


## Line of sight from ha metres above a to hb above b, over roofs and round
## the shoulder of hills.
static func looks(a: Vector2, b: Vector2, ha: float, hb: float) -> bool:
	var l := a.distance_to(b)
	var n := int(l / clampf(l / 36.0, 2.0, 5.0))
	var ya := ground(a.x, a.y) + ha
	var yb := ground(b.x, b.y) + hb
	for s in range(1, n):
		var f := float(s) / n
		var p := a.lerp(b, f)
		if solid(Vector3(p.x, lerpf(ya, yb, f), p.y)):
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
			if not layout.is_empty():
				kind = _zone(i, j, roll)
				if kind != "":
					blocks.append({"rect": r, "kind": kind, "i": i, "j": j})
					obstacles.append(r)
					_top[Vector2i(i, j)] = TOPS[kind]
				continue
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
			_top[Vector2i(i, j)] = 12.0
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
		if not layout.is_empty():
			# only a street with houses on both sides can be barred
			var up := a.x == b.x
			if not (built(a.x, b.y) and built(a.x + 1, b.y) if up else built(b.x, a.y) and built(b.x, a.y + 1)):
				continue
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
	for k in 26 if layout.is_empty() else 14:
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


func _zone(i: int, j: int, roll: float) -> String:
	var k := Vector2i(i, j)
	for n in ["church", "tower"]:
		if layout.has(n) and Vector2i(layout[n][0], layout[n][1]) == k:
			return n
	for t in layout.towns:
		if i >= t[0] and i <= t[1] and j >= t[2] and j <= t[3]:
			if rng.randf() > t[4]:
				return ""
			return "houses" if roll < 0.34 else ("ruin" if roll < 0.62 else ("yard" if roll < 0.70 else "panel"))
	# a lone farm here and there, never on the first slope
	if j < -2 and rng.randf() < 0.07:
		return "houses" if roll < 0.7 else "yard"
	return ""


# ------------------------------------------------------------------ building
var FAR := 185.0  # everything past this is lost in the haze


func build(root: Node3D, only_near := 0.0) -> void:
	if not layout.is_empty():
		FAR = 430.0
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
			"church":
				_church(k, g, bl.rect)
		var c: Vector2 = bl.rect.get_center()
		_place(root, k, g, ground(c.x, c.y))
	_streets(root)
	var props := Kit.new(99, Kit.T_CONCRETE, 0.2, 0.08)
	props.snow_tops = true
	var glow := Kit.new(98)
	if layout.is_empty():
		_backdrop(props)
	else:
		_fields(root)
	props.lift = ground(0, -640)
	glow.lift = props.lift
	_station(props, glow, root)
	props.instance(root)
	glow.instance(root, true)
	if layout.is_empty():
		_ground(root)
	else:
		_terrain(root)


func _place(root: Node3D, k: Kit, g: Kit, y := 0.0) -> void:
	for a in [k, g]:
		if not a.empty():
			var mi: MeshInstance3D = a.instance(root, a == g)
			mi.visibility_range_end = FAR
			mi.position.y = y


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
	var at_ := func(z: float) -> Kit:
		var c := int(floor(z / 60.0))
		if not ks.has(c):
			ks[c] = Kit.new(c + 900, Kit.T_CONCRETE, 0.4, 0.04)
			ks[c].snow_tops = true
			gs[c] = Kit.new(c + 800)
		return ks[c]
	var open := not layout.is_empty()
	for seg in blocked:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var mid := (a + b) * 0.5
		var k: Kit = at_.call(mid.y)
		var across := Vector2(1, 0) if absf(a.x - b.x) < 1.0 else Vector2(0, 1)
		for i in 30:
			var q := mid + across * rng.randf_range(-6.8, 6.8) + across.orthogonal() * rng.randf_range(-2.0, 2.0)
			k.lift = ground(q.x, q.y)
			k.tex = [Kit.T_CONCRETE, Kit.T_BRICK, Kit.T_RUST][rng.randi() % 3]
			_rock(k, Vector3(q.x, rng.randf_range(0.1, 1.1), q.y), rng.randf_range(1.0, 2.6), Kit.CONCRETE * rng.randf_range(0.5, 0.9))
		for i in 3:
			var q := mid + across * (i - 1) * 4.5 + across.orthogonal() * 2.0
			k.lift = ground(q.x, q.y)
			_hedgehog(k, Vector3(q.x, 0, q.y))
		k.tex = Kit.T_CLOTH
		for row in 3:
			for i in 9 - row:
				var q := mid + across * (i - 4 + row * 0.5) * 1.25 + across.orthogonal() * 3.0
				k.lift = ground(q.x, q.y)
				k.ball(Kit.xf(Vector3(q.x, 0.22 + row * 0.36, q.y), Vector3(0, (0.0 if across.x > 0 else PI * 0.5) + rng.randf_range(-0.15, 0.15), 0)), Vector3(0.68, 0.24, 0.36), Color(0.44, 0.40, 0.32) * rng.randf_range(0.8, 1.05), 8, 5)
		k.lift = ground(mid.x, mid.y)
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
	for ks_ in ks.values():
		ks_.lift = 0.0
	for ix in (range(IMIN - 1, IMAX + 1) if not open else [0]):
		var x: float = (ix + 0.5) * CELL
		var prev := Vector3.ZERO
		var z := 60.0
		while z > -580.0:
			var k: Kit = at_.call(z)
			var g: Kit = gs[int(floor(z / 60.0))]
			if open:
				x = road_x(z)
				if z > -110.0:
					z -= 18.0
					continue  # nothing in front of the view
			var p := at(x + 6.4, z)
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
			if rng.randf() < 0.4 and (not open or block_at(x - 14.0, z, 10.0)):
				var lp := at(x - 6.4, z + 9)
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
		var k: Kit = at_.call(car.pos.y)
		k.lift = ground(car.pos.x, car.pos.y)
		_car(k, Kit.xf(Vector3(car.pos.x, 0, car.pos.y), Vector3(0, car.rot, rng.randf_range(-0.05, 0.05))))
	for ks_ in ks.values():
		ks_.lift = 0.0
	for s in supply_spots:
		var k: Kit = at_.call(s.z)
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
	for i in 420 if not open else 160:
		var n: Vector2 = street_nodes[rng.randi() % street_nodes.size()]
		var p := n + Vector2(rng.randf_range(-17, 17), rng.randf_range(-17, 17))
		var k: Kit = at_.call(p.y)
		k.lift = ground(p.x, p.y)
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
		l.position = Vector3(x, k.lift + 2, GOAL_Z + 6)
	var lbl := Label3D.new()
	lbl.text = "ESTAÇÃO NORTE"
	lbl.font_size = 220
	lbl.modulate = Color(0.95, 0.75, 0.4)
	lbl.outline_size = 0
	lbl.shaded = false
	root.add_child(lbl)
	lbl.position = c + Vector3(0, k.lift + 21.5, 17.2)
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


## Rolling snow with bare earth showing on the steep and windswept parts.
func _terrain(root: Node3D) -> void:
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.03
	var y := func(i: int, j: int) -> float:
		return _h[clampi(j, 0, HROWS - 1) * HW + clampi(i, 0, HW - 1)]
	var vert := func(k: Kit, i: int, j: int, bare: bool) -> void:
		var x := (i - HX) * HS
		var z := HZ0 - j * HS
		var nn := Vector3(y.call(i - 1, j) - y.call(i + 1, j), 2.0 * HS, y.call(i, j + 1) - y.call(i, j - 1)).normalized()
		var f := 0.86 + 0.22 * n.get_noise_2d(x, z)
		var c := (Color(0.42, 0.39, 0.36) if bare else Kit.SNOW) * f
		if not bare:
			var thin := smoothstep(0.20, 0.75, n.get_noise_2d(x * 0.7, z * 0.7 + 500.0) + (1.0 - nn.y) * 5.0)
			c = c.lerp(Color(0.30, 0.27, 0.24), thin * 0.75)
		k._v(Vector3(x, y.call(i, j), z), nn, Color(c.r, c.g, c.b, (Kit.T_ROAD if bare else Kit.T_SNOW) / 31.0), Vector2(x, z) * 0.16, Vector4.ZERO)
	for cj in range(0, HROWS - 1, 13):
		for ci in range(0, HW - 1, 24):
			var k := Kit.new(1, Kit.T_SNOW, 0.16, 0.0)
			for j in range(cj, mini(cj + 13, HROWS - 1)):
				for i in range(ci, ci + 24):
					var x := (i - HX + 0.5) * HS
					var z := HZ0 - (j + 0.5) * HS
					var town := false
					for d in [Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
						town = town or block_at(x + d.x, z + d.y)
					town = town and not block_at(x, z)
					var bare := town
					for q in [[i, j], [i, j + 1], [i + 1, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
						vert.call(k, q[0], q[1], bare)
			var mi := k.instance(root)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the road, two ruts of frozen mud
	var pts := []
	var z := 130.0
	while z > -612.0:
		pts.append(Vector2(road_x(z), z))
		z -= 3.0
	for c in range(0, pts.size() - 1, 40):
		var k := Kit.new(c, Kit.T_ROAD, 0.16, 0.0)
		for i in range(c, mini(c + 40, pts.size() - 1)):
			var cols := [-3.6, -2.4, -1.2, 0.0, 1.2, 2.4, 3.6]
			for m in 6:
				var dark: float = 0.30 if m in [1, 4] else 0.40
				var q := []
				for e in [[i, m], [i + 1, m], [i, m + 1], [i, m + 1], [i + 1, m], [i + 1, m + 1]]:
					var p: Vector2 = pts[e[0]] + Vector2(cols[e[1]], 0)
					k._v(at(p.x, p.y, 0.09), Vector3.UP, Color(dark, dark, dark * 1.05, Kit.T_ROAD / 31.0), p * 0.16, Vector4.ZERO)
		var mi := k.instance(root)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _fields(root: Node3D) -> void:
	var ks := {}
	for p in props:
		var key := Vector2i(floori(p.pos.x / 80.0), floori(p.pos.y / 80.0))
		if not ks.has(key):
			ks[key] = Kit.new(key.x * 71 + key.y * 13 + 400, Kit.T_WOOD, 0.4, 0.03)
			ks[key].snow_tops = true
		var k: Kit = ks[key]
		k.lift = ground(p.pos.x, p.pos.y)
		var o := Vector3(p.pos.x, 0, p.pos.y)
		var t := Kit.xf(o, Vector3(0, p.rot, 0))
		match p.kind:
			"pine":
				_pine(k, t, p.s)
			"tree":
				_dead_tree(k, o)
			"rock":
				k.tex = Kit.T_CONCRETE
				for i in 4:
					_rock(k, t * Vector3(i * 0.8 - 1.2, 0.3, (i % 2) * 0.7 - 0.3), rng.randf_range(1.6, 3.4) * p.s, Kit.CONCRETE * rng.randf_range(0.5, 0.75))
			"hay":
				k.tex = Kit.T_CLOTH
				k.ball(t, Vector3(1.5, 1.9, 1.5) * p.s, Color(0.50, 0.41, 0.24), 9, 6)
				k.tex = Kit.T_WOOD
				k.pipe([t * Vector3(0, 0, 0), t * Vector3(0.1, 3.0 * p.s, 0)], 0.05, Kit.WOOD * 0.6, 4)
			"fence":
				k.tex = Kit.T_WOOD
				for i in 11:
					var q := t * Vector3((i - 5) * 2.0, 0, 0)
					if rng.randf() < 0.2:
						continue
					k.lift = ground(q.x, q.z)
					var tilt := Vector3(rng.randf_range(-0.2, 0.2), p.rot, rng.randf_range(-0.15, 0.15))
					k.boxp(q + Vector3(0, 0.6, 0), Vector3(0.14, 1.4, 0.14), Kit.WOOD * 0.6, tilt)
					for r in 2:
						if rng.randf() < 0.75:
							k.boxp(t * Vector3((i - 4.5) * 2.0, 0.5 + r * 0.45, 0), Vector3(2.0, 0.12, 0.06), Kit.WOOD * 0.65, tilt * Vector3(0.3, 1, 0.5))
			"crater":
				k.snow_tops = false
				k.tex = Kit.T_ROAD
				var cr: float = 2.4 * p.s
				k.lathe(t, [Vector2(cr * 1.5, -0.15), Vector2(cr, 0.42), Vector2(cr * 0.7, 0.10), Vector2(0.1, 0.04)], 12, Color(0.22, 0.21, 0.21), false)
				k.snow_tops = true
			"trench":
				k.tex = Kit.T_CLOTH
				for r in 2:
					for i in 14 - r:
						var q := t * Vector3((i - 6.5 + r * 0.5) * 1.25, 0, 0.7 * sin(i * 0.9))
						k.lift = ground(q.x, q.z)
						k.ball(Kit.xf(q + Vector3(0, 0.2 + r * 0.36, 0), Vector3(0, p.rot + rng.randf_range(-0.2, 0.2), 0)), Vector3(0.68, 0.24, 0.36), Color(0.44, 0.40, 0.32) * rng.randf_range(0.7, 1.0), 7, 4)
			"wreck":
				_wreck(k, t)
	for key in ks:
		var mi: MeshInstance3D = ks[key].instance(root)
		mi.visibility_range_end = 330.0


func _pine(k: Kit, t: Transform3D, s: float) -> void:
	k.tex = Kit.T_WOOD
	k.pipe([t.origin, t.origin + Vector3(0, 2.2 * s, 0)], 0.2 * s, Color(0.22, 0.18, 0.15), 5)
	k.tex = Kit.T_FUR
	k.snow_tops = false
	var lean := Vector3(rng.randf_range(-0.05, 0.05), rng.randf() * TAU, rng.randf_range(-0.05, 0.05))
	for i in 4:
		var r := (2.3 - i * 0.48) * s
		var tt := Kit.xf(t.origin + Vector3(0, (1.3 + i * 1.55) * s, 0), lean)
		k.lathe(tt, [Vector2(r, -0.25 * s), Vector2(r * 0.45, 0.95 * s), Vector2(0.03, 2.2 * s)], 7, Color(0.17, 0.22, 0.19) * (0.8 + i * 0.12), false)
		k.tex = Kit.T_SNOW
		k.lathe(tt * Kit.xf(Vector3(0, 0.12 * s, 0)), [Vector2(r * 0.72, 0.28 * s), Vector2(r * 0.42, 0.98 * s), Vector2(0.02, 2.2 * s)], 6, Kit.SNOW * 0.85, false)
		k.tex = Kit.T_FUR
	k.snow_tops = true


## A tank that did not make it.
func _wreck(k: Kit, t: Transform3D) -> void:
	k.tex = Kit.T_RUST
	var c := Color(0.30, 0.25, 0.22)
	var tt := t * Kit.xf(Vector3.ZERO, Vector3(0.05, 0, rng.randf_range(-0.16, 0.16)))
	k.box(_sub(tt, Vector3(0, 1.05, 0)), Vector3(2.2, 0.9, 5.0), c)
	k.box(_sub(tt, Vector3(0, 1.5, -2.3), Vector3(0.6, 0, 0)), Vector3(2.2, 0.8, 0.2), c * 0.9)
	k.tex = Kit.T_IRON
	for sx in [-1.35, 1.35]:
		k.box(_sub(tt, Vector3(sx, 0.65, 0)), Vector3(0.5, 1.0, 5.4), c * 0.6)
	k.tex = Kit.T_RUST
	var tu := _sub(tt, Vector3(0.3, 1.9, 0.3), Vector3(0.12, rng.randf_range(-1, 1), 0.1))
	k.box(tu, Vector3(1.8, 0.8, 2.1), c * 0.85)
	k.tex = Kit.T_IRON
	k.pipe([tu * Vector3(0, 0, -1.0), tu * Vector3(0, -0.5, -3.8)], 0.11, c * 0.7, 7)


func _church(k: Kit, g: Kit, r: Rect2) -> void:
	var c := r.get_center()
	var t := Kit.xf(Vector3(c.x, 0, c.y))
	var wall := Color(0.58, 0.55, 0.50)
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, 4.0, 1.5)), Vector3(10, 8, 17), wall)
	k.tex = Kit.T_RUST
	k.extrude(_sub(t, Vector3(0, 8.0, 1.5)), PackedVector2Array([Vector2(-5.6, 0), Vector2(5.6, 0), Vector2(0, 5.4)]), 17.6, Kit.RUST_DARK)
	k.tex = Kit.T_CONCRETE
	k.box(_sub(t, Vector3(0, 9.0, -8.2)), Vector3(5.4, 18, 5.4), wall * 0.95)
	k.box(_sub(t, Vector3(0, 18.2, -8.2)), Vector3(6.1, 0.6, 6.1), wall * 0.7)
	k.tex = Kit.T_RUST
	k.lathe(_sub(t, Vector3(0, 18.5, -8.2)), [Vector2(2.9, 0), Vector2(1.5, 3.2), Vector2(0.05, 10.0)], 8, Color(0.26, 0.31, 0.29))
	k.tex = Kit.T_PLAIN
	for a in 4:
		var f := _sub(t, Vector3(0, 0, -8.2), Vector3(0, a * PI * 0.5, 0))
		k.box(_sub(f, Vector3(0, 15.2, 2.7)), Vector3(1.7, 3.0, 0.1), Color(0.03, 0.03, 0.035))
		k.box(_sub(f, Vector3(0, 8.0, 2.7)), Vector3(0.7, 2.0, 0.1), Color(0.05, 0.05, 0.06))
	for sx in [-1, 1]:
		for i in 5:
			var w := _sub(t, Vector3(sx * 5.02, 4.4, -4.5 + i * 3.1), Vector3(0, sx * PI * 0.5, 0))
			(g if i == 3 else k).box(w, Vector3(1.0, 3.2, 0.08), Color(0.85, 0.45, 0.16) if i == 3 else Color(0.04, 0.05, 0.06))
	k.box(_sub(t, Vector3(0, 1.8, -10.95)), Vector3(2.0, 3.4, 0.1), Color(0.10, 0.07, 0.05))
	_rubble(k, c, 11.5, 12)
