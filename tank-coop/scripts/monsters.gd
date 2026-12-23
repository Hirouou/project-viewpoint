class_name Monsters
extends RefCounted
## Bodies of the enemies: the "sucateiro" (a starved thing wearing welded
## scrap, with a lamp where its face should be) and the junk-heap gun.


static func creature(id: int, rng: RandomNumberGenerator, kind := 0) -> Node3D:
	var root := Node3D.new()
	var anim := Node3D.new()
	root.add_child(anim)
	var k := Kit.new(id * 13 + 1, Kit.T_FLESH, 1.1, 0.0)
	var r := k.rng
	var skin := Color(0.40, 0.37, 0.36) * rng.randf_range(0.75, 1.0)
	# arched, starved torso: hips -> ribcage -> shoulders -> neck
	k.loft(Transform3D.IDENTITY, [
		[Vector3(0, 0.95, 0.72), 0.05, 0.05, Vector3(-1.35, 0, 0)],
		[Vector3(0, 1.02, 0.62), 0.17, 0.13, Vector3(-1.3, 0, 0)],
		[Vector3(0, 1.10, 0.46), 0.14, 0.10, Vector3(-1.2, 0, 0)],
		[Vector3(0, 1.24, 0.24), 0.12, 0.10, Vector3(-1.2, 0, 0)],
		[Vector3(0, 1.33, 0.02), 0.22, 0.20, Vector3(-1.45, 0, 0)],
		[Vector3(0, 1.34, -0.22), 0.27, 0.22, Vector3(-1.65, 0, 0)],
		[Vector3(0, 1.30, -0.42), 0.20, 0.15, Vector3(-1.8, 0, 0)],
		[Vector3(0, 1.22, -0.56), 0.09, 0.09, Vector3(-1.9, 0, 0)],
		[Vector3(0, 1.12, -0.74), 0.075, 0.08, Vector3(-1.9, 0, 0)]], 10, skin)
	# spine and ribs pushing through the skin
	for i in 12:
		var f := i / 11.0
		var p := _on_back(0.58 - f * 1.05)
		k.loft(Kit.xf(p, Vector3(-0.5 + f, 0, 0)), [[Vector3(0, -0.05, 0), 0.03, 0.04], [Vector3(0, 0.07, 0.02), 0.006, 0.01]], 5, skin * 1.1)
	for i in 5:
		for s in [-1, 1]:
			var z := 0.05 - i * 0.085
			k.pipe([Vector3(s * 0.05, 1.54, z), Vector3(s * 0.25, 1.42, z - 0.03), Vector3(s * 0.24, 1.22, z - 0.06), Vector3(s * 0.10, 1.12, z - 0.08)], 0.018, skin * 1.05, 5)
	# scrap armour wired to the back
	k.edge = 0.02
	for i in 6:
		k.tex = [Kit.T_RUST, Kit.T_WHITE, Kit.T_IRON][i % 3]
		var a := (i - 2.5) * 0.42
		var t := Kit.xf(Vector3(sin(a) * 0.30, 1.40 + cos(a) * 0.20, 0.30 - (i % 3) * 0.30), Vector3(r.randf_range(-0.3, 0.3), r.randf_range(-0.4, 0.4), -a))
		var w := r.randf_range(0.28, 0.44)
		k.extrude(t * Kit.xf(Vector3.ZERO, Vector3(PI / 2, 0, 0)), PackedVector2Array([Vector2(-w * 0.5, -w * 0.4), Vector2(w * 0.4, -w * 0.55), Vector2(w * 0.55, w * 0.3), Vector2(w * 0.1, w * 0.62), Vector2(-w * 0.5, w * 0.4)]), 0.025, [Kit.RUST, Color(0.6, 0.6, 0.56), Kit.IRON][i % 3])
		k.bolt(t * Kit.xf(Vector3(0, 0.013, 0)), 0.03)
	k.tex = Kit.T_IRON
	for i in 5:
		var a := r.randf_range(-0.9, 0.9)
		var b := Vector3(sin(a) * 0.25, 1.45, r.randf_range(-0.25, 0.4))
		k.pipe([b, b + Vector3(sin(a) * 0.3, r.randf_range(0.25, 0.5), r.randf_range(0.0, 0.3)), b + Vector3(sin(a) * 0.45, r.randf_range(0.4, 0.85), r.randf_range(0.1, 0.5))], 0.014, Kit.RUST_DARK, 5, 0.005)
	k.chain(Vector3(-0.22, 1.2, -0.45), Vector3(0.22, 1.2, -0.45), 0.22, 0.07)
	# head: a dented bucket-lamp jammed over a too-long jaw
	var ht := Kit.xf(Vector3(0, 1.10, -0.86), Vector3(0.25, 0, r.randf_range(-0.25, 0.25)))
	k.tex = Kit.T_RUST
	k.lathe(ht * Kit.xf(Vector3(0, 0.05, 0), Vector3(-PI / 2, 0, 0)), [Vector2(0.08, -0.20), Vector2(0.15, -0.14), Vector2(0.165, 0.10), Vector2(0.185, 0.11), Vector2(0.185, 0.14), Vector2(0.12, 0.13), Vector2(0.10, 0.06)], 11, Kit.RUST)
	k.tex = Kit.T_IRON
	for i in 4:
		k.pipe([ht * Vector3(-0.10 + i * 0.067, -0.07, -0.15), ht * Vector3(-0.10 + i * 0.067, 0.17, -0.15)], 0.008, Kit.IRON, 4)
	k.tex = Kit.T_FLESH
	k.edge = 0.0
	k.loft(ht, [[Vector3(0, -0.10, 0.08), 0.06, 0.07], [Vector3(0, -0.17, -0.02), 0.075, 0.12], [Vector3(0, -0.27, -0.08), 0.05, 0.11], [Vector3(0, -0.31, -0.10), 0.02, 0.05]], 9, skin * Color(0.8, 0.55, 0.52))
	k.tex = Kit.T_PLAIN
	for i in 7:
		var a := -1.0 + i * 0.33
		k.loft(ht * Kit.xf(Vector3(sin(a) * 0.07, -0.18, -0.02 - cos(a) * 0.115), Vector3(0.2, 0, 0)), [[Vector3(0, -0.03, 0), 0.010, 0.010], [Vector3(0, 0.05, 0), 0.002, 0.002]], 4, Color(0.66, 0.60, 0.44))
	if kind == 1:
		# sapper: a fused drum chained to its back
		var dt := Kit.xf(Vector3(0, 1.78, 0.02), Vector3(PI / 2 - 0.1, 0, 0))
		k.tex = Kit.T_PAINT
		k.lathe(dt, [Vector2(0.24, -0.42), Vector2(0.26, -0.40), Vector2(0.25, -0.15), Vector2(0.27, -0.13), Vector2(0.25, -0.11), Vector2(0.25, 0.13), Vector2(0.27, 0.15), Vector2(0.25, 0.17), Vector2(0.26, 0.40), Vector2(0.24, 0.42)], 12, Color(0.55, 0.10, 0.06))
		k.tex = Kit.T_IRON
		for z in [-0.26, 0.28]:
			k.torus(Kit.xf(Vector3(0, 1.70, z)), 0.34, 0.03, Kit.IRON, 14, 4)
		k.pipe([Vector3(0, 1.95, 0.42), Vector3(0.06, 2.12, 0.5), Vector3(0, 2.2, 0.6)], 0.018, Kit.CREAM, 4)
	elif kind == 2:
		# howler: gramophone horn growing out of the spine
		k.tex = Kit.T_BRASS
		k.lathe(Kit.xf(Vector3(0, 1.5, 0.05), Vector3(-0.5, 0, 0)), [Vector2(0.05, 0), Vector2(0.06, 0.35), Vector2(0.12, 0.62), Vector2(0.26, 0.85), Vector2(0.52, 1.02), Vector2(0.50, 1.03), Vector2(0.2, 0.8), Vector2(0.05, 0.5)], 14, Kit.BRASS * 0.55)
	k.instance(anim)
	var g := Kit.new(id + 1)
	if kind == 1:
		g.ball(Kit.xf(Vector3(0, 2.2, 0.6)), Vector3.ONE * 0.05, Color(1.0, 0.35, 0.1), 6, 4)
		Kit.halo(anim, Vector3(0, 2.2, 0.6), 0.9, Color(1.0, 0.25, 0.06, 0.8))
	g.lathe(ht * Kit.xf(Vector3(0, 0.05, -0.05), Vector3(-PI / 2, 0, 0)), [Vector2(0.09, 0), Vector2(0.05, 0.04), Vector2(0.01, 0.05)], 9, Color(1.0, 0.82, 0.45))
	g.instance(anim, true)
	var halo := Kit.halo(anim, ht * Vector3(0, 0.05, -0.28), 1.5, Color(1.0, 0.62, 0.25, 0.55))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.28)
	l.light_energy = 0.9
	l.omni_range = 4.5
	l.light_cull_mask = 1
	anim.add_child(l)
	l.position = ht * Vector3(0, 0.0, -0.45)
	# four long, wrong-jointed limbs
	var limbs := []
	for s in [-1, 1]:
		for fr in [true, false]:
			var n := Node3D.new()
			anim.add_child(n)
			n.position = Vector3(s * (0.24 if fr else 0.13), 1.32 if fr else 1.02, -0.32 if fr else 0.58)
			var lk := Kit.new(id + 7, Kit.T_FLESH, 1.1, 0.0)
			var y0: float = -n.position.y
			var kn := Vector3(s * 0.34, 0.10 if fr else 0.02, -0.10 if fr else 0.30)
			var ft := Vector3(s * 0.30, y0 + 0.06, -0.45 if fr else 0.05)
			var mid := kn.lerp(ft, 0.45) + Vector3(s * 0.05, 0, 0.05)
			lk.pipe([Vector3.ZERO, kn * 0.55 + Vector3(0, 0.02, 0), kn], 0.062, skin, 7, 0.045)
			lk.ball(Kit.xf(kn), Vector3.ONE * 0.062, skin * 1.05, 7, 5)
			lk.pipe([kn, mid, ft], 0.050, skin * 0.92, 7, 0.026)
			for f in 4:
				var fa := (f - 1.5) * 0.45
				var kp := ft + Vector3(sin(fa) * 0.10, 0.03, -cos(fa) * 0.10)
				lk.pipe([ft, kp, kp + Vector3(sin(fa) * 0.09, -0.08, -cos(fa) * 0.09)], 0.017, skin * 0.75, 5, 0.004)
			if fr:
				lk.tex = Kit.T_RUST
				lk.edge = 0.02
				lk.lathe(Kit.along(mid, ft), [Vector2(0.075, -0.16), Vector2(0.065, 0.12)], 7, Kit.RUST, false)
			lk.instance(n)
			limbs.append(n)
	root.set_meta("anim", anim)
	root.set_meta("limbs", limbs)
	root.set_meta("lamp", l)
	root.set_meta("halo", halo)
	return root


