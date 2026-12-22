class_name TankInt
extends Node3D
## The cramped crew compartment. All players live here; the outside world is
## only seen through the visor glass, the gun sight and the periscope.
## Local space: floor y=0, forward -Z. The node sits far below the city.

const LAYER := 2
const BOUNDS := Rect2(-2.45, -3.0, 4.9, 6.2)
const H := PI * 0.5

## Who sits where, as in a real tank: the driver sunk in the nose, the gunner
## higher beside the gun, the loader on his feet behind the breech, the captain
## at the back with his head up in the cupola. "pos" is where the body goes.
const LAMP := 0.42  # overall strength of the cabin lamps
const GUN_AT := Vector3(0, 0.62, 1.15)  # the gunner's platform, up beside the breech
const BOW_Z := -2.45
const TOP_Y := 1.05  # captain's tower
const SEATS := {
	"driver": {"pos": Vector3(-1.45, -0.155, -2.13), "eye": Vector3(-1.45, 1.26, -2.16), "yaw": 0.0},
	"gunner": {"pos": Vector3(1.45, 0.505, -0.03), "eye": Vector3(1.4, 1.92, 0.07), "yaw": 0.0},
	"commander": {"pos": Vector3(-1.45, 1.295, 1.52), "eye": Vector3(-1.45, 2.71, 1.62), "yaw": 0.0},
	"bow": {"pos": Vector3(1.45, -0.155, -1.71), "eye": Vector3(1.45, 1.30, -1.66), "yaw": 0.0},
}
const CUPOLA := Vector3(-1.45, 2.6, 1.35)
const LEAKS := [Vector3(0.2, 2.2, 2.0), Vector3(-0.75, 2.2, 0.2), Vector3(2.2, 2.0, -0.9), Vector3(-2.2, 1.95, -1.3), Vector3(1.7, 2.2, 1.1)]

var ctl := {}  # name -> Node3D (has StaticBody3D child with meta "ctl")
var lever_l: Node3D
var lever_r: Node3D
var wheel_trav: Node3D
var wheel_elev: Node3D
var trigger: Node3D
var breech_door: Node3D
var furnace_door: Node3D
var peri_tube: Node3D
var coax: Node3D  # receiver of the gun on top of the cannon
var bow_in: Node3D
var needles := {}  # name -> Node3D rotating around local Z
var lamps := {}  # name -> MeshInstance3D
var shells_ap: Array[Node3D] = []
var shells_he: Array[Node3D] = []
var breech_shell: Node3D
var leak_fx: Array[CPUParticles3D] = []
var leak_valves: Array[Node3D] = []
var ammo_label: Label3D
var map_viewport: SubViewport
var map_draw: Control
var bulb: OmniLight3D
var fire_light: OmniLight3D
var alarm_light: OmniLight3D
var visor_light: OmniLight3D
var fire_glow: MeshInstance3D
var visor_view: SubViewport
var visor_cam: Camera3D
var spinners := []  # [node, axis, ratio]
var swingers: Array[Node3D] = []
var obstacles: Array[Rect2] = []
var _t := 0.0
var _k: Kit  # merged static machinery
var _g: Kit  # merged static glowing bits
var _font: Font
var _root: Node3D  # where parts are being added; raised for the upper posts
var gears := {}


func _init() -> void:
	name = "TankInt"
	_font = load("res://fonts/VT323.ttf")
	_k = Kit.new(11, Kit.T_RUST, 1.1)
	_g = Kit.new(12)
	_root = self
	_build_shell()
	_build_driver()
	_build_bow()
	_raised(GUN_AT, _build_gunner)
	_build_gun_and_rack()
	_build_tower()
	_raised(Vector3(0, TOP_Y, 0), _build_commander)
	_build_furnace()
	_build_pipes_and_leaks()
	_build_lights()
	_k.instance(self, false, LAYER)
	_g.instance(self, true, LAYER)
	obstacles = [
		Rect2(0.1, 1.95, 1.8, 1.6),  # boiler
		Rect2(1.8, 2.05, 0.9, 1.2),  # coal bin
		Rect2(0.1, -2.6, 0.8, 3.2),  # gun
		Rect2(0.88, -1.3, 1.15, 2.0),  # gunner's platform
		Rect2(-2.25, 0.75, 1.6, 1.7),  # captain's tower
		Rect2(2.2, -0.6, 0.5, 2.4),  # shell rack
	]


