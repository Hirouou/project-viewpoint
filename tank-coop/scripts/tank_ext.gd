class_name TankExt
extends Node3D
## The steam tank as seen from outside. Forward is -Z.

const H := PI * 0.5
const LINKS := 58
const TRACK_HALF := 2.75  # half length of the straight run
const TRACK_R := 0.62

var turret: Node3D
var gun: Node3D  # pitches
var barrel: Node3D  # recoils
var periscope: Node3D
var muzzle: Node3D
var cam_visor: Node3D
var cam_scope: Node3D
var cam_peri: Node3D
var wheels: Array[Node3D] = []
var tracks: Array[MultiMesh] = []
var track_pos := [0.0, 0.0]
var smoke: CPUParticles3D
var snow_kick: Array[CPUParticles3D] = []
var headlight: SpotLight3D
var mg: Node3D  # pitches with the commander's view
var mg_barrel: Node3D
var mg_muzzle: Node3D
var mg_flash: Node3D
var _flash_t := 0.0
var bow: Node3D  # hull machine gun: turns only with the hull
var bow_muzzle: Node3D
var bow_flash: Node3D
var _bow_t := 0.0
var cam_bow: Node3D
var cam_mg: Node3D
var cam_hatch: Node3D  # the captain's eyes, standing in the open hatch
var rifle: Node3D
var rifle_muzzle: Node3D
var rifle_flash: Node3D
var lid: Node3D
var captain: Avatar  # seen from outside while he is out
var glasses: Node3D  # binoculars, as others see them
var carbine: Node3D
var _rifle_t := 0.0
var _rifle_pose := Vector3(0.13, -0.145, -0.40)


func _init() -> void:
	name = "TankExt"
	_hull()
	_running_gear()
	_turret()
	_effects()


func _rivets(k: Kit, a: Vector3, b: Vector3, n: Vector3, step := 0.22, r := 0.028) -> void:
	k.tex = Kit.T_IRON
	var c := maxi(int(a.distance_to(b) / step), 1)
	for i in c + 1:
		var p := a.lerp(b, float(i) / c)
		k.bolt(Kit.along(p - n, p + n), r, Kit.IRON)