## Height of the creature's back at a given z.
static func _on_back(z: float) -> Vector3:
	var pts := [Vector2(0.62, 1.13), Vector2(0.46, 1.18), Vector2(0.24, 1.32), Vector2(0.02, 1.51), Vector2(-0.22, 1.54), Vector2(-0.42, 1.43), Vector2(-0.56, 1.30)]
	for i in pts.size() - 1:
		if z <= pts[i].x and z >= pts[i + 1].x:
			return Vector3(0, remap(z, pts[i].x, pts[i + 1].x, pts[i].y, pts[i + 1].y), z)
	return Vector3(0, 1.2, z)


static func gun_heap(id: int, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var anim := Node3D.new()
	root.add_child(anim)
	var k := Kit.new(id + 300, Kit.T_RUST, 0.45, 0.04)
	k.snow_tops = true
	for i in 16:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.8, 2.6)
		k.tex = [Kit.T_RUST, Kit.T_CONCRETE, Kit.T_IRON, Kit.T_WHITE][i % 4]
		k.boxp(Vector3(cos(a) * d, maxf(1.5 - d * 0.55, 0.12), sin(a) * d), Vector3(rng.randf_range(0.5, 1.9), rng.randf_range(0.12, 0.6), rng.randf_range(0.5, 1.4)), Kit.RUST * rng.randf_range(0.7, 1.1), Vector3(rng.randf(), rng.randf() * 3, rng.randf()))
	k.snow_tops = false
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(0, 0.0, 0)), [Vector2(2.0, 0), Vector2(1.7, 0.5), Vector2(1.25, 1.45)], 11, Kit.RUST_DARK)
	k.lathe(Kit.xf(Vector3(0, 1.4, 0)), [Vector2(1.5, 0), Vector2(1.35, 0.35), Vector2(0.8, 0.45), Vector2(0.75, 1.0)], 12, Kit.IRON)
	k.gear(Kit.xf(Vector3(0, 2.45, 0), Vector3(PI / 2, 0, 0)), 1.25, 0.14, 26, Kit.RUST)
	# split shield with a slot
	k.tex = Kit.T_WHITE
	for s in [-1, 1]:
		k.extrude(Kit.xf(Vector3(s * 0.72, 3.3, -0.75), Vector3(-0.18, -s * 0.35, 0)), PackedVector2Array([Vector2(-0.6, -0.9), Vector2(0.6, -0.9), Vector2(0.55, 0.5 + s * 0.2), Vector2(0.1, 1.0), Vector2(-0.6, 0.7)]), 0.09, Color(0.40, 0.39, 0.36))
	k.tex = Kit.T_IRON
	k.lathe(Kit.xf(Vector3(0, 3.35, 0.9), Vector3(-PI / 2, 0, 0)), [Vector2(0.2, 0), Vector2(0.34, 0.1), Vector2(0.34, 1.2), Vector2(0.2, 1.3), Vector2(0.16, 4.2), Vector2(0.24, 4.25), Vector2(0.26, 4.7), Vector2(0.14, 4.7), Vector2(0.12, 4.4)], 12, Kit.IRON)
	for s in [-1, 1]:
		k.spring(Vector3(s * 0.28, 3.6, -0.3), Vector3(s * 0.28, 3.6, -1.6), 0.09, 0.02, 8)
		k.pipe([Vector3(s * 0.9, 2.5, 0.4), Vector3(s * 0.3, 3.35, 0.2)], 0.09, Kit.IRON, 6)
		k.pipe([Vector3(s * 0.3, 3.35, 0.1), Vector3(s * 0.75, 3.35, -0.72)], 0.08, Kit.IRON, 6)
		k.pipe([Vector3(s * 0.8, 2.5, -0.3), Vector3(s * 0.75, 2.8, -0.66)], 0.08, Kit.IRON, 6)
	for i in 9:
		var p := Vector3(rng.randf_range(-0.8, 0.8), 2.4, rng.randf_range(0.2, 0.85))
		k.tex = Kit.T_WOOD if i % 2 else Kit.T_RUST
		k.pipe([p, p + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(1.4, 3.0), rng.randf_range(0.0, 0.9))], 0.045, Kit.RUST_DARK, 5, 0.02)
	k.instance(anim)
	var eye := Node3D.new()
	anim.add_child(eye)
	var ep := Vector3(0.5, 3.75, -1.0)
	var g := Kit.new(id + 301)
	g.lathe(Kit.xf(ep, Vector3(-PI / 2, 0, 0)), [Vector2(0.17, 0), Vector2(0.1, 0.07), Vector2(0.01, 0.08)], 10, Color(1.0, 0.12, 0.05))
	g.instance(eye, true)
	Kit.halo(eye, ep + Vector3(0, 0, -0.2), 3.2, Color(1.0, 0.08, 0.03, 0.6))
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.08, 0.03)
	l.omni_range = 9
	l.light_energy = 1.0
	l.light_cull_mask = 1
	eye.add_child(l)
	l.position = ep + Vector3(0, 0, -0.7)
	root.set_meta("anim", anim)
	root.set_meta("eye", eye)
	return root