# --------------------------------------------------------------- helpers
func _set_layer(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = LAYER  # lamps too: the camera skips lights outside its mask
	for c in n.get_children():
		_set_layer(c)


func _part(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	n.rotation = rot
	return n


## Build a whole post on its own floor height.
func _raised(at: Vector3, build: Callable) -> void:
	var k := _k
	var g := _g
	_root = Node3D.new()
	add_child(_root)
	_root.position = at
	_k = Kit.new(21, Kit.T_RUST, 1.1)
	_g = Kit.new(22)
	build.call()
	_k.instance(_root, false, LAYER)
	_g.instance(_root, true, LAYER)
	_root = self
	_k = k
	_g = g


func _mesh(parent: Node3D, k: Kit, glow := false) -> MeshInstance3D:
	return k.instance(parent, glow, LAYER)


func _clickable(node: Node3D, cname: String, size: Vector3, offset := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("ctl", cname)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = offset
	body.add_child(cs)
	node.add_child(body)
	ctl[cname] = node


func _label(text: String, pos: Vector3, rot := Vector3.ZERO, size := 0.05, col := Color(1.0, 0.68, 0.25), parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = 48
	l.pixel_size = size / 48.0
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	(parent if parent else _root).add_child(l)
	l.position = pos
	l.rotation = rot
	return l


func _lamp(t: Transform3D, lname: String, col: Color, r := 0.03) -> void:
	_k.tex = Kit.T_BRASS
	_k.lathe(t * Kit.xf(Vector3.ZERO, Vector3(H, 0, 0)), [Vector2(r * 1.6, 0), Vector2(r * 1.6, 0.015), Vector2(r * 1.15, 0.03), Vector2(r, 0.03)], 10, Kit.BRASS)
	_k.tex = Kit.T_PLAIN
	_k.ball(t * Kit.xf(Vector3(0, 0, 0.03)), Vector3.ONE * r * 0.95, col * 0.12, 8, 4)
	var n := Node3D.new()
	_root.add_child(n)
	n.transform = t
	var on := Kit.new(1)
	on.var_amt = 0.0
	on.ball(Kit.xf(Vector3(0, 0, 0.03)), Vector3.ONE * r, col, 8, 4)
	var mi := _mesh(n, on, true)
	Kit.halo(mi, Vector3(0, 0, 0.05), r * 9, Color(col.r, col.g, col.b, 0.5), LAYER)
	mi.visible = false
	lamps[lname] = mi


## Dark dial with glowing marks, readable in the gloom.
func _gauge(t: Transform3D, r: float, gname: String, red_from := 0.75) -> void:
	_k.tex = Kit.T_BRASS
	_k.lathe(t * Kit.xf(Vector3.ZERO, Vector3(H, 0, 0)), [Vector2(r * 1.25, -0.03), Vector2(r * 1.25, 0.03), Vector2(r * 1.1, 0.05), Vector2(r, 0.05), Vector2(r, 0.02)], 16, Kit.BRASS, false)
	_k.tex = Kit.T_PLAIN
	_k.lathe(t * Kit.xf(Vector3(0, 0, 0.012), Vector3(H, 0, 0)), [Vector2(r, 0), Vector2(r, 0.008)], 16, Color(0.10, 0.085, 0.07))
	for i in 6:
		var a := TAU * i / 6 + 0.3
		_k.tex = Kit.T_IRON
		_k.bolt(t * Kit.xf(Vector3(cos(a) * r * 1.17, sin(a) * r * 1.17, 0.036), Vector3(H, 0, 0)), r * 0.05)
	for i in 21:
		var f := i / 20.0
		var a := lerpf(-2.3, 2.3, f)
		var big := i % 5 == 0
		var c := Color(0.95, 0.12, 0.05) if f >= red_from else Color(0.95, 0.60, 0.20)
		_g.box(t * Kit.xf(Vector3(sin(a), cos(a), 0) * r * (0.84 if big else 0.88) + Vector3(0, 0, 0.022), Vector3(0, 0, -a)), Vector3(r * (0.05 if big else 0.025), r * (0.2 if big else 0.1), 0.001), c * (1.0 if big else 0.6))
	var nd := Node3D.new()
	_root.add_child(nd)
	nd.transform = t * Kit.xf(Vector3(0, 0, 0.03))
	var nk := Kit.new(4)
	nk.extrude(Transform3D.IDENTITY, PackedVector2Array([Vector2(-r * 0.05, -r * 0.2), Vector2(r * 0.05, -r * 0.2), Vector2(0, r * 0.78)]), 0.004, Color(1.0, 0.78, 0.40))
	_mesh(nd, nk, true)
	needles[gname] = nd


static func gauge_angle(v: float) -> float:
	return lerpf(2.3, -2.3, clampf(v, 0.0, 1.0))


func _spin_gear(pos: Vector3, rot: Vector3, r: float, w: float, teeth: int, ratio: float, col: Color, spokes := 4) -> Node3D:
	var n := _part(_root, pos, rot)
	var k := Kit.new(int(r * 1000), Kit.T_IRON, 1.6, 0.006)
	k.gear(Transform3D.IDENTITY, r, w, teeth, col, spokes)
	_mesh(n, k)
	spinners.append([n, ratio])
	return n


func _seat(sp: Vector3, sy: float) -> void:
	var k := _k
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(sp), [Vector2(0.22, 0), Vector2(0.2, 0.04), Vector2(0.07, 0.08), Vector2(0.06, sy - 0.08), Vector2(0.18, sy - 0.05)], 10, Kit.IRON)
	k.spring(sp + Vector3(0, sy * 0.45, 0), sp + Vector3(0, sy - 0.06, 0), 0.10, 0.012, 5)
	k.tex = Kit.T_LEATHER
	var lc := Color(0.40, 0.25, 0.17)
	k.loft(Kit.xf(sp + Vector3(0, sy, 0)), [[Vector3(0, -0.05, 0), 0.24, 0.22], [Vector3(0, 0.0, 0), 0.29, 0.27], [Vector3(0, 0.05, 0), 0.26, 0.24], [Vector3(0, 0.055, 0), 0.1, 0.1]], 10, lc)
	k.loft(Kit.xf(sp + Vector3(0, sy + 0.42, 0.29), Vector3(H - 0.12, 0, 0)), [[Vector3(0, -0.06, 0), 0.22, 0.24], [Vector3(0, 0, 0), 0.27, 0.29], [Vector3(0, 0.05, 0), 0.22, 0.24]], 10, lc)
	k.tex = Kit.T_IRON
	k.bent_pipe([sp + Vector3(0, sy - 0.05, 0.1), sp + Vector3(0, sy - 0.05, 0.38), sp + Vector3(0, sy + 0.4, 0.38)], 0.02, Kit.IRON)


# --------------------------------------------------------------- hull
func _build_shell() -> void:
	var k := _k
	# floor: tread plates over a dark bilge
	k.tex = Kit.T_IRON
	for x in 6:
		for z in 8:
			var p := Vector3(-2.5 + x, -0.05, -3.5 + z)
			k.boxp(p + Vector3(0, k.rng.randf_range(-0.012, 0.0), 0), Vector3(0.97, 0.1, 0.97), Kit.IRON * 0.75)
			for i in 3:
				for j in 3:
					k.box(Kit.xf(p + Vector3((i - 1) * 0.3, 0.052, (j - 1) * 0.3), Vector3(0, 0.785 if (i + j) % 2 else -0.785, 0)), Vector3(0.16, 0.008, 0.03), Kit.IRON * 0.9)
	k.tex = Kit.T_RUST
	for s in [-1, 1]:
		k.boxp(Vector3(s * 2.9, 1.25, 0), Vector3(0.1, 2.7, 7.4), Kit.RUST_DARK)
	k.boxp(Vector3(0, 1.25, 3.65), Vector3(5.8, 2.6, 0.1), Kit.RUST_DARK)
	k.boxp(Vector3(0, 0.45, -3.62), Vector3(5.8, 1.1, 0.1), Kit.RUST_DARK)
	k.box(Kit.xf(Vector3(0, 1.78, -3.27), Vector3(0.42, 0, 0)), Vector3(5.8, 1.7, 0.1), Kit.RUST_DARK)
	k.boxp(Vector3(-1.85, 2.6, -1.6), Vector3(2.2, 0.1, 4.2), Kit.RUST_DARK)
	k.boxp(Vector3(-1.78, 2.6, 2.95), Vector3(2.34, 0.1, 1.5), Kit.RUST_DARK)
	k.boxp(Vector3(-2.63, 2.6, 1.35), Vector3(0.64, 0.1, 1.7), Kit.RUST_DARK)
	k.boxp(Vector3(2.35, 2.6, 0), Vector3(1.1, 0.1, 7.4), Kit.RUST_DARK)
	k.boxp(Vector3(0.62, 2.6, 2.4), Vector3(2.46, 0.1, 2.6), Kit.RUST_DARK)
	k.boxp(Vector3(0.5, 2.6, -2.8), Vector3(2.7, 0.1, 1.8), Kit.RUST_DARK)
	# I-beam frames
	for z in [-2.55, -1.55, -0.55, 0.55, 1.75, 2.75]:
		for s in [-1, 1]:
			k.tex = Kit.T_RUST
			k.boxp(Vector3(s * 2.66, 1.25, z), Vector3(0.36, 2.6, 0.035), Kit.RUST)
			k.boxp(Vector3(s * 2.49, 1.25, z), Vector3(0.03, 2.6, 0.14), Kit.RUST * 1.1)
			for i in 7:
				k.tex = Kit.T_IRON
				k.bolt(Kit.xf(Vector3(s * 2.475, 0.25 + i * 0.34, z + 0.045), Vector3(0, 0, s * H)), 0.013)
			k.tex = Kit.T_RUST
			k.extrude(Kit.xf(Vector3(s * 2.45, 2.45, z)), PackedVector2Array([Vector2(0, 0.1), Vector2(-s * 0.5, 0.1), Vector2(0, -0.45)]), 0.03, Kit.RUST * 1.05)
		if absf(z + 0.5) > 1.2:
			var bx := 1.0 if z == 1.75 else 0.0  # stops short of the cupola
			k.boxp(Vector3(bx, 2.47, z), Vector3(5.2 - bx * 2.0, 0.2, 0.035), Kit.RUST)
			k.boxp(Vector3(bx, 2.38, z), Vector3(5.2 - bx * 2.0, 0.025, 0.13), Kit.RUST * 1.1)
	# machinery between the frames
	for a in [[-3.0, 0.85], [-2.05, 0.95], [-1.05, 0.95], [0.0, 1.05], [1.15, 1.15], [2.25, 0.95], [3.15, 0.75]]:
		for s in [-1, 1]:
			if s == 1 and a[0] > -0.5 and a[0] < 2.0:
				continue  # shell rack
			if s == -1 and a[0] > 0.9 and a[0] < 1.3:
				continue  # signal panel
			var t := Kit.xf(Vector3(s * 2.8, 1.3, a[0]), Vector3(0, -s * H, 0))
			Parts.greeble(k, _g, t, a[1] - 0.06, 2.1)
	Parts.greeble(k, _g, Kit.xf(Vector3(-1.4, 1.25, 3.56), Vector3(0, PI, 0)), 2.7, 2.1)
	Parts.greeble(k, _g, Kit.xf(Vector3(2.35, 1.6, 3.56), Vector3(0, PI, 0)), 0.9, 1.4)
	# turret ring with its internal gear, and the turret drum above it
	var c := Vector3(0.45, 2.48, -0.4)
	k.tex = Kit.T_IRON
	k.torus(Kit.xf(c, Vector3(H, 0, 0)), 1.42, 0.09, Kit.IRON, 32, 6)
	for i in 72:
		var a := TAU * i / 72
		k.box(Kit.xf(c + Vector3(cos(a) * 1.33, 0.02, sin(a) * 1.33), Vector3(0, -a, 0)), Vector3(0.09, 0.09, 0.055), Kit.STEEL * 0.8)
	k.tex = Kit.T_RUST
	for i in 16:
		var a := TAU * (i + 0.5) / 16
		var p := c + Vector3(cos(a), 0, sin(a)) * 1.48 + Vector3(0, 0.5, 0)
		k.box(Kit.xf(p, Vector3(0, -a, -0.14)), Vector3(0.06, 0.95, 0.62), Kit.RUST_DARK * 1.1)
		if i % 2 == 0:
			Parts.greeble(k, _g, Kit.xf(p - Vector3(cos(a), 0, sin(a)) * 0.05, Vector3(0, -a - H, 0)), 0.45, 0.62, 4)
	k.lathe(Kit.xf(c + Vector3(0, 0.98, 0)), [Vector2(1.5, 0), Vector2(1.5, 0.05)], 16, Kit.RUST_DARK)
	# hanging clutter
	k.tex = Kit.T_IRON
	k.chain(Vector3(-0.45, 2.4, 1.75), Vector3(-0.45, 1.75, 1.75), 0.0, 0.07)
	k.lathe(Kit.xf(Vector3(-0.45, 1.68, 1.75)), [Vector2(0.03, 0.08), Vector2(0.05, 0.02), Vector2(0.05, -0.06), Vector2(0.02, -0.09)], 6, Kit.STEEL)
	k.chain(Vector3(-2.3, 2.35, -1.5), Vector3(-0.9, 2.4, -1.5), 0.18, 0.06)
	k.chain(Vector3(0.9, 2.35, 1.75), Vector3(2.3, 2.3, 1.7), 0.22, 0.06)
	# cable looms along the roof corners
	k.tex = Kit.T_LEATHER
	for i in 6:
		var y := 2.36 - (i % 3) * 0.045
		for s in [-1, 1]:
			var x: float = s * (2.42 - (i / 3) * 0.05)
			for z in [[-3.1, -1.55], [-1.55, 0.55], [0.55, 1.75], [1.75, 3.4]]:
				k.cable(Vector3(x, y, z[0]), Vector3(x, y, z[1]), 0.03 + k.rng.randf() * 0.06, 0.028, [Kit.BLACK * 1.5, Color(0.3, 0.1, 0.07), Color(0.25, 0.22, 0.15)][i % 3], 6)
	# crates, blanket roll, helmet, mug, crew photo
	k.tex = Kit.T_WOOD
	for y in 3:
		k.boxp(Vector3(-2.05, 0.1 + y * 0.17, 2.95), Vector3(0.75, 0.15, 0.55), Kit.WOOD * (0.8 + 0.1 * y))
	k.boxp(Vector3(-0.75, 0.16, 3.1), Vector3(0.7, 0.32, 0.45), Kit.WOOD)
	k.tex = Kit.T_CLOTH
	k.lathe(Kit.xf(Vector3(-2.05, 0.68, 2.95), Vector3(0, 0, H)), [Vector2(0.12, -0.36), Vector2(0.15, -0.33), Vector2(0.15, 0.33), Vector2(0.12, 0.36)], 10, Color(0.42, 0.36, 0.26))
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(-0.75, 0.38, 3.08), Vector3(0.15, 0, 0.1)), [Vector2(0.17, -0.06), Vector2(0.155, 0.02), Vector2(0.11, 0.09), Vector2(0.03, 0.12)], 10, Kit.OLIVE)


# --------------------------------------------------------------- driver
func _build_driver() -> void:
	var k := _k
	_seat(Vector3(-1.45, 0, -2.13), 0.28)
	# armoured glass: a hooded casting with a live view of the street
	var vt := Kit.xf(Vector3(-1.45, 1.47, -3.2), Vector3(0.10, 0, 0))
	k.tex = Kit.T_PAINT
	var hc := Color(0.33, 0.29, 0.24)
	k.box(vt * Kit.xf(Vector3(0, 0.225, 0.05)), Vector3(1.02, 0.13, 0.34), hc)
	k.box(vt * Kit.xf(Vector3(0, -0.205, 0.0)), Vector3(1.02, 0.09, 0.24), hc)
	for s in [-1, 1]:
		k.box(vt * Kit.xf(Vector3(s * 0.46, 0, 0.02)), Vector3(0.11, 0.42, 0.28), hc)
		k.tex = Kit.T_IRON
		for y in [-0.12, 0.0, 0.12]:
			k.bolt(vt * Kit.xf(Vector3(s * 0.46, y, 0.16), Vector3(H, 0, 0)), 0.019)
		k.tex = Kit.T_PAINT
	k.tex = Kit.T_LEATHER
	k.bent_pipe([vt * Vector3(-0.42, 0.17, 0.23), vt * Vector3(0.42, 0.17, 0.23)], 0.035, Color(0.18, 0.13, 0.11))
	k.tex = Kit.T_IRON
	for s in [-1, 1]:
		k.box(vt * Kit.xf(Vector3(s * 0.135, 0, 0.0)), Vector3(0.022, 0.34, 0.05), Kit.IRON)
	visor_view = SubViewport.new()
	visor_view.size = Vector2i(256, 104)
	visor_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(visor_view)
	visor_cam = Camera3D.new()
	visor_cam.fov = 38
	visor_cam.far = 260
	visor_cam.cull_mask = 1
	visor_view.add_child(visor_cam)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.84, 0.33)
	glass.mesh = q
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/glass.gdshader")
	gm.set_shader_parameter("view", visor_view.get_texture())
	glass.material_override = gm
	add_child(glass)
	glass.transform = vt * Kit.xf(Vector3(0, 0, -0.02))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clickable(glass, "visor", Vector3(0.95, 0.45, 0.3))
	# instrument bank under the glass
	var pt := Kit.xf(Vector3(-1.45, 1.06, -3.06), Vector3(-0.42, 0, 0))
	k.tex = Kit.T_PAINT
	k.box(pt * Kit.xf(Vector3(0, 0, -0.05)), Vector3(1.15, 0.38, 0.1), Color(0.25, 0.23, 0.20))
	Parts.bolts(k, pt, 1.15, 0.38)
	_gauge(pt * Kit.xf(Vector3(0, 0.0, 0.01)), 0.135, "drv_pressure")
	_gauge(pt * Kit.xf(Vector3(-0.33, 0.02, 0.01)), 0.095, "drv_speed", 0.9)
	_gauge(pt * Kit.xf(Vector3(0.33, 0.02, 0.01)), 0.095, "drv_hull", 2.0)
	_label("PRESSÃO", pt * Vector3(0, -0.075, 0.034), Vector3(-0.42, 0, 0), 0.04)
	_label("VELOC", pt * Vector3(-0.33, -0.038, 0.034), Vector3(-0.42, 0, 0), 0.032)
	_label("CASCO", pt * Vector3(0.33, -0.038, 0.034), Vector3(-0.42, 0, 0), 0.032)
	Parts.switches(k, _g, Kit.xf(Vector3(-1.45, 0.72, -2.98), Vector3(-0.6, 0, 0)), 1.0, 0.24)
	# order lamps over the hood
	var names := ["sig_fwd", "sig_stop", "sig_left", "sig_right"]
	var texts := ["AVANÇAR", "PARAR", "ESQ", "DIR"]
	var cols := [Color(0.45, 1, 0.35), Color(1, 0.16, 0.06), Color(1, 0.62, 0.15), Color(1, 0.62, 0.15)]
	k.tex = Kit.T_RUST
	k.boxp(Vector3(-1.45, 1.86, -3.02), Vector3(1.05, 0.15, 0.08), Kit.RUST * 0.8)
	for i in 4:
		var x := -1.45 + (i - 1.5) * 0.25
		_lamp(Kit.xf(Vector3(x, 1.88, -2.98)), "drv_" + names[i], cols[i], 0.026)
		_label(texts[i], Vector3(x, 1.81, -2.975), Vector3.ZERO, 0.035, Color(0.85, 0.7, 0.45))
	# track levers in toothed quadrants
	lever_l = _lever(Vector3(-1.86, 0.16, -2.72), "lever_l")
	lever_r = _lever(Vector3(-1.04, 0.16, -2.72), "lever_r")
	# side cheeks full of machinery, angled towards the driver
	Parts.greeble(k, _g, Kit.xf(Vector3(-2.35, 1.25, -2.98), Vector3(0, 0.75, 0)), 0.62, 1.5)
	Parts.greeble(k, _g, Kit.xf(Vector3(-0.55, 1.25, -3.05), Vector3(0, -0.7, 0)), 0.60, 1.6)
	# transmission with exposed gears on the right
	k.tex = Kit.T_IRON
	k.boxp(Vector3(-0.38, 0.35, -2.45), Vector3(0.36, 0.7, 0.9), Kit.IRON * 0.9)
	Parts.bolts(k, Kit.xf(Vector3(-0.57, 0.35, -2.45), Vector3(0, -H, 0)), 0.9, 0.7, 0.018)
	_spin_gear(Vector3(-0.62, 0.62, -2.42), Vector3(0, H, 0), 0.24, 0.05, 22, 1.0, Kit.RUST * 1.25)
	_spin_gear(Vector3(-0.62, 0.36, -2.16), Vector3(0, H, 0), 0.145, 0.05, 13, -1.69, Kit.BRASS)
	# overhead: gear train and a spring bank
	_spin_gear(Vector3(-2.02, 2.1, -2.72), Vector3(0.2, 0, 0), 0.2, 0.05, 18, -0.7, Kit.RUST * 1.2)
	_spin_gear(Vector3(-1.72, 2.2, -2.70), Vector3(0.2, 0, 0), 0.12, 0.05, 11, 1.15, Kit.STEEL)
	for i in 5:
		Parts.piston(k, Kit.xf(Vector3(-1.35 + i * 0.13, 2.16, -2.95), Vector3(0.3, 0, 0)), 0.34, 0.035)
	var seat := _part(self, Vector3(-1.45, 0.6, -2.0))
	_clickable(seat, "seat_driver", Vector3(0.7, 1.2, 0.7))