func _hull() -> void:
	var k := Kit.new(4, Kit.T_WHITE, 0.55, 0.03)
	k.grime_h = 1.4
	var w := Color(0.44, 0.435, 0.41)
	var bare := Color(0.44, 0.40, 0.36)
	# side profile, extruded across the width
	var prof := PackedVector2Array([Vector2(-3.55, 0.75), Vector2(-3.05, 0.45), Vector2(3.3, 0.45), Vector2(3.6, 0.9), Vector2(3.5, 1.75), Vector2(-2.35, 1.75), Vector2(-3.75, 1.12)])
	k.extrude(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3.ZERO), prof, 2.9, w)
	# superstructure with sloped cheeks
	var sup := PackedVector2Array([Vector2(-1.45, 0), Vector2(1.45, 0), Vector2(1.2, 0.32), Vector2(-1.2, 0.32)])
	k.extrude(Kit.xf(Vector3(0, 1.74, -0.2)), sup, 3.9, w * 0.95)
	# bolted appliqué plates on the glacis
	var gt := Kit.xf(Vector3(0, 1.435, -3.05), Vector3(-0.423, 0, 0))
	k.tex = Kit.T_RUST
	for p in [[0.66, 0.02, 1.2, 1.15], [-0.72, -0.46, 1.1, 0.44]]:
		k.box(gt * Kit.xf(Vector3(p[0], 0.03, p[1])), Vector3(p[2], 0.07, p[3]), bare)
		for x in [-1, 1]:
			for z in [-1, 1]:
				k.bolt(gt * Kit.xf(Vector3(p[0] + x * (p[2] / 2 - 0.08), 0.065, p[1] + z * (p[3] / 2 - 0.08))), 0.035, Kit.IRON)
	# driver's hood
	k.tex = Kit.T_WHITE
	k.boxp(Vector3(-0.72, 1.86, -2.42), Vector3(1.05, 0.42, 0.75), w * 0.9)
	k.tex = Kit.T_IRON
	k.boxp(Vector3(-0.72, 1.90, -2.81), Vector3(0.82, 0.24, 0.05), Kit.IRON)
	k.tex = Kit.T_PLAIN
	k.boxp(Vector3(-0.72, 1.90, -2.84), Vector3(0.62, 0.10, 0.02), Kit.BLACK * 0.4)
	_rivets(k, Vector3(-1.2, 2.08, -2.1), Vector3(-0.25, 2.08, -2.1), Vector3.UP, 0.19)
	# bow machine gun: armoured blister and ball beside the driver
	k.tex = Kit.T_WHITE
	k.boxp(Vector3(0.74, 1.84, -2.42), Vector3(0.86, 0.40, 0.72), w * 0.9)
	_rivets(k, Vector3(0.36, 2.05, -2.1), Vector3(1.12, 2.05, -2.1), Vector3.UP, 0.19)
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(0.74, 1.86, -2.76), Vector3(-H, 0, 0)), [Vector2(0.24, 0), Vector2(0.24, 0.07), Vector2(0.17, 0.09)], 12, Kit.IRON)
	k.ball(Kit.xf(Vector3(0.74, 1.86, -2.80)), Vector3.ONE * 0.16, Kit.IRON * 0.9, 12, 8)
	# boiler drum lying across the engine deck
	k.tex = Kit.T_RUST
	var bt := Kit.xf(Vector3(0, 2.12, 2.45), Vector3(H, 0, 0))
	k.lathe(bt, [Vector2(0.35, -1.25), Vector2(0.85, -1.12), Vector2(1.05, -0.9), Vector2(1.05, 0.9), Vector2(0.85, 1.12), Vector2(0.35, 1.25)], 16, Color(0.34, 0.31, 0.29))
	k.tex = Kit.T_IRON
	for z in [-0.85, 0.0, 0.85]:
		k.lathe(bt, [Vector2(1.12, z - 0.07), Vector2(1.12, z + 0.07)], 16, Kit.IRON)
		for i in 16:
			var a := PI * i / 15.0
			k.ball(Kit.xf(Vector3(cos(a) * 1.13, 2.12 + sin(a) * 1.13, 2.45 + z)), Vector3.ONE * 0.035, Kit.IRON, 5, 3)
	# stack with a spark cap, stayed by rods
	k.tex = Kit.T_RUST
	k.lathe(Kit.xf(Vector3(0.45, 3.0, 2.9)), [Vector2(0.38, 0), Vector2(0.30, 0.2), Vector2(0.27, 1.5), Vector2(0.31, 1.52), Vector2(0.31, 1.62), Vector2(0.27, 1.64), Vector2(0.42, 1.95), Vector2(0.40, 2.05), Vector2(0.28, 1.95)], 12, Kit.RUST_DARK)
	k.tex = Kit.T_IRON
	for s in [[-0.7, 2.3], [1.2, 2.3], [0.45, 3.75]]:
		k.pipe([Vector3(s[0], 2.7, s[1]), Vector3(0.45, 4.55, 2.9)], 0.018, Kit.IRON, 4)
	k.tex = Kit.T_BRASS
	k.lathe(Kit.xf(Vector3(-0.35, 3.15, 2.2)), [Vector2(0.3, 0), Vector2(0.3, 0.25), Vector2(0.2, 0.42), Vector2(0.05, 0.48)], 10, Kit.BRASS * 0.7)
	k.bent_pipe([Vector3(-0.35, 3.3, 2.2), Vector3(-1.1, 3.3, 2.2), Vector3(-1.3, 2.4, 2.0), Vector3(-1.3, 1.7, 1.2)], 0.055, Color(0.42, 0.33, 0.27))
	k.bent_pipe([Vector3(0.9, 2.7, 2.0), Vector3(1.35, 2.5, 2.0), Vector3(1.35, 1.95, 1.0), Vector3(1.35, 1.95, -0.8)], 0.05, Color(0.42, 0.33, 0.27) * 0.8)
	# fenders, skirts, stowage
	for s in [-1, 1]:
		k.tex = Kit.T_WHITE
		k.boxp(Vector3(s * 1.86, 1.62, 0.0), Vector3(0.86, 0.05, 7.2), w * 0.85)
		k.boxp(Vector3(s * 1.86, 1.45, -3.72), Vector3(0.86, 0.05, 0.45), w * 0.8, Vector3(-0.8, 0, 0))
		for i in 5:
			if (i + s) % 4 == 2:
				continue
			k.tex = Kit.T_RUST if i % 2 else Kit.T_WHITE
			k.boxp(Vector3(s * 2.31, 1.33, -2.65 + i * 1.3), Vector3(0.045, 0.56, 1.22), bare if i % 2 else w * 0.8, Vector3(0, 0, s * k.rng.randf_range(-0.02, 0.10)))
			_rivets(k, Vector3(s * 2.335, 1.55, -3.15 + i * 1.3), Vector3(s * 2.335, 1.55, -2.15 + i * 1.3), Vector3(s, 0, 0), 0.33)
		k.tex = Kit.T_WOOD
		for i in 3:
			k.boxp(Vector3(s * 1.86, 1.76 + (i % 2) * 0.22, -1.3 + i * 0.55 * s), Vector3(0.6, 0.24, 0.5), Kit.WOOD * (0.7 + i * 0.1), Vector3(0, k.rng.randf_range(-0.1, 0.1), 0))
		k.tex = Kit.T_CLOTH
		k.lathe(Kit.xf(Vector3(s * 1.88, 1.82, 1.4 * s), Vector3(H, 0, 0)), [Vector2(0.12, -0.75), Vector2(0.19, -0.7), Vector2(0.17, 0.0), Vector2(0.19, 0.7), Vector2(0.12, 0.75)], 9, Color(0.42, 0.40, 0.30))
		k.tex = Kit.T_IRON
		k.chain(Vector3(s * 0.9, 1.05, -3.72), Vector3(s * 0.15, 1.05, -3.74), 0.35, 0.16)
		k.torus(Kit.xf(Vector3(s * 0.95, 0.95, -3.68)), 0.14, 0.04, Kit.IRON, 12, 5)
	# spare links and tow cable
	for i in 5:
		k.boxp(Vector3(-0.75 + i * 0.21, 1.02, -3.72), Vector3(0.17, 0.34, 0.09), Kit.IRON * 0.8, Vector3(0.5, 0, 0))
	k.tex = Kit.T_IRON
	k.bent_pipe([Vector3(1.32, 1.72, 2.9), Vector3(1.38, 1.76, 0.5), Vector3(1.3, 1.78, -1.6), Vector3(0.6, 1.8, -2.3)], 0.035, Kit.STEEL * 0.8, 0.3, 6)
	# snow caught on the flat parts
	k.tex = Kit.T_SNOW
	for p in [Vector3(1.8, 1.65, 2.9), Vector3(-1.8, 1.65, -2.7), Vector3(1.0, 1.76, 1.35), Vector3(-1.9, 1.65, 2.6), Vector3(0, 3.16, 2.75)]:
		k.ball(Kit.xf(p, Vector3(0, k.rng.randf() * 3, 0)), Vector3(0.36, 0.09, 0.5), Kit.SNOW, 9, 5)
	k.instance(self)


