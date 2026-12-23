class_name WarModels
extends RefCounted
## Bodies of the people and machines fighting on our side.

const H := PI * 0.5
const COAT := Color(0.33, 0.32, 0.24)
const DRAB := Color(0.36, 0.38, 0.29)


## Soldier, in pieces for MultiMeshes. Origin of the trunk is the hip,
## forward is -Z. aim: rifle at the shoulder instead of across the chest.
static func trunk(aim: bool) -> ArrayMesh:
	var k := Kit.new(31, Kit.T_CLOTH, 2.0, 0.004)
	k.loft(Transform3D.IDENTITY, [
		[Vector3(0, -0.16, 0), 0.20, 0.17], [Vector3(0, 0.0, 0), 0.17, 0.14], [Vector3(0, 0.10, 0), 0.165, 0.125],
		[Vector3(0, 0.32, -0.01), 0.205, 0.15], [Vector3(0, 0.46, 0), 0.20, 0.135], [Vector3(0, 0.55, 0), 0.09, 0.08]], 8, COAT)
	# pack, blanket roll, belt
	k.boxp(Vector3(0, 0.32, 0.20), Vector3(0.30, 0.34, 0.15), COAT * 0.8)
	k.cylp(Vector3(-0.21, 0.52, 0.20), 0.065, 0.42, 7, Color(0.42, 0.40, 0.33), Vector3(0, 0, -H))
	k.tex = Kit.T_LEATHER
	k.lathe(Transform3D(Basis.from_scale(Vector3(1.2, 1, 0.95)), Vector3(0, 0.06, 0)), [Vector2(0.15, -0.025), Vector2(0.15, 0.025)], 8, Color(0.25, 0.16, 0.11))
	for s in [-1, 1]:
		k.boxp(Vector3(s * 0.10, 0.05, -0.15), Vector3(0.09, 0.09, 0.06), Color(0.27, 0.18, 0.12))
	# head and dished helmet
	k.tex = Kit.T_SKIN
	k.loft(Kit.xf(Vector3(0, 0.56, -0.015)), [[Vector3(0, 0.0, 0.01), 0.055, 0.06], [Vector3(0, 0.06, -0.015), 0.07, 0.085], [Vector3(0, 0.15, 0), 0.08, 0.095], [Vector3(0, 0.22, 0), 0.07, 0.085]], 7, Color(0.58, 0.47, 0.40))
	k.tex = Kit.T_PAINT
	k.lathe(Kit.xf(Vector3(0, 0.71, -0.01), Vector3(0.08, 0, 0)), [Vector2(0.165, -0.01), Vector2(0.155, 0.02), Vector2(0.115, 0.05), Vector2(0.09, 0.115), Vector2(0.02, 0.145)], 9, DRAB * 0.9)
	# arms and rifle
	k.tex = Kit.T_CLOTH
	var butt := Vector3(0.12, 0.46, -0.10) if aim else Vector3(0.20, 0.10, -0.20)
	var tip := Vector3(0.05, 0.50, -1.12) if aim else Vector3(-0.30, 0.66, -0.36)
	var grip := butt.lerp(tip, 0.22)
	var fore := butt.lerp(tip, 0.55)
	k.pipe([Vector3(0.20, 0.44, 0), Vector3(0.31, 0.24, -0.10 if not aim else -0.16), grip], 0.055, COAT * 0.95, 6, 0.04)
	k.pipe([Vector3(-0.20, 0.44, 0), Vector3(-0.27, 0.24, -0.16 if not aim else -0.28), fore], 0.055, COAT * 0.95, 6, 0.04)
	k.tex = Kit.T_SKIN
	k.ball(Kit.xf(grip), Vector3.ONE * 0.045, Color(0.5, 0.4, 0.34), 5, 4)
	k.ball(Kit.xf(fore), Vector3.ONE * 0.045, Color(0.5, 0.4, 0.34), 5, 4)
	k.tex = Kit.T_WOOD
	k.rod(butt - Vector3(0, 0.03, 0), butt.lerp(tip, 0.65), 0.05, Kit.WOOD * 0.8)
	k.tex = Kit.T_IRON
	k.rod(butt.lerp(tip, 0.3) + Vector3(0, 0.025, 0), tip, 0.024, Kit.IRON * 0.8)
	return k.mesh()


static func thigh() -> ArrayMesh:
	var k := Kit.new(32, Kit.T_CLOTH, 2.0, 0.004)
	k.pipe([Vector3(0, 0.04, 0), Vector3(0, -0.2, -0.01), Vector3(0, -0.42, 0)], 0.09, COAT * 0.75, 6, 0.065)
	return k.mesh()


