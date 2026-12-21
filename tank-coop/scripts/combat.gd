class_name Combat
extends Node3D
## Enemies, shells and explosions. The host runs the logic; every phone draws
## the result from snapshots and events.

const CREATURE := 0
const TURRET := 1
const SLOTS := [Vector3(-1.9, 1.6, -1.6), Vector3(1.9, 1.6, -1.6), Vector3(-1.9, 1.7, 1.0), Vector3(1.9, 1.7, 1.0), Vector3(-0.8, 2.3, 2.9), Vector3(0.9, 1.9, -3.0)]

var game: Node
var city: City
var enemies := {}  # id -> dict (host: full state; client: render state)
var visuals := {}  # id -> Node3D
var shells := []  # {id, pos, vel, kind, owner, node}
var _next_id := 1
var _spawn_t := 3.0
var _shake_t := 0.0
var rng := RandomNumberGenerator.new()


func setup(g: Node, c: City) -> void:
	game = g
	city = c
	rng.randomize()
	if multiplayer.is_server():
		for p in city.turret_spots:
			_add(TURRET, p + Vector3(0, 0, 0), 0.0)


func _add(type: int, pos: Vector3, yaw: float) -> int:
	var id := _next_id
	_next_id += 1
	enemies[id] = {"type": type, "pos": pos, "yaw": yaw, "hp": 1 if type == CREATURE else 2, "state": 0, "t": rng.randf_range(0, 5), "slot": -1, "vel": Vector3.ZERO}
	return id


# ======================================================== host simulation
func host_update(dt: float) -> void:
	var tpos: Vector3 = game.tank_pos
	var progress := clampf((City.START.z - tpos.z) / (City.START.z - City.GOAL_Z), 0.0, 1.0)
	# spawning
	_spawn_t -= dt
	var alive := 0
	for e in enemies.values():
		if e.type == CREATURE and e.state != 2:
			alive += 1
	var cap := int(3 + progress * 9) * (1 + int(game.crew_count() > 2))
	if _spawn_t <= 0.0:
		_spawn_t = lerpf(9.0, 4.0, progress)
		if alive < cap:
			var n := rng.randi_range(1, 2 + int(progress * 3))
			var base := _spawn_point(tpos)
			if base != Vector3.INF:
				for i in n:
					_add(CREATURE, base + Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3)), 0.0)
				game.event("growl", [base])
	# spinning the hull throws clingers off
	if absf(game.yaw_rate) > 0.45:
		_shake_t += dt
	else:
		_shake_t = maxf(0.0, _shake_t - dt * 0.5)
	var throw_off := _shake_t > 1.1
	if throw_off:
		_shake_t = 0.0
	var dead := []
	for id in enemies:
		var e: Dictionary = enemies[id]
		e.t += dt
		if e.type == CREATURE:
			_creature(id, e, dt, tpos, throw_off)
		else:
			_turret(id, e, dt, tpos)
		if e.state == 2 and e.t > 4.0:
			dead.append(id)
	for id in dead:
		enemies.erase(id)
	_update_shells(dt, true)


func _spawn_point(tpos: Vector3) -> Vector3:
	var fwd := Vector3(-sin(game.tank_yaw), 0, -cos(game.tank_yaw))
	for tries in 12:
		var n: Vector2 = city.street_nodes[rng.randi() % city.street_nodes.size()]
		var p := Vector3(n.x, 0, n.y)
		var d := p.distance_to(tpos)
		if d < 45 or d > 95:
			continue
		if (p - tpos).normalized().dot(fwd) < -0.3 and tries < 9:
			continue
		return p
	return Vector3.INF