func _lever(pos: Vector3, cname: String) -> Node3D:
	var k := _k
	k.tex = Kit.T_IRON
	for s in [-1, 1]:
		k.gear(Kit.xf(pos + Vector3(s * 0.05, 0, 0), Vector3(0, H, 0)), 0.2, 0.018, 34, Kit.IRON)
	k.boxp(pos + Vector3(0, -0.1, 0), Vector3(0.2, 0.2, 0.4), Kit.RUST_DARK)
	var piv := _part(self, pos)
	var b := Kit.new(6, Kit.T_IRON, 2.0, 0.006)
	b.extrude(Kit.xf(Vector3(0, 0.3, 0), Vector3(0, H, 0)), PackedVector2Array([Vector2(-0.035, -0.3), Vector2(0.035, -0.3), Vector2(0.02, 0.33), Vector2(-0.02, 0.33)]), 0.03, Kit.STEEL)
	b.pipe([Vector3(0, 0.12, 0.045), Vector3(0, 0.6, 0.035)], 0.008, Kit.STEEL)
	b.spring(Vector3(0, 0.2, 0.045), Vector3(0, 0.36, 0.042), 0.018, 0.004, 7)
	b.tex = Kit.T_BRASS
	b.box(Kit.xf(Vector3(0, 0.62, 0.05), Vector3(0.25, 0, 0)), Vector3(0.022, 0.15, 0.012), Kit.BRASS)
	b.tex = Kit.T_PAINT
	b.lathe(Kit.xf(Vector3(0, 0.62, 0)), [Vector2(0.022, 0), Vector2(0.036, 0.015), Vector2(0.03, 0.05), Vector2(0.034, 0.11), Vector2(0.04, 0.16), Vector2(0.03, 0.195), Vector2(0.008, 0.205)], 9, Kit.RED)
	_mesh(piv, b)
	_clickable(piv, cname, Vector3(0.24, 0.6, 0.28), Vector3(0, 0.55, 0))
	return piv


# --------------------------------------------------------------- gunner
func _wheel(pos: Vector3, rot: Vector3, r: float, cname: String) -> Node3D:
	var piv := _part(_root, pos, rot)
	var k := Kit.new(7, Kit.T_IRON, 1.8, 0.006)
	k.torus(Transform3D.IDENTITY, r, r * 0.085, Kit.STEEL * 0.95, 22, 7)
	for i in 5:
		var a := TAU * i / 5
		k.extrude(Transform3D(Basis(Vector3(0, 0, 1), a - H), Vector3.ZERO), PackedVector2Array([Vector2(-r * 0.09, 0), Vector2(r * 0.09, 0), Vector2(r * 0.055, r * 0.96), Vector2(-r * 0.055, r * 0.96)]), r * 0.07, Kit.IRON * 1.15)
	k.lathe(Kit.xf(Vector3.ZERO, Vector3(H, 0, 0)), [Vector2(r * 0.24, -0.03), Vector2(r * 0.24, 0.02), Vector2(r * 0.14, 0.035), Vector2(r * 0.13, 0.055)], 10, Kit.IRON)
	k.bolt(Kit.xf(Vector3(0, 0, 0.05), Vector3(H, 0, 0)), r * 0.09)
	k.tex = Kit.T_WOOD
	k.lathe(Kit.xf(Vector3(r, 0, 0.02), Vector3(H, 0, 0)), [Vector2(0.014, 0), Vector2(0.024, 0.02), Vector2(0.021, 0.07), Vector2(0.026, 0.12), Vector2(0.01, 0.13)], 8, Kit.WOOD * 1.2)
	_mesh(piv, k)
	_clickable(piv, cname, Vector3(r * 2.4, r * 2.4, 0.25))
	var t := Kit.xf(pos, rot)
	_k.tex = Kit.T_IRON
	_k.pipe([t * Vector3(0, 0, 0), t * Vector3(0, 0, -0.4)], 0.028, Kit.STEEL)
	return piv


