class_name Parts
extends RefCounted
## Library of machine parts used to clutter the tank. Every part is built in a
## local frame: it sits on the XY plane and sticks out towards +Z.

const HALF := PI * 0.5


static func bolts(k: Kit, t: Transform3D, w: float, h: float, r := 0.014, inset := 0.035) -> void:
	var keep := k.tex
	k.tex = Kit.T_IRON
	for x in [-1, 1]:
		for y in [-1, 1]:
			k.bolt(t * Kit.xf(Vector3(x * (w / 2 - inset), y * (h / 2 - inset), 0), Vector3(HALF, 0, 0)), r)
	k.tex = keep


static func plate(k: Kit, t: Transform3D, w: float, h: float, d := 0.03) -> void:
	k.tex = [Kit.T_RUST, Kit.T_PAINT, Kit.T_IRON][k.rng.randi() % 3]
	k.box(t * Kit.xf(Vector3(0, 0, d / 2)), Vector3(w, h, d), [Kit.RUST, Kit.OLIVE * 0.8, Kit.IRON][k.tex])
	bolts(k, t * Kit.xf(Vector3(0, 0, d)), w, h)


static func junction(k: Kit, t: Transform3D, w: float, h: float) -> void:
	var d := k.rng.randf_range(0.09, 0.2)
	k.tex = Kit.T_PAINT if k.rng.randf() < 0.6 else Kit.T_RUST
	var c := Kit.OLIVE.lerp(Kit.RUST, k.rng.randf()) * k.rng.randf_range(0.7, 1.05)
	k.box(t * Kit.xf(Vector3(0, 0, d / 2)), Vector3(w * 0.9, h * 0.9, d), c)
	k.box(t * Kit.xf(Vector3(0, 0, d + 0.012)), Vector3(w * 0.76, h * 0.76, 0.024), c * 0.85)
	bolts(k, t * Kit.xf(Vector3(0, 0, d + 0.024)), w * 0.76, h * 0.76, 0.01, 0.025)
	k.tex = Kit.T_IRON
	if k.rng.randf() < 0.55:
		var n := int(h * 0.5 / 0.035)
		for i in n:
			k.box(t * Kit.xf(Vector3(0, (i - n / 2.0) * 0.035, d + 0.03), Vector3(0.6, 0, 0)), Vector3(w * 0.5, 0.022, 0.01), Kit.BLACK * 2.0)
	else:
		k.boxp((t * Kit.xf(Vector3(w * 0.25, 0, d + 0.045))).origin, Vector3(0.03, 0.1, 0.03), Kit.STEEL)


static func finned(k: Kit, t: Transform3D, l: float, r: float, vertical := false) -> void:
	var prof := [Vector2(r * 0.6, -l / 2), Vector2(r * 1.05, -l / 2), Vector2(r * 1.05, -l / 2 + 0.04)]
	var n := maxi(int((l - 0.12) / 0.062), 1)
	for i in n:
		var y := -l / 2 + 0.05 + i * 0.062
		prof.append_array([Vector2(r * 0.72, y), Vector2(r * 0.72, y + 0.026), Vector2(r, y + 0.026), Vector2(r, y + 0.046)])
	prof.append_array([Vector2(r * 1.05, l / 2 - 0.04), Vector2(r * 1.05, l / 2), Vector2(r * 0.6, l / 2)])
	k.tex = Kit.T_IRON
	k.lathe(t * Kit.xf(Vector3(0, 0, r * 1.05), Vector3.ZERO if vertical else Vector3(0, 0, HALF)), prof, 9, Kit.IRON if k.rng.randf() < 0.6 else Kit.COPPER * 0.8)


static func flange(k: Kit, t: Transform3D, r: float) -> void:
	k.tex = Kit.T_RUST
	k.lathe(t * Kit.xf(Vector3.ZERO, Vector3(HALF, 0, 0)), [Vector2(r, 0), Vector2(r, 0.05), Vector2(r * 0.72, 0.05), Vector2(r * 0.72, 0.12), Vector2(r * 0.8, 0.12), Vector2(r * 0.8, 0.15), Vector2(r * 0.58, 0.15), Vector2(r * 0.55, 0.02)], 12, Kit.RUST, false)
	k.tex = Kit.T_IRON
	k.lathe(t * Kit.xf(Vector3(0, 0, 0.02), Vector3(HALF, 0, 0)), [Vector2(r * 0.57, 0), Vector2(r * 0.57, 0.01)], 12, Kit.BLACK * 0.6)
	for i in 6:
		var a := TAU * i / 6
		k.bolt(t * Kit.xf(Vector3(cos(a) * r * 0.87, sin(a) * r * 0.87, 0.05), Vector3(HALF, 0, 0)), r * 0.09)