func _creature(id: int, e: Dictionary, dt: float, tpos: Vector3, throw_off: bool) -> void:
	if e.state == 2:
		e.vel.y -= 9.8 * dt
		e.pos += e.vel * dt
		if e.pos.y < 0.0:
			e.pos.y = 0.0
			e.vel = Vector3.ZERO
		return
	if e.state == 1:
		var basis := Basis(Vector3.UP, game.tank_yaw)
		e.pos = tpos + basis * SLOTS[e.slot]
		e.yaw = game.tank_yaw + (PI * 0.5 if SLOTS[e.slot].x > 0 else -PI * 0.5)
		game.hull_damage(1.3 * dt, false)
		if fmod(e.t, 1.1) < dt:
			game.event("bang", [e.slot])
		if throw_off:
			e.state = 3
			e.t = 0.0
			e.vel = (e.pos - tpos).normalized() * 9.0 + Vector3(0, 5, 0)
			e.slot = -1
		return
	if e.state == 3:  # thrown, stunned
		e.vel.y -= 9.8 * dt
		e.pos += e.vel * dt
		if e.pos.y <= 0.0:
			e.pos.y = 0.0
			e.vel = Vector3.ZERO
		if e.t > 2.5:
			e.state = 0
		return
	# chase
	var to = tpos - e.pos
	to.y = 0
	var d = to.length()
	var dir = to / maxf(d, 0.01)
	var wig := Vector3(-dir.z, 0, dir.x) * sin(e.t * 2.3 + id) * 0.6
	var spd := 4.6 if d > 12 else 3.6
	var np: Vector3 = e.pos + (dir + wig).normalized() * spd * dt
	var p2 := _push_out(Vector2(np.x, np.z), 0.6)
	e.pos = Vector3(p2.x, 0, p2.y)
	e.yaw = atan2(-dir.x, -dir.z)
	# rammed by the tank
	var fwd := Vector3(-sin(game.tank_yaw), 0, -cos(game.tank_yaw))
	if d < 3.6 and absf(game.tank_speed) > 2.0 and dir.dot(fwd) * signf(game.tank_speed) < -0.4:
		kill(id, fwd * game.tank_speed * 2.0 + Vector3(0, 4, 0))
		game.event("squish", [e.pos])
		return
	if d < 3.4:
		var used := []
		for o in enemies.values():
			if o.state == 1:
				used.append(o.slot)
		for s in SLOTS.size():
			if not (s in used):
				e.state = 1
				e.slot = s
				game.event("cling", [s])
				break


func _turret(id: int, e: Dictionary, dt: float, tpos: Vector3) -> void:
	if e.state == 2:
		return
	var to = tpos - e.pos
	var d := Vector2(to.x, to.z).length()
	e.yaw = lerp_angle(e.yaw, atan2(-to.x, -to.z), 1.0 - exp(-1.5 * dt))
	if d < 150 and e.t > 7.0 and _los(Vector2(e.pos.x, e.pos.z), Vector2(tpos.x, tpos.z)):
		e.t = rng.randf_range(-1.5, 0.0)
		var from: Vector3 = e.pos + Vector3(0, 4.2, 0)
		var aim := tpos + Vector3(rng.randf_range(-2.5, 2.5), 1.5, rng.randf_range(-2.5, 2.5))
		var flight := from.distance_to(aim) / 55.0
		var vel := (aim - from) / flight + Vector3(0, 0.5 * 9.8 * 0.4 * flight, 0)
		spawn_shell(from, vel, 2, id)


func _los(a: Vector2, b: Vector2) -> bool:
	var dir := (b - a)
	var l := dir.length()
	dir /= l
	var s := 6.0
	while s < l - 4.0:
		var p := a + dir * s
		for r in city.obstacles:
			if r.size.x < 20:
				continue
			if r.has_point(p):
				return false
		s += 3.0
	return true


func _push_out(p: Vector2, r: float) -> Vector2:
	for o in city.obstacles:
		var q := Vector2(clampf(p.x, o.position.x, o.end.x), clampf(p.y, o.position.y, o.end.y))
		var d := p - q
		var l := d.length()
		if l < r and l > 0.0001:
			p = q + d / l * r
		elif l <= 0.0001:
			var c := o.get_center()
			var away := (p - c)
			if absf(away.x) / o.size.x > absf(away.y) / o.size.y:
				p.x = o.end.x + r if away.x > 0 else o.position.x - r
			else:
				p.y = o.end.y + r if away.y > 0 else o.position.y - r
	return p


