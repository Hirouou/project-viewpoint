class_name War
extends Node3D
## The battle around the crew: infantry, allied tanks, shellfire and planes.
## The host decides who goes where and who dies; every phone draws it.

enum { RUN, AIM, DOWN }

const CALLS := ["MARTELO", "BIGORNA"]
const SPOT := [Vector2(-13.0, 14.0), Vector2(16.0, 9.0)]  # beside us, metres right and ahead
const MAX_MEN := 44
const FALL_T := 5.4
const HIT_T := 2.2

var game: Game
var level := 0.0  # 0 quiet .. 1 everything is falling from the sky
var men_want := 0
var tanks_want := 0
var men := {}  # id -> dict
var tanks := [{}, {}]
var post := Vector2.INF  # the place being held, if any
var hush := false  # everybody keeps still and listens
var lost_men := 0
var rng := RandomNumberGenerator.new()
var _next := 1
var _squad_t := 0.0
var _arty_t := 4.0
var _sky_t := 18.0
var _far_t := 1.0
var _flak_t := 5.0
var _head := Vector2(0, -1)
var _front := Vector2(0, -1)
var _foe := false  # somebody to charge at
var _due := []  # host: [seconds, what, args]
var _seen := []  # phones: the same, for things that only show
var _planes := []
var _wrecks: Array[Node3D] = []
var _mm := {}
var _pits: MultiMesh
var _pit_n := 0
var _rifle_t := 0.0
var _t := 0.0
var _naps := []  # guests: which enemies have not noticed us


func setup(g: Game) -> void:
	game = g
	rng.randomize()
	var parts := {"trunk": WarModels.trunk(false), "aim": WarModels.trunk(true), "thigh": WarModels.thigh(), "shin": WarModels.shin()}
	for n in parts:
		_mm[n] = _multi(parts[n], MAX_MEN * (2 if n in ["thigh", "shin"] else 1))
	var k := Kit.new(9, Kit.T_ROAD, 0.4, 0.0)
	k.lathe(Transform3D.IDENTITY, [Vector2(3.6, -0.25), Vector2(2.3, 0.34), Vector2(1.6, 0.05), Vector2(0.1, 0.03)], 11, Color(0.17, 0.155, 0.15), false)
	_pits = _multi(k.mesh(), 48)
	_pits.visible_instance_count = 0
	# fires burning along the way, seen from every hill
	rng.seed = int(g.data.seed) + 5
	for i in 6:
		var x := (110.0 + rng.randf() * 45.0) * (1.0 if i % 2 else -1.0)
		var f := Fx.burn(self, City.at(x, -40.0 - i * 100.0 - rng.randf() * 50.0), rng.randf_range(3.0, 4.6), false)
		f.set_meta("pillar", true)
		f.visible = false
		_pillars.append(f)
	rng.randomize()

var _pillars := []