static func track_xf(d: float) -> Transform3D:
	# position on the stadium loop, d in metres
	var arc := PI * TRACK_R
	var straight := TRACK_HALF * 2.0
	var total := 2.0 * (arc + straight)
	d = fposmod(d, total)
	var y0 := 0.68
	if d < straight:  # ground run, moving backwards
		return Kit.xf(Vector3(0, y0 - TRACK_R, -TRACK_HALF + d))
	d -= straight
	if d < arc:
		var a := d / TRACK_R
		return Kit.xf(Vector3(0, y0 - cos(a) * TRACK_R, TRACK_HALF + sin(a) * TRACK_R), Vector3(-a, 0, 0))
	d -= arc
	if d < straight:
		var sag := 0.07 * absf(sin(d / straight * PI * 3.0))
		return Kit.xf(Vector3(0, y0 + TRACK_R - sag, TRACK_HALF - d), Vector3(PI, 0, 0))
	d -= straight
	var b := d / TRACK_R
	return Kit.xf(Vector3(0, y0 + cos(b) * TRACK_R, -TRACK_HALF - sin(b) * TRACK_R), Vector3(PI - b, 0, 0))


static func track_len() -> float:
	return 2.0 * (PI * TRACK_R + TRACK_HALF * 2.0)


func _running_gear() -> void:
	var lk := Kit.new(15, Kit.T_IRON, 0.9, 0.02)
	lk.boxp(Vector3(0, 0, 0), Vector3(0.66, 0.06, 0.235), Kit.IRON * 0.9)
	lk.boxp(Vector3(0, -0.045, 0.02), Vector3(0.62, 0.05, 0.07), Kit.STEEL * 0.8)
	lk.boxp(Vector3(0, 0.075, 0), Vector3(0.07, 0.12, 0.12), Kit.IRON)
	var lm := lk.mesh()
	for s in [-1, 1]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lm
		mm.instance_count = LINKS
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Kit.mat()
		add_child(mi)
		mi.position.x = s * 1.92
		tracks.append(mm)
		# drive sprocket, idler, road wheels, bogies
		for i in 7:
			var n := Node3D.new()
			add_child(n)
			var wk := Kit.new(20 + i, Kit.T_WHITE, 0.9, 0.02)
			var big := i == 0 or i == 6
			var r := 0.50 if big else 0.40
			n.position = Vector3(s * 1.92, 0.68 if big else 0.49, [-2.75, -1.9, -1.0, -0.05, 0.9, 1.85, 2.75][i])
			if big:
				wk.tex = Kit.T_IRON
				wk.gear(Kit.xf(Vector3(s * 0.2, 0, 0), Vector3(0, H, 0)), 0.56, 0.08, 15, Kit.IRON, 5)
				wk.gear(Kit.xf(Vector3(-s * 0.2, 0, 0), Vector3(0, H, 0)), 0.56, 0.08, 15, Kit.IRON, 5)
			else:
				var rot := Kit.xf(Vector3.ZERO, Vector3(0, 0, -s * H))
				wk.lathe(rot, [Vector2(r, -0.24), Vector2(r, 0.24), Vector2(r * 0.86, 0.24), Vector2(r * 0.8, 0.12), Vector2(r * 0.34, 0.16), Vector2(r * 0.32, 0.27), Vector2(r * 0.15, 0.29)], 14, Color(0.50, 0.47, 0.42))
				wk.tex = Kit.T_IRON
				for b in 6:
					var a := TAU * b / 6
					wk.bolt(rot * Kit.xf(Vector3(cos(a) * r * 0.56, 0.14, sin(a) * r * 0.56)), 0.03, Kit.IRON)
			wk.instance(n)
			n.set_meta("r", r)
			n.set_meta("side", s)
			wheels.append(n)
	_place_links()


func _place_links() -> void:
	var step := track_len() / LINKS
	for t in 2:
		for i in LINKS:
			tracks[t].set_instance_transform(i, track_xf(i * step + track_pos[t]))