func kill(id: int, impulse := Vector3.ZERO) -> void:
	var e: Dictionary = enemies.get(id, {})
	if e.is_empty() or e.state == 2:
		return
	e.state = 2
	e.t = 0.0
	e.vel = impulse
	e.slot = -1
	game.event("enemy_die", [e.pos, e.type])


# ============================================================== shells
func spawn_shell(pos: Vector3, vel: Vector3, kind: int, owner: int) -> void:
	game.event("shell", [pos, vel, kind, owner])


func on_shell(pos: Vector3, vel: Vector3, kind: int, _owner: int) -> void:
	var node := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 1.4) if kind < 2 else Vector3(0.35, 0.35, 0.9)
	node.mesh = bm
	node.material_override = Kit.color_mat(Color(1.0, 0.75, 0.35) if kind < 2 else Color(1.0, 0.2, 0.1), true)
	add_child(node)
	node.position = pos
	shells.append({"pos": pos, "vel": vel, "kind": kind, "node": node, "age": 0.0})


func _update_shells(dt: float, authoritative: bool) -> void:
	var done := []
	for s in shells:
		var steps := 4
		var hit := false
		for i in steps:
			var h := dt / steps
			s.vel.y -= 9.8 * 0.4 * h
			s.pos += s.vel * h
			s.age += h
			if authoritative and _shell_hits(s):
				hit = true
				break
			if s.pos.y < 0.0 or s.age > 6.0:
				hit = true
				if authoritative:
					explode(s.pos, s.kind)
				break
		if is_instance_valid(s.node):
			s.node.position = s.pos
			if s.vel.length() > 0.1:
				s.node.look_at(s.pos + s.vel, Vector3.UP)
		if hit:
			done.append(s)
	for s in done:
		shells.erase(s)
		if is_instance_valid(s.node):
			s.node.queue_free()


func _shell_hits(s: Dictionary) -> bool:
	var p: Vector3 = s.pos
	if s.kind == 2:
		if p.distance_to(game.tank_pos + Vector3(0, 1.4, 0)) < 3.0:
			game.tank_hit(p)
			explode(p, 3)
			return true
	else:
		for id in enemies:
			var e: Dictionary = enemies[id]
			if e.state == 2:
				continue
			var r := 1.4 if e.type == CREATURE else 2.6
			var c: Vector3 = e.pos + Vector3(0, 1.0 if e.type == CREATURE else 2.5, 0)
			if p.distance_to(c) < r:
				if e.type == TURRET:
					e.hp -= 2 if s.kind == 0 else 1
					if e.hp <= 0:
						kill(id, Vector3(0, 6, 0))
					else:
						game.event("ricochet", [p])
				else:
					kill(id, s.vel.normalized() * 10 + Vector3(0, 5, 0))
				explode(p, s.kind)
				return true
	if p.y < 14.0:
		for r in city.obstacles:
			if r.has_point(Vector2(p.x, p.z)):
				explode(p, s.kind)
				return true
	return false


func explode(p: Vector3, kind: int) -> void:
	# kind 0 AP, 1 HE, 2 enemy shell into ground, 3 enemy shell on hull
	if kind == 1:
		for id in enemies:
			var e: Dictionary = enemies[id]
			if e.state == 2:
				continue
			var d: float = e.pos.distance_to(p)
			if e.type == CREATURE and d < 7.0:
				kill(id, (e.pos - p).normalized() * 12 + Vector3(0, 8, 0))
			elif e.type == TURRET and d < 4.0:
				e.hp -= 1
				if e.hp <= 0:
					kill(id)
		if p.distance_to(game.tank_pos) < 7.0:
			game.hull_damage(8.0, true)
	game.event("boom", [p, kind])


# ============================================================ client side
func snapshot() -> Array:
	var out := []
	for id in enemies:
		var e: Dictionary = enemies[id]
		out.append_array([id, e.type, snappedf(e.pos.x, 0.01), snappedf(e.pos.y, 0.01), snappedf(e.pos.z, 0.01), snappedf(e.yaw, 0.01), e.state])
	return out