static func shin() -> ArrayMesh:
	var k := Kit.new(33, Kit.T_CLOTH, 2.0, 0.004)
	k.pipe([Vector3(0, 0.02, 0), Vector3(0, -0.36, 0.01)], 0.068, COAT * 0.7, 6, 0.055)
	k.tex = Kit.T_LEATHER
	k.boxp(Vector3(0, -0.40, -0.04), Vector3(0.11, 0.09, 0.27), Color(0.15, 0.11, 0.09))
	return k.mesh()


## Allied medium tank: riveted, tall, olive under the dirt. Returns
## [root, turret, gun, muzzle].
static func ally(seed_: int, badge: String) -> Array:
	var root := Node3D.new()
	var k := Kit.new(seed_, Kit.T_PAINT, 0.6, 0.03)
	k.grime_h = 1.3
	var c := DRAB * (0.95 + 0.12 * (seed_ % 3))
	var side := PackedVector2Array([Vector2(-2.9, 0.75), Vector2(-2.6, 0.5), Vector2(2.7, 0.5), Vector2(2.95, 0.95), Vector2(2.75, 1.65), Vector2(-1.7, 1.75), Vector2(-3.0, 1.15)])
	k.extrude(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3.ZERO), side, 1.75, c)
	k.boxp(Vector3(0, 1.80, 1.35), Vector3(1.9, 0.28, 2.3), c * 0.85)
	k.boxp(Vector3(-0.45, 1.72, -1.75), Vector3(0.6, 0.34, 0.6), c * 0.95)
	k.tex = Kit.T_PLAIN
	k.boxp(Vector3(-0.45, 1.76, -2.06), Vector3(0.4, 0.08, 0.02), Kit.BLACK * 0.4)
	k.tex = Kit.T_IRON
	for s in [-1, 1]:
		# track as one worn loop, wheels standing out of it
		var loop := PackedVector2Array([Vector2(-2.75, 0.10), Vector2(2.45, 0.10), Vector2(3.05, 0.55), Vector2(3.05, 0.95), Vector2(2.6, 1.28), Vector2(-2.7, 1.28), Vector2(-3.25, 0.95), Vector2(-3.2, 0.6)])
		k.extrude(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(s * 1.22, 0, 0)), loop, 0.52, Kit.IRON * 0.55)
		for i in 6:
			k.lathe(Kit.xf(Vector3(s * 1.46, 0.52, -2.2 + i * 0.86), Vector3(0, 0, -s * H)), [Vector2(0.38, 0), Vector2(0.38, 0.06), Vector2(0.24, 0.07), Vector2(0.10, 0.12), Vector2(0.02, 0.12)], 10, c * 0.7)
		k.tex = Kit.T_PAINT
		k.boxp(Vector3(s * 1.24, 1.36, 0.0), Vector3(0.66, 0.05, 5.9), c * 0.8)
		k.tex = Kit.T_CLOTH
		k.cylp(Vector3(s * 1.2, 1.52, 1.2), 0.15, 1.3, 7, Color(0.42, 0.40, 0.30), Vector3(H, 0, 0))
		k.tex = Kit.T_WOOD
		k.boxp(Vector3(s * 1.2, 1.52, -0.7), Vector3(0.45, 0.28, 0.6), Kit.WOOD * 0.8)
		k.tex = Kit.T_IRON
		k.cylp(Vector3(s * 0.6, 1.75, 2.55), 0.10, 0.75, 7, Kit.RUST_DARK, Vector3(-0.5, 0, 0))
	k.tex = Kit.T_SNOW
	k.ball(Kit.xf(Vector3(0.2, 1.95, 1.6)), Vector3(0.6, 0.07, 0.7), Kit.SNOW, 8, 4)
	k.instance(root)
	var tu := Node3D.new()
	root.add_child(tu)
	tu.position = Vector3(0, 1.78, -0.25)
	var tk := Kit.new(seed_ + 1, Kit.T_PAINT, 0.6, 0.03)
	tk.lathe(Transform3D(Basis.from_scale(Vector3(0.92, 1, 1.15)), Vector3.ZERO), [Vector2(1.05, -0.05), Vector2(1.08, 0.1), Vector2(0.98, 0.62), Vector2(0.82, 0.78), Vector2(0.05, 0.82)], 10, c)
	tk.lathe(Kit.xf(Vector3(0.32, 0.78, 0.25)), [Vector2(0.36, 0), Vector2(0.36, 0.26), Vector2(0.30, 0.32), Vector2(0.02, 0.36)], 9, c * 0.9)
	tk.boxp(Vector3(0, 0.36, 1.2), Vector3(1.1, 0.45, 0.45), c * 0.85)
	tk.tex = Kit.T_IRON
	tk.pipe([Vector3(-0.55, 0.7, 0.7), Vector3(-0.6, 2.4, 0.85)], 0.012, Kit.IRON, 4)
	# white band and name for friend-or-foe
	tk.tex = Kit.T_WHITE
	tk.lathe(Transform3D(Basis.from_scale(Vector3(0.93, 1, 1.16)), Vector3(0, 0.44, 0)), [Vector2(1.028, 0), Vector2(1.012, 0.10)], 10, Color(0.72, 0.71, 0.66), false)
	tk.instance(tu)
	for s in [-1, 1]:
		var l := Label3D.new()
		l.text = badge
		l.font = load("res://fonts/BlackOpsOne.ttf")
		l.font_size = 40
		l.pixel_size = 0.0062
		l.modulate = Color(0.80, 0.78, 0.70)
		l.outline_size = 0
		l.shaded = true
		tu.add_child(l)
		l.position = Vector3(s * 1.02, 0.24, 0.1)
		l.rotation = Vector3(-0.17, s * H, 0)
	var gun := Node3D.new()
	tu.add_child(gun)
	gun.position = Vector3(0, 0.32, -1.0)
	var gk := Kit.new(seed_ + 2, Kit.T_PAINT, 0.6, 0.02)
	gk.boxp(Vector3(0, 0, -0.1), Vector3(0.75, 0.5, 0.4), c * 0.9)
	gk.tex = Kit.T_IRON
	gk.lathe(Kit.xf(Vector3(0, 0, -0.2), Vector3(-H, 0, 0)), [Vector2(0.17, 0), Vector2(0.15, 0.5), Vector2(0.095, 0.55), Vector2(0.08, 2.5), Vector2(0.13, 2.52), Vector2(0.13, 2.85), Vector2(0.06, 2.86)], 9, Kit.IRON * 0.85)
	gk.instance(gun)
	var m := Node3D.new()
	gun.add_child(m)
	m.position = Vector3(0, 0, -3.1)
	return [root, tu, gun, m]