func _build_gunner() -> void:
	var k := _k
	_seat(Vector3(1.45, 0, -1.12), 0.32)
	# checker-plate platform on four legs
	k.tex = Kit.T_IRON
	k.boxp(Vector3(1.45, -0.02, -1.15), Vector3(1.15, 0.05, 1.35), Kit.IRON * 0.9)
	for x in [0.93, 1.97]:
		for z in [-1.75, -0.52]:
			k.rod(Vector3(x, -0.02, z), Vector3(x, -0.62, z), 0.035, Kit.IRON)
	k.tex = Kit.T_PAINT
	k.bent_pipe([Vector3(0.93, 0.0, -0.50), Vector3(0.93, 0.62, -0.50), Vector3(0.93, 0.62, -1.0), Vector3(0.93, 0.0, -1.0)], 0.018, Color(0.5, 0.4, 0.14))
	k.tex = Kit.T_RUST
	k.boxp(Vector3(1.45, -0.13, -0.49), Vector3(1.15, 0.18, 0.04), Kit.RUST)
	_coax_inside()
	# sight: heavy tube with rubber eyepiece
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(1.4, 1.36, -1.95), Vector3(-H, 0, 0)), [Vector2(0.05, 0.75), Vector2(0.075, 0.73), Vector2(0.075, 0.45), Vector2(0.10, 0.44), Vector2(0.10, 0.2), Vector2(0.07, 0.19), Vector2(0.07, -0.12), Vector2(0.09, -0.13), Vector2(0.09, -0.22)], 12, Kit.IRON * 0.9)
	k.tex = Kit.T_LEATHER
	k.lathe(Kit.xf(Vector3(1.4, 1.36, -1.73), Vector3(H, 0, 0)), [Vector2(0.07, 0), Vector2(0.095, 0.02), Vector2(0.10, 0.07), Vector2(0.075, 0.085), Vector2(0.055, 0.03)], 12, Color(0.14, 0.11, 0.10), false)
	var eye := MeshInstance3D.new()
	var eq := QuadMesh.new()
	eq.size = Vector2(0.13, 0.13)
	eye.mesh = eq
	var em := ShaderMaterial.new()
	em.shader = load("res://shaders/glass.gdshader")
	em.set_shader_parameter("view", visor_view.get_texture())
	em.set_shader_parameter("round_", 1.0)
	eye.material_override = em
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(eye)
	eye.position = Vector3(1.4, 1.36, -1.70)
	k.tex = Kit.T_PAINT
	k.boxp(Vector3(1.4, 1.52, -1.95), Vector3(0.14, 0.16, 0.2), Color(0.3, 0.26, 0.2))
	k.tex = Kit.T_IRON
	k.rod(Vector3(1.4, 1.55, -1.95), Vector3(1.4, 2.4, -1.95), 0.05, Kit.IRON)
	# gear case behind the wheels, open so the train shows
	k.tex = Kit.T_RUST
	k.boxp(Vector3(1.45, 0.85, -2.25), Vector3(1.25, 0.95, 0.3), Kit.RUST_DARK)
	Parts.bolts(k, Kit.xf(Vector3(1.45, 0.85, -2.1)), 1.25, 0.95, 0.02)
	Parts.switches(k, _g, Kit.xf(Vector3(1.4, 0.62, -2.07)), 0.5, 0.26)
	wheel_trav = _wheel(Vector3(1.02, 0.98, -1.72), Vector3(-0.12, 0.1, 0), 0.215, "wheel_trav")
	wheel_elev = _wheel(Vector3(1.86, 1.02, -1.60), Vector3(-0.05, -0.65, 0), 0.18, "wheel_elev")
	gears.GearTrav = _spin_gear(Vector3(1.02, 0.98, -2.04), Vector3.ZERO, 0.2, 0.05, 20, 0.0, Kit.BRASS)
	gears.GearTrav2 = _spin_gear(Vector3(1.30, 0.86, -2.04), Vector3.ZERO, 0.11, 0.05, 11, 0.0, Kit.STEEL)
	gears.GearElev = _spin_gear(Vector3(1.72, 0.95, -2.04), Vector3.ZERO, 0.23, 0.05, 23, 0.0, Kit.RUST * 1.2)
	var scope := _part(_root, Vector3(1.4, 1.36, -1.75))
	_clickable(scope, "scope", Vector3(0.3, 0.3, 0.4))
	trigger = _part(_root, Vector3(1.42, 0.86, -1.95))
	var tk := Kit.new(9, Kit.T_PAINT, 2.0, 0.006)
	tk.lathe(Kit.xf(Vector3(0, 0.0, 0.0), Vector3(0.7, 0, 0)), [Vector2(0.018, 0), Vector2(0.016, 0.18), Vector2(0.03, 0.19), Vector2(0.045, 0.23), Vector2(0.03, 0.265)], 9, Kit.RED * 1.1)
	_mesh(trigger, tk)
	_clickable(trigger, "trigger", Vector3(0.18, 0.35, 0.35), Vector3(0, 0.1, 0.1))
	_label("FOGO", Vector3(1.42, 0.765, -2.06), Vector3.ZERO, 0.06, Color(1.0, 0.25, 0.1))
	k.tex = Kit.T_PAINT
	k.boxp(Vector3(1.4, 1.76, -1.92), Vector3(0.66, 0.26, 0.08), Color(0.24, 0.21, 0.18))
	Parts.bolts(k, Kit.xf(Vector3(1.4, 1.76, -1.88)), 0.66, 0.26, 0.01, 0.025)
	_gauge(Kit.xf(Vector3(1.4, 1.76, -1.87)), 0.09, "bearing", 2.0)
	_lamp(Kit.xf(Vector3(1.17, 1.79, -1.88)), "gun_ready", Color(0.45, 1.0, 0.35), 0.024)
	_lamp(Kit.xf(Vector3(1.63, 1.79, -1.88)), "gun_fire", Color(1.0, 0.16, 0.06), 0.024)
	_label("PRONTO", Vector3(1.17, 1.72, -1.875), Vector3.ZERO, 0.035)
	_label("ALVO", Vector3(1.4, 1.73, -1.845), Vector3.ZERO, 0.03)
	_label("FOGO", Vector3(1.63, 1.72, -1.875), Vector3.ZERO, 0.035)
	var seat := _part(_root, Vector3(1.45, 0.6, -0.95))
	_clickable(seat, "seat_gunner", Vector3(0.6, 1.2, 0.6))


static func shell_kit(he: bool) -> Kit:
	var k := Kit.new(12, Kit.T_BRASS, 1.6, 0.006)
	var t := Kit.xf(Vector3.ZERO, Vector3(0, 0, H))
	k.lathe(t, [Vector2(0.078, -0.30), Vector2(0.078, -0.285), Vector2(0.068, -0.28), Vector2(0.072, -0.26), Vector2(0.066, 0.12), Vector2(0.056, 0.17)], 10, Kit.BRASS)
	k.tex = Kit.T_PAINT
	var c := Color(0.42, 0.40, 0.28) if he else Color(0.20, 0.19, 0.18)
	k.lathe(t, [Vector2(0.056, 0.17), Vector2(0.055, 0.29), Vector2(0.044, 0.38), Vector2(0.022, 0.46), Vector2(0.004, 0.49)], 10, c)
	k.lathe(t, [Vector2(0.058, 0.22), Vector2(0.058, 0.25)], 10, Kit.RED if he else Kit.CREAM)
	return k


func _build_gun_and_rack() -> void:
	var k := _k
	var x := 0.45
	# barrel sleeve through the mantlet
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(x, 1.55, 0), Vector3(-H, 0, 0)), [Vector2(0.16, 3.3), Vector2(0.17, 2.4), Vector2(0.24, 2.39), Vector2(0.24, 2.1), Vector2(0.19, 2.09), Vector2(0.21, 0.72), Vector2(0.27, 0.7)], 14, Kit.IRON * 0.95)
	k.tex = Kit.T_PAINT
	k.lathe(Kit.xf(Vector3(x, 1.55, -2.45), Vector3(-H, 0, 0)), [Vector2(0.62, 0.0), Vector2(0.62, 0.12), Vector2(0.4, 0.3), Vector2(0.3, 0.34)], 12, Color(0.32, 0.28, 0.22))
	for i in 8:
		var a := TAU * i / 8
		k.tex = Kit.T_IRON
		k.bolt(Kit.xf(Vector3(x + cos(a) * 0.54, 1.55 + sin(a) * 0.54, -2.45), Vector3(H, 0, 0)), 0.03)
	# breech ring: chamfered block
	k.tex = Kit.T_IRON
	var bp := PackedVector2Array([Vector2(-0.3, -0.18), Vector2(-0.2, -0.28), Vector2(0.2, -0.28), Vector2(0.3, -0.18), Vector2(0.3, 0.18), Vector2(0.2, 0.28), Vector2(-0.2, 0.28), Vector2(-0.3, 0.18)])
	k.extrude(Kit.xf(Vector3(x, 1.55, -0.22)), bp, 0.95, Kit.IRON * 1.05)
	k.lathe(Kit.xf(Vector3(x, 1.55, 0.2), Vector3(H, 0, 0)), [Vector2(0.19, 0.0), Vector2(0.19, 0.075), Vector2(0.115, 0.075), Vector2(0.09, -0.2)], 16, Kit.STEEL * 1.05, false)
	k.lathe(Kit.xf(Vector3(x, 1.55, 0.25), Vector3(H, 0, 0)), [Vector2(0.10, 0), Vector2(0.10, 0.004)], 16, Kit.BLACK * 0.4)
	for i in 10:
		var a := TAU * i / 10
		k.bolt(Kit.xf(Vector3(x + cos(a) * 0.155, 1.55 + sin(a) * 0.155, 0.275), Vector3(H, 0, 0)), 0.011)
	# recoil cylinders with springs above
	for s in [-1, 1]:
		k.lathe(Kit.xf(Vector3(x + s * 0.15, 1.95, -0.6), Vector3(-H, 0, 0)), [Vector2(0.055, -0.55), Vector2(0.075, -0.53), Vector2(0.075, 0.1), Vector2(0.09, 0.11), Vector2(0.09, 0.16)], 10, Kit.IRON)
		k.lathe(Kit.xf(Vector3(x + s * 0.15, 1.95, -0.6), Vector3(-H, 0, 0)), [Vector2(0.028, 0.1), Vector2(0.028, 1.4)], 8, Kit.STEEL * 1.2)
		k.spring(Vector3(x + s * 0.15, 1.95, -0.78), Vector3(x + s * 0.15, 1.95, -1.9), 0.06, 0.012, 13, Kit.STEEL)
	k.tex = Kit.T_RUST
	k.boxp(Vector3(x, 1.95, -0.1), Vector3(0.52, 0.2, 0.05), Kit.RUST)
	k.boxp(Vector3(x, 1.95, -1.95), Vector3(0.52, 0.22, 0.06), Kit.RUST)
	# trunnion arms hanging from the ring
	for s in [-1, 1]:
		k.extrude(Kit.xf(Vector3(x + s * 0.36, 1.95, -0.7), Vector3(0, H, 0)), PackedVector2Array([Vector2(-0.35, 0.5), Vector2(0.35, 0.5), Vector2(0.12, -0.5), Vector2(-0.12, -0.5)]), 0.05, Kit.RUST * 1.1)
		Parts.flange(k, Kit.xf(Vector3(x + s * 0.385, 1.55, -0.7), Vector3(0, s * H, 0)), 0.11)
	# elevation sector: big toothed arc under the cradle
	k.tex = Kit.T_IRON
	for i in 17:
		var a := -H - 0.75 + i * 0.094
		k.box(Kit.xf(Vector3(x + 0.18, 1.55 + sin(a) * 0.72, -0.7 + cos(a) * 0.72), Vector3(-a, 0, 0)), Vector3(0.05, 0.05, 0.04), Kit.STEEL)
		k.box(Kit.xf(Vector3(x + 0.18, 1.55 + sin(a) * 0.64, -0.7 + cos(a) * 0.64), Vector3(-a, 0, 0)), Vector3(0.05, 0.07, 0.12), Kit.IRON)
	gears.GearElev2 = _spin_gear(Vector3(x + 0.18, 0.76, -0.7), Vector3(0, H, 0), 0.085, 0.07, 10, 0.0, Kit.BRASS, 0)
	# recoil guard rails, padded
	k.tex = Kit.T_PAINT
	for s in [-1, 1]:
		k.bent_pipe([Vector3(x + s * 0.36, 1.36, -0.1), Vector3(x + s * 0.36, 1.36, 0.78), Vector3(x + s * 0.36, 1.74, 0.78), Vector3(x + s * 0.36, 1.74, -0.1)], 0.02, Color(0.5, 0.4, 0.14))
	k.tex = Kit.T_LEATHER
	k.boxp(Vector3(x, 1.18, 0.55), Vector3(0.5, 0.06, 0.45), Color(0.3, 0.2, 0.14), Vector3(0.15, 0, 0))
	breech_door = _part(self, Vector3(x, 1.3, 0.31))
	var dk := Kit.new(13, Kit.T_IRON, 1.6)
	dk.extrude(Transform3D.IDENTITY, PackedVector2Array([Vector2(-0.17, -0.1), Vector2(0.17, -0.1), Vector2(0.17, 0.08), Vector2(0.1, 0.13), Vector2(-0.1, 0.13), Vector2(-0.17, 0.08)]), 0.07, Kit.STEEL)
	dk.tex = Kit.T_BRASS
	dk.lathe(Kit.xf(Vector3(0.19, 0, 0.02), Vector3(0, 0, -H)), [Vector2(0.015, 0), Vector2(0.015, 0.14), Vector2(0.028, 0.16), Vector2(0.02, 0.2)], 8, Kit.BRASS)
	_mesh(breech_door, dk)
	var breech := _part(self, Vector3(x, 1.55, 0.35))
	_clickable(breech, "breech", Vector3(0.6, 0.6, 0.5))
	breech_shell = _part(self, Vector3(x, 1.55, 0.35), Vector3(0, -H, 0))
	_mesh(breech_shell, shell_kit(false))
	breech_shell.visible = false
	# shell rack: cradle of tubes
	k.tex = Kit.T_RUST
	k.boxp(Vector3(2.78, 1.1, 0.6), Vector3(0.05, 1.5, 2.25), Kit.RUST_DARK)
	for z in [-0.5, 1.7]:
		k.boxp(Vector3(2.5, 1.05, z), Vector3(0.5, 1.5, 0.05), Kit.RUST)
	for i in 8:
		var n := _part(self, Vector3(2.5, 1.36, -0.34 + i * 0.27))
		_rack_slot(n, false)
		shells_ap.append(n)
	for i in 6:
		var n := _part(self, Vector3(2.5, 0.84, -0.24 + i * 0.33))
		_rack_slot(n, true)
		shells_he.append(n)
	for y in [1.62, 1.1, 0.55]:
		k.tex = Kit.T_IRON
		k.boxp(Vector3(2.27, y, 0.6), Vector3(0.05, 0.05, 2.2), Kit.IRON)
	k.tex = Kit.T_LEATHER
	for i in 4:
		k.boxp(Vector3(2.235, 1.1, -0.2 + i * 0.53), Vector3(0.012, 1.0, 0.05), Color(0.35, 0.22, 0.14))
	_clickable(_part(self, Vector3(2.45, 1.36, 0.6)), "rack_ap", Vector3(0.5, 0.4, 2.2))
	_clickable(_part(self, Vector3(2.45, 0.84, 0.6)), "rack_he", Vector3(0.5, 0.4, 2.2))
	k.tex = Kit.T_PAINT
	k.boxp(Vector3(2.5, 1.98, 0.6), Vector3(0.1, 0.24, 1.1), Color(0.18, 0.16, 0.14))
	Parts.bolts(k, Kit.xf(Vector3(2.45, 1.98, 0.6), Vector3(0, -H, 0)), 1.1, 0.24, 0.012)
	ammo_label = _label("PERF 00 EXPL 00", Vector3(2.44, 1.98, 0.6), Vector3(0, -H, 0), 0.15, Color(1.0, 0.48, 0.10))