func apply_snapshot(a: Array) -> void:
	var seen := {}
	var i := 0
	while i + 6 < a.size():
		var id: int = a[i]
		seen[id] = true
		var e: Dictionary = enemies.get(id, {})
		if e.is_empty():
			e = {"type": a[i + 1], "pos": Vector3(a[i + 2], a[i + 3], a[i + 4]), "yaw": a[i + 5], "state": a[i + 6], "t": 0.0, "slot": -1, "vel": Vector3.ZERO, "hp": 1}
			enemies[id] = e
		e.target = Vector3(a[i + 2], a[i + 3], a[i + 4])
		e.target_yaw = a[i + 5]
		e.state = a[i + 6]
		i += 7
	for id in enemies.keys():
		if not seen.has(id):
			enemies.erase(id)


func render(dt: float) -> void:
	if not multiplayer.is_server():
		_update_shells(dt, false)
		for e in enemies.values():
			if e.has("target"):
				e.pos = e.pos.lerp(e.target, 1.0 - exp(-10.0 * dt))
				e.yaw = lerp_angle(e.yaw, e.target_yaw, 1.0 - exp(-10.0 * dt))
	for id in visuals.keys():
		if not enemies.has(id):
			visuals[id].queue_free()
			visuals.erase(id)
	for id in enemies:
		var e: Dictionary = enemies[id]
		var v: Node3D = visuals.get(id)
		if v == null:
			v = _make_creature(id) if e.type == CREATURE else _make_turret(id)
			add_child(v)
			visuals[id] = v
		v.position = e.pos
		v.rotation.y = e.yaw
		var anim: Node3D = v.get_meta("anim")
		var t = Time.get_ticks_msec() / 1000.0 + id
		if e.type == CREATURE:
			var limbs: Array = v.get_meta("limbs")
			if e.state == 2:
				anim.rotation.z = lerpf(anim.rotation.z, 1.5, 1.0 - exp(-5.0 * dt))
				anim.position.y = lerpf(anim.position.y, -0.5, 1.0 - exp(-2.0 * dt))
			elif e.state == 1:
				anim.rotation.x = -0.9 + sin(t * 9.0) * 0.25
				for li in limbs.size():
					limbs[li].rotation.x = -1.2 + sin(t * 9.0 + li) * 0.5
			else:
				anim.rotation.x = sin(t * 12.0) * 0.08
				anim.rotation.z = 0
				for li in limbs.size():
					limbs[li].rotation.x = sin(t * 11.0 + li * PI) * 0.9
		else:
			anim.rotation.y = 0
			if e.state == 2:
				anim.rotation.z = lerpf(anim.rotation.z, 0.5, 1.0 - exp(-2.0 * dt))
				anim.position.y = lerpf(anim.position.y, -1.5, 1.0 - exp(-1.0 * dt))
				var eye: Node3D = v.get_meta("eye")
				eye.visible = false


