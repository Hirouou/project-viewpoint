class_name Fx
extends RefCounted
## One-shot visual effects. Every node frees itself.


static func _burst(parent: Node3D, pos: Vector3, n: int, life: float, dir: Vector3, spread: float, v0: float, v1: float, s0: float, s1: float, grav: Vector3, ramp: Array, tex := "puff", add := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	parent.add_child(p)
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = n
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.damping_min = v0 * 0.6
	p.damping_max = v1 * 0.6
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	p.gravity = grav
	p.angle_max = 360
	p.local_coords = false
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1.0))
	if not add:
		p.scale_amount_curve = c
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray(ramp)
	p.color_ramp = g
	p.mesh = QuadMesh.new()
	p.mesh.material = Kit.sprite_mat(tex, add)
	p.emitting = true
	_die(p, life + 0.3)
	return p


static func _die(n: Node, t: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(t)
	tw.tween_callback(func():
		if not n.has_meta("keep"):
			n.queue_free())


static func flash(parent: Node3D, pos: Vector3, col: Color, energy: float, rng_: float, t: float) -> void:
	var l := OmniLight3D.new()
	parent.add_child(l)
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_
	l.light_cull_mask = 1
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, t)
	tw.tween_callback(l.queue_free)


static func boom(parent: Node3D, pos: Vector3, size := 1.0) -> void:
	var p := pos + Vector3(0, 0.4, 0)
	flash(parent, p + Vector3(0, 1.5, 0), Color(1.0, 0.6, 0.25), 9.0 * size, 22.0 * size, 0.45)
	_burst(parent, p, 14, 0.45, Vector3.UP, 85, 5 * size, 12 * size, 1.4 * size, 3.0 * size, Vector3.ZERO, [Color(1, 0.9, 0.6, 1), Color(1, 0.45, 0.1, 0.8), Color(0.4, 0.05, 0, 0)], "puff", true)
	_burst(parent, p, 22, 2.8, Vector3.UP, 60, 2 * size, 7 * size, 2.2 * size, 4.6 * size, Vector3(0.6, 0.7, 0.3), [Color(0.10, 0.085, 0.075, 0.95), Color(0.12, 0.11, 0.11, 0.7), Color(0.18, 0.18, 0.2, 0)])
	_burst(parent, p, 26, 1.3, Vector3.UP, 55, 9 * size, 20 * size, 0.12, 0.30, Vector3(0, -16, 0), [Color(1, 0.8, 0.4, 1), Color(1, 0.35, 0.08, 1), Color(0.5, 0.05, 0, 0)], "halo", true)
	_burst(parent, p, 22, 1.5, Vector3.UP, 40, 8 * size, 16 * size, 0.25, 0.7, Vector3(0, -18, 0), [Color(0.13, 0.12, 0.12, 1), Color(0.13, 0.12, 0.12, 1), Color(0.13, 0.12, 0.12, 0)])


static func sparks(parent: Node3D, pos: Vector3, n := 8) -> void:
	_burst(parent, pos, n, 0.45, Vector3.UP, 80, 3, 9, 0.06, 0.16, Vector3(0, -12, 0), [Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.15, 1), Color(0.6, 0.1, 0, 0)], "halo", true)


static func puff(parent: Node3D, pos: Vector3, size: float, col := Color(0.5, 0.52, 0.56, 0.7), n := 9) -> void:
	_burst(parent, pos, n, 0.9, Vector3.UP, 75, 1.5 * size, 4 * size, 0.7 * size, 1.6 * size, Vector3(0, -1.5, 0), [col, Color(col, col.a * 0.6), Color(col, 0)])


static func blood(parent: Node3D, pos: Vector3, dir: Vector3, n := 10) -> void:
	_burst(parent, pos, n, 0.7, (dir + Vector3(0, 0.6, 0)).normalized(), 40, 2, 7, 0.14, 0.45, Vector3(0, -13, 0), [Color(0.20, 0.02, 0.015, 1), Color(0.14, 0.012, 0.01, 1), Color(0.08, 0.005, 0.0, 0)])


static func muzzle(parent: Node3D, pos: Vector3, dir: Vector3) -> void:
	flash(parent, pos + dir, Color(1.0, 0.75, 0.4), 12.0, 26.0, 0.22)
	_burst(parent, pos, 14, 0.18, dir, 16, 14, 34, 0.9, 2.2, Vector3.ZERO, [Color(1, 0.95, 0.7, 1), Color(1, 0.55, 0.15, 0.9), Color(0.6, 0.1, 0, 0)], "puff", true)
	_burst(parent, pos, 18, 1.8, dir, 28, 4, 15, 1.2, 2.8, Vector3(0.4, 0.5, 0.2), [Color(0.42, 0.41, 0.40, 0.8), Color(0.35, 0.35, 0.36, 0.5), Color(0.3, 0.3, 0.32, 0)])


static func tracer(parent: Node3D, a: Vector3, b: Vector3) -> void:
	if a.distance_to(b) < 1.0:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.10, 0.10, 6.0)
	mi.mesh = bm
	mi.material_override = Kit.color_mat(Color(1.0, 0.75, 0.35), true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.look_at_from_position(a, b, Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", b, a.distance_to(b) / 170.0)
	tw.tween_callback(mi.queue_free)


static func embers(parent: Node3D, pos: Vector3, n: int) -> void:
	_burst(parent, pos, n, 0.8, Vector3.UP, 30, 1.5, 4, 0.7, 1.7, Vector3(0, 2, 0), [Color(1, 0.7, 0.3, 0.9), Color(1, 0.3, 0.06, 0.7), Color(0.4, 0.04, 0, 0)], "puff", true)


## Tumbling plates of scrap.
static func debris(parent: Node3D, pos: Vector3, dir: Vector3, n: int, size: float) -> void:
	for i in n:
		var k := Kit.new(randi() % 1000, Kit.T_RUST, 0.8, 0.01)
		k.boxp(Vector3.ZERO, Vector3(size * randf_range(0.5, 1.2), size * 0.12, size * randf_range(0.4, 1.0)), Kit.RUST)
		var m: Node3D = k.instance(parent)
		m.position = pos + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * size
		var v := (dir * 0.6 + Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1))) * randf_range(2.5, 6.0)
		var fall := (v.y + sqrt(v.y * v.y + 19.6 * maxf(m.position.y - 0.05, 0.1))) / 9.8
		var a := m.position
		var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var tw := m.create_tween()
		tw.tween_method(func(t: float):
			m.position = a + v * t + Vector3(0, -4.9 * t * t, 0)
			m.rotation = spin * t, 0.0, fall, fall)
		tw.tween_interval(4.0)
		tw.tween_callback(m.queue_free)