func _turret() -> void:
	turret = Node3D.new()
	add_child(turret)
	turret.position = Vector3(0, 2.02, -0.35)
	var w := Color(0.45, 0.445, 0.42)
	var k := Kit.new(6, Kit.T_WHITE, 0.55, 0.03)
	# cast bowl, longer than wide
	var secs := []
	for p in [[0.0, 1.22, 1.35], [0.14, 1.34, 1.52], [0.5, 1.26, 1.42], [0.82, 1.0, 1.12], [0.96, 0.62, 0.7], [0.98, 0.1, 0.1]]:
		secs.append([Vector3(0, p[0], 0.08), p[1], p[2]])
	k.loft(Transform3D.IDENTITY, secs, 14, w)
	# bustle, bin and cheek plates
	k.extrude(Kit.xf(Vector3(0, 0.45, 1.65), Vector3(0, H, 0)), PackedVector2Array([Vector2(-0.55, -0.3), Vector2(0.4, -0.3), Vector2(0.5, 0.32), Vector2(-0.4, 0.3)]), 1.6, w * 0.85)
	k.tex = Kit.T_RUST
	for s in [-1, 1]:
		k.box(Kit.xf(Vector3(s * 1.18, 0.42, -0.72), Vector3(0, -s * 0.72, s * 0.16)), Vector3(0.07, 0.62, 0.95), Color(0.46, 0.42, 0.38))
		for y in [0.18, 0.66]:
			for z in [-0.36, 0.36]:
				k.bolt(Kit.xf(Vector3(s * 1.18, 0.42, -0.72), Vector3(0, -s * 0.72, s * 0.16)) * Kit.xf(Vector3(s * 0.035, y - 0.42, z), Vector3(0, 0, -s * H)), 0.035, Kit.IRON)
	# mantlet
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(0, 0.45, -1.3), Vector3(0, 0, H)), [Vector2(0.1, -0.62), Vector2(0.44, -0.58), Vector2(0.48, 0), Vector2(0.44, 0.58), Vector2(0.1, 0.62)], 12, Kit.IRON)
	# hatch with hinge, vents, grab rails
	k.tex = Kit.T_WHITE
	k.lathe(Kit.xf(Vector3(0.45, 0.92, 0.35)), [Vector2(0.42, 0), Vector2(0.42, 0.14), Vector2(0.36, 0.16), Vector2(0.34, 0.2), Vector2(0.05, 0.24)], 14, w * 0.9)
	k.tex = Kit.T_IRON
	k.torus(Kit.xf(Vector3(0.45, 1.17, 0.35), Vector3(H, 0, 0)), 0.09, 0.02, Kit.IRON, 10, 4)
	for s in [-1, 1]:
		k.bent_pipe([Vector3(s * 1.2, 0.55, 0.3), Vector3(s * 1.36, 0.62, 0.3), Vector3(s * 1.30, 0.62, 1.0), Vector3(s * 1.08, 0.55, 1.0)], 0.02, Kit.IRON, 0.08, 5)
	k.pipe([Vector3(-0.75, 0.7, 1.5), Vector3(-0.85, 2.9, 1.75)], 0.018, Kit.IRON, 4, 0.006)
	k.tex = Kit.T_CLOTH
	k.lathe(Kit.xf(Vector3(0, 0.9, 1.68), Vector3(0, 0, H)), [Vector2(0.1, -0.7), Vector2(0.17, -0.65), Vector2(0.15, 0), Vector2(0.17, 0.65), Vector2(0.1, 0.7)], 9, Color(0.45, 0.42, 0.32))
	k.tex = Kit.T_SNOW
	k.ball(Kit.xf(Vector3(-0.25, 0.97, 0.75)), Vector3(0.5, 0.07, 0.4), Kit.SNOW, 9, 5)
	k.instance(turret)
	gun = Node3D.new()
	turret.add_child(gun)
	gun.position = Vector3(0, 0.45, -1.35)
	barrel = Node3D.new()
	gun.add_child(barrel)
	var g := Kit.new(8, Kit.T_WHITE, 0.6, 0.02)
	var fw := Vector3(-H, 0, 0)
	g.lathe(Kit.xf(Vector3.ZERO, fw), [Vector2(0.34, 0.2), Vector2(0.31, 0.65), Vector2(0.22, 0.75), Vector2(0.21, 1.75), Vector2(0.24, 1.76), Vector2(0.24, 1.9), Vector2(0.165, 1.92), Vector2(0.14, 4.1)], 12, w * 0.9)
	g.tex = Kit.T_IRON
	g.lathe(Kit.xf(Vector3.ZERO, fw), [Vector2(0.17, 4.05), Vector2(0.25, 4.1), Vector2(0.25, 4.22), Vector2(0.17, 4.25), Vector2(0.17, 4.36), Vector2(0.24, 4.39), Vector2(0.24, 4.55), Vector2(0.13, 4.57), Vector2(0.11, 4.3)], 12, Kit.IRON)
	# recoil tubes under the barrel, canvas lashings
	for s in [-1, 1]:
		g.pipe([Vector3(s * 0.13, -0.24, -0.3), Vector3(s * 0.13, -0.24, -1.8)], 0.055, Kit.STEEL * 0.8, 7)
	g.tex = Kit.T_CLOTH
	for z in [-2.35, -2.52, -2.69, -3.2]:
		g.torus(Kit.xf(Vector3(0, 0, z), Vector3(0.12, 0, 0)), 0.165, 0.045, Color(0.42, 0.38, 0.28), 10, 5)
	g.instance(barrel)
	muzzle = Node3D.new()
	barrel.add_child(muzzle)
	muzzle.position = Vector3(0, 0, -4.7)
	cam_scope = Node3D.new()
	gun.add_child(cam_scope)
	cam_scope.position = Vector3(0.42, 0.32, -0.75)
	periscope = Node3D.new()
	turret.add_child(periscope)
	periscope.position = Vector3(-0.45, 0.9, 0.3)
	var pk := Kit.new(9, Kit.T_IRON, 0.9, 0.02)
	pk.lathe(Transform3D.IDENTITY, [Vector2(0.24, 0), Vector2(0.24, 0.1), Vector2(0.13, 0.14), Vector2(0.13, 0.42)], 10, Kit.IRON)
	pk.boxp(Vector3(0, 0.52, 0), Vector3(0.32, 0.24, 0.3), Kit.IRON)
	pk.boxp(Vector3(0, 0.66, -0.05), Vector3(0.36, 0.04, 0.44), Kit.IRON)
	pk.tex = Kit.T_PLAIN
	pk.boxp(Vector3(0, 0.52, -0.155), Vector3(0.24, 0.13, 0.01), Color(0.16, 0.22, 0.24))
	pk.instance(periscope)
	_cupola()
	_machine_gun()
	_bow_gun()
	rifle_flash = mg_flash.duplicate()
	rifle_muzzle.add_child(rifle_flash)
	rifle_flash.scale = Vector3.ONE * 0.35
	rifle_flash.visible = false
	cam_peri = Node3D.new()
	periscope.add_child(cam_peri)
	cam_peri.position = Vector3(0, 0.55 + 0.32, -0.3)
	cam_visor = Node3D.new()
	add_child(cam_visor)
	cam_visor.position = Vector3(-0.72, 1.92, -2.9)