func _rack_slot(n: Node3D, he: bool) -> void:
	_k.tex = Kit.T_IRON
	_k.lathe(Kit.xf(n.position, Vector3(0, 0, H)), [Vector2(0.105, -0.2), Vector2(0.105, 0.22), Vector2(0.088, 0.22), Vector2(0.088, -0.18)], 10, Kit.IRON * 0.8, false)
	var h := _part(n, Vector3(-0.02, 0, 0), Vector3(0, PI, 0))
	_mesh(h, shell_kit(he))


# --------------------------------------------------------------- commander
func _build_commander() -> void:
	var k := _k
	_seat(Vector3(-1.45, 0.28, 1.52), 0.40)
	k.tex = Kit.T_IRON
	# periscope
	k.lathe(Kit.xf(Vector3(-1.45, 2.2, 1.02)), [Vector2(0.11, -0.12), Vector2(0.11, 0.1), Vector2(0.17, 0.12), Vector2(0.17, 0.3)], 12, Kit.IRON)
	peri_tube = _part(_root, Vector3(-1.45, 1.88, 1.02))
	var pk := Kit.new(52, Kit.T_IRON, 1.6)
	pk.lathe(Kit.xf(Vector3(0, 0.12, 0)), [Vector2(0.09, -0.1), Vector2(0.075, 0.25)], 12, Kit.STEEL * 0.9)
	pk.tex = Kit.T_PAINT
	pk.boxp(Vector3(0, -0.03, 0), Vector3(0.27, 0.19, 0.2), Color(0.3, 0.27, 0.21))
	for s in [-1, 1]:
		pk.tex = Kit.T_LEATHER
		pk.lathe(Kit.xf(Vector3(s * 0.065, -0.02, 0.1), Vector3(H, 0, 0)), [Vector2(0.045, 0), Vector2(0.055, 0.05), Vector2(0.045, 0.06), Vector2(0.03, 0.01)], 10, Kit.BLACK * 2, false)
		pk.tex = Kit.T_BRASS
		pk.bent_pipe([Vector3(s * 0.13, -0.05, 0), Vector3(s * 0.24, -0.05, 0), Vector3(s * 0.25, -0.17, 0.02)], 0.014, Kit.BRASS)
		pk.tex = Kit.T_WOOD
		pk.lathe(Kit.xf(Vector3(s * 0.25, -0.2, 0.02)), [Vector2(0.02, -0.06), Vector2(0.026, 0), Vector2(0.02, 0.06)], 8, Kit.WOOD)
	pk.tex = Kit.T_IRON
	Parts.bolts(pk, Kit.xf(Vector3(0, -0.03, 0.1)), 0.27, 0.19, 0.009, 0.02)
	_mesh(peri_tube, pk)
	_clickable(peri_tube, "periscope", Vector3(0.6, 0.4, 0.4))
	# plotting table
	var tt := Kit.xf(Vector3(-1.45, 0.98, 0.52), Vector3(0.42, 0, 0))
	k.tex = Kit.T_WOOD
	k.box(tt, Vector3(1.42, 0.05, 0.98), Kit.WOOD)
	k.tex = Kit.T_BRASS
	for s in [-1, 1]:
		k.box(tt * Kit.xf(Vector3(s * 0.7, 0.03, 0)), Vector3(0.035, 0.06, 0.98), Kit.BRASS * 0.8)
		k.box(tt * Kit.xf(Vector3(0, 0.03, s * 0.48)), Vector3(1.42, 0.06, 0.035), Kit.BRASS * 0.8)
	k.tex = Kit.T_IRON
	for s in [-1, 1]:
		# the map table swings from the roof and rests on the tower
		k.rod(Vector3(-1.45 + s * 0.66, 1.17, 0.12), Vector3(-1.45 + s * 0.66, 1.5, 0.12), 0.018, Kit.STEEL)
		k.rod(Vector3(-1.45 + s * 0.6, 0.80, 0.85), Vector3(-1.45 + s * 0.6, 0.22, 0.95), 0.022, Kit.IRON)
	# brass dividers and pencil on the map
	k.tex = Kit.T_BRASS
	k.box(tt * Kit.xf(Vector3(0.42, 0.035, 0.2), Vector3(0, 0.5, 0)), Vector3(0.01, 0.01, 0.2), Kit.BRASS)
	k.box(tt * Kit.xf(Vector3(0.46, 0.035, 0.2), Vector3(0, 0.95, 0)), Vector3(0.01, 0.01, 0.2), Kit.BRASS)
	k.tex = Kit.T_PAINT
	k.box(tt * Kit.xf(Vector3(-0.45, 0.036, 0.25), Vector3(0, 1.1, 0)), Vector3(0.012, 0.012, 0.17), Kit.RED)
	# order telegraph
	var st := Kit.xf(Vector3(-2.44, 1.04, 1.15), Vector3(0, H, 0))
	k.tex = Kit.T_PAINT
	k.box(st * Kit.xf(Vector3(0, 0, -0.1)), Vector3(0.82, 0.62, 0.22), Color(0.27, 0.23, 0.18))
	Parts.bolts(k, st * Kit.xf(Vector3(0, 0, 0.01)), 0.82, 0.62, 0.016)
	Parts.greeble(k, _g, Kit.xf(Vector3(-2.7, 0.45, 1.15), Vector3(0, H, 0)), 1.0, 0.5)
	Parts.greeble(k, _g, Kit.xf(Vector3(-2.7, -0.4, 1.15), Vector3(0, H, 0)), 1.0, 0.9)
	var names := ["sig_fwd", "sig_stop", "sig_left", "sig_right", "sig_fire"]
	var labels := ["AVANÇAR", "PARAR", "ESQ", "DIR", "FOGO"]
	var cols := [Color(0.24, 0.42, 0.18), Color(0.6, 0.12, 0.07), Color(0.62, 0.42, 0.12), Color(0.62, 0.42, 0.12), Color(0.75, 0.1, 0.05)]
	for i in 5:
		var p := Vector3([-0.25, 0.0, -0.25, 0.0, 0.26][i], [0.13, 0.13, -0.13, -0.13, 0.0][i], 0.01)
		var big: float = 1.5 if i == 4 else 1.0
		var b := Node3D.new()
		_root.add_child(b)
		b.transform = st * Kit.xf(p)
		k.tex = Kit.T_BRASS
		k.lathe(b.transform * Kit.xf(Vector3.ZERO, Vector3(H, 0, 0)), [Vector2(0.068 * big, 0), Vector2(0.068 * big, 0.015), Vector2(0.052 * big, 0.02)], 12, Kit.BRASS)
		var bk := Kit.new(60 + i, Kit.T_PAINT, 1.6)
		bk.lathe(Kit.xf(Vector3.ZERO, Vector3(H, 0, 0)), [Vector2(0.048 * big, 0), Vector2(0.048 * big, 0.04), Vector2(0.04 * big, 0.055), Vector2(0.01, 0.06)], 12, cols[i])
		_mesh(b, bk)
		_clickable(b, names[i], Vector3(0.18, 0.18, 0.14))
		_label(labels[i], Vector3(0, -0.095 * big, 0.004), Vector3.ZERO, 0.05, Color(1.0, 0.68, 0.25), b)
	# map
	map_viewport = SubViewport.new()
	map_viewport.size = Vector2i(384, 288)
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_root.add_child(map_viewport)
	map_draw = preload("res://scripts/map_draw.gd").new()
	map_draw.size = Vector2(384, 288)
	map_viewport.add_child(map_draw)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.34, 0.9)
	quad.mesh = qm
	var mm := ShaderMaterial.new()
	mm.shader = load("res://shaders/paper.gdshader")
	mm.set_shader_parameter("page", map_viewport.get_texture())
	quad.material_override = mm
	_root.add_child(quad)
	quad.transform = tt * Kit.xf(Vector3(0, 0.028, 0), Vector3(-H, 0, 0))
	_clickable(_part(_root, tt.origin), "map", Vector3(1.3, 0.3, 0.9))
	var seat := _part(_root, Vector3(-1.45, 1.0, 1.7))
	_clickable(seat, "seat_commander", Vector3(0.7, 1.0, 0.7))


