class_name TankInt
extends Node3D
## The cramped crew compartment. All players live here; the outside world is
## only seen through the visor, the gun sight and the periscope.
## Local space: floor y=0, forward -Z. The node sits far below the city.

const LAYER := 2
const BOUNDS := Rect2(-2.5, -3.25, 5.0, 6.55)

const SEATS := {
	"driver": {"pos": Vector3(-1.5, 0, -2.3), "eye": Vector3(-1.5, 1.22, -2.4), "yaw": 0.0},
	"gunner": {"pos": Vector3(1.45, 0, -1.15), "eye": Vector3(1.45, 1.27, -1.2), "yaw": 0.0},
	"commander": {"pos": Vector3(-1.5, 0, 1.55), "eye": Vector3(-1.5, 1.62, 1.5), "yaw": 0.0},
}
const LEAKS := [Vector3(0.2, 2.25, 2.0), Vector3(-0.9, 2.25, 0.2), Vector3(2.35, 2.0, -0.9), Vector3(-2.35, 1.9, -1.4), Vector3(1.7, 2.3, 1.1)]

var ctl := {}  # name -> Node3D (has StaticBody3D child with meta "ctl")
var lever_l: Node3D
var lever_r: Node3D
var wheel_trav: Node3D
var wheel_elev: Node3D
var trigger: Node3D
var breech_door: Node3D
var furnace_door: Node3D
var peri_tube: Node3D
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
var fire_glow: MeshInstance3D
var obstacles: Array[Rect2] = []


func _init() -> void:
	name = "TankInt"
	_build_shell()
	_build_driver()
	_build_gunner()
	_build_breech_and_rack()
	_build_commander()
	_build_furnace()
	_build_pipes_and_leaks()
	_build_lights()
	obstacles = [
		Rect2(0.2, 2.0, 1.6, 1.6),  # boiler
		Rect2(1.8, 2.05, 0.9, 1.2),  # coal bin
		Rect2(0.15, -1.1, 0.7, 1.75),  # gun breech
		Rect2(-2.2, -0.15, 1.4, 1.0),  # map table
		Rect2(2.3, -0.6, 0.5, 2.4),  # shell rack
	]