func _machine_gun() -> void:
	mg = Node3D.new()
	gun.add_child(mg)
	mg.position = Vector3(-0.02, 0.62, -0.35)
	mg.scale = Vector3.ONE * 1.45
	var k := Kit.new(31, Kit.T_IRON, 1.4, 0.01)
	k.boxp(Vector3(-0.12, 0, 0.02), Vector3(0.16, 0.07, 0.12), Kit.IRON)
	k.boxp(Vector3(0, 0, 0.12), Vector3(0.13, 0.17, 0.56), Kit.IRON)
	k.boxp(Vector3(0, 0.10, 0.10), Vector3(0.11, 0.04, 0.40), Kit.STEEL * 0.8)
	k.tex = Kit.T_PAINT
	k.boxp(Vector3(0.18, -0.05, 0.10), Vector3(0.20, 0.26, 0.32), Kit.OLIVE)
	k.tex = Kit.T_BRASS
	for i in 5:
		k.lathe(Kit.xf(Vector3(0.15 - i * 0.022, 0.09 + 0.035 * sin(i * 0.7), 0.02), Vector3(-H, 0, 0)), [Vector2(0.012, -0.05), Vector2(0.012, 0.03), Vector2(0.004, 0.06)], 6, Kit.BRASS)
	k.instance(mg)
	mg_barrel = Node3D.new()
	mg.add_child(mg_barrel)
	var b := Kit.new(32, Kit.T_IRON, 1.4, 0.008)
	var prof := [Vector2(0.03, 0.1), Vector2(0.062, 0.12)]
	for i in 7:
		prof.append_array([Vector2(0.062, 0.18 + i * 0.09), Vector2(0.045, 0.185 + i * 0.09), Vector2(0.045, 0.205 + i * 0.09), Vector2(0.062, 0.21 + i * 0.09)])
	prof.append_array([Vector2(0.058, 0.84), Vector2(0.024, 0.86), Vector2(0.024, 1.12), Vector2(0.045, 1.13), Vector2(0.052, 1.27), Vector2(0.03, 1.27), Vector2(0.02, 1.18)])
	b.lathe(Kit.xf(Vector3.ZERO, Vector3(-H, 0, 0)), prof, 10, Kit.IRON)
	b.instance(mg_barrel)
	mg_muzzle = Node3D.new()
	mg_barrel.add_child(mg_muzzle)
	mg_muzzle.position = Vector3(0, 0, -1.32)
	mg_flash = Node3D.new()
	mg_muzzle.add_child(mg_flash)
	Kit.halo(mg_flash, Vector3.ZERO, 0.75, Color(1.0, 0.72, 0.3, 1.0))
	var g := Kit.new(33)
	for i in 3:
		var a := TAU * i / 3
		g.pipe([Vector3.ZERO, Vector3(cos(a) * 0.05, sin(a) * 0.05, -0.12), Vector3(cos(a) * 0.12, sin(a) * 0.12, -0.24)], 0.03, Color(1.0, 0.85, 0.5), 4, 0.002)
	g.pipe([Vector3.ZERO, Vector3(0, 0, -0.42)], 0.04, Color(1.0, 0.9, 0.6), 5, 0.002)
	g.instance(mg_flash, true)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.light_energy = 3.0
	l.omni_range = 9.0
	l.light_cull_mask = 1
	mg_flash.add_child(l)
	mg_flash.visible = false
	# saddle on the cannon, and a ring sight for the eye behind it
	var c := Kit.new(35, Kit.T_IRON, 1.4, 0.008)
	c.boxp(Vector3(0, -0.17, 0.02), Vector3(0.18, 0.20, 0.34), Kit.IRON)
	c.torus(Kit.xf(Vector3(0, 0.21, 0.02)), 0.045, 0.006, Kit.STEEL * 0.6, 14, 4)
	c.rod(Vector3(0, 0.10, 0.02), Vector3(0, 0.166, 0.02), 0.006, Kit.STEEL * 0.6)
	c.rod(Vector3(0, 0.05, -1.10), Vector3(0, 0.185, -1.10), 0.006, Kit.STEEL * 0.6)
	c.instance(mg)
	cam_mg = Node3D.new()
	mg.add_child(cam_mg)
	cam_mg.position = Vector3(0, 0.215, 0.62)
	cam_mg.scale = Vector3.ONE / 1.45