static func valve(k: Kit, t: Transform3D, r: float, col := Kit.RED) -> void:
	k.tex = Kit.T_BRASS
	k.lathe(t * Kit.xf(Vector3.ZERO, Vector3(HALF, 0, 0)), [Vector2(r * 0.55, 0), Vector2(r * 0.55, 0.04), Vector2(r * 0.3, 0.06), Vector2(r * 0.2, 0.14)], 8, Kit.BRASS)
	k.tex = Kit.T_PAINT
	var w := t * Kit.xf(Vector3(0, 0, 0.14), Vector3(0, 0, k.rng.randf() * 2))
	k.torus(w, r, r * 0.13, col, 14, 5)
	for i in 3:
		k.box(w * Transform3D(Basis(Vector3(0, 0, 1), i * TAU / 6), Vector3.ZERO), Vector3(r * 1.9, r * 0.14, r * 0.12), col * 0.8)


static func dial(k: Kit, g: Kit, t: Transform3D, r: float, val := 0.5) -> void:
	k.tex = Kit.T_BRASS
	k.lathe(t * Kit.xf(Vector3.ZERO, Vector3(HALF, 0, 0)), [Vector2(r * 1.2, 0), Vector2(r * 1.2, 0.035), Vector2(r * 1.05, 0.05), Vector2(r, 0.05), Vector2(r, 0.03)], 14, Kit.BRASS, false)
	k.tex = Kit.T_PAINT
	k.lathe(t * Kit.xf(Vector3(0, 0, 0.02), Vector3(HALF, 0, 0)), [Vector2(r, 0), Vector2(r, 0.01)], 14, Kit.CREAM * 0.8)
	k.tex = Kit.T_PLAIN
	for i in 7:
		var a := lerpf(-2.2, 2.2, i / 6.0)
		k.box(t * Kit.xf(Vector3(sin(a) * r * 0.8, cos(a) * r * 0.8, 0.032), Vector3(0, 0, -a)), Vector3(r * 0.07, r * 0.2, 0.002), Kit.RED if i > 4 else Kit.BLACK)
	var na := lerpf(-2.2, 2.2, val)
	k.box(t * Kit.xf(Vector3(sin(na) * r * 0.3, cos(na) * r * 0.3, 0.036), Vector3(0, 0, -na)), Vector3(r * 0.06, r * 0.85, 0.003), Kit.BLACK)


static func switches(k: Kit, g: Kit, t: Transform3D, w: float, h: float) -> void:
	k.tex = Kit.T_PAINT
	k.box(t * Kit.xf(Vector3(0, 0, 0.035)), Vector3(w * 0.94, h * 0.94, 0.07), Color(0.24, 0.23, 0.21))
	bolts(k, t * Kit.xf(Vector3(0, 0, 0.07)), w * 0.94, h * 0.94, 0.009, 0.02)
	var nx := maxi(int(w / 0.075), 1)
	var ny := maxi(int(h / 0.1), 1)
	for i in nx:
		for j in ny:
			var p := Vector3((i + 0.5 - nx / 2.0) * w * 0.8 / nx, (j + 0.5 - ny / 2.0) * h * 0.8 / ny, 0.07)
			var roll := k.rng.randf()
			if roll < 0.35:
				k.tex = Kit.T_IRON
				k.lathe(t * Kit.xf(p, Vector3(HALF, 0, 0)), [Vector2(0.014, 0), Vector2(0.014, 0.008)], 6, Kit.STEEL)
				k.box(t * Kit.xf(p + Vector3(0, 0, 0.02), Vector3(0.5 if k.rng.randf() < 0.5 else -0.5, 0, 0)), Vector3(0.009, 0.01, 0.045), Kit.STEEL)
			elif roll < 0.6:
				var on := k.rng.randf() < 0.45
				var c: Color = [Color(1.0, 0.62, 0.2), Color(0.55, 1.0, 0.35), Color(1.0, 0.18, 0.08)][k.rng.randi() % 3]
				k.tex = Kit.T_IRON
				k.lathe(t * Kit.xf(p, Vector3(HALF, 0, 0)), [Vector2(0.016, 0), Vector2(0.016, 0.01)], 6, Kit.IRON)
				if on:
					g.ball(t * Kit.xf(p + Vector3(0, 0, 0.012)), Vector3.ONE * 0.010, c, 6, 3)
			elif roll < 0.85:
				k.tex = Kit.T_IRON
				k.lathe(t * Kit.xf(p, Vector3(HALF, 0, 0)), [Vector2(0.022, 0), Vector2(0.02, 0.022)], 8, Kit.IRON * 0.8)
				k.tex = Kit.T_PLAIN
				k.box(t * Kit.xf(p + Vector3(0, 0.008, 0.024)), Vector3(0.004, 0.02, 0.003), Kit.CREAM)


static func piston(k: Kit, t: Transform3D, h: float, r: float) -> void:
	k.tex = Kit.T_IRON
	k.lathe(t * Kit.xf(Vector3(0, -h * 0.22, r * 1.3)), [Vector2(r * 1.25, -h * 0.28), Vector2(r * 1.25, -h * 0.22), Vector2(r, -h * 0.22), Vector2(r, h * 0.2), Vector2(r * 1.25, h * 0.2), Vector2(r * 1.25, h * 0.26), Vector2(r * 0.6, h * 0.29)], 10, Kit.IRON)
	k.lathe(t * Kit.xf(Vector3(0, h * 0.25, r * 1.3)), [Vector2(r * 0.33, -h * 0.25), Vector2(r * 0.33, h * 0.25)], 6, Kit.STEEL * 1.2)
	var a := t * Vector3(0, h * 0.06, r * 1.3)
	k.spring(a, t * Vector3(0, h * 0.44, r * 1.3), r * 0.72, r * 0.12, 6, Kit.STEEL)
	k.tex = Kit.T_RUST
	for y in [-0.46, 0.46]:
		k.box(t * Kit.xf(Vector3(0, y * h, r * 1.1)), Vector3(r * 2.8, h * 0.07, r * 2.2), Kit.RUST)