# --------------------------------------------------------------- helpers
func _set_layer(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = LAYER
	for c in n.get_children():
		_set_layer(c)


func _part(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	n.rotation = rot
	return n


func _mesh(parent: Node3D, k: Kit, glow := false) -> MeshInstance3D:
	var mi := k.instance(parent, glow, LAYER)
	return mi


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


func _lamp(parent: Node3D, pos: Vector3, lname: String, col: Color, size := 0.07) -> void:
	var off := Kit.new(1)
	off.boxp(Vector3.ZERO, Vector3(size, size, size * 0.6), col * 0.25)
	var on := Kit.new(1)
	on.boxp(Vector3.ZERO, Vector3(size, size, size * 0.6), col)
	var n := _part(parent, pos)
	_mesh(n, off)
	var mi := _mesh(n, on, true)
	mi.visible = false
	lamps[lname] = mi
	var cage := Kit.new(2)
	cage.boxp(Vector3(0, 0, -0.03), Vector3(size * 1.6, size * 1.6, 0.03), Kit.IRON)
	_mesh(n, cage)


func _gauge(parent: Node3D, pos: Vector3, rot: Vector3, r: float, gname: String) -> void:
	var n := _part(parent, pos, rot)
	var k := Kit.new(3)
	k.cyl(Kit.xf(Vector3(0, 0, -0.02), Vector3(PI * 0.5, 0, 0)), r * 1.15, r * 1.15, 0.05, 12, Kit.BRASS)
	k.cyl(Kit.xf(Vector3(0, 0, 0.005), Vector3(PI * 0.5, 0, 0)), r, r, 0.01, 12, Kit.CREAM)
	for i in 9:
		var a := lerpf(-2.3, 2.3, i / 8.0)
		var red := i >= 7
		k.boxp(Vector3(sin(a) * r * 0.8, cos(a) * r * 0.8, 0.012), Vector3(0.008, r * 0.2, 0.004), Kit.RED if red else Kit.IRON, Vector3(0, 0, -a))
	_mesh(n, k)
	var nd := _part(n, Vector3(0, 0, 0.02))
	var nk := Kit.new(4)
	nk.boxp(Vector3(0, r * 0.38, 0), Vector3(r * 0.08, r * 0.8, 0.006), Color(0.08, 0.06, 0.05))
	nk.boxp(Vector3(0, 0, 0), Vector3(r * 0.16, r * 0.16, 0.01), Kit.BRASS)
	_mesh(nd, nk)
	needles[gname] = nd


static func gauge_angle(v: float) -> float:
	return lerpf(2.3, -2.3, clampf(v, 0.0, 1.0))


# --------------------------------------------------------------- shell
func _build_shell() -> void:
	var k := Kit.new(11)
	k.grime_h = 1.2
	var wall := Color(0.33, 0.22, 0.14)
	var paint := Color(0.3, 0.32, 0.25)
	# floor plates
	for x in range(-3, 3):
		for z in range(-4, 4):
			k.boxp(Vector3(x + 0.5, -0.05, z + 0.5), Vector3(0.98, 0.1, 0.98), Color(0.17, 0.15, 0.13))
	# side walls with ribs, painted lower half
	for s in [-1, 1]:
		k.boxp(Vector3(s * 2.85, 0.6, 0), Vector3(0.1, 1.2, 7.4), paint)
		k.boxp(Vector3(s * 2.85, 1.9, 0), Vector3(0.1, 1.4, 7.4), wall)
		for z in range(-3, 4):
			k.boxp(Vector3(s * 2.75, 1.25, z), Vector3(0.12, 2.5, 0.14), Kit.RUST_DARK)
			for y in [0.3, 1.0, 1.7, 2.3]:
				k.boxp(Vector3(s * 2.79, y, z + 0.5), Vector3(0.04, 0.05, 0.05), Kit.IRON)
	# rear wall
	k.boxp(Vector3(0, 1.25, 3.65), Vector3(5.8, 2.5, 0.1), wall)
	# front: low vertical then slope toward the visor
	k.boxp(Vector3(0, 0.5, -3.62), Vector3(5.8, 1.0, 0.1), paint)
	k.box(Kit.xf(Vector3(0, 1.75, -3.27), Vector3(-0.5, 0, 0)), Vector3(5.8, 1.6, 0.1), wall)
	# ceiling with the turret ring cut-out look
	k.boxp(Vector3(0, 2.55, 0), Vector3(5.8, 0.1, 7.4), Color(0.2, 0.15, 0.11))
	for z in range(-3, 4):
		k.boxp(Vector3(0, 2.47, z), Vector3(5.6, 0.1, 0.12), Kit.RUST_DARK)
	k.cyl(Kit.xf(Vector3(0.5, 2.45, -0.4)), 1.35, 1.35, 0.14, 12, Kit.IRON * 1.3)
	k.cyl(Kit.xf(Vector3(0.5, 2.9, -0.4)), 1.3, 1.1, 0.8, 12, wall * 0.9, false)
	k.cyl(Kit.xf(Vector3(0.5, 3.3, -0.4)), 1.1, 1.1, 0.05, 12, wall * 0.8)
	# clutter: crates, toolbox, a photo, cables, first aid, rifle, hanging chain
	k.boxp(Vector3(-2.3, 0.3, 3.0), Vector3(0.7, 0.6, 0.9), Kit.WOOD)
	k.boxp(Vector3(-2.3, 0.75, 3.0), Vector3(0.6, 0.3, 0.6), Color(0.3, 0.32, 0.2))
	k.boxp(Vector3(-0.3, 0.15, 3.2), Vector3(0.8, 0.3, 0.5), Kit.RED * 0.8)
	k.boxp(Vector3(-2.79, 1.75, 2.2), Vector3(0.02, 0.32, 0.24), Kit.CREAM * 0.8)
	k.boxp(Vector3(-2.78, 1.75, 2.2), Vector3(0.02, 0.36, 0.28), Kit.WOOD * 0.6)
	k.boxp(Vector3(2.78, 1.6, 2.6), Vector3(0.05, 0.35, 0.35), Color(0.75, 0.72, 0.65))
	k.boxp(Vector3(2.76, 1.6, 2.6), Vector3(0.05, 0.08, 0.22), Kit.RED)
	k.boxp(Vector3(2.76, 1.6, 2.6), Vector3(0.05, 0.22, 0.08), Kit.RED)
	k.rod(Vector3(-2.7, 0.9, -0.6), Vector3(-2.7, 2.1, -0.4), 0.05, Kit.WOOD * 0.5)
	k.rod(Vector3(-2.7, 1.6, -0.55), Vector3(-2.7, 1.8, -1.1), 0.04, Kit.IRON)
	for c in 9:
		k.boxp(Vector3(-0.5, 2.4 - c * 0.1, 1.6), Vector3(0.03, 0.1, 0.06), Kit.IRON, Vector3(0, c * 1.4, 0))
	for i in 5:
		k.cable(Vector3(-2.7, 2.3 - i * 0.05, -3.0), Vector3(-2.7, 2.2 - i * 0.05, 3.0), 0.15, 0.03, Color(0.08, 0.07, 0.06), 6)
	_mesh(self, k)


# --------------------------------------------------------------- driver
func _build_driver() -> void:
	var k := Kit.new(21)
	var sp: Vector3 = SEATS.driver.pos
	k.boxp(sp + Vector3(0, 0.25, 0), Vector3(0.12, 0.5, 0.12), Kit.IRON)
	k.boxp(sp + Vector3(0, 0.55, 0), Vector3(0.6, 0.12, 0.55), Color(0.3, 0.18, 0.12))
	k.boxp(sp + Vector3(0, 0.95, 0.3), Vector3(0.55, 0.7, 0.1), Color(0.3, 0.18, 0.12))
	# visor housing on the slope
	k.boxp(Vector3(-1.5, 1.38, -3.3), Vector3(0.75, 0.32, 0.22), Kit.IRON * 1.5)
	k.boxp(Vector3(-1.5, 1.38, -3.18), Vector3(0.55, 0.05, 0.02), Color(0.75, 0.8, 0.85))
	k.boxp(Vector3(-1.5, 1.27, -3.16), Vector3(0.7, 0.08, 0.1), Color(0.1, 0.08, 0.07))
	# instrument panel
	k.box(Kit.xf(Vector3(-1.5, 1.0, -3.05), Vector3(-0.35, 0, 0)), Vector3(1.6, 0.5, 0.08), Color(0.22, 0.24, 0.2))
	k.boxp(Vector3(-1.5, 0.2, -3.0), Vector3(0.9, 0.4, 0.3), Kit.IRON)
	_mesh(self, k)
	_gauge(self, Vector3(-2.15, 1.05, -2.98), Vector3(-0.35, 0.25, 0), 0.11, "drv_pressure")
	_gauge(self, Vector3(-0.85, 1.05, -2.98), Vector3(-0.35, -0.25, 0), 0.11, "drv_speed")
	var lab := Label3D.new()
	lab.text = "PRESSÃO        VELOC."
	lab.font_size = 18
	lab.pixel_size = 0.0025
	lab.modulate = Kit.CREAM
	lab.shaded = true
	add_child(lab)
	lab.position = Vector3(-1.5, 0.86, -2.93)
	lab.rotation = Vector3(-0.35, 0, 0)
	for i in 4:
		var lname: String = ["sig_fwd", "sig_stop", "sig_left", "sig_right"][i]
		var col: Color = [Color(0.3, 1, 0.3), Color(1, 0.2, 0.1), Color(1, 0.8, 0.2), Color(1, 0.8, 0.2)][i]
		_lamp(self, Vector3(-1.86 + i * 0.24, 1.66, -3.2), "drv_" + lname, col, 0.08)
	var sl := Label3D.new()
	sl.text = "AVANÇ   PARE   ESQ    DIR"
	sl.font_size = 16
	sl.pixel_size = 0.0022
	sl.modulate = Kit.CREAM
	add_child(sl)
	sl.position = Vector3(-1.5, 1.78, -3.22)
	sl.rotation = Vector3(-0.5, 0, 0)
	# levers
	lever_l = _lever(Vector3(-1.78, 0.32, -2.75), "lever_l")
	lever_r = _lever(Vector3(-1.22, 0.32, -2.75), "lever_r")
	var visor := _part(self, Vector3(-1.5, 1.38, -3.25))
	_clickable(visor, "visor", Vector3(0.8, 0.4, 0.4))
	var seat := _part(self, sp + Vector3(0, 0.6, 0))
	_clickable(seat, "seat_driver", Vector3(0.7, 1.2, 0.7))


func _lever(pos: Vector3, cname: String) -> Node3D:
	var base := Kit.new(5)
	base.boxp(pos + Vector3(0, -0.15, 0), Vector3(0.2, 0.3, 0.35), Kit.IRON)
	for i in 7:
		base.boxp(pos + Vector3(0, 0.02, -0.15 + i * 0.05), Vector3(0.22, 0.03, 0.02), Kit.BRASS * 0.6)
	_mesh(self, base)
	var piv := _part(self, pos)
	var k := Kit.new(6)
	k.boxp(Vector3(0, 0.35, 0), Vector3(0.05, 0.7, 0.05), Kit.IRON * 1.5)
	k.cyl(Kit.xf(Vector3(0, 0.75, 0)), 0.055, 0.045, 0.16, 6, Kit.RED)
	k.boxp(Vector3(0, 0.6, 0.04), Vector3(0.03, 0.12, 0.05), Kit.BRASS)
	_mesh(piv, k)
	_clickable(piv, cname, Vector3(0.22, 0.6, 0.25), Vector3(0, 0.55, 0))
	return piv


# --------------------------------------------------------------- gunner
func _wheel(pos: Vector3, rot: Vector3, r: float, cname: String) -> Node3D:
	var piv := _part(self, pos, rot)
	var k := Kit.new(7)
	k.cyl(Kit.xf(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), r, r, 0.04, 14, Kit.RUST * 1.3, false)
	k.cyl(Kit.xf(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), r * 0.86, r * 0.86, 0.045, 14, Kit.RUST * 0.6, false)
	for i in 4:
		var a := i * PI * 0.5
		k.rod(Vector3.ZERO, Vector3(cos(a), sin(a), 0) * r * 0.93, 0.025, Kit.RUST)
	k.cyl(Kit.xf(Vector3(0, 0, 0)), 0.04, 0.04, 0.08, 6, Kit.BRASS, true)
	k.cyl(Kit.xf(Vector3(r * 0.93, 0, 0.07), Vector3(PI * 0.5, 0, 0)), 0.025, 0.025, 0.14, 6, Kit.WOOD)
	_mesh(piv, k)
	_clickable(piv, cname, Vector3(r * 2.2, r * 2.2, 0.2))
	var hub := Kit.new(8)
	hub.rod(pos, pos + (Basis.from_euler(rot) * Vector3(0, 0, -0.35)), 0.05, Kit.IRON)
	_mesh(self, hub)
	return piv


func _build_gunner() -> void:
	var k := Kit.new(31)
	var sp: Vector3 = SEATS.gunner.pos
	k.boxp(sp + Vector3(0, 0.25, 0), Vector3(0.12, 0.5, 0.12), Kit.IRON)
	k.boxp(sp + Vector3(0, 0.58, 0), Vector3(0.5, 0.12, 0.5), Color(0.3, 0.18, 0.12))
	k.boxp(sp + Vector3(0, 0.95, 0.28), Vector3(0.45, 0.6, 0.1), Color(0.3, 0.18, 0.12))
	# sight with eye cup
	k.boxp(Vector3(1.45, 1.3, -1.95), Vector3(0.16, 0.18, 0.5), Kit.IRON * 1.4)
	k.cyl(Kit.xf(Vector3(1.45, 1.3, -1.66), Vector3(PI * 0.5, 0, 0)), 0.07, 0.09, 0.1, 8, Color(0.08, 0.07, 0.07))
	k.rod(Vector3(1.45, 1.4, -2.15), Vector3(1.45, 2.4, -2.15), 0.1, Kit.IRON)
	k.boxp(Vector3(1.45, 0.9, -2.2), Vector3(0.7, 0.5, 0.3), Color(0.22, 0.24, 0.2))
	_mesh(self, k)
	wheel_trav = _wheel(Vector3(1.05, 0.95, -1.75), Vector3(0, 0, 0), 0.2, "wheel_trav")
	wheel_elev = _wheel(Vector3(1.95, 1.05, -1.45), Vector3(0, -PI * 0.5, 0), 0.17, "wheel_elev")
	var scope := _part(self, Vector3(1.45, 1.3, -1.8))
	_clickable(scope, "scope", Vector3(0.3, 0.3, 0.4))
	# trigger lever
	trigger = _part(self, Vector3(1.8, 0.62, -1.85))
	var tk := Kit.new(9)
	tk.boxp(Vector3(0, 0.15, 0), Vector3(0.04, 0.3, 0.04), Kit.IRON * 1.5)
	tk.boxp(Vector3(0, 0.32, 0), Vector3(0.08, 0.08, 0.08), Kit.RED)
	_mesh(trigger, tk)
	_clickable(trigger, "trigger", Vector3(0.2, 0.45, 0.2), Vector3(0, 0.2, 0))
	_lamp(self, Vector3(1.2, 1.62, -2.1), "gun_ready", Color(0.3, 1.0, 0.3))
	_lamp(self, Vector3(1.7, 1.62, -2.1), "gun_fire", Color(1.0, 0.15, 0.1))
	_gauge(self, Vector3(1.45, 1.68, -2.08), Vector3.ZERO, 0.1, "bearing")
	var lab := Label3D.new()
	lab.text = "PRONTO   ALVO   FOGO!"
	lab.font_size = 16
	lab.pixel_size = 0.0022
	lab.modulate = Kit.CREAM
	add_child(lab)
	lab.position = Vector3(1.45, 1.84, -2.08)
	var seat := _part(self, sp + Vector3(0, 0.6, 0))
	_clickable(seat, "seat_gunner", Vector3(0.6, 1.2, 0.6))


func _shell_mesh(parent: Node3D, he: bool) -> MeshInstance3D:
	var k := Kit.new(12)
	k.cyl(Kit.xf(Vector3(0, 0, 0), Vector3(0, 0, PI * 0.5)), 0.07, 0.07, 0.42, 8, Kit.BRASS)
	k.cyl(Kit.xf(Vector3(-0.32, 0, 0), Vector3(0, 0, PI * 0.5)), 0.065, 0.065, 0.22, 8, Color(0.25, 0.25, 0.24) if not he else Color(0.32, 0.34, 0.25))
	k.cyl(Kit.xf(Vector3(-0.5, 0, 0), Vector3(0, 0, PI * 0.5)), 0.065, 0.0, 0.14, 8, Color(0.35, 0.35, 0.36) if not he else Color(0.32, 0.34, 0.25))
	if he:
		k.cyl(Kit.xf(Vector3(-0.27, 0, 0), Vector3(0, 0, PI * 0.5)), 0.068, 0.068, 0.04, 8, Kit.RED)
	return _mesh(parent, k)


func _build_breech_and_rack() -> void:
	var k := Kit.new(41)
	# gun breech hanging from the turret
	k.boxp(Vector3(0.5, 1.55, -0.2), Vector3(0.55, 0.5, 1.4), Kit.IRON * 1.6)
	k.boxp(Vector3(0.5, 1.9, -0.2), Vector3(0.7, 0.2, 1.6), Kit.RUST_DARK)
	k.rod(Vector3(0.2, 1.9, 0.6), Vector3(0.2, 2.45, 0.2), 0.06, Kit.IRON)
	k.rod(Vector3(0.8, 1.9, 0.6), Vector3(0.8, 2.45, 0.2), 0.06, Kit.IRON)
	k.boxp(Vector3(0.5, 1.05, 0.55), Vector3(0.7, 0.05, 0.05), Kit.BRASS * 0.8)
	k.cylp(Vector3(0.5, 1.75, -1.2), 0.25, 0.4, 8, Kit.IRON, Vector3(PI * 0.5, 0, 0))
	# deflector guard
	k.boxp(Vector3(0.12, 1.5, 0.7), Vector3(0.04, 0.6, 0.5), Kit.OLIVE)
	k.boxp(Vector3(0.88, 1.5, 0.7), Vector3(0.04, 0.6, 0.5), Kit.OLIVE)
	# shell rack on the right wall
	k.boxp(Vector3(2.55, 1.05, 0.6), Vector3(0.5, 1.2, 2.2), Color(0.2, 0.17, 0.13))
	for y in [0.65, 1.05, 1.45]:
		k.boxp(Vector3(2.3, y, 0.6), Vector3(0.06, 0.05, 2.2), Kit.IRON)
	_mesh(self, k)
	breech_door = _part(self, Vector3(0.5, 1.55, 0.52))
	var dk := Kit.new(13)
	dk.boxp(Vector3.ZERO, Vector3(0.5, 0.45, 0.08), Kit.IRON * 2.0)
	dk.boxp(Vector3(0.18, 0, 0.06), Vector3(0.05, 0.25, 0.06), Kit.BRASS)
	_mesh(breech_door, dk)
	var breech := _part(self, Vector3(0.5, 1.55, 0.45))
	_clickable(breech, "breech", Vector3(0.7, 0.6, 0.5))
	breech_shell = _part(self, Vector3(0.5, 1.55, 0.3), Vector3(0, PI * 0.5, 0))
	_shell_mesh(breech_shell, false)
	breech_shell.visible = false
	for i in 8:
		var n := _part(self, Vector3(2.5, 1.3, -0.3 + i * 0.25))
		_shell_mesh(n, false)
		shells_ap.append(n)
	for i in 6:
		var n := _part(self, Vector3(2.5, 0.85, -0.2 + i * 0.3))
		_shell_mesh(n, true)
		shells_he.append(n)
	var rap := _part(self, Vector3(2.45, 1.3, 0.6))
	_clickable(rap, "rack_ap", Vector3(0.5, 0.35, 2.2))
	var rhe := _part(self, Vector3(2.45, 0.85, 0.6))
	_clickable(rhe, "rack_he", Vector3(0.5, 0.35, 2.2))
	ammo_label = Label3D.new()
	ammo_label.font_size = 42
	ammo_label.pixel_size = 0.003
	ammo_label.modulate = Color(1.0, 0.55, 0.15)
	ammo_label.shaded = false
	ammo_label.text = "PERF 00 · EXPL 00"
	add_child(ammo_label)
	ammo_label.position = Vector3(2.74, 1.85, 0.6)
	ammo_label.rotation = Vector3(0, -PI * 0.5, 0)


# --------------------------------------------------------------- commander
func _build_commander() -> void:
	var k := Kit.new(51)
	var sp: Vector3 = SEATS.commander.pos
	k.boxp(sp + Vector3(0, 0.4, 0), Vector3(0.7, 0.8, 0.7), Kit.IRON)
	k.boxp(sp + Vector3(0, 0.85, 0), Vector3(0.55, 0.12, 0.5), Color(0.3, 0.18, 0.12))
	k.boxp(sp + Vector3(0, 1.25, 0.3), Vector3(0.5, 0.7, 0.1), Color(0.3, 0.18, 0.12))
	k.boxp(sp + Vector3(0, 0.5, -0.45), Vector3(0.4, 0.08, 0.2), Kit.IRON)
	# periscope tube from the ceiling
	k.boxp(Vector3(-1.5, 2.3, 1.05), Vector3(0.2, 0.5, 0.2), Kit.IRON)
	# map table
	k.boxp(Vector3(-1.5, 0.5, 0.35), Vector3(0.12, 1.0, 0.12), Kit.IRON)
	k.box(Kit.xf(Vector3(-1.5, 1.02, 0.35), Vector3(0.45, 0, 0)), Vector3(1.4, 0.06, 1.0), Kit.WOOD)
	k.cylp(Vector3(-2.0, 1.17, 0.62), 0.05, 0.1, 6, Kit.CREAM * 0.9)
	# signal panel
	k.box(Kit.xf(Vector3(-2.45, 1.4, 1.0), Vector3(0, PI * 0.5, 0.0)), Vector3(0.6, 0.5, 0.1), Color(0.22, 0.24, 0.2))
	_mesh(self, k)
	peri_tube = _part(self, Vector3(-1.5, 1.95, 1.05))
	var pk := Kit.new(52)
	pk.boxp(Vector3(0, 0, 0), Vector3(0.28, 0.25, 0.32), Kit.IRON * 1.4)
	pk.boxp(Vector3(0, 0, 0.17), Vector3(0.22, 0.08, 0.04), Color(0.04, 0.04, 0.04))
	pk.boxp(Vector3(-0.22, -0.08, 0), Vector3(0.2, 0.05, 0.05), Kit.BRASS)
	pk.boxp(Vector3(0.22, -0.08, 0), Vector3(0.2, 0.05, 0.05), Kit.BRASS)
	_mesh(peri_tube, pk)
	_clickable(peri_tube, "periscope", Vector3(0.6, 0.35, 0.4))
	var seat := _part(self, sp + Vector3(0, 0.9, 0))
	_clickable(seat, "seat_commander", Vector3(0.7, 1.0, 0.7))
	# signal buttons
	var names := ["sig_fwd", "sig_stop", "sig_left", "sig_right", "sig_fire"]
	var labels := ["AVANÇAR", "PARAR", "ESQUERDA", "DIREITA", "FOGO!"]
	var cols := [Color(0.3, 0.9, 0.3), Color(0.9, 0.2, 0.1), Color(0.9, 0.75, 0.2), Color(0.9, 0.75, 0.2), Color(1, 0.3, 0.1)]
	for i in 5:
		var row := i / 3
		var col := i % 3
		var p := Vector3(-2.38, 1.52 - row * 0.22, 0.82 + col * 0.18)
		var b := _part(self, p, Vector3(0, PI * 0.5, 0))
		var bk := Kit.new(60 + i)
		bk.cyl(Kit.xf(Vector3(0, 0, 0.02), Vector3(PI * 0.5, 0, 0)), 0.045, 0.045, 0.05, 8, cols[i])
		bk.boxp(Vector3(0, 0, -0.01), Vector3(0.12, 0.12, 0.02), Kit.IRON)
		_mesh(b, bk)
		_clickable(b, names[i], Vector3(0.16, 0.16, 0.14))
		var lb := Label3D.new()
		lb.text = labels[i]
		lb.font_size = 14
		lb.pixel_size = 0.0018
		lb.modulate = Kit.CREAM
		b.add_child(lb)
		lb.position = Vector3(0, -0.085, 0.03)
	# map
	map_viewport = SubViewport.new()
	map_viewport.size = Vector2i(384, 288)
	map_viewport.transparent_bg = false
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(map_viewport)
	map_draw = preload("res://scripts/map_draw.gd").new()
	map_draw.size = Vector2(384, 288)
	map_viewport.add_child(map_draw)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.3, 0.92)
	quad.mesh = qm
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = map_viewport.get_texture()
	mm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mm.emission_enabled = true
	mm.emission_texture = map_viewport.get_texture()
	mm.emission_energy_multiplier = 0.35
	quad.material_override = mm
	add_child(quad)
	quad.position = Vector3(-1.5, 1.06, 0.35)
	quad.rotation = Vector3(-PI * 0.5 + 0.45, 0, 0)
	var mapn := _part(self, Vector3(-1.5, 1.06, 0.35))
	_clickable(mapn, "map", Vector3(1.3, 0.2, 0.9))


# --------------------------------------------------------------- furnace
func _build_furnace() -> void:
	var k := Kit.new(71)
	k.grime_h = 0.9
	k.cylp(Vector3(1.0, 1.25, 2.85), 0.78, 2.5, 12, Kit.RUST * 1.1)
	for y in [0.3, 1.1, 1.9, 2.4]:
		k.cylp(Vector3(1.0, y, 2.85), 0.82, 0.08, 12, Kit.IRON)
	# firebox frame
	k.boxp(Vector3(1.0, 0.72, 2.1), Vector3(0.7, 0.6, 0.1), Kit.IRON * 1.4)
	k.boxp(Vector3(1.0, 0.72, 2.14), Vector3(0.5, 0.4, 0.05), Color(0.05, 0.02, 0.01))
	# ash tray, poker, shovel
	k.boxp(Vector3(1.0, 0.15, 1.95), Vector3(0.7, 0.1, 0.3), Kit.IRON)
	k.rod(Vector3(0.3, 0.05, 2.1), Vector3(0.45, 1.1, 2.15), 0.03, Kit.IRON)
	k.rod(Vector3(2.0, 0.1, 2.0), Vector3(2.2, 1.2, 2.2), 0.04, Kit.WOOD)
	k.boxp(Vector3(1.98, 0.12, 1.98), Vector3(0.28, 0.04, 0.3), Kit.IRON, Vector3(0.3, 0.5, 0))
	# coal bin full of lumps
	k.boxp(Vector3(2.25, 0.3, 2.65), Vector3(0.85, 0.6, 1.1), Kit.WOOD * 0.8)
	for i in 30:
		k.boxp(Vector3(2.25 + randf_range(-0.35, 0.35), 0.6 + randf() * 0.15, 2.65 + randf_range(-0.45, 0.45)), Vector3(0.14, 0.11, 0.13), Color(0.05, 0.05, 0.05), Vector3(randf(), randf(), randf()))
	_mesh(self, k)
	var glow := Kit.new(72)
	glow.boxp(Vector3(1.0, 0.68, 2.16), Vector3(0.44, 0.3, 0.02), Color(1.0, 0.45, 0.1))
	glow.boxp(Vector3(1.0, 0.6, 2.17), Vector3(0.36, 0.1, 0.02), Color(1.0, 0.85, 0.35))
	fire_glow = _mesh(self, glow, true)
	furnace_door = _part(self, Vector3(0.75, 0.72, 2.07))
	var dk := Kit.new(73)
	dk.boxp(Vector3(0.25, 0, -0.03), Vector3(0.5, 0.42, 0.05), Kit.IRON * 1.7)
	for x in [0.12, 0.25, 0.38]:
		dk.boxp(Vector3(x, 0.08, -0.06), Vector3(0.06, 0.02, 0.01), Color(0.9, 0.35, 0.08))
	dk.boxp(Vector3(0.44, 0, -0.08), Vector3(0.04, 0.12, 0.05), Kit.BRASS)
	_mesh(furnace_door, dk)
	_clickable(furnace_door, "furnace", Vector3(0.7, 0.6, 0.3), Vector3(0.25, 0, 0))
	var bin := _part(self, Vector3(2.25, 0.6, 2.65))
	_clickable(bin, "coal", Vector3(0.9, 0.5, 1.1))
	_gauge(self, Vector3(1.0, 1.65, 2.06), Vector3(0, PI, 0), 0.14, "boiler")
	var lab := Label3D.new()
	lab.text = "CALDEIRA"
	lab.font_size = 22
	lab.pixel_size = 0.003
	lab.modulate = Kit.CREAM
	add_child(lab)
	lab.position = Vector3(1.0, 1.9, 2.05)
	lab.rotation = Vector3(0, PI, 0)


func _build_pipes_and_leaks() -> void:
	var k := Kit.new(81)
	var route := [Vector3(1.0, 2.3, 2.6), Vector3(1.0, 2.3, 1.1), Vector3(-0.9, 2.3, 1.1), Vector3(-0.9, 2.3, -2.6), Vector3(-2.4, 2.3, -2.6), Vector3(-2.4, 1.2, -2.6)]
	for i in route.size() - 1:
		k.rod(route[i], route[i + 1], 0.09, Kit.COPPER)
	var r2 := [Vector3(1.0, 2.2, 2.6), Vector3(2.35, 2.2, 2.0), Vector3(2.35, 2.0, -2.8), Vector3(2.35, 0.3, -2.8)]
	for i in r2.size() - 1:
		k.rod(r2[i], r2[i + 1], 0.07, Kit.COPPER * 0.85)
	k.rod(Vector3(-2.4, 2.3, -1.4), Vector3(-2.4, 1.9, -1.4), 0.07, Kit.COPPER)
	k.rod(Vector3(0.2, 2.3, 2.0), Vector3(0.2, 2.3, 1.1), 0.07, Kit.COPPER)
	k.rod(Vector3(1.7, 2.3, 1.1), Vector3(1.0, 2.3, 1.1), 0.07, Kit.COPPER)
	for p in route:
		k.cylp(p, 0.11, 0.12, 8, Kit.BRASS)
	_mesh(self, k)
	for i in LEAKS.size():
		var p: Vector3 = LEAKS[i]
		var v := _part(self, p)
		var vk := Kit.new(90 + i)
		vk.cylp(Vector3(0, -0.08, 0), 0.06, 0.12, 6, Kit.BRASS)
		vk.cyl(Kit.xf(Vector3(0, -0.16, 0)), 0.12, 0.12, 0.03, 8, Kit.RED, true)
		_mesh(v, vk)
		_clickable(v, "leak%d" % i, Vector3(0.45, 0.45, 0.45))
		leak_valves.append(v)
		var fx := CPUParticles3D.new()
		v.add_child(fx)
		fx.amount = 30
		fx.lifetime = 0.9
		fx.local_coords = false
		fx.direction = Vector3(randf_range(-1, 1), -0.6, randf_range(-1, 1)).normalized()
		fx.spread = 25
		fx.initial_velocity_min = 1.2
		fx.initial_velocity_max = 2.2
		fx.gravity = Vector3(0, 0.4, 0)
		fx.scale_amount_min = 0.5
		fx.scale_amount_max = 1.4
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.3))
		sc.add_point(Vector2(1, 2.0))
		fx.scale_amount_curve = sc
		var grad := Gradient.new()
		grad.set_color(0, Color(0.95, 0.95, 0.95, 0.7))
		grad.set_color(1, Color(0.8, 0.8, 0.8, 0.0))
		fx.color_ramp = grad
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12)
		var bmat := StandardMaterial3D.new()
		bmat.vertex_color_use_as_albedo = true
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = bmat
		fx.mesh = bm
		fx.emitting = false
		fx.layers = LAYER
		leak_fx.append(fx)