## Raised ring with vision blocks round the captain's hatch.
func _cupola() -> void:
	var k := Kit.new(12, Kit.T_WHITE, 0.6, 0.02)
	var c := Vector3(-0.45, 0.80, 0.42)
	k.lathe(Kit.xf(c), [Vector2(0.52, 0), Vector2(0.52, 0.30), Vector2(0.44, 0.36), Vector2(0.38, 0.36), Vector2(0.38, 0.10)], 14, Color(0.42, 0.415, 0.39))
	k.tex = Kit.T_IRON
	for i in 7:
		var a := -2.1 + i * 0.7
		var t := Kit.xf(c + Vector3(sin(a), 0, -cos(a)) * 0.52 + Vector3(0, 0.22, 0), Vector3(0, -a, 0))
		k.box(t, Vector3(0.24, 0.13, 0.08), Kit.IRON)
		k.tex = Kit.T_PLAIN
		k.box(t * Kit.xf(Vector3(0, 0, -0.042)), Vector3(0.17, 0.06, 0.01), Color(0.42, 0.24, 0.10))
		k.tex = Kit.T_IRON
	k.lathe(Kit.xf(c + Vector3(0, 0.1, 0)), [Vector2(0.39, 0), Vector2(0.01, 0.005)], 14, Kit.BLACK * 0.5)
	k.instance(turret)
	lid = Node3D.new()
	turret.add_child(lid)
	lid.position = c + Vector3(0, 0.36, 0.42)
	var l := Kit.new(14, Kit.T_WHITE, 0.6, 0.012)
	l.lathe(Kit.xf(Vector3(0, 0, -0.42)), [Vector2(0.01, -0.01), Vector2(0.42, -0.01), Vector2(0.44, 0.02), Vector2(0.40, 0.05), Vector2(0.01, 0.07)], 14, Color(0.42, 0.415, 0.39))
	l.tex = Kit.T_IRON
	l.torus(Kit.xf(Vector3(0, -0.03, -0.42), Vector3(H, 0, 0)), 0.12, 0.018, Kit.IRON, 10, 4)
	l.pipe([Vector3(-0.14, 0, 0), Vector3(0.14, 0, 0)], 0.03, Kit.IRON, 6)
	l.instance(lid)
	captain = Avatar.new()
	turret.add_child(captain)
	captain.setup(Color(0.45, 0.34, 0.13), "", 1)
	_outdoors(captain)
	captain.visible = false
	glasses = Node3D.new()
	turret.add_child(glasses)
	var g := Kit.new(37, Kit.T_LEATHER, 2.0, 0.002)
	for x in [-0.036, 0.036]:
		g.pipe([Vector3(x, 0, 0.05), Vector3(x, 0, -0.02)], 0.022, Kit.BLACK * 1.6, 9)
		g.pipe([Vector3(x * 1.25, 0, -0.02), Vector3(x * 1.25, 0, -0.11)], 0.034, Kit.BLACK * 1.6, 9)
		g.tex = Kit.T_IRON
		g.torus(Kit.xf(Vector3(x * 1.25, 0, -0.11)), 0.033, 0.005, Kit.STEEL, 10, 4)
		g.tex = Kit.T_LEATHER
	g.boxp(Vector3(0, 0, -0.03), Vector3(0.05, 0.02, 0.07), Kit.IRON)
	g.instance(glasses)
	glasses.visible = false
	cam_hatch = Node3D.new()
	add_child(cam_hatch)
	_carbine()