## Patched-up twin-boom fighter-bomber. Nose towards -Z. Returns
## [root, propellers].
static func plane(seed_: int, burnt := false) -> Array:
	var root := Node3D.new()
	var k := Kit.new(seed_, Kit.T_PAINT, 0.5, 0.03)
	var c := Color(0.16, 0.14, 0.13) if burnt else Color(0.34, 0.37, 0.33)
	k.loft(Transform3D(Basis(Vector3.RIGHT, -H), Vector3.ZERO), [[Vector3(0, -2.6, 0), 0.25, 0.3], [Vector3(0, -2.0, 0), 0.55, 0.62], [Vector3(0, 0.5, 0), 0.68, 0.75], [Vector3(0, 2.4, 0), 0.55, 0.55], [Vector3(0, 3.4, 0), 0.22, 0.24]], 9, c)
	k.tex = Kit.T_PLAIN
	k.ball(Kit.xf(Vector3(0, 0.58, -1.3)), Vector3(0.42, 0.5, 1.15), Color(0.10, 0.13, 0.15), 8, 5)
	k.tex = Kit.T_PAINT
	# wings: thick at the root, a rust patch and a bright band each side
	for s in [-1, 1]:
		var w := PackedVector2Array([Vector2(0.3 * s, -1.0), Vector2(7.4 * s, -0.35), Vector2(7.7 * s, 0.35), Vector2(0.3 * s, 1.25)])
		k.extrude(Kit.xf(Vector3(0, -0.12, 0), Vector3(H, 0, s * 0.05)), w, 0.2, c * 0.95)
		k.tex = Kit.T_WHITE
		k.boxp(Vector3(s * 5.3, 0.06 + 0.265 * 0.6, 0.05), Vector3(0.55, 0.26, 1.72), Color(0.66, 0.65, 0.6) if not burnt else c, Vector3(0, 0, s * 0.05))
		k.tex = Kit.T_RUST
		k.boxp(Vector3(s * 3.7, 0.12, 0.2), Vector3(0.8, 0.24, 0.9), Kit.RUST * 0.8, Vector3(0, 0.2, s * 0.05))
		k.tex = Kit.T_PAINT
		k.loft(Transform3D(Basis(Vector3.RIGHT, -H), Vector3(s * 2.3, 0.05, 0)), [[Vector3(0, -5.0, 0), 0.12, 0.2], [Vector3(0, -1.0, 0), 0.28, 0.32], [Vector3(0, 1.4, 0), 0.42, 0.45], [Vector3(0, 2.1, 0), 0.34, 0.36], [Vector3(0, 2.4, 0), 0.10, 0.10]], 8, c * 0.9)
		k.extrude(Kit.xf(Vector3(s * 2.3, 0.6, 4.6), Vector3(0, H, 0)), PackedVector2Array([Vector2(0.7, -0.5), Vector2(-0.6, -0.5), Vector2(-0.5, 0.9), Vector2(0.1, 0.95)]), 0.1, Color(0.50, 0.12, 0.08) if not burnt else c)
	k.boxp(Vector3(0, 0.25, 4.7), Vector3(4.6, 0.1, 0.9), c)
	k.instance(root)
	var props := []
	for s in [-1, 1]:
		var n := Node3D.new()
		root.add_child(n)
		n.position = Vector3(s * 2.3, 0.05, -2.5)
		var pk := Kit.new(3, Kit.T_IRON, 1.0, 0.01)
		pk.ball(Transform3D.IDENTITY, Vector3(0.16, 0.16, 0.3), Kit.IRON, 7, 5)
		for i in 3:
			pk.box(Kit.xf(Vector3(cos(TAU * i / 3) * 0.7, sin(TAU * i / 3) * 0.7, 0), Vector3(0, 0, TAU * i / 3)) * Kit.xf(Vector3.ZERO, Vector3(0.5, 0, 0)), Vector3(1.4, 0.16, 0.04), Kit.IRON * 0.7)
		pk.instance(n)
		props.append(n)
	return [root, props]


