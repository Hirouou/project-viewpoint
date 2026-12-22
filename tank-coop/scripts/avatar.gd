class_name Avatar
extends Node3D
## Low-poly crew member with a sculpted face. Three looks: ribbed tanker
## helmet with goggles, wool cap with beard, soot-black balaclava.

const L := 2

var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var knees: Array[Node3D] = []
var elbows: Array[Node3D] = []
var head: Node3D
var body: Node3D
var held: Node3D
var lids: Array[Node3D] = []
var _walk := 0.0
var _blink := 2.0
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var target_pitch := 0.0
var seated := false
var hands := [Vector3.INF, Vector3.INF]  # what each hand is on, in the parent's space
var look_yaw := 0.0  # head turned from the body
var _grip := [Vector3.INF, Vector3.INF]


func setup(hat: Color, pname: String, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 77 + 5
	var look := seed_ % 3
	var coat: Color = [Color(0.36, 0.30, 0.22), Color(0.30, 0.33, 0.27), Color(0.27, 0.25, 0.25)][look]
	var skin: Color = [Color(0.60, 0.50, 0.43), Color(0.44, 0.33, 0.26), Color(0.64, 0.55, 0.49)][look]
	body = Node3D.new()
	add_child(body)
	# padded jacket: quilted rolls
	var k := Kit.new(seed_, Kit.T_CLOTH, 2.2, 0.006)
	var secs := [[Vector3(0, 0.78, 0), 0.19, 0.15], [Vector3(0, 0.82, 0), 0.215, 0.165]]
	for i in 6:
		var y := 0.88 + i * 0.088
		var w: float = [0.205, 0.200, 0.208, 0.222, 0.230, 0.212][i]
		secs.append([Vector3(0, y, 0), w * 0.93, w * 0.66])
		secs.append([Vector3(0, y + 0.044, 0), w * 1.03, w * 0.76])
	secs.append([Vector3(0, 1.43, 0), 0.17, 0.13])
	secs.append([Vector3(0, 1.47, 0), 0.10, 0.10])
	k.loft(Transform3D.IDENTITY, secs, 12, coat)
	k.tex = Kit.T_LEATHER
	k.lathe(Transform3D(Basis.from_scale(Vector3(1.17, 1, 0.84)), Vector3(0, 0.9, 0)), [Vector2(0.18, -0.02), Vector2(0.185, 0), Vector2(0.18, 0.02)], 12, Color(0.28, 0.18, 0.12))
	k.pipe([Vector3(-0.18, 1.40, -0.12), Vector3(-0.02, 1.14, -0.20), Vector3(0.18, 0.92, -0.17)], 0.018, Color(0.30, 0.19, 0.12), 5)
	k.boxp(Vector3(0.17, 0.84, -0.13), Vector3(0.12, 0.12, 0.06), Color(0.30, 0.19, 0.12), Vector3(0, -0.5, 0))
	k.tex = Kit.T_BRASS
	k.boxp(Vector3(0, 0.9, -0.178), Vector3(0.05, 0.045, 0.02), Kit.BRASS)
	# scarf in the player's colour
	k.tex = Kit.T_CLOTH
	k.torus(Kit.xf(Vector3(0, 1.46, 0.0), Vector3(H90 + 0.12, 0.1, 0)), 0.105, 0.048, hat, 12, 6)
	k.torus(Kit.xf(Vector3(0, 1.425, -0.01), Vector3(H90 - 0.1, 0.0, 0.1)), 0.125, 0.045, hat * 0.85, 12, 6)
	k.box(Kit.xf(Vector3(0.09, 1.30, -0.165), Vector3(-0.15, 0, 0.12)), Vector3(0.09, 0.24, 0.025), hat * 0.9)
	k.instance(body, false, L)
	head = Node3D.new()
	body.add_child(head)
	head.position = Vector3(0, 1.50, 0)
	_face(rng, look, skin, hat)
	for s in [-1, 1]:
		_leg(s, seed_)
		_arm(s, seed_, coat)
	var lab := Label3D.new()
	lab.text = pname
	lab.font = load("res://fonts/VT323.ttf")
	lab.font_size = 32
	lab.pixel_size = 0.0032
	lab.outline_size = 6
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.modulate = hat.lightened(0.45)
	lab.position = Vector3(0, 1.98, 0)
	lab.layers = L
	add_child(lab)
	held = Node3D.new()
	body.add_child(held)
	held.position = Vector3(0, 1.1, -0.35)


const H90 := PI * 0.5


func _leg(s: int, seed_: int) -> void:
	var leg := Node3D.new()
	body.add_child(leg)
	leg.position = Vector3(s * 0.11, 0.83, 0)
	var cloth := Color(0.26, 0.25, 0.22)
	var tk := Kit.new(seed_ + 3, Kit.T_CLOTH, 2.2, 0.006)
	tk.loft(Transform3D.IDENTITY, [[Vector3(0, 0.05, 0), 0.07, 0.08], [Vector3(0, 0.03, 0), 0.10, 0.12], [Vector3(0, -0.2, 0), 0.105, 0.115], [Vector3(0, -0.38, -0.01), 0.085, 0.09], [Vector3(0, -0.45, -0.01), 0.07, 0.075], [Vector3(0, -0.47, -0.01), 0.03, 0.03]], 9, cloth)
	tk.instance(leg, false, L)
	legs.append(leg)
	var knee := Node3D.new()
	leg.add_child(knee)
	knee.position = Vector3(0, -0.41, -0.01)
	var bk := Kit.new(seed_ + 6, Kit.T_CLOTH, 2.2, 0.006)
	bk.loft(Transform3D.IDENTITY, [[Vector3(0, 0.05, 0), 0.05, 0.05], [Vector3(0, 0.02, 0), 0.078, 0.082], [Vector3(0, -0.09, 0.01), 0.085, 0.09]], 9, cloth)
	bk.tex = Kit.T_LEATHER
	bk.loft(Transform3D.IDENTITY, [[Vector3(0, -0.07, 0.01), 0.10, 0.10], [Vector3(0, -0.11, 0.01), 0.085, 0.09], [Vector3(0, -0.31, 0.01), 0.07, 0.08], [Vector3(0, -0.36, -0.04), 0.07, 0.14], [Vector3(0, -0.42, -0.04), 0.07, 0.15]], 9, Color(0.16, 0.12, 0.10))
	bk.instance(knee, false, L)
	knees.append(knee)


func _arm(s: int, seed_: int, coat: Color) -> void:
	var arm := Node3D.new()
	body.add_child(arm)
	arm.position = Vector3(s * 0.232, 1.33, 0)
	var bend := Vector3(s * 0.072, -0.21, -0.01)
	var uk := Kit.new(seed_ + 4, Kit.T_CLOTH, 2.2, 0.006)
	uk.loft(Transform3D.IDENTITY, [[Vector3(-s * 0.005, 0.088, 0), 0.015, 0.018], [Vector3(s * 0.012, 0.072, 0), 0.046, 0.050], [Vector3(s * 0.03, 0.04, 0), 0.064, 0.072], [Vector3(s * 0.055, -0.05, 0), 0.068, 0.076], [Vector3(s * 0.068, -0.13, 0), 0.060, 0.067], [bend, 0.060, 0.066], [bend + Vector3(0, -0.045, 0), 0.03, 0.035]], 9, coat * 0.95)
	uk.instance(arm, false, L)
	arms.append(arm)
	var el := Node3D.new()
	arm.add_child(el)
	el.position = bend
	var ak := Kit.new(seed_ + 7, Kit.T_CLOTH, 2.2, 0.006)
	ak.loft(Transform3D.IDENTITY, [[Vector3(0, 0.045, 0), 0.03, 0.03], [Vector3(0, 0.02, 0), 0.058, 0.063], [Vector3(0, -0.09, -0.005), 0.060, 0.064], [Vector3(-s * 0.004, -0.17, -0.015), 0.050, 0.055], [Vector3(-s * 0.008, -0.25, -0.03), 0.054, 0.060]], 9, coat * 0.95)
	ak.tex = Kit.T_LEATHER
	var hp := Vector3(-s * 0.008, -0.29, -0.035)
	ak.loft(Kit.xf(hp), [[Vector3(0, 0.05, 0), 0.055, 0.06], [Vector3(0, 0.0, 0), 0.04, 0.045], [Vector3(0, -0.05, 0), 0.03, 0.05], [Vector3(0, -0.09, -0.005), 0.026, 0.05]], 8, Color(0.24, 0.16, 0.11))
	for f in 4:
		ak.pipe([hp + Vector3(0, -0.08, -0.04 + f * 0.024), hp + Vector3(-s * 0.012, -0.13, -0.042 + f * 0.023), hp + Vector3(-s * 0.035, -0.155, -0.04 + f * 0.022)], 0.012, Color(0.22, 0.15, 0.10), 5)
	ak.pipe([hp + Vector3(0, -0.03, -0.045), hp + Vector3(-s * 0.02, -0.075, -0.075)], 0.014, Color(0.22, 0.15, 0.10), 5)
	ak.instance(el, false, L)
	elbows.append(el)


func _face(rng: RandomNumberGenerator, look: int, skin: Color, hat: Color) -> void:
	var k := Kit.new(rng.randi() % 999, Kit.T_SKIN, 2.6, 0.0)
	# skull as stacked sections: jaw, mouth, cheekbones, brow, crown
	var gaunt: float = [1.0, 1.06, 0.92][look]
	k.loft(Transform3D.IDENTITY, [
		[Vector3(0, -0.06, 0.02), 0.052, 0.055],
		[Vector3(0, 0.0, 0.0), 0.058, 0.07],
		[Vector3(0, 0.012, -0.032), 0.050 * gaunt, 0.074],
		[Vector3(0, 0.05, -0.022), 0.074 * gaunt, 0.092],
		[Vector3(0, 0.095, -0.012), 0.084 * gaunt, 0.098],
		[Vector3(0, 0.135, -0.006), 0.092, 0.102],
		[Vector3(0, 0.165, -0.002), 0.086, 0.092],
		[Vector3(0, 0.195, 0.0), 0.093, 0.106],
		[Vector3(0, 0.25, 0.008), 0.088, 0.102],
		[Vector3(0, 0.295, 0.014), 0.05, 0.06],
		[Vector3(0, 0.305, 0.014), 0.01, 0.01]], 14, skin)
	# nose: bridge, bulb, nostrils
	var nl: float = [0.030, 0.024, 0.036][look]
	k.loft(Transform3D.IDENTITY, [[Vector3(0, 0.175, -0.090), 0.010, 0.012], [Vector3(0, 0.140, -0.103), 0.012, 0.016], [Vector3(0, 0.112, -0.112 - nl * 0.35), 0.019, 0.022], [Vector3(0, 0.100, -0.104 - nl * 0.3), 0.017, 0.020], [Vector3(0, 0.095, -0.098), 0.008, 0.010]], 8, skin * Color(0.99, 0.95, 0.93))
	for s in [-1, 1]:
		k.ball(Kit.xf(Vector3(s * 0.016, 0.104, -0.104)), Vector3(0.010, 0.009, 0.013), skin * Color(0.98, 0.86, 0.82), 6, 4)
		# cheekbone, brow ridge, ear
		k.ball(Kit.xf(Vector3(s * 0.054, 0.125, -0.074), Vector3(0, 0, s * 0.4)), Vector3(0.025, 0.018, 0.014), skin * Color(1.0, 0.98, 0.97), 10, 6)
		k.box(Kit.xf(Vector3(s * 0.038, 0.186, -0.091), Vector3(0.25, -s * 0.28, -s * [0.18, -0.12, 0.25][look])), Vector3(0.060, 0.016, 0.022), skin * 0.92)
		if look != 2:
			k.ball(Kit.xf(Vector3(s * 0.096, 0.135, 0.012), Vector3(0, s * 0.3, 0)), Vector3(0.010, 0.030, 0.019), skin * 0.95, 7, 5)
		# folds from nose to mouth
		k.pipe([Vector3(s * 0.026, 0.104, -0.098), Vector3(s * 0.040, 0.066, -0.092)], 0.004, skin * 0.72, 4)
	# lips
	k.tex = Kit.T_SKIN
	var tilt: float = [-0.004, 0.004, -0.007][look]
	k.pipe([Vector3(-0.030, 0.058 + tilt, -0.098), Vector3(0, 0.062, -0.110), Vector3(0.030, 0.058 + tilt, -0.098)], 0.0065, skin * Color(0.80, 0.55, 0.50), 5)
	k.pipe([Vector3(-0.026, 0.050 + tilt, -0.097), Vector3(0, 0.049, -0.109), Vector3(0.026, 0.050 + tilt, -0.097)], 0.0075, skin * Color(0.85, 0.62, 0.56), 5)
	k.ball(Kit.xf(Vector3(0, 0.018, -0.088)), Vector3(0.024, 0.017, 0.018), skin * 0.97, 7, 5)
	# eyes, set deep
	var white := Color(0.80, 0.76, 0.68)
	for s in [-1, 1]:
		k.tex = Kit.T_PLAIN
		k.ball(Kit.xf(Vector3(s * 0.036, 0.154, -0.080)), Vector3(0.0175, 0.0165, 0.016), white, 9, 6)
		var off: Vector3 = Vector3([0.004, -0.003, 0.0][look], [0.0, 0.002, -0.001][look], 0)
		k.ball(Kit.xf(Vector3(s * 0.036, 0.154, -0.0885) + off), Vector3(0.0088, 0.0088, 0.0085), [Color(0.30, 0.20, 0.10), Color(0.10, 0.07, 0.05), Color(0.25, 0.36, 0.42)][look], 8, 5)
		k.ball(Kit.xf(Vector3(s * 0.036, 0.154, -0.0945) + off), Vector3(0.0042, 0.0042, 0.004), Color(0.01, 0.01, 0.01), 6, 4)
		k.tex = Kit.T_SKIN
		# bags under the eyes
		k.pipe([Vector3(s * 0.018, 0.139, -0.092), Vector3(s * 0.036, 0.133, -0.095), Vector3(s * 0.054, 0.139, -0.085)], 0.004, skin * Color(0.80, 0.72, 0.70), 5)
	# hair on the face
	k.tex = Kit.T_FUR
	var hair: Color = [Color(0.17, 0.12, 0.09), Color(0.10, 0.08, 0.07), Color(0.42, 0.30, 0.20)][look]
	for s in [-1, 1]:
		k.box(Kit.xf(Vector3(s * 0.038, 0.190, -0.101), Vector3(0.2, -s * 0.28, -s * [0.20, -0.14, 0.28][look])), Vector3(0.052, 0.012, 0.010), hair)
	if look == 1:
		k.loft(Transform3D.IDENTITY, [[Vector3(0, -0.075, -0.075), 0.022, 0.02], [Vector3(0, -0.035, -0.055), 0.050, 0.055], [Vector3(0, 0.005, -0.030), 0.071, 0.082], [Vector3(0, 0.040, -0.016), 0.083, 0.090], [Vector3(0, 0.085, 0.004), 0.091, 0.080], [Vector3(0, 0.12, 0.012), 0.092, 0.075]], 12, hair)
	elif look == 0:
		k.tex = Kit.T_SKIN
		k.pipe([Vector3(0.058, 0.128, -0.082), Vector3(0.050, 0.075, -0.084)], 0.0035, Color(0.62, 0.30, 0.26), 4)
	_headgear(k, look, hat)
	k.instance(head, false, L)
	for s in [-1, 1]:
		var lid := Node3D.new()
		head.add_child(lid)
		lid.position = Vector3(s * 0.036, 0.154, -0.080)
		var lk := Kit.new(3, Kit.T_SKIN, 2.6, 0.0)
		var pts := []
		for i in 5:
			var a := -1.0 + i * 0.5
			pts.append(Vector3(sin(a) * 0.019, 0.004, -cos(a) * 0.0195))
		lk.pipe(pts, 0.0062, skin * 0.84, 5)
		lk.instance(lid, false, L)
		lid.rotation.x = 0.35
		lids.append(lid)


func _headgear(k: Kit, look: int, hat: Color) -> void:
	if look == 0:
		# padded leather tanker helmet: ribs running front to back
		var c := Color(0.24, 0.16, 0.11)
		k.tex = Kit.T_LEATHER
		k.loft(Transform3D.IDENTITY, [[Vector3(0, 0.205, 0.012), 0.103, 0.114], [Vector3(0, 0.26, 0.014), 0.100, 0.112], [Vector3(0, 0.31, 0.016), 0.066, 0.076], [Vector3(0, 0.325, 0.016), 0.02, 0.02]], 14, c)
		k.loft(Transform3D.IDENTITY, [[Vector3(0, -0.02, 0.045), 0.070, 0.062], [Vector3(0, 0.06, 0.040), 0.090, 0.080], [Vector3(0, 0.15, 0.030), 0.098, 0.096], [Vector3(0, 0.215, 0.022), 0.102, 0.106]], 12, c)
		for i in 5:
			var x := (i - 2) * 0.040
			var pts := []
			for j in 7:
				var a := -0.25 + j * 0.55
				var sc := sqrt(maxf(1.0 - pow(x / 0.115, 2), 0.05))
				pts.append(Vector3(x, 0.215 + sin(a) * 0.118 * sc, 0.014 - cos(a) * 0.118 * sc))
			k.pipe(pts, 0.017, c * 1.25, 6)
		for s in [-1, 1]:
			k.loft(Kit.xf(Vector3(s * 0.098, 0.0, 0.01)), [[Vector3(-s * 0.03, -0.01, -0.02), 0.012, 0.03], [Vector3(-s * 0.008, 0.06, 0), 0.016, 0.050], [Vector3(0, 0.13, 0), 0.020, 0.058], [Vector3(0, 0.22, 0), 0.012, 0.055]], 8, c)
			k.lathe(Kit.xf(Vector3(s * 0.112, 0.125, 0.01), Vector3(0, 0, -s * H90)), [Vector2(0.040, 0), Vector2(0.036, 0.018), Vector2(0.015, 0.022)], 10, c * 0.7)
		k.pipe([Vector3(-0.07, 0.0, -0.03), Vector3(0, -0.022, -0.07), Vector3(0.07, 0.0, -0.03)], 0.007, c * 0.8, 4)
		# goggles pushed up
		for s in [-1, 1]:
			var gt := Kit.xf(Vector3(s * 0.040, 0.238, -0.112), Vector3(-H90 + 0.35, 0, 0))
			k.tex = Kit.T_BRASS
			k.lathe(gt, [Vector2(0.034, -0.01), Vector2(0.036, 0.018), Vector2(0.028, 0.022)], 10, Kit.BRASS)
			k.tex = Kit.T_PLAIN
			k.lathe(gt, [Vector2(0.028, 0.02), Vector2(0.01, 0.026)], 10, Color(0.32, 0.17, 0.06))
		k.tex = Kit.T_LEATHER
		k.lathe(Kit.xf(Vector3(0, 0.238, 0.014)), [Vector2(0.112, -0.012), Vector2(0.121, 0), Vector2(0.112, 0.012)], 14, Color(0.12, 0.09, 0.08))
	elif look == 1:
		k.tex = Kit.T_CLOTH
		var c := hat * 0.8
		k.loft(Transform3D.IDENTITY, [[Vector3(0, 0.195, 0.008), 0.104, 0.115], [Vector3(0, 0.205, 0.008), 0.112, 0.123], [Vector3(0, 0.245, 0.010), 0.112, 0.123], [Vector3(0, 0.252, 0.012), 0.103, 0.115], [Vector3(0, 0.30, 0.022), 0.090, 0.100], [Vector3(0, 0.335, 0.035), 0.055, 0.06], [Vector3(0, 0.345, 0.04), 0.01, 0.01]], 16, c)
	else:
		k.tex = Kit.T_CLOTH
		var c := Color(0.16, 0.15, 0.15)
		k.loft(Transform3D.IDENTITY, [[Vector3(0, 0.200, 0.006), 0.101, 0.113], [Vector3(0, 0.26, 0.010), 0.096, 0.110], [Vector3(0, 0.305, 0.014), 0.056, 0.066], [Vector3(0, 0.318, 0.014), 0.01, 0.01]], 14, c)
		k.loft(Transform3D.IDENTITY, [[Vector3(0, -0.07, 0.015), 0.075, 0.075], [Vector3(0, 0.0, 0.0), 0.068, 0.090], [Vector3(0, 0.05, -0.016), 0.083, 0.108], [Vector3(0, 0.098, -0.010), 0.092, 0.116], [Vector3(0, 0.122, 0.010), 0.099, 0.100]], 14, c)
		k.loft(Transform3D.IDENTITY, [[Vector3(0, -0.02, 0.045), 0.070, 0.062], [Vector3(0, 0.06, 0.040), 0.090, 0.080], [Vector3(0, 0.15, 0.030), 0.098, 0.096], [Vector3(0, 0.215, 0.022), 0.102, 0.106]], 12, c)
		for s in [-1, 1]:
			k.loft(Transform3D.IDENTITY, [[Vector3(s * 0.076, 0.10, 0.02), 0.026, 0.086], [Vector3(s * 0.076, 0.16, 0.02), 0.028, 0.082], [Vector3(s * 0.074, 0.22, 0.02), 0.028, 0.086]], 8, c)
		k.tex = Kit.T_IRON
		k.torus(Kit.xf(Vector3(0, 0.215, 0.02), Vector3(0, 0, 0)), 0.115, 0.009, Kit.IRON, 12, 4, PI)
		k.tex = Kit.T_LEATHER
		for s in [-1, 1]:
			k.lathe(Kit.xf(Vector3(s * 0.106, 0.14, 0.02), Vector3(0, 0, -s * H90)), [Vector2(0.044, 0), Vector2(0.046, 0.02), Vector2(0.034, 0.035), Vector2(0.01, 0.038)], 10, Color(0.20, 0.13, 0.10))


func set_held(item: String) -> void:
	for c in held.get_children():
		c.queue_free()
	if item == "":
		return
	var k := Kit.new(5, Kit.T_IRON, 1.6, 0.006)
	if item == "coal":
		k.boxp(Vector3(0, 0, -0.2), Vector3(0.25, 0.03, 0.3), Kit.IRON)
		k.tex = Kit.T_COAL
		for i in 7:
			k.ball(Kit.xf(Vector3(k.rng.randf_range(-0.07, 0.07), 0.05, -0.2 + k.rng.randf_range(-0.09, 0.09)), Vector3(i, i * 2, 0)), Vector3(0.05, 0.04, 0.05), Color(0.2, 0.19, 0.2), 5, 3)
		k.tex = Kit.T_WOOD
		k.pipe([Vector3(0, 0, -0.05), Vector3(0, 0.1, 0.5)], 0.016, Kit.WOOD, 6)
		k.instance(held, false, L)
	else:
		var mi := TankInt.shell_kit(item == "HE").instance(held, false, L)
		mi.rotation.y = -H90


func update_anim(delta: float) -> void:
	var prev := position
	position = position.lerp(target_pos, 1.0 - exp(-12.0 * delta))
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
	head.rotation.y = lerp_angle(head.rotation.y, look_yaw, 1.0 - exp(-7.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, clampf(target_pitch, -0.6, 0.6), 1.0 - exp(-10.0 * delta))
	_blink -= delta
	if _blink < -0.13:
		_blink = randf_range(1.5, 5.0)
	for l in lids:
		l.rotation.x = -0.25 if _blink < 0.0 else 0.35
	var spd := (position - prev).length() / maxf(delta, 0.001)
	if seated:
		legs[0].rotation.x = 1.4
		legs[1].rotation.x = 1.4
		knees[0].rotation.x = -1.35
		knees[1].rotation.x = -1.35
		body.position.y = -0.24
		for i in 2:
			arms[i].rotation = Vector3(0.55, 0, 0)
			elbows[i].rotation = Vector3(0.75, 0, 0)
		_reach(delta)
		return
	body.position.y = 0.0
	if spd > 0.2:
		_walk += delta * 9.0
	else:
		_walk = lerpf(_walk, roundf(_walk / PI) * PI, 0.2)
	var sw := sin(_walk) * 0.6
	legs[0].rotation.x = sw
	legs[1].rotation.x = -sw
	knees[0].rotation.x = -maxf(-sw, 0.0) * 1.1 - 0.05
	knees[1].rotation.x = -maxf(sw, 0.0) * 1.1 - 0.05
	var carrying := held.get_child_count() > 0
	arms[0].rotation = Vector3(1.2 if carrying else -sw * 0.8, 0, 0)
	arms[1].rotation = Vector3(1.2 if carrying else sw * 0.8, 0, 0)
	elbows[0].rotation = Vector3(0.35, 0, 0)
	elbows[1].rotation = Vector3(0.35, 0, 0)
	_reach(delta)


## Two-bone reach: put the gloves on the controls.
func _reach(delta: float) -> void:
	for i in 2:
		if hands[i] == Vector3.INF:
			_grip[i] = Vector3.INF
			continue
		_grip[i] = hands[i] if _grip[i] == Vector3.INF else _grip[i].lerp(hands[i], 1.0 - exp(-11.0 * delta))
		var s := -1.0 if i == 0 else 1.0
		var from := arms[i].position
		var upper := elbows[i].position
		var fore := Vector3(-s * 0.012, -0.385, -0.04)
		var to: Vector3 = (transform * body.transform).affine_inverse() * _grip[i] - from
		var a := upper.length()
		var b := fore.length()
		var d := clampf(to.length(), b - a + 0.03, a + b - 0.004)
		var dir := to.normalized()
		var pole := Vector3(s * 0.55, -1.0, 0.35)
		pole = (pole - dir * pole.dot(dir)).normalized()
		var x := (a * a - b * b + d * d) / (2.0 * d)
		var e := dir * x + pole * sqrt(maxf(a * a - x * x, 0.0))
		var ab := Basis(Quaternion(upper.normalized(), e.normalized()))
		var fb := Basis(Quaternion(fore.normalized(), (dir * d - e).normalized()))
		arms[i].basis = ab
		elbows[i].basis = ab.inverse() * fb