func _outdoors(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = 1
	if n is Label3D:
		n.visible = false
	if n is MeshInstance3D and n.material_override == Kit.mat(true):
		n.material_override = Kit.mat(false)
	for c in n.get_children():
		_outdoors(c)


## The captain's own weapon, held in front of his eyes.
func _carbine() -> void:
	rifle = Node3D.new()
	cam_hatch.add_child(rifle)
	rifle.position = _rifle_pose
	var k := Kit.new(36, Kit.T_WOOD, 2.4, 0.002)
	k.extrude(Kit.xf(Vector3(0, -0.02, 0.12), Vector3(0, H, 0)), PackedVector2Array([Vector2(-0.30, -0.10), Vector2(-0.30, 0.02), Vector2(-0.06, 0.035), Vector2(0.34, 0.03), Vector2(0.34, -0.012), Vector2(0.02, -0.03)]), 0.042, Kit.WOOD * 1.1)
	k.tex = Kit.T_IRON
	k.boxp(Vector3(0, 0.025, -0.02), Vector3(0.036, 0.045, 0.24), Kit.IRON * 0.9)
	k.boxp(Vector3(0, -0.085, -0.05), Vector3(0.028, 0.13, 0.055), Kit.IRON * 0.7, Vector3(0.15, 0, 0))
	k.pipe([Vector3(0, 0.025, -0.1), Vector3(0, 0.025, -0.62)], 0.011, Kit.STEEL * 0.7, 8)
	k.boxp(Vector3(0, 0.055, 0.05), Vector3(0.026, 0.022, 0.012), Kit.IRON * 0.6)
	k.boxp(Vector3(0, 0.050, -0.60), Vector3(0.005, 0.036, 0.008), Kit.IRON * 0.6)
	# gloved hands and sleeves
	k.tex = Kit.T_LEATHER
	var glove := Color(0.20, 0.14, 0.10)
	k.ball(Kit.xf(Vector3(0.008, -0.05, 0.10)), Vector3(0.036, 0.042, 0.045), glove, 9, 6)
	k.ball(Kit.xf(Vector3(-0.012, -0.03, -0.26)), Vector3(0.038, 0.034, 0.055), glove, 9, 6)
	k.tex = Kit.T_CLOTH
	k.pipe([Vector3(0.012, -0.065, 0.12), Vector3(0.10, -0.26, 0.34)], 0.045, Color(0.30, 0.33, 0.27), 9, 0.06)
	k.pipe([Vector3(-0.02, -0.045, -0.23), Vector3(-0.20, -0.30, 0.12)], 0.042, Color(0.30, 0.33, 0.27), 9, 0.06)
	k.instance(rifle)
	# the same weapon in his hands, for everyone looking from outside
	carbine = rifle.duplicate()
	turret.add_child(carbine)
	carbine.visible = false
	rifle_muzzle = Node3D.new()
	rifle.add_child(rifle_muzzle)
	rifle_muzzle.position = Vector3(0, 0.025, -0.64)
	rifle.visible = false


func _bow_gun() -> void:
	bow = Node3D.new()
	add_child(bow)
	bow.position = Vector3(0.74, 1.86, -2.80)
	var b := Kit.new(34, Kit.T_IRON, 1.4, 0.008)
	b.lathe(Kit.xf(Vector3.ZERO, Vector3(-H, 0, 0)), [Vector2(0.075, 0.1), Vector2(0.07, 0.62), Vector2(0.032, 0.66), Vector2(0.032, 0.86), Vector2(0.055, 0.88), Vector2(0.06, 1.0), Vector2(0.03, 1.0), Vector2(0.02, 0.9)], 10, Kit.IRON)
	for i in 5:
		b.torus(Kit.xf(Vector3(0, 0, -0.18 - i * 0.1)), 0.072, 0.012, Kit.STEEL * 0.7, 10, 4)
	b.instance(bow)
	bow_muzzle = Node3D.new()
	bow.add_child(bow_muzzle)
	bow_muzzle.position = Vector3(0, 0, -1.05)
	bow_flash = mg_flash.duplicate()
	bow_muzzle.add_child(bow_flash)
	bow_flash.visible = false
	cam_bow = Node3D.new()
	bow.add_child(cam_bow)
	cam_bow.position = Vector3(0, 0.17, 0.02)


## Lid up and captain out (mode 1 carbine, 2 binoculars), or all shut.
## mine: this phone is the captain, so his own body stays out of the way.
func hatch(mode: int, mine: bool, dt: float) -> void:
	var out := mode > 0
	lid.rotation.x = lerpf(lid.rotation.x, 1.9 if out else 0.0, 1.0 - exp(-7.0 * dt))
	cam_hatch.position = turret.transform * Vector3(-0.45, 2.05, 0.36)
	cam_hatch.rotation = Vector3(cam_peri.rotation.x, turret.rotation.y + periscope.rotation.y, 0)
	rifle.visible = mode == 1
	_rifle_t -= dt
	if _rifle_t <= 0.0:
		rifle_flash.visible = false
	rifle.position = rifle.position.lerp(_rifle_pose, 1.0 - exp(-14.0 * dt))
	captain.visible = out and not mine
	glasses.visible = captain.visible and mode == 2
	carbine.visible = captain.visible and mode == 1
	if captain.visible:
		captain.target_pos = Vector3(-0.45, 0.52, 0.42)
		captain.position = captain.target_pos
		captain.target_yaw = periscope.rotation.y
		captain.target_pitch = cam_peri.rotation.x * 0.7
		var b := Basis.from_euler(Vector3(cam_peri.rotation.x, periscope.rotation.y, 0))
		var eye := Vector3(-0.45, 2.05, 0.36)
		glasses.transform = Transform3D(b, eye + b * Vector3(0, -0.01, -0.17))
		carbine.transform = Transform3D(b, eye + b * Vector3(0.12, -0.17, -0.27))
		if mode == 1:
			captain.hands = [eye + b * Vector3(0.10, -0.18, -0.52), eye + b * Vector3(0.16, -0.22, -0.20)]
		else:
			captain.hands = [eye + b * Vector3(-0.07, -0.03, -0.17), eye + b * Vector3(0.07, -0.03, -0.17)]
		captain.update_anim(dt)


func rifle_kick() -> void:
	_rifle_t = 0.05
	rifle_flash.visible = true
	rifle.position = _rifle_pose + Vector3(0, 0.012, 0.07)


func bow_kick() -> void:
	_bow_t = 0.045
	bow_flash.visible = true
	bow_flash.rotation.z = randf() * TAU


func mg_kick() -> void:
	_flash_t = 0.045
	mg_flash.visible = true
	mg_flash.rotation.z = randf() * TAU
	mg_barrel.position.z = 0.05


func _effects() -> void:
	# headlamp in a guard
	var lp := Vector3(1.15, 1.95, -2.75)
	var k := Kit.new(3, Kit.T_IRON, 0.9, 0.015)
	k.lathe(Kit.xf(lp, Vector3(-H, 0, 0)), [Vector2(0.06, -0.2), Vector2(0.17, -0.1), Vector2(0.2, 0.1), Vector2(0.17, 0.1)], 12, Kit.IRON)
	k.pipe([lp + Vector3(0, -0.4, 0.05), lp + Vector3(0, -0.1, 0.05)], 0.03, Kit.IRON, 5)
	k.instance(self)
	var g := Kit.new(3)
	g.lathe(Kit.xf(lp, Vector3(-H, 0, 0)), [Vector2(0.16, 0.08), Vector2(0.1, 0.13), Vector2(0.02, 0.14)], 12, Color(1.0, 0.86, 0.56))
	g.instance(self, true)
	Kit.halo(self, lp + Vector3(0, 0, -0.25), 1.6, Color(1.0, 0.75, 0.42, 0.35))
	headlight = SpotLight3D.new()
	add_child(headlight)
	headlight.position = lp + Vector3(0, 0, -0.3)
	headlight.light_color = Color(1.0, 0.80, 0.52)
	headlight.light_energy = 9.0
	headlight.spot_range = 42
	headlight.spot_angle = 26
	headlight.spot_attenuation = 1.1
	headlight.light_cull_mask = 1
	headlight.rotation.x = -0.10
	smoke = _puffs(Vector3(0.45, 5.05, 2.9), 44, 4.5, Color(0.035, 0.034, 0.038, 0.85), Color(0.10, 0.105, 0.12, 0.0), 1.3, 2.6)
	smoke.direction = Vector3(0, 1, 0.2)
	smoke.spread = 9
	smoke.initial_velocity_min = 1.6
	smoke.initial_velocity_max = 3.2
	smoke.gravity = Vector3(0.9, 0.2, 0.7)
	for s in [-1, 1]:
		var p := _puffs(Vector3(s * 1.92, 0.3, 3.4), 18, 1.0, Color(0.55, 0.58, 0.64, 0.6), Color(0.4, 0.43, 0.48, 0.0), 0.5, 1.1)
		p.direction = Vector3(0, 0.8, 1)
		p.spread = 28
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 2.6
		p.gravity = Vector3(0, -2.5, 0)
		p.emitting = false
		snow_kick.append(p)


func _puffs(pos: Vector3, n: int, life: float, c0: Color, c1: Color, s0: float, s1: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	add_child(p)
	p.position = pos
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.preprocess = life
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	p.angle_max = 360
	p.angular_velocity_max = 25
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.3))
	sc.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	p.color_ramp = g
	p.mesh = QuadMesh.new()
	p.mesh.material = Kit.sprite_mat("puff", false, Color.WHITE)
	return p


