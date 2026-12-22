class_name Monsters
extends RefCounted
## Bodies of the enemies: the "sucateiro" (a starved thing wearing welded
## scrap, with a lamp where its face should be) and the junk-heap gun.


static func creature(id: int, rng: RandomNumberGenerator) -> Node3D:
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
		var p := Vector3(0, 1.10 + 0.52 * sin(0.35 + f * 1.9) - 0.03, 0.62 - f * 1.15)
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
	k.instance(anim)
	var g := Kit.new(id + 1)
	g.lathe(ht * Kit.xf(Vector3(0, 0.05, -0.05), Vector3(-PI / 2, 0, 0)), [Vector2(0.09, 0), Vector2(0.05, 0.04), Vector2(0.01, 0.05)], 9, Color(1.0, 0.82, 0.45))
	g.instance(anim, true)
	Kit.halo(anim, ht * Vector3(0, 0.05, -0.28), 1.5, Color(1.0, 0.62, 0.25, 0.55))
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
	return root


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
		k.boxp(Vector3(cos(a) * d, rng.randf_range(0.1, 1.9 - d * 0.5), sin(a) * d), Vector3(rng.randf_range(0.5, 1.9), rng.randf_range(0.12, 0.6), rng.randf_range(0.5, 1.4)), Kit.RUST * rng.randf_range(0.7, 1.1), Vector3(rng.randf(), rng.randf() * 3, rng.randf()))
	k.snow_tops = false
	k.tex = Kit.T_IRON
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
		k.pipe([Vector3(s * 0.9, 2.5, 0.4), Vector3(s * 0.5, 3.3, 0.2)], 0.09, Kit.IRON, 6)
	for i in 9:
		var p := Vector3(rng.randf_range(-1.3, 1.3), 2.4, rng.randf_range(0.0, 1.4))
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