func _build_lights() -> void:
	var k := Kit.new(95)
	k.boxp(Vector3(0, 2.42, 0.6), Vector3(0.18, 0.08, 0.18), Kit.IRON)
	for i in 4:
		var a := i * PI * 0.5
		k.rod(Vector3(0, 2.4, 0.6), Vector3(cos(a) * 0.09, 2.2, 0.6 + sin(a) * 0.09), 0.015, Kit.IRON)
	_mesh(self, k)
	var g := Kit.new(96)
	g.boxp(Vector3(0, 2.28, 0.6), Vector3(0.08, 0.1, 0.08), Color(1.0, 0.85, 0.6))
	g.boxp(Vector3(0.2, 2.42, -2.3), Vector3(0.14, 0.1, 0.14), Color(0.9, 0.08, 0.05))
	_mesh(self, g, true)
	bulb = _light(Vector3(0, 2.15, 0.6), Color(1.0, 0.72, 0.42), 1.1, 7.0)
	fire_light = _light(Vector3(1.0, 0.75, 1.8), Color(1.0, 0.42, 0.12), 1.8, 4.5)
	alarm_light = _light(Vector3(0.2, 2.25, -2.3), Color(1.0, 0.05, 0.03), 0.0, 8.0)
	_light(Vector3(-1.5, 1.6, -2.7), Color(0.6, 0.8, 0.55), 0.35, 1.6)
	_light(Vector3(-1.6, 1.9, 0.4), Color(1.0, 0.8, 0.5), 0.5, 2.2)
	_light(Vector3(1.45, 1.9, -1.6), Color(1.0, 0.7, 0.4), 0.4, 1.8)