func animate(speed: float, yaw_rate: float, turret_yaw: float, gun_pitch: float, peri_yaw: float, throttle: float, delta: float, peri_pitch := 0.0) -> void:
	turret.rotation.y = turret_yaw
	gun.rotation.x = gun_pitch
	periscope.rotation.y = peri_yaw
	cam_peri.rotation.x = peri_pitch
	_bow_t -= delta
	if _bow_t <= 0.0:
		bow_flash.visible = false
	_flash_t -= delta
	if _flash_t <= 0.0:
		mg_flash.visible = false
	mg_barrel.position.z = lerpf(mg_barrel.position.z, 0.0, 1.0 - exp(-30.0 * delta))
	for w in wheels:
		var v: float = speed + w.get_meta("side") * yaw_rate * 1.9
		w.rotation.x -= v / w.get_meta("r") * delta
	track_pos[0] += (speed - yaw_rate * 1.9) * delta
	track_pos[1] += (speed + yaw_rate * 1.9) * delta
	_place_links()
	smoke.speed_scale = 0.8 + absf(throttle) * 0.6
	for p in snow_kick:
		p.emitting = absf(speed) > 1.0
	barrel.position.z = lerpf(barrel.position.z, 0.0, 1.0 - exp(-4.0 * delta))


func recoil() -> void:
	barrel.position.z = 0.6