static func gears(k: Kit, t: Transform3D, w: float, h: float) -> void:
	var r := minf(w, h) * 0.38
	k.tex = Kit.T_RUST
	k.box(t * Kit.xf(Vector3(0, 0, 0.02)), Vector3(w * 0.9, h * 0.9, 0.04), Kit.RUST_DARK)
	k.tex = Kit.T_IRON
	k.gear(t * Kit.xf(Vector3(-w * 0.08, -h * 0.06, 0.09)), r, 0.045, 18, Kit.RUST * 1.2, 4)
	k.gear(t * Kit.xf(Vector3(w * 0.3, h * 0.28, 0.1)), r * 0.45, 0.06, 9, Kit.BRASS)


static func tank_bottle(k: Kit, t: Transform3D, h: float, r: float) -> void:
	k.tex = Kit.T_PAINT
	var c: Color = [Color(0.45, 0.16, 0.1), Color(0.3, 0.34, 0.26), Color(0.4, 0.34, 0.2)][k.rng.randi() % 3]
	k.lathe(t * Kit.xf(Vector3(0, 0, r)), [Vector2(r * 0.7, -h / 2), Vector2(r, -h * 0.44), Vector2(r, h * 0.28), Vector2(r * 0.75, h * 0.38), Vector2(r * 0.28, h * 0.42), Vector2(r * 0.28, h * 0.5)], 10, c)
	k.tex = Kit.T_IRON
	for y in [-0.25, 0.15]:
		k.lathe(t * Kit.xf(Vector3(0, y * h, r)), [Vector2(r * 1.05, -0.015), Vector2(r * 1.05, 0.015)], 10, Kit.IRON)


## Random mechanical wall: splits the rectangle and drops a part in each cell.
static func greeble(k: Kit, g: Kit, t: Transform3D, w: float, h: float, depth := 0) -> void:
	var r := k.rng
	if (w > 0.62 or h > 0.62 or (w > 0.36 and h > 0.36 and r.randf() < 0.55)) and depth < 6:
		var f := r.randf_range(0.36, 0.64)
		if w > h * r.randf_range(0.8, 1.3):
			greeble(k, g, t * Kit.xf(Vector3(-w * (1 - f) / 2, 0, 0)), w * f, h, depth + 1)
			greeble(k, g, t * Kit.xf(Vector3(w * f / 2, 0, 0)), w * (1 - f), h, depth + 1)
		else:
			greeble(k, g, t * Kit.xf(Vector3(0, -h * (1 - f) / 2, 0)), w, h * f, depth + 1)
			greeble(k, g, t * Kit.xf(Vector3(0, h * f / 2, 0)), w, h * (1 - f), depth + 1)
		return
	var s := minf(w, h)
	var asp := w / h
	var roll := r.randf()
	if asp > 1.7:
		if roll < 0.55:
			finned(k, t, w * 0.92, s * 0.4)
		elif roll < 0.8:
			switches(k, g, t, w, h)
		else:
			k.tex = Kit.T_BRASS
			for i in 3:
				k.pipe([t * Vector3(-w / 2, (i - 1) * h * 0.3, 0.05), t * Vector3(w / 2, (i - 1) * h * 0.3, 0.05)], minf(0.03, h * 0.12), Kit.COPPER * 0.8, 6)
	elif asp < 0.6:
		if roll < 0.35:
			piston(k, t, h * 0.95, s * 0.3)
		elif roll < 0.6:
			finned(k, t, h * 0.92, s * 0.38, true)
		elif roll < 0.8:
			tank_bottle(k, t, h * 0.95, s * 0.4)
		else:
			k.tex = Kit.T_BRASS
			for i in 3:
				k.pipe([t * Vector3((i - 1) * w * 0.3, -h / 2, 0.05), t * Vector3((i - 1) * w * 0.3, h / 2, 0.05)], minf(0.03, w * 0.12), Kit.COPPER * 0.8, 6)
	else:
		plate(k, t, w * 0.97, h * 0.97)
		var t2 := t * Kit.xf(Vector3(0, 0, 0.03))
		if roll < 0.3:
			junction(k, t2, w * 0.85, h * 0.85)
		elif roll < 0.45:
			flange(k, t2, s * 0.4)
		elif roll < 0.58:
			dial(k, g, t2, s * 0.26, r.randf())
		elif roll < 0.72:
			valve(k, t2, s * 0.28, Kit.RED if r.randf() < 0.6 else Kit.RUST)
		elif roll < 0.86:
			gears(k, t2, w * 0.9, h * 0.9)
		else:
			switches(k, g, t2, w * 0.85, h * 0.85)