const WALK_H := 13.0  # height of the hip ring above ground
const UPPER := 8.6
const LOWER := 11.4


## "O Sineiro": a cracked church bell the size of a house, carried by three
## legs welded from pylons and rails. It tolls before it burns.
static func walker(id: int, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	body.position.y = WALK_H
	var k := Kit.new(id * 7 + 3, Kit.T_IRON, 0.3, 0.05)
	# hip ring with three sockets
	k.torus(Kit.xf(Vector3.ZERO, Vector3(PI / 2, 0, 0)), 2.3, 0.34, Kit.IRON, 24, 7)
	for i in 24:
		var a := TAU * i / 24
		k.bolt(Kit.xf(Vector3(cos(a) * 2.3, 0.33, sin(a) * 2.3)), 0.09, Kit.STEEL)
	for i in 3:
		var a := TAU * i / 3 + PI / 2
		var dir := Vector3(cos(a), 0, sin(a))
		k.tex = Kit.T_IRON
		k.lathe(Kit.along(dir * 2.75 - dir.cross(Vector3.UP) * 0.6, dir * 2.75 + dir.cross(Vector3.UP) * 0.6), [Vector2(0.4, -0.7), Vector2(0.62, -0.6), Vector2(0.62, 0.6), Vector2(0.4, 0.7)], 12, Kit.IRON)
		k.tex = Kit.T_RUST
		k.pipe([dir * 2.5 + Vector3(0, 0.2, 0), dir * 1.9 + Vector3(0, 2.0, 0), dir * 0.9 + Vector3(0, 3.1, 0)], 0.17, Kit.RUST, 7)
	# meat packed into the crown of the bell, pipes feeding it
	k.tex = Kit.T_FLESH
	k.edge = 0.0
	k.loft(Transform3D.IDENTITY, [[Vector3(0, -0.5, 0), 0.7, 0.7], [Vector3(0.1, 0.1, 0), 1.8, 1.7], [Vector3(-0.1, 0.8, 0.1), 1.5, 1.7], [Vector3(0, 1.5, 0), 0.8, 0.8]], 12, Color(0.40, 0.30, 0.28))
	for i in 9:
		var a := TAU * i / 9 + 0.2
		var p := Vector3(cos(a), 0, sin(a))
		k.pipe([p * 1.4 + Vector3(0, 0.6, 0), p * 1.9 + Vector3(0, 0.0, 0), p * 1.3 + Vector3(0, -0.7, 0), p * 0.5 + Vector3(0, -1.0, 0)], 0.13, Color(0.36, 0.24, 0.23), 6)
	k.instance(body)
	# bell and eye turn together
	var head := Node3D.new()
	body.add_child(head)
	head.position.y = 0.9
	var b := Kit.new(id + 9, Kit.T_BRASS, 0.28, 0.06)
	var bronze := Color(0.36, 0.38, 0.31)
	b.lathe(Transform3D.IDENTITY, [Vector2(2.25, 0.0), Vector2(2.95, -0.25), Vector2(3.05, 0.0), Vector2(2.75, 0.45), Vector2(2.35, 1.2), Vector2(2.1, 2.2), Vector2(1.95, 3.1), Vector2(1.6, 3.7), Vector2(0.9, 4.05), Vector2(0.3, 4.12)], 20, bronze, false)
	b.lathe(Transform3D.IDENTITY, [Vector2(2.9, -0.2), Vector2(2.1, 1.0), Vector2(1.8, 2.9), Vector2(0.2, 3.6)], 20, Color(0.06, 0.055, 0.05), false)
	for y in [[0.62, 2.72], [0.78, 2.62], [2.45, 2.09], [2.62, 2.06]]:
		b.torus(Kit.xf(Vector3(0, y[0], 0), Vector3(PI / 2, 0, 0)), y[1], 0.06, bronze * 1.15, 20, 5)
	# crown loops and a broken yoke
	b.tex = Kit.T_IRON
	for i in 4:
		b.torus(Kit.xf(Vector3(0, 4.2, 0), Vector3(0, i * PI / 4, 0)), 0.42, 0.11, Kit.IRON, 12, 6)
	b.tex = Kit.T_WOOD
	b.boxp(Vector3(0.2, 4.75, 0), Vector3(3.6, 0.55, 0.6), Kit.WOOD * 0.6, Vector3(0, 0, 0.12))
	b.tex = Kit.T_IRON
	for x in [-1.1, 0.0, 1.2]:
		b.boxp(Vector3(0.2 + x, 4.75 + x * 0.12, 0), Vector3(0.16, 0.68, 0.72), Kit.IRON, Vector3(0, 0, 0.12))
	# patches riveted over the crack
	b.tex = Kit.T_RUST
	for i in 5:
		var a: float = [0.7, 1.9, 3.0, 4.3, 5.5][i]
		var y: float = [1.5, 2.3, 1.2, 1.9, 2.5][i]
		var rr: float = [2.33, 2.13, 2.42, 2.22, 2.10][i]
		var t := Kit.xf(Vector3(sin(a) * rr, y, cos(a) * rr), Vector3(-0.2, a, rng.randf_range(-0.2, 0.2)))
		b.box(t, Vector3(1.1, 0.9, 0.1), Kit.RUST)
		for x in [-0.45, 0.45]:
			for z in [-0.35, 0.35]:
				b.bolt(t * Kit.xf(Vector3(x, z, 0.05), Vector3(PI / 2, 0, 0)), 0.05)
	# eye housing hangs under the lip and looks forward (-Z)
	b.tex = Kit.T_IRON
	var et := Kit.xf(Vector3(0, -0.75, -1.5), Vector3(-PI / 2 - 0.0, 0, 0))
	b.lathe(et, [Vector2(0.35, -0.9), Vector2(0.75, -0.6), Vector2(0.85, 0.5), Vector2(1.0, 0.55), Vector2(1.0, 0.85), Vector2(0.78, 0.85), Vector2(0.7, 0.45)], 14, Kit.IRON)
	for i in 6:
		var a := TAU * i / 6
		b.pipe([et * Vector3(cos(a) * 0.95, 0.8, sin(a) * 0.95), et * Vector3(cos(a) * 0.45, 1.05, sin(a) * 0.45)], 0.05, Kit.IRON, 5)
	b.pipe([Vector3(-0.7, 0.9, -1.0), Vector3(-0.75, -0.6, -1.3)], 0.12, Kit.IRON, 6)
	b.pipe([Vector3(0.7, 0.9, -1.0), Vector3(0.75, -0.6, -1.3)], 0.12, Kit.IRON, 6)
	b.instance(head)
	var eye := Node3D.new()
	head.add_child(eye)
	eye.position = Vector3(0, -0.75, -2.2)
	var g := Kit.new(id + 2)
	g.lathe(Kit.xf(Vector3.ZERO, Vector3(-PI / 2, 0, 0)), [Vector2(0.72, 0), Vector2(0.45, 0.22), Vector2(0.02, 0.3)], 14, Color(1.0, 0.78, 0.42))
	var gm := g.instance(eye, true)
	gm.material_override = Kit.color_mat(Color(1.0, 0.78, 0.42), true).duplicate()
	var halo := Kit.halo(eye, Vector3(0, 0, -0.6), 5.0, Color(1.0, 0.66, 0.3, 0.55))
	var spot := SpotLight3D.new()
	eye.add_child(spot)
	spot.position = Vector3(0, 0, -0.5)
	spot.light_color = Color(1.0, 0.8, 0.5)
	spot.light_energy = 22.0
	spot.spot_range = 75.0
	spot.spot_angle = 13.0
	spot.spot_attenuation = 0.8
	spot.light_cull_mask = 1
	# visible light shaft
	var sh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 7.5
	cm.height = 34.0
	cm.radial_segments = 20
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	sh.mesh = cm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/shaft.gdshader")
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eye.add_child(sh)
	sh.position = Vector3(0, 0, -17.4)
	sh.rotation.x = PI / 2
	# chains hanging from the lip: real chain, each on its own swinging node
	var chains := []
	for i in 7:
		var a := TAU * (i + 0.5) / 7 + 0.25
		var n := Node3D.new()
		body.add_child(n)
		n.position = Vector3(cos(a) * 1.9, -0.1, sin(a) * 1.9)
		var ck := Kit.new(id + 40 + i, Kit.T_IRON, 0.8, 0.02)
		var l := rng.randf_range(3.0, 7.0)
		ck.chain(Vector3.ZERO, Vector3(0, -l, 0), 0.0, 0.42)
		if i % 2 == 0:
			ck.bent_pipe([Vector3(0, -l, 0), Vector3(0, -l - 0.8, 0), Vector3(0.5, -l - 1.0, 0), Vector3(0.55, -l - 0.45, 0)], 0.07, Kit.STEEL, 0.2, 6)
		else:
			ck.tex = Kit.T_BRASS
			ck.lathe(Kit.xf(Vector3(0, -l - 0.7, 0)), [Vector2(0.42, 0), Vector2(0.28, 0.25), Vector2(0.22, 0.55), Vector2(0.05, 0.7)], 9, bronze)
		ck.instance(n)
		chains.append(n)
	# legs: hip -> knee -> foot, posed every frame by Monsters.pose_walker
	var legs := []
	for i in 3:
		var up := Node3D.new()
		var lo := Node3D.new()
		var ft := Node3D.new()
		for n in [up, lo, ft]:
			root.add_child(n)
		_strut(Kit.new(id + 60 + i, Kit.T_RUST, 0.4, 0.04), UPPER, 0.62, 0.42).instance(up)
		_strut(Kit.new(id + 70 + i, Kit.T_IRON, 0.4, 0.04), LOWER, 0.46, 0.16).instance(lo)
		var fk := Kit.new(id + 80 + i, Kit.T_IRON, 0.5, 0.04)
		fk.lathe(Transform3D.IDENTITY, [Vector2(0.75, 0.0), Vector2(0.7, 0.2), Vector2(0.3, 0.5), Vector2(0.22, 1.2)], 9, Kit.IRON)
		for c in 3:
			var a := TAU * c / 3
			fk.pipe([Vector3(cos(a) * 0.3, 0.5, sin(a) * 0.3), Vector3(cos(a) * 1.1, 0.45, sin(a) * 1.1), Vector3(cos(a) * 1.55, 0.0, sin(a) * 1.55)], 0.2, Kit.RUST, 6, 0.05)
		fk.instance(ft)
		legs.append({"up": up, "lo": lo, "ft": ft, "pos": Vector3.INF, "from": Vector3.ZERO, "to": Vector3.ZERO, "t": 1.0})
	root.set_meta("anim", body)
	root.set_meta("head", head)
	root.set_meta("eye", eye)
	root.set_meta("eye_mat", gm.material_override)
	root.set_meta("halo", halo)
	root.set_meta("spot", spot)
	root.set_meta("shaft", sm)
	root.set_meta("chains", chains)
	root.set_meta("legs", legs)
	pose_walker(root, Vector3.ZERO, 0.0, 0.0)
	return root


## Lattice limb along +Y from 0 to l.
static func _strut(k: Kit, l: float, w0: float, w1: float) -> Kit:
	var c := func(i: int, f: float) -> Vector3:
		var a := TAU * i / 4 + PI / 4
		var w := lerpf(w0, w1, f) * (1.0 + 0.35 * sin(f * PI))
		return Vector3(cos(a) * w, f * l, sin(a) * w)
	for i in 4:
		k.pipe([c.call(i, 0.0), c.call(i, 0.33), c.call(i, 0.66), c.call(i, 1.0)], 0.085, Kit.RUST, 5)
	var n := int(l / 1.3)
	for j in n:
		for i in 4:
			var a: Vector3 = c.call(i, float(j) / n)
			var b: Vector3 = c.call(i + 1, float(j + 1) / n)
			k.pipe([a, b] if (i + j) % 2 else [c.call(i + 1, float(j) / n), c.call(i, float(j + 1) / n)], 0.045, Kit.RUST_DARK, 4)
	k.tex = Kit.T_IRON
	k.pipe([Vector3.ZERO, Vector3(0, l * 0.62, 0)], w0 * 0.42, Kit.IRON, 8)
	k.pipe([Vector3(0, l * 0.6, 0), Vector3(0, l, 0)], w0 * 0.24, Kit.STEEL, 7)
	k.ball(Kit.xf(Vector3(0, l, 0)), Vector3.ONE * w1 * 1.5, Kit.IRON, 9, 6)
	k.ball(Transform3D.IDENTITY, Vector3.ONE * w0 * 1.1, Kit.IRON, 9, 6)
	return k


## Plants the feet and bends the legs. Returns the feet that landed now.
static func pose_walker(root: Node3D, vel: Vector3, dt: float, collapse: float) -> Array:
	var body: Node3D = root.get_meta("anim")
	var legs: Array = root.get_meta("legs")
	var landed := []
	var xf := root.transform
	var stepping := false
	for l in legs:
		if l.t < 1.0:
			stepping = true
	for i in 3:
		var l: Dictionary = legs[i]
		var a := TAU * i / 3 + PI / 2
		var out := Vector3(cos(a), 0, sin(a))
		var want: Vector3 = xf * (out * 6.6)
		want.y = City.ground(want.x, want.z)
		if l.pos == Vector3.INF or l.pos.distance_to(want) > 25.0:
			l.pos = want
			l.t = 1.0
		if l.t < 1.0:
			l.t = minf(l.t + dt / 0.75, 1.0)
			var f: float = l.t * l.t * (3.0 - 2.0 * l.t)
			l.pos = l.from.lerp(l.to, f) + Vector3(0, sin(f * PI) * 4.2, 0)
			if l.t >= 1.0:
				landed.append(l.pos)
		elif not stepping and collapse <= 0.0 and l.pos.distance_to(want) > 3.0:
			var far := true
			for o in legs:
				if o != l and o.t >= 1.0:
					var oi := legs.find(o)
					var ow: Vector3 = xf * (Vector3(cos(TAU * oi / 3 + PI / 2), 0, sin(TAU * oi / 3 + PI / 2)) * 6.6)
					ow.y = City.ground(ow.x, ow.z)
					if o.pos.distance_to(ow) > l.pos.distance_to(want) + 0.1:
						far = false
			if far:
				l.from = l.pos
				l.to = want + vel * 1.0
				l.to.y = City.ground(l.to.x, l.to.z)
				l.t = 0.0
				stepping = true
		var hip: Vector3 = body.transform * (out * 2.75)
		var foot: Vector3 = xf.affine_inverse() * l.pos + Vector3(0, 1.0, 0)
		var dv := foot - hip
		var d := clampf(dv.length(), 3.2, UPPER + LOWER - 0.05)
		var ca := clampf((UPPER * UPPER + d * d - LOWER * LOWER) / (2.0 * UPPER * d), -1.0, 1.0)
		var dirv := dv.normalized()
		var side := (out + Vector3(0, 1.4, 0)).normalized()
		side = (side - dirv * side.dot(dirv)).normalized()
		var knee := hip + dirv * UPPER * ca + side * UPPER * sqrt(1.0 - ca * ca)
		var up := Kit.along(hip, knee)
		up.origin = hip
		l.up.transform = up
		var lo := Kit.along(knee, foot)
		lo.origin = knee
		l.lo.transform = lo
		l.ft.position = foot - Vector3(0, 1.0, 0)
	return landed