## Sandbag line, wire and tank traps around a place worth holding. The gaps
## at the sides and rear let tanks through.
static func fort(root: Node3D, at: Vector2) -> void:
	var k := Kit.new(int(at.x * 7.0 + at.y), Kit.T_CLOTH, 0.8, 0.02)
	k.snow_tops = true
	var r := k.rng
	for i in 46:
		var a := lerpf(-1.25, 1.25, i / 45.0)
		if absf(a) < 0.13:
			continue
		for row in 3:
			var rad := 15.0 + 0.5 * sin(i * 1.3)
			var aa := a + (row % 2) * 0.026
			var p := at + Vector2(sin(aa), -cos(aa)) * rad
			if City.block_at(p.x, p.y, 0.5):
				continue
			k.ball(Kit.xf(City.at(p.x, p.y, 0.15 + row * 0.30), Vector3(0, -aa + r.randf_range(-0.12, 0.12), r.randf_range(-0.06, 0.06))), Vector3(0.52, 0.20, 0.33), Color(0.46, 0.41, 0.32) * r.randf_range(0.7, 1.05), 6, 4)
	k.snow_tops = false
	for i in 9:
		var a := lerpf(-1.3, 1.3, i / 8.0)
		if absf(a) < 0.15:
			continue
		var p := at + Vector2(sin(a), -cos(a)) * 25.0
		if City.block_at(p.x, p.y, 1.0):
			continue
		if i % 2 == 0:
			# steel hedgehog
			k.tex = Kit.T_RUST
			var o := City.at(p.x, p.y, 0.7)
			for d in [Vector3(1, 1, 0.3), Vector3(-1, 1, 0.4), Vector3(0.1, 0.8, -1)]:
				k.rod(o - d.normalized() * 1.0, o + d.normalized() * 1.0, 0.16, Kit.RUST_DARK)
		else:
			# coils of wire on stakes
			var t := Vector2(cos(a), sin(a))
			k.tex = Kit.T_WOOD
			for q in [-1, 0, 1]:
				var s: Vector2 = p + t * q * 2.6
				k.rod(City.at(s.x, s.y, -0.1), City.at(s.x, s.y, 1.1) + Vector3(0.1, 0, 0), 0.09, Kit.WOOD * 0.6)
			k.tex = Kit.T_IRON
			var pts := []
			for q in 45:
				var s := p + t * (q / 44.0 - 0.5) * 5.6
				pts.append(City.at(s.x, s.y, 0.55 + 0.42 * sin(q * 1.15)) + Vector3(-t.y, 0, t.x) * 0.42 * cos(q * 1.15))
			k.pipe(pts, 0.014, Kit.IRON, 3)
	# ammunition crates and drums by the parking place
	k.tex = Kit.T_WOOD
	for i in 5:
		var p := at + Vector2(-7.5 + (i % 3) * 1.1, 5.0 + (i / 3) * 0.9)
		if not City.block_at(p.x, p.y, 0.5):
			k.box(Kit.xf(City.at(p.x, p.y, 0.3 + 0.55 * float(i == 4)), Vector3(0, r.randf_range(-0.4, 0.4), 0)), Vector3(1.0, 0.5, 0.6), Kit.WOOD * r.randf_range(0.7, 1.0))
	if not k.empty():
		var mi := k.instance(root)
		mi.visibility_range_end = 260.0