func _light(pos: Vector3, col: Color, energy: float, rng_: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	add_child(l)
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_
	l.omni_attenuation = 1.4
	l.light_cull_mask = 1 << (LAYER - 1)
	return l


func finalize() -> void:
	_set_layer(self)


## Push a point (local xz) out of walls and furniture.
func collide(p: Vector2, r := 0.28) -> Vector2:
	p.x = clampf(p.x, BOUNDS.position.x + r, BOUNDS.end.x - r)
	p.y = clampf(p.y, BOUNDS.position.y + r, BOUNDS.end.y - r)
	for o in obstacles:
		var q := Vector2(clampf(p.x, o.position.x, o.end.x), clampf(p.y, o.position.y, o.end.y))
		var d := p - q
		var l := d.length()
		if l < r:
			if l < 0.0001:
				# inside: push out along the shortest axis
				var dx1 := p.x - o.position.x
				var dx2 := o.end.x - p.x
				var dz1 := p.y - o.position.y
				var dz2 := o.end.y - p.y
				var m := minf(minf(dx1, dx2), minf(dz1, dz2))
				if m == dx1:
					p.x = o.position.x - r
				elif m == dx2:
					p.x = o.end.x + r
				elif m == dz1:
					p.y = o.position.y - r
				else:
					p.y = o.end.y + r
			else:
				p = q + d / l * r
	return p