func _make_creature(id: int) -> Node3D:
	var root := Node3D.new()
	var anim := Node3D.new()
	root.add_child(anim)
	var k := Kit.new(id)
	k.var_amt = 0.15
	var skin := Kit.FLESH * rng.randf_range(0.75, 1.0)
	# hunched torso with scrap plates bolted on the back
	k.box(Kit.xf(Vector3(0, 1.15, 0.1), Vector3(0.6, 0, 0)), Vector3(0.55, 0.5, 1.1), skin)
	k.box(Kit.xf(Vector3(0, 1.32, 0.15), Vector3(0.6, 0.1, 0)), Vector3(0.62, 0.08, 0.7), Kit.RUST)
	k.box(Kit.xf(Vector3(0.05, 1.42, 0.45), Vector3(0.9, -0.2, 0.2)), Vector3(0.5, 0.07, 0.4), Kit.RUST_DARK)
	k.box(Kit.xf(Vector3(0, 1.1, -0.1), Vector3(0.6, 0, 0)), Vector3(0.45, 0.2, 0.4), Kit.BLOOD)
	k.rod(Vector3(0.2, 1.45, 0.3), Vector3(0.35, 1.9, 0.6), 0.04, Kit.IRON)
	k.rod(Vector3(-0.15, 1.45, 0.4), Vector3(-0.3, 1.8, 0.8), 0.04, Kit.IRON)
	# long head with a jaw
	k.box(Kit.xf(Vector3(0, 1.05, -0.65), Vector3(0.3, 0, 0)), Vector3(0.32, 0.34, 0.5), skin * 0.9)
	k.box(Kit.xf(Vector3(0, 0.88, -0.75), Vector3(0.5, 0, 0)), Vector3(0.28, 0.08, 0.42), Kit.BLOOD)
	for tx in [-0.08, 0.0, 0.08]:
		k.boxp(Vector3(tx, 0.95, -0.95), Vector3(0.03, 0.08, 0.03), Kit.CREAM)
	k.instance(anim)
	var g := Kit.new(id + 1)
	g.boxp(Vector3(0.07, 1.16, -0.9), Vector3(0.1, 0.08, 0.05), Color(1.0, 0.85, 0.3))
	g.instance(anim, true)
	var limbs := []
	for s in [-1, 1]:
		for fz in [-0.35, 0.45]:
			var l := Node3D.new()
			anim.add_child(l)
			l.position = Vector3(s * 0.3, 1.05, fz)
			var lk := Kit.new(id + 7)
			lk.rod(Vector3.ZERO, Vector3(s * 0.25, -0.5, -0.1), 0.09, skin * 0.85)
			lk.rod(Vector3(s * 0.25, -0.5, -0.1), Vector3(s * 0.2, -1.05, -0.2), 0.07, skin * 0.7)
			lk.boxp(Vector3(s * 0.2, -1.07, -0.28), Vector3(0.12, 0.05, 0.2), Kit.BLOOD)
			lk.instance(l)
			limbs.append(l)
	root.set_meta("anim", anim)
	root.set_meta("limbs", limbs)
	return root


func _make_turret(id: int) -> Node3D:
	var root := Node3D.new()
	var anim := Node3D.new()
	root.add_child(anim)
	var k := Kit.new(id + 300)
	k.snow_tops = true
	for i in 10:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.5, 2.2)
		k.boxp(Vector3(cos(a) * r, rng.randf_range(0.3, 1.6), sin(a) * r), Vector3(1.4, 0.8, 1.2), Kit.RUST * rng.randf_range(0.6, 1.2), Vector3(rng.randf(), rng.randf(), rng.randf()))
	k.cyl(Kit.xf(Vector3(0, 2.6, 0)), 1.2, 0.9, 1.6, 7, Kit.RUST_DARK)
	k.cyl(Kit.xf(Vector3(0, 3.6, 0)), 1.0, 0.7, 0.8, 7, Kit.IRON)
	k.cyl(Kit.xf(Vector3(0, 4.0, -2.0), Vector3(PI * 0.5, 0, 0)), 0.16, 0.2, 3.4, 6, Kit.IRON * 1.3)
	k.boxp(Vector3(0, 4.0, -3.8), Vector3(0.45, 0.45, 0.4), Kit.IRON)
	for i in 4:
		k.rod(Vector3(rng.randf_range(-1, 1), 3.4, rng.randf_range(-1, 1)), Vector3(rng.randf_range(-1.6, 1.6), 5.5, rng.randf_range(-1.6, 1.6)), 0.06, Kit.WOOD * 0.6)
	k.box(Kit.xf(Vector3(0, 3.0, -0.8), Vector3(0.2, 0, 0)), Vector3(1.6, 1.0, 0.1), Kit.FLESH * 0.6)
	k.instance(anim)
	var eye := Node3D.new()
	anim.add_child(eye)
	var g := Kit.new(id + 301)
	g.boxp(Vector3(0.4, 3.9, -0.7), Vector3(0.25, 0.25, 0.1), Color(1.0, 0.1, 0.05))
	g.instance(eye, true)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.1, 0.05)
	l.omni_range = 7
	l.light_energy = 1.5
	l.light_cull_mask = 1
	eye.add_child(l)
	l.position = Vector3(0.4, 3.9, -1.2)
	root.set_meta("anim", anim)
	root.set_meta("eye", eye)
	return root
