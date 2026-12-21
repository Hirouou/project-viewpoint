class_name Kit
extends RefCounted
## Low-poly mesh builder. Every face is flat shaded and vertex coloured with a
## little random variation, which gives the hand-painted, chunky look without
## any textures. Many parts are merged into one mesh so phones draw them cheap.

const SNOW := Color(0.84, 0.86, 0.9)

# palette -------------------------------------------------------------------
const RUST := Color(0.36, 0.22, 0.13)
const RUST_DARK := Color(0.2, 0.13, 0.09)
const IRON := Color(0.13, 0.12, 0.11)
const BRASS := Color(0.72, 0.52, 0.22)
const COPPER := Color(0.62, 0.34, 0.18)
const OLIVE := Color(0.29, 0.31, 0.24)
const CREAM := Color(0.86, 0.8, 0.64)
const RED := Color(0.6, 0.08, 0.06)
const WOOD := Color(0.4, 0.27, 0.15)
const CONCRETE := Color(0.5, 0.5, 0.49)
const FLESH := Color(0.72, 0.55, 0.52)
const BLOOD := Color(0.32, 0.04, 0.04)

static var _mat: StandardMaterial3D
static var _glow: StandardMaterial3D

var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var var_amt := 0.08
var snow_tops := false
var grime_h := 0.0
var _count := 0


func _init(seed_: int = 1) -> void:
	rng.seed = seed_
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


static func mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.9
		_mat.metallic_specular = 0.25
	return _mat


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


func _v(p: Vector3, n: Vector3, c: Color) -> void:
	if grime_h > 0.0:
		var k := clampf(p.y / grime_h, 0.0, 1.0)
		var g := lerpf(0.55, 1.0, k)
		c = Color(c.r * g, c.g * g, c.b * g, 1.0)
	st.set_normal(n)
	st.set_color(c)
	st.add_vertex(p)
	_count += 1


## Convex polygon with known outward normal. Winding is fixed automatically
## (Godot treats clockwise as front facing).
func face(pts: Array, n: Vector3, col: Color) -> void:
	if snow_tops and n.y > 0.65:
		col = SNOW.lerp(col, 0.12)
	var f := 1.0 + rng.randf_range(-var_amt, var_amt)
	var c := Color(col.r * f, col.g * f, col.b * f, 1.0)
	var a: Vector3 = pts[0]
	for i in range(1, pts.size() - 1):
		var b: Vector3 = pts[i]
		var d: Vector3 = pts[i + 1]
		if (b - a).cross(d - a).dot(n) > 0.0:
			_v(a, n, c)
			_v(d, n, c)
			_v(b, n, c)
		else:
			_v(a, n, c)
			_v(b, n, c)
			_v(d, n, c)


static func xf(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)


func box(t: Transform3D, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c: Array[Vector3] = []
	for i in 8:
		c.append(t * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var b := t.basis
	face([c[1], c[3], c[7], c[5]], b.x.normalized(), col)
	face([c[0], c[4], c[6], c[2]], -b.x.normalized(), col)
	face([c[2], c[6], c[7], c[3]], b.y.normalized(), col)
	face([c[0], c[1], c[5], c[4]], -b.y.normalized(), col)
	face([c[4], c[5], c[7], c[6]], b.z.normalized(), col)
	face([c[0], c[2], c[3], c[1]], -b.z.normalized(), col)


func boxp(pos: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	box(xf(pos, rot), size, col)


## Cylinder / cone / frustum along local Y, centred on the transform origin.
func cyl(t: Transform3D, r0: float, r1: float, h: float, sides: int, col: Color, caps := true) -> void:
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / sides
		var d := Vector3(cos(a), 0, sin(a))
		bot.append(t * (d * r0 + Vector3(0, -h * 0.5, 0)))
		top.append(t * (d * r1 + Vector3(0, h * 0.5, 0)))
	for i in sides:
		var j := (i + 1) % sides
		var am := TAU * (float(i) + 0.5) / sides
		var nl := Vector3(cos(am) * h, r0 - r1, sin(am) * h).normalized()
		face([bot[i], bot[j], top[j], top[i]], (t.basis * nl).normalized(), col)
	if caps:
		if r1 > 0.001:
			face(top, t.basis.y.normalized(), col)
		if r0 > 0.001:
			face(bot, -t.basis.y.normalized(), col)


func cylp(pos: Vector3, r: float, h: float, sides: int, col: Color, rot := Vector3.ZERO) -> void:
	cyl(xf(pos, rot), r, r, h, sides, col)


## Extrude a convex polygon (XY plane) along local Z.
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
	face(fr, t.basis.z.normalized(), col)
	face(bk, -t.basis.z.normalized(), col)
	for i in n:
		var j := (i + 1) % n
		var e := poly[j] - poly[i]
		var n2 := Vector2(e.y, -e.x).normalized()
		if n2.dot((poly[i] + poly[j]) * 0.5 - cen) < 0.0:
			n2 = -n2
		face([fr[i], fr[j], bk[j], bk[i]], (t.basis * Vector3(n2.x, n2.y, 0)).normalized(), col)


## Thin rod between two points (square section).
func rod(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(w, l, w), col)


## Sagging cable between two points.
func cable(a: Vector3, b: Vector3, sag: float, w: float, col: Color, segs := 5) -> void:
	var prev := a
	for i in range(1, segs + 1):
		var f := float(i) / segs
		var p := a.lerp(b, f) + Vector3(0, -sag * 4.0 * f * (1.0 - f), 0)
		rod(prev, p, w, col)
		prev = p


func empty() -> bool:
	return _count == 0


func mesh() -> ArrayMesh:
	if _count == 0:
		return null
	return st.commit()


func instance(parent: Node, glow := false, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh()
	mi.material_override = glow_mat() if glow else mat()
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