func _multi(m: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Kit.mat()
	mi.custom_aabb = AABB(Vector3(-400, -60, -800), Vector3(800, 200, 1200))
	add_child(mi)
	return mm


func set_scene(men_: int, tanks_: int, level_: float) -> void:
	men_want = men_
	tanks_want = tanks_
	level = level_


func clear() -> void:
	men.clear()
	for t in tanks:
		if t.has("root") and is_instance_valid(t.root):
			t.root.queue_free()
	tanks = [{}, {}]
	for p in _planes:
		if is_instance_valid(p.root):
			p.root.queue_free()
	_planes.clear()
	_due.clear()
	_seen.clear()
	_squad_t = 0.0
	for w in _wrecks:
		if is_instance_valid(w):
			w.queue_free()
	_wrecks.clear()


## In a cutscene every phone plays its own copy.
func _emit(what: String, a: Array) -> void:
	if game.state == "cut":
		on_event(what, a)
	else:
		game.event(what, a)


static func _v2(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


# ======================================================== host simulation
func step(dt: float) -> void:
	for d in _due:
		d[0] -= dt
	for d in _due.filter(func(d): return d[0] <= 0.0):
		_due.erase(d)
		_land(d[1], d[2])
	_bearings(dt)
	_squads(dt)
	for id in men.keys():
		_soldier(id, men[id], dt)
	for i in 2:
		_ally(i, dt)
	if level > 0.0 and not hush:
		_shelling(dt)


## Which way is forward, and is anyone there?
func _bearings(dt: float) -> void:
	var here := _v2(game.tank_pos)
	_head = _head.slerp(Vector2(-sin(game.tank_yaw), -cos(game.tank_yaw)), 1.0 - exp(-0.7 * dt)).normalized() if _head.dot(Vector2(-sin(game.tank_yaw), -cos(game.tank_yaw))) > -0.98 else Vector2(-sin(game.tank_yaw), -cos(game.tank_yaw))
	var to := Vector2.ZERO
	var bd := 130.0
	_foe = false
	for e in game.combat.enemies.values():
		if e.state == Combat.DEAD or _dozing(e):
			continue
		var d: float = _v2(e.pos).distance_to(here)
		if d < bd and (e.see or d < 45.0):
			bd = d
			to = _v2(e.pos) - here
			_foe = true
	if not _foe:
		to = game.goal - here if game.goal != Vector2.INF else _head
	if to.length() > 1.0:
		to = to.normalized()
		_front = _front.slerp(to, 1.0 - exp(-1.5 * dt)).normalized() if _front.dot(to) > -0.95 else to


## A camp that has not noticed us. The first shot belongs to the crew.
func _dozing(e: Dictionary) -> bool:
	if not multiplayer.is_server():
		return _naps.has(e.id)
	return e.type == Combat.CREATURE and game.combat.packs.get(e.pack, {}).get("phase", "") == "camp"


func _living() -> int:
	var n := 0
	for m in men.values():
		n += int(m.st != DOWN)
	return n


func _squads(dt: float) -> void:
	_squad_t -= dt
	if _squad_t > 0.0 or men_want <= 0:
		return
	_squad_t = 2.0
	var n := _living()
	if n > men_want - 3:
		return
	_squad_t = 7.0 if n > 4 else 2.5
	# they come up from behind, past the tank
	var back := -_front if post == Vector2.INF else Vector2(0, 1)
	var side := Vector2(-back.y, back.x) * (1.0 if rng.randf() < 0.5 else -1.0)
	var o := _v2(game.tank_pos) + back * rng.randf_range(15, 22) + side * rng.randf_range(6, 11)
	if City.block_at(o.x, o.y, 1.0):
		return
	for i in mini(rng.randi_range(4, 6), men_want - n):
		var p := o + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		men[_next] = _man(_next, City.at(p.x, p.y))
		_next += 1


func _man(id: int, p: Vector3) -> Dictionary:
	return {"id": id, "pos": p, "yaw": game.tank_yaw, "st": RUN, "t": 0.0, "goal": _v2(p), "vel": Vector3.ZERO, "lane": rng.randf_range(4.5, 23.0) * (1.0 if id % 2 else -1.0), "cool": rng.randf_range(0.3, 1.2), "gait": rng.randf() * TAU, "low": 0.0, "foe": 0, "spin": 0.0, "shot": rng.randf()}


func _soldier(id: int, m: Dictionary, dt: float) -> void:
	if m.st == DOWN:
		return
	m.t -= dt
	var here := _v2(m.pos)
	var us := _v2(game.tank_pos)
	if here.distance_to(us) > 105.0:
		men.erase(id)
		return
	if m.t <= 0.0:
		_orders(m, here, us)
	var v: Vector2 = m.goal - here
	if m.st == RUN:
		if v.length() < 1.3:
			m.st = AIM
			m.t = rng.randf_range(1.6, 3.6)
		else:
			v = v.normalized()
			# never under the tracks
			var away := here - us
			if away.length() < 5.2:
				var s := signf(_head.cross(away))
				v = (v + away.normalized() * 1.2 + Vector2(-_head.y, _head.x) * (s if s != 0.0 else 1.0) * 0.8).normalized()
			for t in tanks:
				if not t.is_empty() and here.distance_to(_v2(t.pos)) < 4.2:
					v = (v + (here - _v2(t.pos)).normalized() * 1.4).normalized()
			var sp := (5.9 if _foe or game.tank_speed > 2.0 else 3.6) * (0.4 if hush else 1.0)
			var p: Vector2 = game.combat._push_out(here + v * sp * dt, 0.55)
			m.pos = City.at(p.x, p.y)
			m.yaw = lerp_angle(m.yaw, atan2(-v.x, -v.y), 1.0 - exp(-9.0 * dt))
	else:
		var e: Dictionary = game.combat.enemies.get(m.foe, {})
		if not e.is_empty() and e.state != Combat.DEAD:
			var to: Vector2 = _v2(e.pos) - here
			m.yaw = lerp_angle(m.yaw, atan2(-to.x, -to.y), 1.0 - exp(-8.0 * dt))
			m.cool -= dt
			if m.cool <= 0.0:
				m.cool = rng.randf_range(0.7, 1.5)
				# rifles wear them down; the crew's guns finish them
				if e.type == Combat.CREATURE and rng.randf() < 0.22 and e.hp > 0.7:
					e.hp -= 0.3
					e.stun = 0.12
		elif here.distance_to(us) < 5.0:
			m.t = 0.0


func _orders(m: Dictionary, here: Vector2, us: Vector2) -> void:
	var foe := {}
	var bd := 95.0
	for e in game.combat.enemies.values():
		if e.state == Combat.DEAD or _dozing(e):
			continue
		var d: float = _v2(e.pos).distance_to(here)
		if d < bd:
			bd = d
			foe = e
	m.foe = foe.get("id", 0)
	if post != Vector2.INF:
		# man the sandbags
		var a: float = m.lane / 23.0 * 1.12
		a += 0.16 * signf(a)
		m.goal = post + Vector2(sin(a), -cos(a)) * 13.6
		m.st = AIM if here.distance_to(m.goal) < 1.5 else RUN
		m.t = 2.0 + rng.randf()
		return
	var side := Vector2(-_front.y, _front.x)
	if not foe.is_empty():
		if m.st == RUN and bd < 70.0 or bd < 15.0:
			m.st = AIM
			m.t = rng.randf_range(1.6, 3.4)
			return
		# a dash forward, never quite onto their claws
		var to := (_v2(foe.pos) - here).normalized()
		m.goal = here + to * clampf(bd - 13.0, 0.0, rng.randf_range(8, 14)) + side * rng.randf_range(-4, 4)
		if m.goal.distance_to(us) > 70.0 and bd > 30.0:
			m.goal = us + _front * 40.0 + side * m.lane
		m.st = RUN
		m.t = rng.randf_range(1.8, 3.2)
		return
	var ahead := rng.randf_range(11.0, 30.0)
	if absf(game.tank_speed) < 0.5:
		ahead = rng.randf_range(5.0, 17.0)
	var want: Vector2 = us + _front * ahead + side * m.lane
	if City.block_at(want.x, want.y, 0.8):
		want = us + _front * ahead + side * signf(m.lane) * 4.5
	if here.distance_to(want) > 5.0 or m.st == RUN and game.tank_speed > 1.0:
		m.goal = want
		m.st = RUN
		m.t = rng.randf_range(1.5, 3.0)
	else:
		m.st = AIM
		m.t = rng.randf_range(2.0, 4.0)


## Nearest man for something hungry to go after.
func prey(p: Vector3, reach: float) -> int:
	var best := 0
	for id in men:
		if men[id].st != DOWN:
			var d: float = men[id].pos.distance_to(p)
			if d < reach:
				reach = d
				best = id
	return best


func fell(id: int, push: Vector3) -> void:
	if men.has(id) and men[id].st != DOWN:
		lost_men += 1
		_emit("man_die", [id, men[id].pos, push])


## Everyone in the open near a burst.
func burst(p: Vector3, r: float) -> void:
	for id in men.keys():
		var d: float = men[id].pos.distance_to(p)
		if men[id].st != DOWN and d < r:
			fell(id, (men[id].pos - p + Vector3(0, 0.5, 0)).normalized() * lerpf(9.0, 4.0, d / r) + Vector3(0, 6, 0))


func beam(a: Vector3, b: Vector3) -> void:
	for id in men.keys():
		if men[id].st != DOWN and Combat._seg_dist(men[id].pos + Vector3(0, 0.9, 0), a, b) < 1.5:
			fell(id, Vector3(0, 5, 0))
	for i in 2:
		if up(i) and Combat._seg_dist(tanks[i].pos + Vector3(0, 1.3, 0), a, b) < 2.2:
			wound(i, get_process_delta_time() * 1.6)


# ------------------------------------------------------------ allied tanks
func up(i: int) -> bool:
	return not tanks[i].is_empty() and not tanks[i].dead


func _ally(i: int, dt: float) -> void:
	var t: Dictionary = tanks[i]
	if t.is_empty() or t.dead:
		if not t.is_empty():
			t.gone += dt
		if tanks_want > i and (t.is_empty() or t.gone > 50.0):
			_enter(i)
		return
	var us := _v2(game.tank_pos)
	var here := _v2(t.pos)
	var side := Vector2(-_head.y, _head.x)
	var want: Vector2 = us + side * SPOT[i].x + _head * SPOT[i].y
	if post != Vector2.INF:
		want = post + Vector2(SPOT[i].x * 0.72, -4.0)
	if City.block_at(want.x, want.y, 3.0) or not City.sees(us, want, 1.5):
		want = us - _head * (12.0 + 10.0 * i)
	var v := want - here
	var d := v.length()
	if d > 130.0:
		_enter(i)
		return
	var diff := angle_difference(t.yaw, atan2(-v.x, -v.y)) if d > 3.0 else angle_difference(t.yaw, atan2(-_front.x, -_front.y) if absf(game.tank_speed) < 0.5 else game.tank_yaw)
	t.yaw += clampf(diff * 1.5, -0.75, 0.75) * dt
	var go := clampf(d * 0.45, 0.0, 6.4) * clampf(1.2 - absf(diff) * 1.4, 0.0, 1.0) if d > 3.0 else 0.0
	t.spd = move_toward(t.spd, go, 3.0 * dt)
	var p: Vector2 = here + Vector2(-sin(t.yaw), -cos(t.yaw)) * t.spd * dt
	for o in game.city.obstacles:
		if o.grow(2.2).has_point(p):
			p = game.combat._push_rect(p, 2.1, o)
	for q in [us, _v2(tanks[1 - i].pos) if not tanks[1 - i].is_empty() else Vector2.INF]:
		if q != Vector2.INF and p.distance_to(q) < 7.0:
			p = q + (p - q).normalized() * 7.0
	t.pos = City.at(p.x, p.y)
	# its gunner is no marksman
	t.cool -= dt
	var foe := {}
	var bd := 150.0
	for e in game.combat.enemies.values():
		if e.state == Combat.DEAD or _dozing(e) or not e.see or e.vis < 3.0:
			continue
		var q: float = e.pos.distance_to(t.pos) * (0.6 if e.type != Combat.CREATURE else 1.0)
		if q < bd and q > 12.0:
			bd = q
			foe = e
	var aim: float = t.yaw
	var el := 0.02
	if not foe.is_empty():
		var c: Vector3 = Combat.eye_of(foe) if foe.type == Combat.WALKER else foe.pos + Vector3(0, 1, 0)
		var to: Vector3 = c - t.pos - Vector3(0, 2.1, 0)
		var flat := Vector2(to.x, to.z).length()
		aim = atan2(-to.x, -to.z)
		el = atan2(to.y + 0.5 * 3.92 * pow(flat / 95.0, 2), flat)
		if t.cool <= 0.0 and absf(angle_difference(t.yaw + t.tur, aim)) < 0.04 and t.has("muzzle"):
			t.cool = rng.randf_range(7.0, 12.0)
			var m := 0.016
			var dir := Basis.from_euler(Vector3(el + rng.randf_range(-m, m) * 0.6, aim + rng.randf_range(-m, m), 0)) * Vector3.FORWARD
			game.combat.spawn_shell(t.muzzle.global_position, dir * 95.0, 4, 0)
	t.tur = wrapf(t.tur + clampf(angle_difference(t.yaw + t.tur, aim), -0.8 * dt, 0.8 * dt), -PI, PI)
	t.el = move_toward(t.el, clampf(el, -0.2, 0.4), 0.3 * dt)


func _enter(i: int) -> void:
	var t: Dictionary = tanks[i]
	if t.has("root") and is_instance_valid(t.root):
		if t.dead:
			_keep(t.root)
		else:
			t.root.queue_free()
	var side := Vector2(-_head.y, _head.x)
	var p: Vector2 = _v2(game.tank_pos) + side * SPOT[i].x - _head * 14.0
	if game.mission.i > 2 or City.block_at(p.x, p.y, 3.0):
		p = _v2(game.tank_pos) - _head * (30.0 + 9.0 * i)
	tanks[i] = {"pos": City.at(p.x, p.y), "yaw": game.tank_yaw, "tur": 0.0, "el": 0.02, "spd": 0.0, "dead": false, "hp": 3.0, "cool": rng.randf_range(5, 9), "gone": 0.0, "age": 0.0}


func _keep(n: Node3D) -> void:
	_wrecks.append(n)
	while _wrecks.size() > 3:
		var w: Node3D = _wrecks.pop_front()
		if is_instance_valid(w):
			w.queue_free()


func wound(i: int, amount: float) -> void:
	if not up(i):
		return
	tanks[i].hp -= amount
	if tanks[i].hp <= 0.0:
		_emit("ally_die", [i, tanks[i].pos])


## Does an enemy shell at p strike one of ours?
func struck(p: Vector3) -> bool:
	for i in 2:
		if up(i) and p.distance_to(tanks[i].pos + Vector3(0, 1.4, 0)) < 2.7:
			wound(i, 1.0)
			return true
	return false


# -------------------------------------------------------- shells and planes
func _shelling(dt: float) -> void:
	_arty_t -= dt
	if _arty_t <= 0.0:
		_arty_t = lerpf(7.0, 1.0, level) * rng.randf_range(0.5, 1.4)
		var us := _v2(game.tank_pos)
		var p := Vector2.INF
		if rng.randf() < 0.3 and _living() > 5:
			var m: Dictionary = men.values()[rng.randi() % men.size()]
			p = _v2(m.pos) + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
		else:
			var a := atan2(_front.x, _front.y) + rng.randf_range(-1.0, 1.0)
			p = us + Vector2(sin(a), cos(a)) * rng.randf_range(20.0, 105.0)
		if p.distance_to(us) > 15.0 and not City.block_at(p.x, p.y, 0.5):
			shell_at(p, rng.randf_range(0.7, 1.25), 1.2)
	_sky_t -= dt
	if _sky_t <= 0.0 and level > 0.3:
		_sky_t = rng.randf_range(24.0, 48.0) / (0.4 + level)
		if rng.randf() < 0.3:
			plane_down()
		else:
			_emit("plane", ["pass", City.at(game.tank_pos.x, game.tank_pos.z), rng.randf() * TAU, rng.randi() % 999])


func shell_at(p: Vector2, size: float, delay: float, ours := false) -> void:
	_emit("arty", [City.at(p.x, p.y), size, delay])
	_due.append([delay, "raid" if ours else "arty", [City.at(p.x, p.y), size]])


## One of ours is hit overhead and comes down in front of the crew.
func plane_down(dist := 0.0, early := 0.0) -> void:
	var a := atan2(_front.x, _front.y) + rng.randf_range(-0.35, 0.35)
	var p := _v2(game.tank_pos) + Vector2(sin(a), cos(a)) * (dist if dist > 0.0 else rng.randf_range(60.0, 110.0))
	p.x = clampf(p.x, -135, 135)
	# it comes over the enemy, towards us
	var from := a + rng.randf_range(0.3, 0.85) * (1.0 if rng.randf() < 0.5 else -1.0)
	_emit("plane", ["fall", City.at(p.x, p.y), from, rng.randi() % 999, early])
	_due.append([FALL_T - early, "crash", [City.at(p.x, p.y), 1.0]])


## Three planes sweep the ground ahead: the cavalry.
func airstrike(at: Vector2) -> void:
	var a := rng.randf_range(-0.5, 0.5) + PI * 0.5
	_emit("plane", ["raid", City.at(at.x, at.y), a, rng.randi() % 999])
	for i in 8:
		var p := at + Vector2(sin(a), cos(a)) * (28.0 - i * 8.0) + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		if p.distance_to(_v2(game.tank_pos)) > 17.0:
			shell_at(p, 1.35, 3.3 + i * 0.16, true)


## Something reaches the ground.
func _land(what: String, a: Array) -> void:
	var p: Vector3 = a[0]
	match what:
		"arty":
			burst(p, 5.0 * a[1])
			for i in 2:
				if up(i) and tanks[i].pos.distance_to(p) < 3.5:
					wound(i, 1.0)
		"raid":
			if game.state == "play":
				game.combat._blast(p, 9.0)
				for id in game.combat.enemies.keys():
					var e: Dictionary = game.combat.enemies[id]
					if e.type != Combat.CREATURE and e.pos.distance_to(p) < 8.0:
						game.combat._hurt(id, e, 1.0)
		"crash":
			burst(p, 9.0)
			if game.state == "play":
				game.combat._blast(p, 10.0)


# ================================================================ network
func snapshot() -> Array:
	var t := []
	for q in tanks:
		t.append([] if q.is_empty() or q.dead else [snappedf(q.pos.x, 0.01), snappedf(q.pos.z, 0.01), snappedf(q.yaw, 0.01), snappedf(q.tur, 0.01), snappedf(q.el, 0.01), snappedf(q.spd, 0.1)])
	var m := PackedFloat32Array()
	for id in men:
		var q: Dictionary = men[id]
		if q.st != DOWN:
			m.append_array([id, q.pos.x, q.pos.z, q.yaw, q.st])
	var naps := []
	for e in game.combat.enemies.values():
		if _dozing(e):
			naps.append(e.id)
	return [t, m, level, naps]


func apply(a: Array) -> void:
	level = a[2]
	_naps = a[3]
	for i in 2:
		var s: Array = a[0][i]
		var t: Dictionary = tanks[i]
		if s.is_empty():
			if not t.is_empty() and not t.dead:
				if t.has("root") and is_instance_valid(t.root):
					t.root.queue_free()
				tanks[i] = {}
			continue
		var p := City.at(s[0], s[1])
		if t.is_empty() or t.dead or t.pos.distance_to(p) > 15.0:
			if t.has("root") and is_instance_valid(t.root):
				if t.dead:
					_keep(t.root)
				else:
					t.root.queue_free()
			t = {"pos": p, "yaw": s[2], "tur": s[3], "el": s[4], "dead": false, "age": 0.0}
			tanks[i] = t
		t.to = [p, s[2], s[3], s[4]]
		t.spd = s[5]
	var seen := {}
	var m: PackedFloat32Array = a[1]
	for i in range(0, m.size(), 5):
		var id := int(m[i])
		seen[id] = true
		var p := City.at(m[i + 1], m[i + 2])
		if not men.has(id):
			men[id] = _man(id, p)
			men[id].yaw = m[i + 3]
		elif men[id].st == DOWN:
			continue
		men[id].to = p
		men[id].to_yaw = m[i + 3]
		men[id].st = int(m[i + 4])
	for id in men.keys():
		if not seen.has(id) and men[id].st != DOWN:
			men.erase(id)


# ================================================================ drawing
func on_event(what: String, a: Array) -> bool:
	match what:
		"man_die":
			var m: Dictionary = men.get(a[0], {})
			if not m.is_empty():
				m.st = DOWN
				m.t = 0.0
				m.vel = a[2]
				m.spin = randf_range(-3.0, 3.0)
			Fx.blood(self, a[1] + Vector3(0, 1.1, 0), a[2].normalized(), 9)
			if randf() < 0.75:
				Sfx.play3d("man", a[1], self, 0.95, 1.0, 110.0)
		"ally_die":
			_ally_dies(a[0], a[1])
		"arty":
			_seen.append([a[2], "arty", a])
			if a[0].distance_to(game.tank_pos) < 75.0:
				Sfx.play3d("whistle", a[0] + Vector3(0, 8, 0), self, 0.8, 1.0, 130.0)
		"plane":
			_launch(a)
		_:
			return false
	return true


func _ally_dies(i: int, p: Vector3) -> void:
	var t: Dictionary = tanks[i]
	Fx.boom(self, p + Vector3(0, 1, 0), 1.9)
	Fx.debris(self, p + Vector3(0, 2, 0), Vector3.UP, 9, 0.7)
	Sfx.play3d("explosion", p, self, 1.0, 0.8, 240.0)
	if t.is_empty():
		return
	t.dead = true
	t.gone = 0.0
	if t.has("root"):
		# the turret jumps its ring and the hull goes black
		var tu: Node3D = t.turret
		var tw := tu.create_tween()
		tw.tween_property(tu, "position:y", 5.2, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(tu, "rotation", tu.rotation + Vector3(0.7, 1.4, 0.5), 1.0)
		tw.tween_property(tu, "position", Vector3(0.75, 1.65, 0.3), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		Fx.burn(t.root, Vector3(0, 1.7, 0.4), 1.3)


func _launch(a: Array) -> void:
	var kind: String = a[0]
	var n := 1 if kind == "fall" else 3 if kind == "raid" else 2
	for i in n:
		var made := WarModels.plane(a[3] % 5 + i)
		add_child(made[0])
		var lag := i * (0.0 if kind == "raid" else 0.35)
		_planes.append({"root": made[0], "props": made[1], "kind": kind, "at": a[1], "from": a[2], "t": (a[4] if a.size() > 4 else 0.0) - lag, "i": i, "smoke": null, "hit": false})
		made[0].visible = false
	Sfx.play3d("plane", a[1] + Vector3(0, 40, 0), self, 1.0, 0.95, 420.0)


## Where a plane is, t seconds in. Everybody works it out alike.
func _flight(p: Dictionary, t: float) -> Vector3:
	var d := Vector3(sin(p.from), 0, cos(p.from))  # it comes from here
	var side := Vector3(d.z, 0, -d.x)
	match p.kind:
		"fall":
			var h := 74.0
			var q: Vector3 = p.at + d * (FALL_T - t) * 46.0
			if t > HIT_T:
				h *= 1.0 - pow((t - HIT_T) / (FALL_T - HIT_T), 1.75)
			return Vector3(q.x, p.at.y + h, q.z)
		"raid":
			var q: Vector3 = p.at + d * (3.0 - t) * 62.0 + side * (p.i - 1) * 17.0
			return Vector3(q.x, p.at.y + 34.0 + pow(absf(t - 3.0), 2) * 2.2, q.z) + d * float(p.i != 1) * 11.0
	var q: Vector3 = p.at + d * (3.2 - t) * 74.0 + side * (12.0 * sin(t * 1.3 + p.i) + p.i * 9.0)
	return Vector3(q.x, p.at.y + 58.0 + p.i * 7.0 + 6.0 * sin(t * 0.9), q.z)


func _fly(dt: float) -> void:
	for p in _planes.duplicate():
		p.t += dt
		if p.t < 0.0:
			continue
		var root: Node3D = p.root
		root.visible = true
		var o := _flight(p, p.t)
		var v := _flight(p, p.t + 0.06) - o
		root.position = o
		root.look_at(o + v, Vector3.UP)
		var roll := 0.0
		if p.kind == "pass":
			roll = 0.5 * cos(p.t * 1.3 + p.i)
		elif p.kind == "fall" and p.t > HIT_T:
			roll = pow(p.t - HIT_T, 1.5) * 0.75
		root.rotate_object_local(Vector3.FORWARD, roll)
		for q in p.props:
			q.rotation.z += dt * 47.0
		if p.kind == "fall":
			if p.t > HIT_T - 1.2 and not p.hit and fmod(p.t, 0.22) < dt:
				_flak(o + v.normalized() * 14.0 + Vector3(randf_range(-9, 9), randf_range(-7, 7), randf_range(-9, 9)))
			if p.t > HIT_T and not p.hit:
				p.hit = true
				Fx.boom(self, o, 1.5)
				Fx.debris(self, o, v.normalized(), 6, 0.9)
				Sfx.play3d("explosion", o, self, 0.9, 1.2, 320.0)
				Sfx.play3d("dive", p.at + Vector3(0, 12, 0), self, 1.0, 1.0, 380.0)
				p.smoke = _trail(root)
			if p.t >= FALL_T:
				_crash(p)
				continue
		if p.t > (FALL_T + 1.0 if p.kind == "fall" else 8.0):
			root.queue_free()
			_planes.erase(p)


func _trail(root: Node3D) -> CPUParticles3D:
	var s := Fx._burst(root, Vector3(-2.3, 0.2, 0), 70, 3.4, Vector3.UP, 180, 0.4, 1.6, 1.8, 5.2, Vector3(0.6, 0.6, 0.2), [Color(1.0, 0.42, 0.10, 0.95), Color(0.06, 0.05, 0.05, 0.85), Color(0.10, 0.10, 0.10, 0)])
	s.set_meta("keep", true)
	s.one_shot = false
	s.explosiveness = 0.0
	var fire := Fx._burst(root, Vector3(-2.3, 0.2, -0.6), 14, 0.35, Vector3.BACK, 25, 2, 6, 1.4, 2.8, Vector3.ZERO, [Color(1, 0.8, 0.4, 1), Color(1, 0.35, 0.08, 0.8), Color(0.5, 0.05, 0, 0)], "puff", true)
	fire.set_meta("keep", true)
	fire.one_shot = false
	fire.explosiveness = 0.0
	return s


func _crash(p: Dictionary) -> void:
	var s: CPUParticles3D = p.smoke
	if s:
		s.remove_meta("keep")
		s.reparent(self)
		s.emitting = false
		Fx._die(s, 4.0)
	p.root.queue_free()
	_planes.erase(p)
	var at: Vector3 = p.at
	Fx.dirt(self, at, 1.7)
	Fx.boom(self, at + Vector3(0, 1, 0), 2.8)
	Fx.debris(self, at + Vector3(0, 2, 0), -Vector3(sin(p.from), 0, cos(p.from)), 12, 1.1)
	Sfx.play3d("explosion", at, self, 1.0, 0.65, 420.0)
	game.jolt(at, 1.3, 130.0)
	_pit(at, 1.7)
	var w := Node3D.new()
	add_child(w)
	w.position = at + Vector3(0, 0.9, 0)
	var body: Node3D = WarModels.plane(1, true)[0]
	w.add_child(body)
	body.rotation = Vector3(-0.42, p.from, 0.5)
	Fx.burn(w, Vector3.ZERO, 2.1)
	_keep(w)


func _flak(p: Vector3) -> void:
	Fx.flash(self, p, Color(1.0, 0.7, 0.4), 4.0, 25.0, 0.2)
	Fx.puff(self, p, 2.6, Color(0.07, 0.065, 0.065, 0.9), 7)


## A hole in the ground, lying on the slope.
func _pit(p: Vector3, s: float) -> void:
	var n := Vector3(City.ground(p.x - 1, p.z) - City.ground(p.x + 1, p.z), 2.0, City.ground(p.x, p.z - 1) - City.ground(p.x, p.z + 1)).normalized()
	_pits.set_instance_transform(_pit_n % 48, Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, p.x) * Basis.from_scale(Vector3.ONE * s), p))
	_pit_n += 1
	_pits.visible_instance_count = mini(_pit_n, 48)


func render(dt: float) -> void:
	_t += dt
	for d in _seen:
		d[0] -= dt
	for d in _seen.filter(func(d): return d[0] <= 0.0):
		_seen.erase(d)
		var a: Array = d[2]
		Fx.dirt(self, a[0], a[1])
		_pit(a[0], a[1])
		Sfx.play3d("explosion", a[0], self, 0.9, 1.0 / a[1], 200.0)
		game.jolt(a[0], 0.8 * a[1], 55.0)
	_fly(dt)
	_horizon(dt)
	_draw_tanks(dt)
	_draw_men(dt)


## The rest of the war, over the hills.
func _horizon(dt: float) -> void:
	for f in _pillars:
		var on: bool = level > 0.0 and f.position.distance_to(game.tank_pos) < 330.0
		if f.visible != on:
			f.visible = on
	if level <= 0.0:
		return
	_far_t -= dt
	if _far_t <= 0.0:
		_far_t = randf_range(0.5, 3.6) / (0.35 + level)
		var a := randf() * TAU
		var o := game.tank_pos + Vector3(sin(a), 0, cos(a)) * randf_range(230, 330)
		o.y = City.ground(o.x, o.z) + 9.0
		var h := Kit.halo(self, o, randf_range(45, 90), Color(1.0, 0.58, 0.28, 0.34))
		var tw := h.create_tween()
		tw.tween_interval(0.05)
		tw.tween_property(h, "scale", Vector3.ONE * 0.05, 0.22)
		tw.tween_callback(h.queue_free)
		if randf() < 0.45:
			get_tree().create_timer(0.8).timeout.connect(func(): Sfx.play("far", 0.22 + 0.3 * randf()))
	_flak_t -= dt
	if _flak_t <= 0.0:
		_flak_t = randf_range(3.0, 9.0) / (0.3 + level)
		var a := atan2(_front.x, _front.y) + randf_range(-1.3, 1.3)
		var o := game.tank_pos + Vector3(sin(a), 0, cos(a)) * randf_range(160, 260)
		o.y = City.ground(o.x, o.z)
		var d := Vector3(randf_range(-0.5, 0.5), randf_range(0.5, 1.1), randf_range(-0.5, 0.5)).normalized()
		for i in 7:
			get_tree().create_timer(i * 0.11).timeout.connect(func():
				if is_inside_tree():
					Fx.tracer(self, o, o + (d + Vector3(i * 0.012, 0, 0)) * 220.0))


func _slope(yaw: float, p: Vector3) -> Vector2:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(-f.y, f.x)
	return Vector2(atan2(City.ground(p.x + f.x * 2.2, p.z + f.y * 2.2) - City.ground(p.x - f.x * 2.2, p.z - f.y * 2.2), 4.4), atan2(City.ground(p.x + r.x * 1.3, p.z + r.y * 1.3) - City.ground(p.x - r.x * 1.3, p.z - r.y * 1.3), 2.6))


func _draw_tanks(dt: float) -> void:
	for i in 2:
		var t: Dictionary = tanks[i]
		if t.is_empty() or t.dead:
			continue
		if not t.has("root"):
			var m := WarModels.ally(40 + i, CALLS[i])
			add_child(m[0])
			t.root = m[0]
			t.turret = m[1]
			t.gun = m[2]
			t.muzzle = m[3]
			t.tilt = _slope(t.yaw, t.pos)
			var s := Fx.burn(t.root, Vector3(0.6, 2.1, 2.9), 0.34, false)
			s.get_child(0).emitting = false
			t.fume = s.get_child(1)
		if t.has("to"):
			var f := 1.0 - exp(-10.0 * dt)
			t.pos = t.pos.lerp(t.to[0], f)
			t.yaw = lerp_angle(t.yaw, t.to[1], f)
			t.tur = lerp_angle(t.tur, t.to[2], f)
			t.el = lerpf(t.el, t.to[3], f)
		t.tilt = t.tilt.lerp(_slope(t.yaw, t.pos), 1.0 - exp(-5.0 * dt))
		var shake := clampf(t.spd / 5.0, 0, 1)
		t.root.position = t.pos + Vector3(0, 0.03 * sin(_t * 10.0 + i) * shake, 0)
		t.root.rotation = Vector3(t.tilt.x + 0.012 * sin(_t * 6.0 + i) * shake, t.yaw, t.tilt.y + 0.012 * sin(_t * 4.7) * shake)
		t.turret.rotation.y = t.tur
		t.gun.rotation.x = t.el


func recoil(p: Vector3) -> void:
	for t in tanks:
		if t.has("gun") and is_instance_valid(t.gun) and t.muzzle.global_position.distance_to(p) < 2.5:
			var g: Node3D = t.gun
			g.position.z = -0.55
			g.create_tween().tween_property(g, "position:z", -1.0, 0.5)


func _draw_men(dt: float) -> void:
	_rifle_t -= dt
	var n := 0
	var na := 0
	for id in men.keys():
		var m: Dictionary = men[id]
		if n + na >= MAX_MEN:
			break
		if m.has("to") and m.st != DOWN:
			var f := 1.0 - exp(-10.0 * dt)
			m.pos = m.pos.lerp(m.to, f)
			m.yaw = lerp_angle(m.yaw, m.to_yaw, f)
		var hip := 0.88
		var pitch := 0.0
		var roll := 0.0
		var th := [0.0, 0.0]
		var kn := [0.0, 0.0]
		var aim := false
		match int(m.st):
			RUN:
				m.low = move_toward(m.low, 0.0, dt * 4.0)
				m.gait += dt * 10.5
				var s := sin(m.gait)
				th = [0.85 * s + 0.25, -0.85 * s + 0.25]
				kn = [-0.35 - 0.95 * maxf(cos(m.gait), 0.0), -0.35 - 0.95 * maxf(-cos(m.gait), 0.0)]
				hip = 0.84 + 0.05 * absf(cos(m.gait))
				pitch = -0.38
			AIM:
				m.low = move_toward(m.low, 1.0, dt * 4.0)
				aim = true
				hip = lerpf(0.86, 0.50, m.low)
				th = [1.45 * m.low, -0.1 * m.low]
				kn = [-1.45 * m.low, -1.55 * m.low]
				pitch = -0.08
				_rifle(m, dt)
			DOWN:
				m.t += dt
				if m.t > 26.0:
					men.erase(id)
					continue
				var gy := City.ground(m.pos.x, m.pos.z)
				if m.pos.y > gy + 0.01 or m.vel.y > 0.0:
					m.vel.y -= 17.0 * dt
					m.pos += m.vel * dt
					if m.pos.y <= gy:
						m.pos.y = gy
						m.vel = Vector3.ZERO
				var k := smoothstep(0.0, 0.55, m.t)
				hip = lerpf(0.86, 0.17, k) - maxf(m.t - 22.0, 0.0) * 0.12
				pitch = 1.5 * k * signf(m.spin)
				roll = 0.3 * m.spin * k
				th = [0.3 * k, -0.25 * k]
				kn = [-0.5 * k, -0.2 * k]
		var base := Transform3D(Basis(Vector3.UP, m.yaw), m.pos + Vector3(0, hip, 0))
		var body := base * Transform3D(Basis.from_euler(Vector3(pitch, 0, roll)), Vector3.ZERO)
		if aim:
			_mm.aim.set_instance_transform(na, body)
		else:
			_mm.trunk.set_instance_transform(n, body)
		var lb := body if m.st == DOWN else base
		for s in 2:
			var j := (n + na) * 2 + s
			var t := lb * Transform3D(Basis(Vector3.RIGHT, th[s]), Vector3(-0.10 if s == 0 else 0.10, -0.02, 0))
			_mm.thigh.set_instance_transform(j, t)
			_mm.shin.set_instance_transform(j, t * Transform3D(Basis(Vector3.RIGHT, kn[s]), Vector3(0, -0.42, 0)))
		if aim:
			na += 1
		else:
			n += 1
	_mm.trunk.visible_instance_count = n
	_mm.aim.visible_instance_count = na
	_mm.thigh.visible_instance_count = (n + na) * 2
	_mm.shin.visible_instance_count = (n + na) * 2


## Rifle fire is only for show here; the host has already done the sums.
func _rifle(m: Dictionary, dt: float) -> void:
	m.shot -= dt
	if m.shot > 0.0 or hush:
		return
	m.shot = randf_range(0.7, 1.9)
	var d := Vector3(-sin(m.yaw), 0, -cos(m.yaw))
	var foe := Vector3.INF
	var best := 0.93
	for e in game.combat.enemies.values():
		if e.state != Combat.DEAD and not _dozing(e):
			var to: Vector3 = e.pos + Vector3(0, 9.0 if e.type == Combat.WALKER else 1.0, 0) - m.pos
			var c := Vector3(to.x, 0, to.z).normalized().dot(d)
			if c > best and to.length() < 110.0:
				best = c
				foe = m.pos + to
	if foe == Vector3.INF:
		return
	var from: Vector3 = m.pos + Vector3(0, 1.0, 0) + d * 1.1
	Fx.tracer(self, from, foe + Vector3(randf_range(-1, 1), randf_range(-0.6, 0.8), randf_range(-1, 1)))
	Fx._burst(self, from, 3, 0.09, d, 20, 3, 8, 0.25, 0.6, Vector3.ZERO, [Color(1, 0.9, 0.6, 1), Color(1, 0.6, 0.2, 0.9), Color(0.6, 0.1, 0, 0)], "puff", true)
	if _rifle_t <= 0.0:
		_rifle_t = 0.09
		Sfx.play3d("carbine", from, self, 0.42, randf_range(0.92, 1.1), 130.0)