## The captain's tower: a plated locker with rungs, and the cupola above it.
func _build_tower() -> void:
	var k := _k
	k.tex = Kit.T_RUST
	k.boxp(Vector3(-1.45, 0.64, 1.62), Vector3(1.5, 1.28, 1.5), Kit.RUST_DARK * 1.1)
	k.tex = Kit.T_IRON
	k.boxp(Vector3(-1.45, 1.30, 1.62), Vector3(1.6, 0.05, 1.6), Kit.IRON)
	Parts.bolts(k, Kit.xf(Vector3(-0.70, 0.64, 1.62), Vector3(0, H, 0)), 1.5, 1.24, 0.016)
	Parts.greeble(k, _g, Kit.xf(Vector3(-0.72, 0.62, 1.95), Vector3(0, H, 0)), 0.75, 1.0)
	Parts.greeble(k, _g, Kit.xf(Vector3(-1.45, 0.62, 0.89), Vector3(0, PI, 0)), 1.3, 1.0)
	for i in 4:
		var y := 0.28 + i * 0.29
		k.bent_pipe([Vector3(-0.70, y, 1.02), Vector3(-0.59, y, 1.02), Vector3(-0.59, y, 1.40), Vector3(-0.70, y, 1.40)], 0.016, Kit.STEEL)
	k.bent_pipe([Vector3(-0.68, 1.3, 1.0), Vector3(-0.68, 1.95, 1.0), Vector3(-0.68, 1.95, 1.5), Vector3(-0.68, 1.3, 1.5)], 0.02, Color(0.5, 0.4, 0.14))
	# cupola drum: plates between vision blocks, looking out all round
	var c := CUPOLA
	k.tex = Kit.T_IRON
	k.torus(Kit.xf(c, Vector3(H, 0, 0)), 0.86, 0.055, Kit.IRON, 24, 6)
	k.lathe(Kit.xf(c), [Vector2(0.86, 0.02), Vector2(1.28, 0.02), Vector2(1.28, 0.06), Vector2(0.86, 0.06)], 20, Kit.RUST_DARK, false)
	for i in 14:
		var a := TAU * i / 14
		var d := Vector3(sin(a), 0, -cos(a))
		var t := Kit.xf(c + d * 0.86, Vector3(0, -a, 0))
		var window := i in [0, 2, 3, 11, 12, 5, 9]
		k.tex = Kit.T_RUST
		if window:
			k.box(t * Kit.xf(Vector3(0, 0.12, 0)), Vector3(0.40, 0.18, 0.06), Kit.RUST)
			k.box(t * Kit.xf(Vector3(0, 0.70, 0)), Vector3(0.40, 0.66, 0.06), Kit.RUST)
			k.tex = Kit.T_PAINT
			for s in [-1, 1]:
				k.box(t * Kit.xf(Vector3(s * 0.16, 0.29, 0.03)), Vector3(0.07, 0.20, 0.14), Color(0.33, 0.29, 0.24))
			for y in [0.205, 0.375]:
				k.box(t * Kit.xf(Vector3(0, y, 0.03)), Vector3(0.38, 0.045, 0.15), Color(0.33, 0.29, 0.24))
			var q := QuadMesh.new()
			q.size = Vector2(0.25, 0.13)
			var gm := ShaderMaterial.new()
			gm.shader = load("res://shaders/glass.gdshader")
			gm.set_shader_parameter("view", visor_view.get_texture())
			var pane := MeshInstance3D.new()
			pane.mesh = q
			pane.material_override = gm
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(pane)
			pane.transform = t * Kit.xf(Vector3(0, 0.29, 0.04))
		else:
			k.box(t * Kit.xf(Vector3(0, 0.52, 0)), Vector3(0.40, 1.02, 0.06), Kit.RUST_DARK * 1.2)
			Parts.greeble(k, _g, t * Kit.xf(Vector3(0, 0.45, 0.04)), 0.30, 0.6, 3)
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(c + Vector3(0, 1.0, 0)), [Vector2(0.02, 0.10), Vector2(0.5, 0.08), Vector2(0.9, 0.0), Vector2(0.9, 0.05), Vector2(0.5, 0.13), Vector2(0.02, 0.15)], 16, Kit.RUST_DARK, false)
	k.torus(Kit.xf(c + Vector3(0, 0.96, 0.2), Vector3(H, 0, 0)), 0.36, 0.03, Kit.IRON, 16, 5)
	_clickable(_part(self, c + Vector3(0, 0.95, 0.2)), "hatch", Vector3(0.8, 0.25, 0.8))
	k.bent_pipe([c + Vector3(-0.12, 0.98, 0.42), c + Vector3(-0.12, 0.84, 0.42), c + Vector3(0.12, 0.84, 0.42), c + Vector3(0.12, 0.98, 0.42)], 0.014, Kit.BRASS)


## A machine gun as its gunner sees it: receiver, cover, grip, ammo box, belt.
func _mg_body(parent: Node3D) -> void:
	var b := Kit.new(41, Kit.T_IRON, 2.0, 0.006)
	b.boxp(Vector3(0, 0, 0.34), Vector3(0.11, 0.14, 0.46), Kit.IRON * 1.1)
	b.boxp(Vector3(0, 0.085, 0.32), Vector3(0.095, 0.03, 0.34), Kit.STEEL * 0.8)
	b.pipe([Vector3(0, 0, 0.1), Vector3(0, 0, -0.1)], 0.04, Kit.STEEL, 8)
	b.tex = Kit.T_WOOD
	b.boxp(Vector3(0, -0.11, 0.56), Vector3(0.05, 0.16, 0.06), Kit.WOOD, Vector3(-0.3, 0, 0))
	b.tex = Kit.T_PAINT
	b.boxp(Vector3(0.17, -0.08, 0.30), Vector3(0.18, 0.22, 0.26), Kit.OLIVE)
	b.boxp(Vector3(0, -0.075, 0.49), Vector3(0.02, 0.05, 0.02), Kit.RED)
	b.tex = Kit.T_BRASS
	for i in 6:
		b.lathe(Kit.xf(Vector3(0.14 - i * 0.02, 0.05 + 0.03 * sin(i * 0.6), 0.28), Vector3(-H, 0, 0)), [Vector2(0.009, -0.04), Vector2(0.009, 0.025), Vector2(0.002, 0.05)], 6, Kit.BRASS)
	_mesh(parent, b)


## The gunner's second weapon rides on the cannon, over his left hand.
func _coax_inside() -> void:
	coax = _part(_root, Vector3(0.93, 1.62, -1.95))
	_mg_body(coax)
	_clickable(coax, "coax", Vector3(0.35, 0.4, 0.7), Vector3(0.05, 0, 0.3))
	_label("METRALHADORA", Vector3(0.95, 1.80, -1.70), Vector3.ZERO, 0.033)
	_gauge(Kit.xf(Vector3(1.86, 1.52, -1.90), Vector3(0, -0.4, 0)), 0.05, "mg_heat", 0.7)


## Beside the driver, low in the nose: the gun in the front plate, with the
## stoking lever and the steam valves in reach.
func _build_bow() -> void:
	var k := _k
	_seat(Vector3(1.45, 0, -1.65), 0.32)
	Parts.greeble(k, _g, Kit.xf(Vector3(1.45, 1.75, -2.6)), 1.7, 0.8)
	Parts.greeble(k, _g, Kit.xf(Vector3(2.35, 1.0, -1.95), Vector3(0, -0.9, 0)), 0.55, 1.3)
	k.tex = Kit.T_PAINT
	k.boxp(Vector3(1.45, 1.12, -2.60), Vector3(1.05, 0.72, 0.10), Color(0.30, 0.27, 0.21))
	Parts.bolts(k, Kit.xf(Vector3(1.45, 1.12, -2.545)), 1.05, 0.72, 0.02)
	k.tex = Kit.T_IRON
	k.ball(Kit.xf(Vector3(1.45, 1.12, BOW_Z - 0.06)), Vector3.ONE * 0.2, Kit.IRON, 12, 8)
	k.torus(Kit.xf(Vector3(1.45, 1.12, BOW_Z - 0.04)), 0.22, 0.035, Kit.RUST, 16, 6)
	bow_in = _part(self, Vector3(1.45, 1.12, BOW_Z))
	_mg_body(bow_in)
	_clickable(bow_in, "bow_mg", Vector3(0.4, 0.4, 0.6), Vector3(0.05, 0, 0.35))
	# the slot she looks through, above the gun
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.10)
	glass.mesh = q
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/glass.gdshader")
	gm.set_shader_parameter("view", visor_view.get_texture())
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	glass.position = Vector3(1.45, 1.40, -2.52)
	k.tex = Kit.T_PAINT
	for y in [1.33, 1.47]:
		k.boxp(Vector3(1.45, y, -2.52), Vector3(0.44, 0.04, 0.09), Color(0.33, 0.29, 0.24))
	for x in [-0.2, 0.2]:
		k.boxp(Vector3(1.45 + x, 1.40, -2.52), Vector3(0.05, 0.14, 0.09), Color(0.33, 0.29, 0.24))
	_label("METRALHADORA DO CASCO", Vector3(1.45, 1.535, -2.54), Vector3.ZERO, 0.035)
	_gauge(Kit.xf(Vector3(1.80, 1.36, -2.53)), 0.06, "bow_heat", 0.7)
	# spare belts at her feet and the stoking lever by her right knee
	for i in 3:
		k.tex = Kit.T_PAINT
		k.boxp(Vector3(1.05 + i * 0.05, 0.12 + i * 0.22, -2.40), Vector3(0.34, 0.20, 0.26), Kit.OLIVE * (0.8 + 0.1 * i), Vector3(0, 0.1 * (i - 1), 0))
	k.tex = Kit.T_IRON
	k.boxp(Vector3(2.02, 0.10, -1.95), Vector3(0.22, 0.20, 0.3), Kit.IRON)
	k.rod(Vector3(2.02, 0.18, -1.95), Vector3(1.96, 0.78, -1.85), 0.022, Kit.STEEL)
	k.tex = Kit.T_PAINT
	k.ball(Kit.xf(Vector3(1.96, 0.80, -1.85)), Vector3.ONE * 0.05, Kit.RED, 9, 6)
	_label("CARVÃO", Vector3(2.0, 0.90, -2.0), Vector3(0, -0.5, 0), 0.045)
	_clickable(_part(self, Vector3(1.98, 0.6, -1.9)), "coal", Vector3(0.3, 0.7, 0.4))
	_clickable(_part(self, Vector3(1.45, 0.6, -1.5)), "seat_bow", Vector3(0.6, 1.2, 0.5))


