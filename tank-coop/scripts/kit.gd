class_name Kit
extends RefCounted
## Procedural mesh builder. Parts are merged into one mesh; every face carries
## a surface id (texture array layer), metric UVs and its distance to the
## face borders, so the shader can paint worn edges, bumps and grime.

const SNOW := Color(0.52, 0.535, 0.555)

# surfaces (index = texture array layer) -------------------------------------
enum { T_RUST, T_PAINT, T_IRON, T_BRASS, T_CONCRETE, T_SNOW, T_WOOD, T_FLESH, T_CLOTH, T_LEATHER, T_COAL, T_BRICK, T_WHITE, T_FUR, T_SKIN, T_ROAD, T_PLAIN }
const TEX_FILES := ["00_rust", "01_paint", "02_iron", "03_brass", "04_concrete", "05_snow", "06_wood", "07_flesh", "08_cloth", "09_leather", "10_coal", "11_brick", "12_whitewash", "13_fur", "14_skin", "15_road"]

# palette --------------------------------------------------------------------
const RUST := Color(0.54, 0.46, 0.40)
const RUST_DARK := Color(0.40, 0.35, 0.32)
const IRON := Color(0.42, 0.40, 0.38)
const STEEL := Color(0.64, 0.61, 0.57)
const BRASS := Color(0.74, 0.58, 0.34)
const COPPER := Color(0.72, 0.50, 0.38)
const OLIVE := Color(0.40, 0.41, 0.32)
const CREAM := Color(0.86, 0.80, 0.64)
const RED := Color(0.62, 0.12, 0.08)
const WOOD := Color(0.48, 0.34, 0.22)
const CONCRETE := Color(0.52, 0.51, 0.49)
const FLESH := Color(0.70, 0.56, 0.52)
const BLOOD := Color(0.34, 0.05, 0.04)
const BLACK := Color(0.05, 0.045, 0.04)

static var _mat: ShaderMaterial
static var _mat_in: ShaderMaterial
static var _glow: StandardMaterial3D

var rng := RandomNumberGenerator.new()
var var_amt := 0.08
var snow_tops := false
var grime_h := 0.0
var tex := T_RUST
var uvs := 1.1  # texture tiles per metre
var uv_lock := false  # continuous texture across faces (ground)
var edge := 0.012  # width of the worn border, metres
var _pv := PackedVector3Array()
var _pn := PackedVector3Array()
var _pc := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _cu := PackedFloat32Array()


var lift := 0.0  # raises everything added from here on


func _init(seed_: int = 1, tex_ := T_RUST, uvs_ := 1.1, edge_ := 0.012) -> void:
	rng.seed = seed_
	tex = tex_
	uvs = uvs_
	edge = edge_


static func mat(indoor := false) -> ShaderMaterial:
	if _mat == null:
		var imgs: Array[Image] = []
		for f in TEX_FILES:
			var im: Image = (load("res://tex/%s.png" % f) as Texture2D).get_image()
			if im.is_compressed():
				im.decompress()
			im.clear_mipmaps()
			im.convert(Image.FORMAT_RGBA8)
			im.generate_mipmaps()
			imgs.append(im)
		var arr := Texture2DArray.new()
		arr.create_from_images(imgs)
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/surface.gdshader")
		_mat.set_shader_parameter("tex", arr)
		_mat_in = _mat.duplicate()
		_mat_in.set_shader_parameter("indoor", 1.0)
	return _mat_in if indoor else _mat


static func glow_mat() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _glow