# --------------------------------------------------------------- furnace
func _build_furnace() -> void:
	var k := _k
	var c := Vector3(1.0, 0, 2.85)
	k.tex = Kit.T_RUST
	k.lathe(Kit.xf(c), [Vector2(0.86, 0), Vector2(0.86, 0.12), Vector2(0.78, 0.13), Vector2(0.78, 1.06), Vector2(0.83, 1.07), Vector2(0.83, 1.17), Vector2(0.78, 1.18), Vector2(0.78, 1.75), Vector2(0.70, 1.95), Vector2(0.5, 2.1), Vector2(0.24, 2.18), Vector2(0.22, 2.6)], 16, Kit.RUST * 1.1)
	k.tex = Kit.T_IRON
	for y in [0.2, 0.98, 1.24, 1.7]:
		for i in 26:
			var a := TAU * i / 26
			k.ball(Kit.xf(c + Vector3(cos(a) * 0.782, y, sin(a) * 0.782)), Vector3.ONE * 0.02, Kit.IRON, 5, 3)
	# cast door frame with arch
	var ft := Kit.xf(Vector3(1.0, 0.66, 1.9), Vector3(0, PI, 0))
	k.boxp(Vector3(1.0, 0.34, 1.97), Vector3(0.82, 0.14, 0.26), Kit.IRON)
	for s in [-1, 1]:
		k.boxp(Vector3(1.0 + s * 0.34, 0.66, 1.99), Vector3(0.14, 0.52, 0.26), Kit.IRON)
	for i in 7:
		var a := PI * (i + 0.5) / 7
		k.box(ft * Kit.xf(Vector3(cos(a) * 0.34, 0.24 + sin(a) * 0.2, -0.09), Vector3(0, 0, a)), Vector3(0.14, 0.2, 0.26), Kit.IRON)
	Parts.bolts(k, ft * Kit.xf(Vector3(0, -0.08, 0.05)), 0.82, 0.5, 0.02, 0.06)
	k.tex = Kit.T_COAL
	k.boxp(Vector3(1.0, 0.68, 2.045), Vector3(0.6, 0.66, 0.03), Color(0.10, 0.04, 0.02))
	# coals: glowing lumps behind the grate
	var gl := Kit.new(72)
	for i in 34:
		var p := Vector3(1.0 + gl.rng.randf_range(-0.26, 0.26), 0.45 + gl.rng.randf_range(0.0, 0.16), 1.99 + gl.rng.randf_range(-0.04, 0.03))
		var heat := gl.rng.randf()
		gl.ball(Kit.xf(p, Vector3(heat * 5, heat * 9, 0)), Vector3(0.05, 0.04, 0.05), Color(0.55, 0.05, 0.0).lerp(Color(1.0, 0.72, 0.25), heat), 5, 3)
	fire_glow = _mesh(self, gl, true)
	var flames := CPUParticles3D.new()
	add_child(flames)
	flames.position = Vector3(1.0, 0.52, 1.97)
	flames.amount = 16
	flames.lifetime = 0.55
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.22, 0.02, 0.02)
	flames.direction = Vector3.UP
	flames.spread = 8
	flames.gravity = Vector3(0, 0.5, 0)
	flames.initial_velocity_min = 0.3
	flames.initial_velocity_max = 0.7
	flames.scale_amount_min = 0.12
	flames.scale_amount_max = 0.26
	flames.color_ramp = _ramp([Color(1, 0.75, 0.3, 0.7), Color(1, 0.3, 0.05, 0.6), Color(0.5, 0.05, 0.0, 0.0)])
	flames.mesh = QuadMesh.new()
	flames.mesh.material = Kit.sprite_mat("puff", true)
	flames.preprocess = 1.0
	var sparks := CPUParticles3D.new()
	add_child(sparks)
	sparks.position = Vector3(1.0, 0.55, 1.85)
	sparks.amount = 14
	sparks.lifetime = 1.6
	sparks.randomness = 1.0
	sparks.direction = Vector3(0, 0.6, -1)
	sparks.spread = 35
	sparks.gravity = Vector3(0, 0.25, 0)
	sparks.initial_velocity_min = 0.3
	sparks.initial_velocity_max = 1.1
	sparks.scale_amount_min = 0.008
	sparks.scale_amount_max = 0.018
	sparks.color_ramp = _ramp([Color(1, 0.8, 0.4, 1), Color(1, 0.35, 0.08, 1), Color(0.6, 0.05, 0, 0)])
	sparks.mesh = QuadMesh.new()
	sparks.mesh.material = Kit.sprite_mat("halo", true)
	sparks.preprocess = 2.0
	# door, hinged on the left, half open in play when coal goes in
	furnace_door = _part(self, Vector3(1.28, 0.66, 1.83), Vector3(0, PI, 0))
	var dk := Kit.new(73, Kit.T_IRON, 1.6)
	var dp := PackedVector2Array([Vector2(0, -0.24), Vector2(0.56, -0.24), Vector2(0.56, 0.18), Vector2(0.44, 0.33), Vector2(0.28, 0.38), Vector2(0.12, 0.33), Vector2(0, 0.18)])
	dk.extrude(Kit.xf(Vector3(0, 0, 0.0)), dp, 0.05, Kit.IRON)
	for y in [-0.14, 0.1]:
		dk.boxp(Vector3(0.2, y, 0.035), Vector3(0.44, 0.05, 0.025), Kit.STEEL * 0.8)
		dk.lathe(Kit.xf(Vector3(-0.01, y, 0.03)), [Vector2(0.028, -0.05), Vector2(0.028, 0.05)], 8, Kit.STEEL)
	dk.tex = Kit.T_BRASS
	dk.bent_pipe([Vector3(0.48, -0.08, 0.02), Vector3(0.48, -0.08, 0.09), Vector3(0.48, 0.08, 0.09), Vector3(0.48, 0.08, 0.02)], 0.014, Kit.BRASS)
	_mesh(furnace_door, dk)
	var slit := Kit.new(74)
	for i in 4:
		slit.boxp(Vector3(0.13 + i * 0.09, -0.02, 0.028), Vector3(0.035, 0.14, 0.004), Color(1.0, 0.42, 0.08))
	_mesh(furnace_door, slit, true)
	_clickable(furnace_door, "furnace", Vector3(0.7, 0.7, 0.3), Vector3(0.28, 0, 0))
	# boiler front: gauge, valves, water glass
	_gauge(Kit.xf(Vector3(1.0, 1.47, 2.04), Vector3(0, PI, 0)), 0.17, "boiler")
	_label("CALDEIRA", Vector3(1.0, 1.20, 2.015), Vector3(0, PI, 0), 0.05)
	Parts.valve(k, Kit.xf(Vector3(0.55, 1.5, 2.2), Vector3(0, PI + 0.55, 0)), 0.09)
	Parts.valve(k, Kit.xf(Vector3(1.47, 1.42, 2.22), Vector3(0, PI - 0.6, 0)), 0.075, Kit.BRASS)
	k.tex = Kit.T_BRASS
	k.bent_pipe([Vector3(0.62, 1.12, 2.15), Vector3(0.58, 1.12, 2.03), Vector3(0.58, 0.5, 2.03), Vector3(0.6, 0.42, 2.2)], 0.022, Kit.COPPER)
	k.bent_pipe([Vector3(1.4, 1.1, 2.15), Vector3(1.5, 1.1, 2.0), Vector3(1.5, 0.1, 2.0), Vector3(1.75, 0.1, 2.0)], 0.03, Kit.COPPER)
	# steam piston and flywheel on the left flank of the boiler
	_spin_gear(Vector3(0.06, 0.78, 2.55), Vector3(0, H, 0), 0.42, 0.06, 40, 0.6, Kit.RUST * 1.2, 6)
	Parts.piston(k, Kit.xf(Vector3(0.0, 1.55, 2.3), Vector3(0, -H, 0)), 0.8, 0.07)
	# ash tray, poker, coal bin, shovel
	k.tex = Kit.T_IRON
	k.boxp(Vector3(1.0, 0.06, 1.7), Vector3(0.75, 0.1, 0.35), Kit.IRON * 0.8)
	k.pipe([Vector3(0.38, 0.05, 1.98), Vector3(0.46, 1.0, 2.06)], 0.012, Kit.IRON)
	k.tex = Kit.T_WOOD
	for y in 4:
		k.boxp(Vector3(2.12, 0.09 + y * 0.16, 2.08), Vector3(0.9, 0.145, 0.05), Kit.WOOD * (0.7 + 0.1 * (y % 2)))
		k.boxp(Vector3(1.68, 0.09 + y * 0.16, 2.6), Vector3(0.05, 0.145, 1.0), Kit.WOOD * 0.8)
	k.tex = Kit.T_COAL
	for i in 60:
		var r := k.rng
		var p := Vector3(2.12 + r.randf_range(-0.38, 0.38), 0, 2.58 + r.randf_range(-0.45, 0.42))
		p.y = 0.52 + 0.28 * (1.0 - Vector2(p.x - 2.12, p.z - 2.6).length() * 1.6) + r.randf() * 0.05
		k.ball(Kit.xf(p, Vector3(r.randf() * 6, r.randf() * 6, 0)), Vector3(r.randf_range(0.05, 0.1), 0.05, r.randf_range(0.05, 0.09)), Color(0.20, 0.19, 0.20), 5, 3)
	k.tex = Kit.T_WOOD
	k.pipe([Vector3(1.86, 0.62, 2.3), Vector3(1.72, 1.25, 1.95)], 0.017, Kit.WOOD * 1.2, 7)
	k.tex = Kit.T_IRON
	k.box(Kit.xf(Vector3(1.9, 0.56, 2.42), Vector3(0.5, 0.3, 0)), Vector3(0.24, 0.02, 0.28), Kit.STEEL)
	_clickable(_part(self, Vector3(2.12, 0.6, 2.6)), "coal", Vector3(0.95, 0.6, 1.1))


func _ramp(cs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray(cs)
	return g


func _build_pipes_and_leaks() -> void:
	var k := _k
	k.tex = Kit.T_BRASS
	var runs := [
		[[Vector3(1.0, 2.2, 2.6), Vector3(1.0, 2.22, 1.1), Vector3(-0.75, 2.22, 1.1), Vector3(-0.75, 2.22, -2.75), Vector3(-2.2, 2.22, -2.75), Vector3(-2.2, 0.9, -2.75)], 0.05, Kit.COPPER],
		[[Vector3(1.1, 2.15, 2.5), Vector3(2.2, 2.15, 2.0), Vector3(2.2, 2.05, -2.55), Vector3(2.2, 0.2, -2.55)], 0.04, Kit.COPPER * 0.85],
		[[Vector3(0.9, 2.3, 2.6), Vector3(0.9, 2.32, 1.25), Vector3(-0.9, 2.32, 1.25), Vector3(-0.9, 2.32, -3.0)], 0.032, Kit.BRASS * 0.8],
		[[Vector3(-0.62, 2.25, 1.2), Vector3(-0.62, 2.25, -2.95), Vector3(-0.2, 2.25, -2.95), Vector3(-0.2, 0.6, -2.95)], 0.03, Kit.IRON],
		[[Vector3(-2.2, 2.22, -1.3), Vector3(-2.2, 1.9, -1.3), Vector3(-2.5, 1.9, -1.3)], 0.04, Kit.COPPER],
		[[Vector3(0.2, 2.2, 2.0), Vector3(0.2, 2.22, 1.1)], 0.04, Kit.COPPER],
		[[Vector3(1.0, 2.2, 1.1), Vector3(1.7, 2.2, 1.1), Vector3(2.2, 2.1, 1.1)], 0.04, Kit.COPPER],
	]
	for r in runs:
		k.tex = Kit.T_BRASS
		k.bent_pipe(r[0], r[1], r[2], 0.12)
		for i in range(0, r[0].size() - 1):
			var a: Vector3 = r[0][i]
			var b: Vector3 = r[0][i + 1]
			var n := int(a.distance_to(b) / 0.8)
			for j in n:
				var t := Kit.along(a, b)
				t.origin = a.lerp(b, (j + 0.5) / n)
				k.tex = Kit.T_IRON
				k.lathe(t, [Vector2(r[1] * 1.7, -0.035), Vector2(r[1] * 1.7, -0.01), Vector2(r[1] * 1.2, -0.01), Vector2(r[1] * 1.2, 0.01), Vector2(r[1] * 1.7, 0.01), Vector2(r[1] * 1.7, 0.035)], 8, Kit.IRON)
	for i in LEAKS.size():
		var v := _part(self, LEAKS[i])
		var vk := Kit.new(90 + i)
		Parts.valve(vk, Kit.xf(Vector3(0, -0.02, 0), Vector3(H, 0, 0)), 0.1)
		_mesh(v, vk)
		_clickable(v, "leak%d" % i, Vector3(0.45, 0.45, 0.45))
		leak_valves.append(v)
		var fx := CPUParticles3D.new()
		v.add_child(fx)
		fx.amount = 36
		fx.lifetime = 1.1
		fx.local_coords = false
		fx.direction = Vector3([0.6, 0.9, -1.0, 1.0, -0.5][i], -0.7, [-0.6, 0.3, 0.2, 0.3, -0.6][i]).normalized()
		fx.spread = 14
		fx.initial_velocity_min = 1.0
		fx.initial_velocity_max = 2.0
		fx.damping_min = 0.8
		fx.damping_max = 1.4
		fx.gravity = Vector3(0, 0.9, 0)
		fx.scale_amount_min = 0.35
		fx.scale_amount_max = 0.7
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.15))
		sc.add_point(Vector2(1, 1.0))
		fx.scale_amount_curve = sc
		fx.color_ramp = _ramp([Color(0.85, 0.72, 0.6, 0.5), Color(0.55, 0.42, 0.34, 0.25), Color(0.3, 0.22, 0.18, 0.0)])
		fx.mesh = QuadMesh.new()
		fx.mesh.material = Kit.sprite_mat("puff", false, Color.WHITE, true)
		fx.emitting = false
		leak_fx.append(fx)


func _cage_lamp(pos: Vector3, col: Color, r := 0.05, chain_len := 0.0) -> Node3D:
	var n := _part(self, pos)
	var k := Kit.new(95, Kit.T_IRON, 1.6)
	if chain_len > 0.0:
		k.pipe([Vector3(0, 0, 0), Vector3(0, -chain_len, 0)], 0.008, Kit.BLACK * 2)
	var o := Vector3(0, -chain_len, 0)
	k.lathe(Kit.xf(o), [Vector2(r * 0.5, 0.03), Vector2(r * 1.2, 0.0), Vector2(r * 1.3, -0.03), Vector2(r * 0.8, -0.03)], 10, Kit.IRON)
	for i in 6:
		var a := TAU * i / 6
		var d := Vector3(cos(a), 0, sin(a)) * r * 1.25
		k.pipe([o + d + Vector3(0, -0.02, 0), o + d * 1.05 + Vector3(0, -r * 1.8, 0), o + d * 0.3 + Vector3(0, -r * 3.0, 0)], 0.004, Kit.STEEL, 4)
	k.torus(Kit.xf(o + Vector3(0, -r * 1.7, 0), Vector3(H, 0, 0)), r * 1.32, 0.004, Kit.STEEL, 12, 4)
	var mi := _mesh(n, k)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Kit.new(96)
	g.lathe(Kit.xf(o), [Vector2(r * 0.4, -0.03), Vector2(r * 0.8, -r * 1.3), Vector2(r * 0.6, -r * 2.1), Vector2(r * 0.1, -r * 2.5)], 8, col)
	_mesh(n, g, true)
	Kit.halo(n, o + Vector3(0, -r * 1.4, 0), r * 14, Color(col.r, col.g * 0.8, col.b * 0.6, 0.22), LAYER)
	return n


func _build_lights() -> void:
	var lamp := _cage_lamp(Vector3(-0.35, 2.42, 0.45), Color(1.0, 0.80, 0.48), 0.05, 0.32)
	swingers.append(lamp)
	bulb = _light(Vector3(0, -0.52, 0), Color(1.0, 0.64, 0.36), 5.0, 6.5, lamp)
	# phones do without: each one redraws the whole cabin
	bulb.shadow_enabled = not OS.has_feature("mobile")
	bulb.shadow_bias = 0.03
	fire_light = _light(Vector3(1.0, 0.85, 1.55), Color(1.0, 0.46, 0.16), 7.0, 6.5)
	fire_light.shadow_enabled = bulb.shadow_enabled
	fire_light.shadow_bias = 0.03
	Kit.halo(self, Vector3(1.0, 0.62, 1.85), 1.3, Color(1.0, 0.42, 0.12, 0.30), LAYER)
	_cage_lamp(Vector3(0.05, 2.4, -2.2), Color(0.85, 0.06, 0.03), 0.05)
	alarm_light = _light(Vector3(0.05, 2.1, -2.2), Color(1.0, 0.03, 0.01), 0.35, 5.0)
	# practical lamps for each post
	_cage_lamp(Vector3(-2.05, 2.02, -2.45), Color(1.0, 0.66, 0.30), 0.035, 0.05)
	_light(Vector3(-2.0, 1.85, -2.35), Color(1.0, 0.62, 0.34), 2.4, 3.2)
	_cage_lamp(Vector3(1.95, 2.05, -1.55), Color(1.0, 0.66, 0.30), 0.035, 0.05)
	_light(Vector3(1.85, 1.85, -1.4), Color(1.0, 0.62, 0.34), 2.4, 3.2)
	_cage_lamp(Vector3(-0.98, 3.34, 1.0), Color(1.0, 0.72, 0.36), 0.035, 0.08)
	_light(Vector3(-1.02, 3.05, 0.92), Color(1.0, 0.66, 0.38), 3.6, 2.8)
	visor_light = _light(Vector3(-1.45, 1.42, -2.75), Color(0.50, 0.62, 0.78), 2.2, 2.0)


func _light(pos: Vector3, col: Color, energy: float, rng_: float, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	(parent if parent else self).add_child(l)
	l.position = pos
	l.light_color = col
	l.light_energy = energy * LAMP
	l.omni_range = rng_
	l.omni_attenuation = 1.5
	l.light_specular = 0.8
	l.light_cull_mask = 1 << (LAYER - 1)
	l.layers = LAYER
	return l


func finalize() -> void:
	_set_layer(self)


## Continuous machine motion. drive: signed engine speed 0..1, motion: jolt.
func animate(delta: float, drive: float, trav: float, elev: float, pressure: float, alarm: bool, sway := 0.0) -> void:
	_t += delta
	for s in spinners:
		if s[1] != 0.0:
			s[0].rotate_object_local(Vector3(0, 0, 1), s[1] * (0.35 + absf(drive) * 3.0) * delta)
	wheel_trav.rotation.z = trav
	wheel_elev.rotation.z = elev
	gears.GearTrav.rotation.z = trav
	gears.GearTrav2.rotation.z = -trav * 20.0 / 11.0
	gears.GearElev.rotation.z = elev * 0.5
	gears.GearElev2.rotation.z = elev
	var fl := 0.82 + 0.13 * sin(_t * 11.3) * sin(_t * 7.1) + 0.09 * sin(_t * 23.7)
	fire_light.light_energy = 7.0 * LAMP * fl * lerpf(0.45, 1.15, pressure)
	bulb.light_energy = 5.0 * LAMP * (0.94 + 0.06 * sin(_t * 31.0)) * (0.35 if fmod(_t, 7.3) < 0.07 else 1.0)
	for l in swingers:
		l.rotation.z = sin(_t * 2.1) * (0.03 + sway)
		l.rotation.x = cos(_t * 1.7) * (0.02 + sway * 0.7)
	alarm_light.light_energy = LAMP * ((0.6 + 4.0 * maxf(sin(_t * 5.0), 0.0)) if alarm else 0.35)


## Push a point (local xz) out of walls and furniture.
func collide(p: Vector2, r := 0.28) -> Vector2:
	p.x = clampf(p.x, BOUNDS.position.x + r, BOUNDS.end.x - r)
	p.y = clampf(p.y, BOUNDS.position.y + r, BOUNDS.end.y - r)
	for o in obstacles:
		var q := Vector2(clampf(p.x, o.position.x, o.end.x), clampf(p.y, o.position.y, o.end.y))
		var d := p - q
		var l := d.length()
		if l < r and l >= 0.0001:
			p = q + d / l * r
		elif l < 0.0001:
			var ex := [p.x - o.position.x, o.end.x - p.x, p.y - o.position.y, o.end.y - p.y]
			match ex.find(ex.min()):
				0: p.x = o.position.x - r
				1: p.x = o.end.x + r
				2: p.y = o.position.y - r
				3: p.y = o.end.y + r
	return p