static func color_mat(c: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## Soft camera-facing sprite used by smoke, steam, sparks and light halos.
static func sprite_mat(file: String, additive := false, col := Color.WHITE, near_fade := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://tex/%s.png" % file)
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = true
	if near_fade:
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 0.3
		m.distance_fade_max_distance = 1.6
	return m


static func halo(parent: Node3D, pos: Vector3, size: float, col: Color, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := sprite_mat("halo", true, col)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.material_override = m
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	return mi


static func xf(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)


## Transform whose local Y runs from a to b, centred between them.
static func along(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y, x.cross(y).normalized()), (a + b) * 0.5)


func _v(p: Vector3, n: Vector3, c: Color, uv: Vector2, ed: Vector4, e := -1.0) -> void:
	if grime_h > 0.0:
		var g := lerpf(0.5, 1.0, clampf(p.y / grime_h, 0.0, 1.0))
		c = Color(c.r * g, c.g * g, c.b * g, c.a)
	p.y += lift
	_pv.append(p)
	_pn.append(n)
	_pc.append(c)
	_uv.append(uv)
	_uv2.append(Vector2(edge if e < 0.0 else e, 0))
	_cu.append(ed.x)
	_cu.append(ed.y)
	_cu.append(ed.z)
	_cu.append(ed.w)


func _tint(col: Color, layer: int) -> Color:
	var f := 1.0 + rng.randf_range(-var_amt, var_amt)
	return Color(clampf(col.r * f, 0, 1), clampf(col.g * f, 0, 1), clampf(col.b * f, 0, 1), layer / 31.0)


## Convex polygon with known outward normal; winding is fixed automatically.
func face(pts: Array, n: Vector3, col: Color) -> void:
	var layer := tex
	if snow_tops and n.y > 0.65:
		col = SNOW
		layer = T_SNOW
	var c := _tint(col, layer)
	var a: Vector3 = pts[0]
	var e1: Vector3 = pts[1] - a
	var w := e1.length()
	var tx := e1 / maxf(w, 0.0001)
	var by := n.cross(tx)
	# texture frame: keep "down" vertical so streaks run down the walls
	var ux := Vector3.UP.cross(n)
	ux = ux.normalized() if ux.length() > 0.2 else Vector3.RIGHT
	var uy := n.cross(ux).normalized()
	var off := Vector2.ZERO if uv_lock else Vector2(rng.randf(), rng.randf())
	var h := 0.0
	if pts.size() == 4:
		h = (pts[3] - a).length()
		if absf(tx.dot(pts[3] - a)) > h * 0.35 or (pts[2] - pts[1] - pts[3] + a).length() > 0.4 * w:
			h = 0.0
	var flip := by.dot(pts[pts.size() - 1] - a) < 0.0
	var uvl := PackedVector2Array()
	var edl: Array[Vector4] = []
	for p in pts:
		var d: Vector3 = p - a
		uvl.append(Vector2(p.dot(ux), -p.dot(uy)) * uvs + off)
		edl.append(Vector4(d.dot(tx), d.dot(-by if flip else by), w, h))
	for i in range(1, pts.size() - 1):
		var o := [0, i, i + 1]
		if (pts[i] - a).cross(pts[i + 1] - a).dot(n) > 0.0:
			o = [0, i + 1, i]
		for q in o:
			_v(pts[q], n, c, uvl[q], edl[q])


func box(t: Transform3D, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c: Array[Vector3] = []
	for i in 8:
		c.append(t * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var b := t.basis.orthonormalized()
	face([c[1], c[3], c[7], c[5]], b.x, col)
	face([c[0], c[4], c[6], c[2]], -b.x, col)
	face([c[2], c[6], c[7], c[3]], b.y, col)
	face([c[0], c[1], c[5], c[4]], -b.y, col)
	face([c[4], c[5], c[7], c[6]], b.z, col)
	face([c[0], c[2], c[3], c[1]], -b.z, col)


func boxp(pos: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	box(xf(pos, rot), size, col)


## Surface through rings of points (all the same length, closed loops).
## Normals are auto-smoothed: edges sharper than ~50 degrees stay hard.
func surf(rings: Array, col: Color, cap0 := true, cap1 := true, loop := false, cols := []) -> void:
	var m: int = rings[0].size()
	var nr := rings.size()
	var q := nr if loop else nr - 1
	var cen := Vector3.ZERO
	for r in rings:
		cen += r[0]
	cen /= nr
	# face normals and global orientation (signed volume)
	var fn: Array[Vector3] = []
	fn.resize(q * m)
	var vol := 0.0
	for i in q:
		var r0: Array = rings[i]
		var r1: Array = rings[(i + 1) % nr]
		for j in m:
			var k := (j + 1) % m
			var nn: Vector3 = (r1[k] - r0[j]).cross(r1[j] - r0[k])
			vol += nn.dot((r0[j] + r1[k]) * 0.5 - cen)
			fn[i * m + j] = nn.normalized()
	var s := 1.0 if vol >= 0.0 else -1.0
	var per := 0.0
	for j in m:
		per += (rings[nr / 2][(j + 1) % m] - rings[nr / 2][j]).length()
	per = maxf(roundf(per * uvs), 1.0)
	var vv := rng.randf()
	for i in q:
		var r0: Array = rings[i]
		var i2 := (i + 1) % nr
		var r1: Array = rings[i2]
		var len_ = (r1[0] - r0[0]).length()
		var v2 = vv + len_ * uvs
		var c0 := _tint(col if cols.is_empty() else cols[i], tex)
		var c1 := c0 if cols.is_empty() else _tint(cols[i2], tex)
		for j in m:
			var k := (j + 1) % m
			var f := fn[i * m + j]
			var hard0 := i == 0 and not loop or fn[posmod(i - 1, q) * m + j].dot(f) < 0.64
			var hard1 := i == q - 1 and not loop or fn[((i + 1) % q) * m + j].dot(f) < 0.64
			var ns := [_sn(fn, q, m, i, j, 0, 0, loop, f) * s, _sn(fn, q, m, i, j, 0, 1, loop, f) * s, _sn(fn, q, m, i, j, 1, 1, loop, f) * s, _sn(fn, q, m, i, j, 1, 0, loop, f) * s]
			var ps := [r0[j], r0[k], r1[k], r1[j]]
			var us := [Vector2(per * j / m, vv), Vector2(per * (j + 1) / m, vv), Vector2(per * (j + 1) / m, v2), Vector2(per * j / m, v2)]
			var lo := 0.0 if hard0 else 1.0
			var hh = len_ + lo + (0.0 if hard1 else 1.0)
			var es := [Vector4(5, lo, 10, hh), Vector4(5, lo, 10, hh), Vector4(5, lo + len_, 10, hh), Vector4(5, lo + len_, 10, hh)]
			var order := [0, 2, 1, 0, 3, 2]
			if (ps[2] - ps[0]).cross(ps[1] - ps[0]).dot(f * s) > 0.0 or (ps[1] == ps[0] and (ps[3] - ps[0]).cross(ps[2] - ps[0]).dot(f * s) > 0.0):
				order = [0, 1, 2, 0, 2, 3]
			for o in order:
				_v(ps[o], ns[o], c0 if o < 2 else c1, us[o], es[o])
		vv = v2
	if not loop:
		if cap0:
			_cap(rings[0], rings[1], col if cols.is_empty() else cols[0])
		if cap1:
			_cap(rings[nr - 1], rings[nr - 2], col if cols.is_empty() else cols[nr - 1])


func _sn(fn: Array[Vector3], q: int, m: int, i: int, j: int, di: int, dj: int, loop: bool, f: Vector3) -> Vector3:
	var out := f
	var oi := i + (1 if di == 1 else -1)
	var oj := posmod(j + (1 if dj == 1 else -1), m)
	var g := fn[i * m + oj]
	if g.dot(f) > 0.64:
		out += g
	if loop:
		oi = posmod(oi, q)
	if oi >= 0 and oi < q:
		g = fn[oi * m + j]
		if g.dot(f) > 0.64:
			out += g
		g = fn[oi * m + oj]
		if g.dot(f) > 0.64:
			out += g
	return out.normalized() if out.length() > 0.01 else f


func _cap(ring: Array, other: Array, col: Color) -> void:
	var c := Vector3.ZERO
	var d := Vector3.ZERO
	for i in ring.size():
		c += ring[i]
		d += ring[i] - other[i]
	c /= ring.size()
	var n := Vector3.ZERO
	for i in ring.size():
		n += (ring[i] - c).cross(ring[(i + 1) % ring.size()] - c)
	if n.length() < 0.0000001:
		return
	n = n.normalized()
	if n.dot(d) < 0.0:
		n = -n
	face(ring, n, col)


static func ring(t: Transform3D, rx: float, rz: float, sides: int, y := 0.0) -> Array:
	var out := []
	for i in sides:
		var a := TAU * (float(i) + 0.5) / sides
		out.append(t * Vector3(cos(a) * rx, y, sin(a) * rz))
	return out


## Turned part: profile is a list of Vector2(radius, y) along local Y.
func lathe(t: Transform3D, prof: Array, sides: int, col: Color, caps := true) -> void:
	var rings := []
	for p in prof:
		rings.append(ring(t, maxf(p.x, 0.0005), maxf(p.x, 0.0005), sides, p.y))
	surf(rings, col, caps, caps)


func cyl(t: Transform3D, r0: float, r1: float, h: float, sides: int, col: Color, caps := true) -> void:
	lathe(t, [Vector2(r0, -h * 0.5), Vector2(r1, h * 0.5)], sides, col, caps)


func cylp(pos: Vector3, r: float, h: float, sides: int, col: Color, rot := Vector3.ZERO) -> void:
	cyl(xf(pos, rot), r, r, h, sides, col)


## Organic shape: list of [center, radius_x, radius_z] rings, optional basis.
func loft(t: Transform3D, secs: Array, sides: int, col: Color, cols := []) -> void:
	var rings := []
	for s in secs:
		var b := Basis.IDENTITY
		if s.size() > 3:
			b = Basis.from_euler(s[3])
		rings.append(ring(t * Transform3D(b, s[0]), s[1], s[2], sides))
	surf(rings, col, true, true, false, cols)


func ball(t: Transform3D, r: Vector3, col: Color, sides := 8, rows := 5) -> void:
	var rings := []
	for i in rows + 1:
		var a := PI * i / rows
		var s := maxf(sin(a), 0.02)
		rings.append(ring(t, r.x * s, r.z * s, sides, -cos(a) * r.y))
	surf(rings, col, false, false)


## Round pipe through a list of points with mitred bends.
func pipe(pts: Array, r: float, col: Color, sides := 8, r_end := -1.0) -> void:
	var rings := []
	var x := Vector3.ZERO
	for i in pts.size():
		var d: Vector3
		if i == 0:
			d = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			d = (pts[i] - pts[i - 1]).normalized()
		else:
			d = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()).normalized()
		if x == Vector3.ZERO:
			x = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		x = (x - d * x.dot(d)).normalized()
		var z := x.cross(d).normalized()
		var rr := r if r_end < 0.0 else lerpf(r, r_end, float(i) / (pts.size() - 1))
		var rg := []
		for k in sides:
			var a := TAU * k / sides
			rg.append(pts[i] + (x * cos(a) + z * sin(a)) * rr)
		rings.append(rg)
	surf(rings, col)


## Same as pipe but rounds the corners of a polyline first.
func bent_pipe(pts: Array, r: float, col: Color, bend := 0.1, sides := 8) -> void:
	var out := [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Vector3 = pts[i] + (pts[i - 1] - pts[i]).normalized() * bend
		var b: Vector3 = pts[i] + (pts[i + 1] - pts[i]).normalized() * bend
		for s in 4:
			var f := s / 3.0
			out.append(a.lerp(pts[i], f).lerp(pts[i].lerp(b, f), f))
	out.append(pts[pts.size() - 1])
	pipe(out, r, col, sides)


func torus(t: Transform3D, big: float, small: float, col: Color, seg := 20, sides := 6, arc := TAU) -> void:
	var rings := []
	var full := arc >= TAU - 0.001
	for i in (seg if full else seg + 1):
		var a := arc * i / seg
		var o := Vector3(cos(a), sin(a), 0)
		var rg := []
		for k in sides:
			var b := TAU * k / sides
			rg.append(t * (o * (big + cos(b) * small) + Vector3(0, 0, sin(b) * small)))
		rings.append(rg)
	surf(rings, col, true, true, full)


## Toothed wheel in the local XY plane.
func gear(t: Transform3D, r: float, w: float, teeth: int, col: Color, spokes := 0) -> void:
	var tl := r * minf(0.16, 9.0 / teeth * 0.16)
	var ri := r * (0.68 if spokes > 0 else 0.0)
	var pts: Array[Vector2] = []
	for i in teeth:
		for k in 4:
			var a = TAU * (i + [0.0, 0.40, 0.52, 0.88][k]) / teeth
			var rr := r if k >= 2 else r - tl
			pts.append(Vector2(cos(a), sin(a)) * rr)
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var e := (b - a).normalized()
		face([t * Vector3(a.x, a.y, -w / 2), t * Vector3(b.x, b.y, -w / 2), t * Vector3(b.x, b.y, w / 2), t * Vector3(a.x, a.y, w / 2)], (t.basis * Vector3(e.y, -e.x, 0)).normalized(), col)
		var ai := a.normalized() * ri
		var bi := b.normalized() * ri
		for s in [-1.0, 1.0]:
			var z: float = s * w / 2
			face([t * Vector3(a.x, a.y, z), t * Vector3(b.x, b.y, z), t * Vector3(bi.x, bi.y, z), t * Vector3(ai.x, ai.y, z)], (t.basis * Vector3(0, 0, s)).normalized(), col)
		if spokes > 0:
			var mi := -(ai + bi).normalized()
			face([t * Vector3(ai.x, ai.y, -w / 2), t * Vector3(bi.x, bi.y, -w / 2), t * Vector3(bi.x, bi.y, w / 2), t * Vector3(ai.x, ai.y, w / 2)], (t.basis * Vector3(mi.x, mi.y, 0)).normalized(), col)
	for i in spokes:
		var a := TAU * i / spokes
		box(t * Transform3D(Basis(Vector3(0, 0, 1), a), Vector3(cos(a), sin(a), 0) * r * 0.4), Vector3(r * 0.72, r * 0.14, w * 0.6), col)
	lathe(t * xf(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), [Vector2(r * 0.2, -w * 0.8), Vector2(r * 0.2, w * 0.8)], 8, col)
	lathe(t * xf(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), [Vector2(r * 0.09, -w * 1.2), Vector2(r * 0.09, w * 1.2)], 6, col * 0.7)


func bolt(t: Transform3D, r: float, col := STEEL) -> void:
	lathe(t, [Vector2(r * 1.25, 0), Vector2(r * 0.95, r * 0.9)], 6, col, false)
	face(ring(t, r * 0.95, r * 0.95, 6, r * 0.9), t.basis.y.normalized(), col)


## Coil spring from a to b.
func spring(a: Vector3, b: Vector3, r: float, wire: float, turns: int, col := STEEL) -> void:
	var t := along(a, b)
	var l := a.distance_to(b)
	var pts := []
	for i in turns * 8 + 1:
		var f := float(i) / (turns * 8)
		pts.append(t * Vector3(cos(f * turns * TAU) * r, (f - 0.5) * l, sin(f * turns * TAU) * r))
	pipe(pts, wire, col, 4)


func chain(a: Vector3, b: Vector3, sag: float, link: float, col := IRON) -> void:
	var l := a.distance_to(b) + sag * 0.8
	var n := maxi(int(l / (link * 0.72)), 2)
	for i in n:
		var f0 := float(i) / n
		var f1 := float(i + 1) / n
		var p0 := a.lerp(b, f0) + Vector3(0, -sag * 4.0 * f0 * (1.0 - f0), 0)
		var p1 := a.lerp(b, f1) + Vector3(0, -sag * 4.0 * f1 * (1.0 - f1), 0)
		var t := along(p0, p1) * xf(Vector3.ZERO, Vector3(0, PI * 0.5 * (i % 2), 0))
		t = t * Transform3D(Basis.from_scale(Vector3(0.62, 1, 1)), Vector3.ZERO)
		torus(t, link * 0.42, link * 0.1, col, 8, 4)


func extrude(t: Transform3D, poly: PackedVector2Array, depth: float, col: Color) -> void:
	var n := poly.size()
	var fr: Array[Vector3] = []
	var bk: Array[Vector3] = []
	var cen := Vector2.ZERO
	for p in poly:
		fr.append(t * Vector3(p.x, p.y, depth * 0.5))
		bk.append(t * Vector3(p.x, p.y, -depth * 0.5))
		cen += p
	cen /= n
	var b := t.basis.orthonormalized()
	face(fr, b.z, col)
	face(bk, -b.z, col)
	for i in n:
		var j := (i + 1) % n
		var e := poly[j] - poly[i]
		var n2 := Vector2(e.y, -e.x).normalized()
		if n2.dot((poly[i] + poly[j]) * 0.5 - cen) < 0.0:
			n2 = -n2
		face([fr[i], fr[j], bk[j], bk[i]], (b * Vector3(n2.x, n2.y, 0)).normalized(), col)


func rod(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	if a.distance_to(b) > 0.001:
		box(along(a, b), Vector3(w, a.distance_to(b), w), col)


func cable(a: Vector3, b: Vector3, sag: float, w: float, col: Color, segs := 5) -> void:
	var pts := []
	for i in segs + 1:
		var f := float(i) / segs
		pts.append(a.lerp(b, f) + Vector3(0, -sag * 4.0 * f * (1.0 - f), 0))
	pipe(pts, w * 0.5, col, 4)


func empty() -> bool:
	return _pv.is_empty()


func tris() -> int:
	return _pv.size() / 3


func mesh() -> ArrayMesh:
	if _pv.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _pv
	arr[Mesh.ARRAY_NORMAL] = _pn
	arr[Mesh.ARRAY_COLOR] = _pc
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_TEX_UV2] = _uv2
	arr[Mesh.ARRAY_CUSTOM0] = _cu
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func instance(parent: Node, glow := false, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh()
	mi.material_override = glow_mat() if glow else mat(layer == 2)
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi
