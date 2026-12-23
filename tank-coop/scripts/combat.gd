class_name Combat
extends Node3D
## Enemies, machine gun, shells and explosions. The host runs the logic;
## every phone draws the result from snapshots and events.
##
## Needs from `game`: tank_pos, tank_yaw, tank_speed, yaw_rate, turret_yaw,
## crew_count(), event(name, args), hull_damage(amount, loud), tank_hit(pos).

enum { CREATURE, TURRET, WALKER }
enum { HUNTER, SAPPER, HOWLER }
# creature states (shared by host and clients)
enum { RUN, CLING, DEAD, THROWN, LURK, FLEE, LEAP }
# walker states
enum { W_PATROL, W_HUNT, W_DEAD, W_STAGGER, W_CHARGE, W_FIRE }

const SLOTS := [Vector3(-1.95, 1.65, -1.5), Vector3(1.95, 1.65, -1.5), Vector3(-1.95, 1.65, 1.1), Vector3(1.95, 1.65, 1.1), Vector3(-0.5, 2.9, 2.4), Vector3(0.5, 1.75, -2.6)]
const STRIDE := 11
const MG_RATE := 11.0
const MG_BELT := 200
const BOW_RATE := 9.0
const BOW_BELT := 150

var game: Node
var city: City
var enemies := {}  # id -> dict (host: full state; client: render state)
var packs := {}  # id -> dict, host only
var visuals := {}  # id -> Node3D
var shells := []
var noise := 0.0  # 0 quiet .. 1 everyone heard that
var mg_ammo := MG_BELT
var mg_heat := 0.0
var mg_jam := false
var stats := {"spawned": 0, "killed": 0, "clings": 0, "leaps": 0, "ambush": 0, "assault": 0, "retreat": 0, "howls": 0, "beams": 0, "beam_hits": 0, "interrupts": 0, "sapped": 0}
var spawn_enabled := true
var ambient_guns := true
var _mg_t := 0.0
# the gun in the front plate, fixed to the hull
var bow_ammo := BOW_BELT
var bow_heat := 0.0
var bow_jam := false
var _bow_t := 0.0
# the captain's carbine
const CLIP := 10
var clip := CLIP
var clip_t := 0.0  # seconds left of reloading
var _rifle_t := 0.0
var marked := {}  # enemy id -> seconds left; everybody hits these harder
var _clock := 0.0
var _next_id := 1
var _spawn_t := 3.0
var _walkers_sent := 0
var _shake_t := 0.0
var _astar := AStar2D.new()
var _small: Array[Rect2] = []  # everything solid that is not a building
var _fire_dir := Vector3.FORWARD
var _suppress_pos := Vector3.INF
var _suppress_t := 0.0
var rng := RandomNumberGenerator.new()


func setup(g: Node, c: City) -> void:
	game = g
	city = c
	rng.randomize()
	for r in city.obstacles:
		if r.size.x != City.BLOCK:
			_small.append(r)
	# street graph: creatures climb barricades, so nothing is closed to them
	for i in city.street_nodes.size():
		_astar.add_point(i, city.street_nodes[i])
	for i in city.street_nodes.size():
		for j in range(i + 1, city.street_nodes.size()):
			if city.street_nodes[i].distance_to(city.street_nodes[j]) < City.CELL + 1.0:
				_astar.connect_points(i, j)
	if multiplayer.is_server() and ambient_guns:
		for p in city.turret_spots:
			_add(TURRET, p, 0.0)


func _add(type: int, pos: Vector3, yaw: float, kind := 0) -> int:
	var id := _next_id
	_next_id += 1
	var hp: float = [4.0, 2.0, 18.0][type]
	if type == CREATURE and kind == SAPPER:
		hp = 2.0
	enemies[id] = {"id": id, "type": type, "kind": kind, "pos": pos, "yaw": yaw, "hp": hp, "max": hp, "stun": 0.0, "state": LURK if type == CREATURE else 0, "t": rng.randf_range(0, 5), "slot": -1, "vel": Vector3.ZERO, "ax": yaw, "ay": 0.0, "goal": pos, "see": false, "vis": 0.0, "see_t": rng.randf() * 0.3, "path": [], "path_t": 0.0, "pack": 0, "cool": 5.0, "aware": 0.0, "seen": pos, "lost": 0.0, "from": pos, "role": 0}
	stats.spawned += 1
	return id


## In the open a pack is seen coming from far away: it advances in a loose
## line and only closes in for the kill. A camp minds its own business until
## it hears the crew.
func spawn_pack(at: Vector3, n: int, phase := "") -> int:
	if phase == "":
		phase = "advance" if at.distance_to(game.tank_pos) > 75.0 and _is_open(at) and _is_open(game.tank_pos) else "stalk"
	var pid := _next_id
	_next_id += 1
	var ids := []
	for i in n:
		var kind := HUNTER
		if i == 2:
			kind = SAPPER
		elif i == 4:
			kind = HOWLER
		var id := _add(CREATURE, City.at(at.x + sin(i * 1.7) * 4.5, at.z + cos(i * 1.7) * 4.5), 0.0, kind)
		enemies[id].pack = pid
		ids.append(id)
	packs[pid] = {"ids": ids, "phase": phase, "home": at, "told": false, "t": 0.0, "plan_t": 0.0, "start": n, "lost": 0}
	return pid


## Few houses about: nowhere to creep from corner to corner.
func _is_open(p: Vector3) -> bool:
	var i := roundi(p.x / City.CELL)
	var j := roundi(p.z / City.CELL)
	var n := 0
	for di in [-1, 0, 1]:
		for dj in [-1, 0, 1]:
			n += int(City.built(i + di, j + dj))
	return n < 4


## Can the crew's eyes, or its enemies', reach each other?
static func in_sight(e: Dictionary, from: Vector3) -> bool:
	return City.looks(Vector2(from.x, from.z), Vector2(e.pos.x, e.pos.z), 2.8, [1.2, 3.0, 15.0][e.type])


func spawn_walker(at: Vector3) -> int:
	return _add(WALKER, at, 0.0)


# ======================================================== host simulation
func host_update(dt: float) -> void:
	noise = maxf(0.0, noise - dt * 0.12)
	_suppress_t -= dt
	mg_heat = maxf(0.0, mg_heat - dt * (0.10 if mg_jam else 0.22))
	if mg_jam and mg_heat < 0.35:
		mg_jam = false
	_mg_t -= dt
	bow_heat = maxf(0.0, bow_heat - dt * (0.10 if bow_jam else 0.22))
	if bow_jam and bow_heat < 0.35:
		bow_jam = false
	_bow_t -= dt
	if game.rally_t > 0.0:
		mg_heat = maxf(0.0, mg_heat - dt * 0.2)
		bow_heat = maxf(0.0, bow_heat - dt * 0.2)
	_rifle_t -= dt
	if clip_t > 0.0:
		clip_t -= dt
		if clip_t <= 0.0:
			clip = CLIP
	for id in marked.keys():
		marked[id] -= dt
		if marked[id] <= 0.0 or not enemies.has(id) or enemies[id].state == DEAD:
			marked.erase(id)
	if spawn_enabled:
		_director(dt)
	if absf(game.yaw_rate) > 0.45:
		_shake_t += dt
	else:
		_shake_t = maxf(0.0, _shake_t - dt * 0.5)
	var throw_off := _shake_t > 1.1
	if throw_off:
		_shake_t = 0.0
	for pid in packs.keys():
		_pack(pid, packs[pid], dt)
	for id in enemies.keys():
		var e: Dictionary = enemies.get(id, {})
		if e.is_empty():
			continue
		e.t += dt
		e.see_t -= dt
		if e.see_t <= 0.0:
			e.see_t = 0.3
			e.see = e.state != DEAD and in_sight(e, game.tank_pos)
		e.vis = e.vis + dt if e.see else maxf(0.0, e.vis - dt * 0.5)
		match e.type:
			CREATURE:
				_creature(id, e, dt, throw_off)
			TURRET:
				_turret(id, e, dt)
			WALKER:
				_walker(id, e, dt)
		if e.state == DEAD and e.t > (14.0 if e.type == WALKER else 5.0) and e.type != TURRET:
			enemies.erase(id)
	_update_shells(dt, true)


func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## 1 when the main gun points straight at p, -1 when it points away.
func _gun_facing(p: Vector3) -> float:
	var to: Vector3 = p - game.tank_pos
	to.y = 0
	return to.normalized().dot(_fwd(game.tank_yaw + game.turret_yaw))


func _director(dt: float) -> void:
	var tpos: Vector3 = game.tank_pos
	var progress := clampf((City.START.z - tpos.z) / (City.START.z - City.GOAL_Z), 0.0, 1.0)
	_spawn_t -= dt
	if _spawn_t > 0.0:
		return
	_spawn_t = lerpf(16.0, 8.0, progress)
	var alive := 0
	var walkers := 0
	for e in enemies.values():
		if e.state != DEAD:
			alive += int(e.type == CREATURE)
			walkers += int(e.type == WALKER)
	if walkers == 0 and progress > 0.15 + 0.35 * _walkers_sent:
		var w := _spawn_point(95, 130)
		if w != Vector3.INF:
			_walkers_sent += 1
			spawn_walker(w)
			game.event("toll", [w])
			return
	if alive + 3 <= int(5 + progress * 9) + 2 * int(game.crew_count() > 2):
		var p := _spawn_point(55, 95)
		if p != Vector3.INF:
			spawn_pack(p, clampi(rng.randi_range(3, 4 + int(progress * 2)), 3, 6))


## A corner the crew cannot see, or far enough off to be a sight worth
## seeing; preferably ahead of the tank.
func _spawn_point(dmin: float, dmax: float) -> Vector3:
	var best := Vector3.INF
	var score := -INF
	for tries in 24:
		var n: Vector2 = city.street_nodes[rng.randi() % city.street_nodes.size()]
		var p := City.at(n.x, n.y)
		var d := p.distance_to(game.tank_pos)
		if d < dmin or d > dmax:
			continue
		var s: float = (p - game.tank_pos).normalized().dot(_fwd(game.tank_yaw)) + rng.randf() * 0.6
		if City.looks(n, _flat(game.tank_pos), 1.2, 2.8):
			if d < 100.0:
				continue
			s += 0.7
		if s > score:
			score = s
			best = p
	return best


# ------------------------------------------------------------------- packs
## Shared brain. stalk: slip from cover to cover until surrounding the tank.
## assault: one decoy shows itself in front of the gun, the rest come from
## behind it. retreat: break off after losses, regroup, try somewhere else.
func _pack(pid: int, p: Dictionary, dt: float) -> void:
	p.t += dt
	p.plan_t -= dt
	var live := []
	for id in p.ids:
		var e: Dictionary = enemies.get(id, {})
		if not e.is_empty() and e.state != DEAD:
			live.append(e)
	var lost: int = p.ids.size() - live.size()
	if lost > 0:
		p.lost += lost
		p.ids = live.map(func(e): return e.id)
	if live.is_empty():
		packs.erase(pid)
		return
	match p.phase:
		"camp":
			var dd: float = p.home.distance_to(game.tank_pos)
			if p.plan_t <= 0.0:
				p.plan_t = rng.randf_range(2.5, 5.0)
				for e in live:
					e.goal = City.at(p.home.x + rng.randf_range(-9, 9), p.home.z + rng.randf_range(-9, 9))
			if p.lost > 0 or dd < 48.0 or game.war.prey(p.home, 27.0) != 0 or noise > 0.5 and dd < 260.0 and p.t > 1.0 or live.any(func(e): return e.hp < e.max):
				p.phase = "advance"
				p.t = 0.0
				p.lost = 0
		"advance":
			if not p.told and live[0].see:
				p.told = true
				game.event("contact", [live[0].pos])
			for i in live.size():
				var e: Dictionary = live[i]
				var to: Vector3 = game.tank_pos - e.pos
				var side := Vector3(-to.z, 0, to.x).normalized() * (i - (live.size() - 1) * 0.5) * 9.0
				e.goal = game.tank_pos + side * clampf(to.length() / 70.0, 0.0, 1.0)
			if live.any(func(e): return e.pos.distance_to(game.tank_pos) < 42.0):
				p.phase = "assault"
				p.t = 0.0
				p.lost = 0
				p.start = live.size()
				stats.assault += 1
				_assign_roles(live)
				game.event("chitter", [live[0].pos])
		"stalk":
			if p.plan_t <= 0.0:
				p.plan_t = 3.5
				_plan_ambush(live)
			var ready := 0
			for e in live:
				if e.pos.distance_to(e.goal) < 2.5:
					ready += 1
			var near := false
			for e in live:
				near = near or e.pos.distance_to(game.tank_pos) < 48.0
			# strike when set, when the crew is busy elsewhere, or out of patience
			var busy := noise > 0.6 or absf(game.tank_speed) < 0.5
			if near and p.t > 4.0 and (ready >= ceili(live.size() * (0.5 if busy else 0.75)) or p.t > 18.0):
				p.phase = "assault"
				p.t = 0.0
				p.lost = 0
				p.start = live.size()
				stats.assault += 1
				_assign_roles(live)
				game.event("chitter", [live[0].pos])
		"assault":
			if p.plan_t <= 0.0:
				p.plan_t = 1.2
				_assign_roles(live)
			if p.lost * 2 >= p.start or (p.t > 30.0 and live.all(func(e): return e.state != CLING)):
				p.phase = "retreat"
				p.t = 0.0
				p.plan_t = 0.0
				stats.retreat += 1
		"retreat":
			if p.plan_t <= 0.0:
				p.plan_t = 4.0
				for e in live:
					e.goal = _cover(e, 45.0, 85.0, -1.0)
			if p.t > 9.0:
				p.phase = "advance" if _is_open(live[0].pos) else "stalk"
				p.t = 0.0
				p.plan_t = 0.0
				# leftovers join the nearest pack that is still planning
				if live.size() < 3:
					for o in packs:
						if o != pid and packs[o].phase == "stalk" and packs[o].ids.size() < 6:
							packs[o].ids.append_array(p.ids)
							for e in live:
								e.pack = o
							packs.erase(pid)
							return


func _plan_ambush(live: Array) -> void:
	stats.ambush += 1
	for i in live.size():
		var e: Dictionary = live[i]
		# spread the pack around the clock, starting behind the turret
		var want := TAU * (i + 0.5) / live.size()
		e.goal = _cover(e, 16.0, 40.0, want)


## Best hiding place around where the tank will be in a few seconds.
func _cover(e: Dictionary, dmin: float, dmax: float, clock: float) -> Vector3:
	var lead: Vector3 = game.tank_pos + _fwd(game.tank_yaw) * clampf(game.tank_speed, -3.0, 6.0) * 5.0
	var c := _flat(lead)
	var now := _flat(game.tank_pos)
	var back: float = game.tank_yaw + game.turret_yaw + PI
	var best: Vector3 = e.pos
	var score := INF
	var ci := roundi(c.x / City.CELL)
	var cj := roundi(c.y / City.CELL)
	var span := 1 if dmax < 45.0 else 2
	for i in range(maxi(ci - span, City.IMIN), mini(ci + span, City.IMAX) + 1):
		for j in range(maxi(cj - span, City.JMIN), mini(cj + span, City.JMAX) + 1):
			for k in 8:
				var a := TAU * k / 8 + 0.32
				var o := Vector2(cos(a), sin(a))
				o *= (City.BLOCK * 0.5 + 1.6) / maxf(absf(o.x), absf(o.y))
				if not City.built(i, j):
					continue
				var p := Vector2(i * City.CELL, j * City.CELL) + o
				var d := p.distance_to(c)
				if d < dmin or d > dmax or p.distance_to(now) < 12.0:
					continue
				var s := p.distance_to(_flat(e.pos)) * 0.7 + rng.randf() * 4.0
				if City.sees(p, c):
					s += 40.0
				if City.sees(p, now):
					s += 25.0
				if clock >= 0.0:
					var ang := atan2(-(p.x - c.x), -(p.y - c.y))
					s += absf(angle_difference(ang, back + clock - PI)) * 9.0
				for q in enemies.values():
					if q.id != e.id and q.type == CREATURE and _flat(q.goal).distance_squared_to(p) < 9.0:
						s += 15.0
				if s < score:
					score = s
					best = City.at(p.x, p.y)
	if score == INF:
		# nothing to hide behind: get away from the guns
		var off := (_flat(e.pos) - now).normalized() * (dmin + dmax) * 0.5
		best = City.at(clampf(now.x + off.x, -135, 135), clampf(now.y + off.y, -620, 55))
	return best


func _assign_roles(live: Array) -> void:
	# decoy = the hunter already closest to the gun line; only if the pack can spare one
	var decoy: Dictionary = {}
	var bs := -INF
	if live.size() >= 3:
		for e in live:
			if e.kind == HUNTER and e.state != CLING:
				var f := _gun_facing(e.pos)
				if f > bs:
					bs = f
					decoy = e
	for e in live:
		e.role = 1 if not decoy.is_empty() and e.id == decoy.id else 0


# --------------------------------------------------------------- creatures
func _creature(id: int, e: Dictionary, dt: float, throw_off: bool) -> void:
	var tpos: Vector3 = game.tank_pos
	match e.state:
		DEAD, THROWN:
			e.vel.y -= 16.0 * dt
			e.pos += e.vel * dt
			var gy := City.ground(e.pos.x, e.pos.z)
			if e.pos.y <= gy:
				e.pos.y = gy
				e.vel = Vector3.ZERO
			if e.state == THROWN and e.t > 2.2:
				e.state = RUN
			return
		CLING:
			_cling(id, e, dt, throw_off)
			return
		LEAP:
			var f: float = clampf(e.t / 0.65, 0.0, 1.0)
			var target: Vector3 = game.hull_xf() * SLOTS[e.slot]
			e.pos = e.from.lerp(target, f) + Vector3(0, sin(f * PI) * 2.6, 0)
			if f >= 1.0:
				e.state = CLING
				e.t = 0.0
				stats.clings += 1
				game.event("cling", [e.slot])
			return
	if e.stun > 0.0:
		e.stun -= dt
		e.pos += e.vel * dt * 0.25
		return
	var pack: Dictionary = packs.get(e.pack, {})
	var phase: String = pack.get("phase", "assault")
	var to = tpos - e.pos
	to.y = 0
	var d = to.length()
	var dir = to / maxf(d, 0.01)
	var goal: Vector3 = e.goal
	var speed := 5.2
	e.cool -= dt
	# keep out of the machine gun's cone of fire
	var scared = _suppress_t > 0.0 and e.pos.distance_to(_suppress_pos) < 7.0 and e.kind != SAPPER
	if phase == "assault":
		speed = 8.6 * (0.62 if e.hp < 2.5 and e.kind != SAPPER else 1.0)
		if e.kind == HOWLER:
			goal = e.goal
			if e.cool < 0.0:
				_howl(e)
		elif e.role == 1:
			# decoy: weave across the gun line at a teasing distance
			var a := atan2(to.x, to.z) + PI
			var gun: float = game.tank_yaw + game.turret_yaw + PI
			var side := sin(e.t * 1.3 + id) * 0.55
			goal = tpos + Vector3(sin(gun + side), 0, cos(gun + side)) * 17.0
			if e.t > 9.0 and d < 24.0 and absf(angle_difference(a, gun)) > 0.0 and _free_slot(e) >= 0 and fmod(e.t, 12.0) > 9.0:
				goal = tpos
		else:
			# flankers circle outside the gun's arc, then come straight in
			var facing := _gun_facing(e.pos)
			if facing > 0.55 and d > 9.0 and d < 26.0 and id % 2 == 0:
				var s := signf(dir.cross(_fwd(game.tank_yaw + game.turret_yaw)).y)
				if s == 0.0:
					s = 1.0
				var tang := Vector3(-dir.z, 0, dir.x) * -s
				goal = e.pos + tang * 7.0 + dir * 3.0
				if City.block_at(goal.x, goal.z, 0.8):
					goal = tpos
			else:
				goal = tpos
		if scared:
			goal = e.pos + (e.pos - _suppress_pos).normalized() * 6.0 - dir * 2.0
			speed = 8.4
	elif phase == "retreat":
		speed = 8.0
	elif phase == "advance":
		speed = 6.4 + 0.5 * sin(id * 2.3)
		if e.kind == HOWLER and e.cool < 0.0 and d < 110.0:
			_howl(e)
	elif phase == "camp":
		speed = 1.7
	else:
		# stalking: freeze in the open while the gun looks this way
		var seen = d < 60.0 and _gun_facing(e.pos) > 0.93 and City.sees(_flat(e.pos), _flat(tpos))
		if seen and e.pos.distance_to(goal) > 2.0:
			speed = 8.2
		if e.kind == HOWLER and e.cool < 0.0 and noise > 0.3:
			_howl(e)
		if d < 9.0 and not pack.is_empty():
			pack.phase = "assault"
			pack.t = 0.0
			pack.start = pack.ids.size()
			pack.lost = 0
			stats.assault += 1
	# soft targets first
	if phase in ["assault", "advance"] and e.role == 0 and e.kind != HOWLER and _hunt_men(id, e, d, dt):
		return
	# arrived: crouch with the lamp hooded
	if phase == "camp" and _flat(e.pos).distance_to(_flat(goal)) < 1.2:
		e.vel = Vector3.ZERO
		e.state = RUN
		return
	if phase in ["stalk", "retreat"] and e.pos.distance_to(goal) < 1.2:
		e.state = LURK
		e.vel = Vector3.ZERO
		e.yaw = lerp_angle(e.yaw, atan2(-dir.x, -dir.z), 1.0 - exp(-3.0 * dt))
		return
	e.state = FLEE if phase == "retreat" or scared else (LURK if phase == "stalk" else RUN)
	if phase == "stalk":
		e.state = LURK if d < 60.0 else RUN
	_walk_to(id, e, goal, speed, dt)
	if e.kind == HOWLER:
		return
	# run over
	var f2 := _fwd(game.tank_yaw)
	if d < 3.9 and absf(game.tank_speed) > 2.0 and (-dir).dot(f2) * signf(game.tank_speed) > 0.45:
		if e.kind == SAPPER:
			_detonate(id, e)
		else:
			kill(id, f2 * game.tank_speed * 2.0 + Vector3(0, 4, 0))
			game.event("squish", [e.pos])
		return
	if phase == "assault" and e.role == 0 or d < 8.0 and phase == "assault":
		if e.kind == SAPPER:
			if d < 3.6:
				stats.sapped += 1
				_detonate(id, e)
		elif d < 7.0 and d > 3.0:
			var s := _free_slot(e)
			if s >= 0:
				e.state = LEAP
				e.slot = s
				e.t = 0.0
				e.from = e.pos
				stats.leaps += 1
				game.event("growl", [e.pos])


## Infantry in the open is easier meat than armour. True while busy with it.
func _hunt_men(id: int, e: Dictionary, d: float, dt: float) -> bool:
	if d < 11.0:
		return false
	e.prey_t = e.get("prey_t", 0.0) - dt
	if e.prey_t <= 0.0:
		e.prey_t = 0.5
		e.prey = game.war.prey(e.pos, minf(24.0, d))
	var m: Dictionary = game.war.men.get(e.get("prey", 0), {})
	if m.is_empty() or m.st == War.DOWN:
		return false
	e.state = RUN
	_walk_to(id, e, m.pos, 7.4, dt)
	if _flat(e.pos).distance_to(_flat(m.pos)) < 1.9:
		if e.kind == SAPPER:
			_detonate(id, e)
		else:
			game.war.fell(m.id, (m.pos - e.pos).normalized() * 4.0 + Vector3(0, 4.5, 0))
			e.stun = 0.7
			e.prey = 0
	return true


func _free_slot(e: Dictionary) -> int:
	var used := []
	for o in enemies.values():
		if o.type == CREATURE and (o.state == CLING or o.state == LEAP):
			used.append(o.slot)
	var best := -1
	var bd := INF
	for s in SLOTS.size():
		if s in used:
			continue
		var dd: float = e.pos.distance_to(game.hull_xf() * SLOTS[s])
		if dd < bd:
			bd = dd
			best = s
	return best


func _cling(_id: int, e: Dictionary, dt: float, throw_off: bool) -> void:
	e.pos = game.hull_xf() * SLOTS[e.slot]
	e.yaw = game.tank_yaw + (PI * 0.5 if SLOTS[e.slot].x > 0 else -PI * 0.5)
	game.hull_damage(1.8 * dt, false, e.pos)
	if fmod(e.t, 1.1) < dt:
		game.event("bang", [e.slot])
	if throw_off:
		e.state = THROWN
		e.t = 0.0
		e.vel = (e.pos - game.tank_pos).normalized() * 9.0 + Vector3(0, 5, 0)
		e.slot = -1


func _howl(e: Dictionary) -> void:
	e.cool = 45.0
	stats.howls += 1
	noise = 1.0
	game.event("howl", [e.pos])
	# every giant in earshot learns where the tank is
	for w in enemies.values():
		if w.type == WALKER and w.pos.distance_to(e.pos) < 160.0:
			w.aware = maxf(w.aware, 0.8)
			w.seen = game.tank_pos
	var pack: Dictionary = packs.get(e.pack, {})
	if not pack.is_empty() and pack.ids.size() < 5:
		var p := _spawn_point(50, 90)
		if p != Vector3.INF:
			for i in 2:
				var n := _add(CREATURE, p + Vector3(i * 1.5, 0, 0), 0.0)
				enemies[n].pack = e.pack
				pack.ids.append(n)


func _detonate(id: int, e: Dictionary) -> void:
	if e.state == DEAD:
		return
	kill(id, Vector3(0, 9, 0))
	var p: Vector3 = e.pos + Vector3(0, 1.2, 0)
	var d: float = e.pos.distance_to(game.tank_pos)
	if d < 6.0:
		game.hull_damage(lerpf(16.0, 5.0, d / 6.0), true, p)
	_blast(p, 3.6)
	game.war.burst(p, 4.5)
	game.event("boom", [p, 1])


func _blast(p: Vector3, r: float) -> void:
	for id in enemies.keys():
		var e: Dictionary = enemies[id]
		if e.state == DEAD:
			continue
		var d: float = e.pos.distance_to(p)
		if e.type == CREATURE and d < r:
			if e.kind == SAPPER:
				_detonate(id, e)
			else:
				kill(id, (e.pos - p).normalized() * 12 + Vector3(0, 8, 0))
		elif e.type == TURRET and d < 4.0:
			_hurt(id, e, 1.0)


func _walk_to(id: int, e: Dictionary, goal: Vector3, speed: float, dt: float) -> void:
	var here := _flat(e.pos)
	var g := _flat(goal)
	var aim := g
	e.path_t -= dt
	if not City.sees(here, g, 0.8):
		if e.path_t <= 0.0 or e.path.is_empty():
			e.path_t = 2.0
			e.path = Array(_astar.get_point_path(_astar.get_closest_point(here), _astar.get_closest_point(g)))
		# cut corners: aim at the furthest visible node
		while e.path.size() > 1 and City.sees(here, e.path[1], 0.8):
			e.path.pop_front()
		if not e.path.is_empty():
			aim = e.path[0]
	else:
		e.path = []
	var v := aim - here
	var l := v.length()
	v = v / maxf(l, 0.01)
	# keep apart from each other
	for o in enemies.values():
		if o.id != id and o.type == CREATURE and o.state != DEAD:
			var away: Vector2 = here - _flat(o.pos)
			var dd := away.length()
			# everyone gives the one with the bomb plenty of room
			var room := 4.8 if o.kind == SAPPER or e.kind == SAPPER else 2.4
			if dd < room and dd > 0.01:
				v += away / dd * (room - dd) * 0.7
	v = v.limit_length(1.0) * minf(speed, l * 3.0 + 1.0)
	var vel := Vector2(e.vel.x, e.vel.z).lerp(v, 1.0 - exp(-5.0 * dt))
	var p := _push_out(here + vel * dt, 0.6)
	e.vel = Vector3(vel.x, 0, vel.y)
	e.pos = City.at(p.x, p.y)
	if vel.length() > 0.4:
		e.yaw = lerp_angle(e.yaw, atan2(-vel.x, -vel.y), 1.0 - exp(-8.0 * dt))


func _push_out(p: Vector2, r: float) -> Vector2:
	var i := clampi(roundi(p.x / City.CELL), City.IMIN, City.IMAX)
	var j := clampi(roundi(p.y / City.CELL), City.JMIN, City.JMAX)
	if City.built(i, j):
		p = _push_rect(p, r, Rect2(i * City.CELL - City.BLOCK * 0.5, j * City.CELL - City.BLOCK * 0.5, City.BLOCK, City.BLOCK))
	for o in _small:
		if o.size.x < 20.0 and o.size.x > 4.0:
			continue  # barricades are climbed over
		if o.grow(r).has_point(p):
			p = _push_rect(p, r, o)
	return p


func _push_rect(p: Vector2, r: float, o: Rect2) -> Vector2:
	var q := Vector2(clampf(p.x, o.position.x, o.end.x), clampf(p.y, o.position.y, o.end.y))
	var d := p - q
	var l := d.length()
	if l < r and l > 0.0001:
		return q + d / l * r
	if l <= 0.0001:
		var c := o.get_center()
		var away := p - c
		if absf(away.x) / o.size.x > absf(away.y) / o.size.y:
			p.x = o.end.x + r if away.x > 0 else o.position.x - r
		else:
			p.y = o.end.y + r if away.y > 0 else o.position.y - r
	return p


# --------------------------------------------------------------- gun heaps
func _turret(id: int, e: Dictionary, dt: float) -> void:
	if e.state == DEAD:
		return
	var tpos: Vector3 = game.tank_pos
	var speed: float = game.tank_speed
	var yaw: float = game.tank_yaw
	# it shares its shells out between everything with tracks
	var pick: int = e.get("pick", -1)
	if pick >= 0 and game.war.up(pick):
		tpos = game.war.tanks[pick].pos
		speed = game.war.tanks[pick].spd
		yaw = game.war.tanks[pick].yaw
	var to: Vector3 = tpos - e.pos
	var d := Vector2(to.x, to.z).length()
	if d > 230.0:
		return
	var want := atan2(-to.x, -to.z)
	e.yaw = lerp_angle(e.yaw, want, 1.0 - exp(-1.5 * dt))
	if d < 190 and e.see and e.vis > 2.0 and e.t > 7.0 + d * 0.02 and absf(angle_difference(e.yaw, want)) < 0.08:
		e.t = rng.randf_range(-1.5, 0.0)
		e.pick = rng.randi_range(-1, 1)
		var from: Vector3 = e.pos + Vector3(0, 3.4, 0) + _fwd(e.yaw) * 4.0
		# lead the target, but miss more the faster it moves
		var flight: float = from.distance_to(tpos) / 60.0
		var miss := 0.6 + d * 0.016 + absf(speed) * 0.35
		var aim: Vector3 = tpos + _fwd(yaw) * speed * flight + Vector3(rng.randf_range(-miss, miss), 1.5, rng.randf_range(-miss, miss))
		var vel := (aim - from) / flight + Vector3(0, 0.5 * 9.8 * 0.4 * flight, 0)
		spawn_shell(from, vel, 2, id)


# --------------------------------------------------------------- the giant
static func eye_of(e: Dictionary) -> Vector3:
	return e.pos + Vector3(0, Monsters.WALK_H + 0.15, 0) + Vector3(-sin(e.ax), 0, -cos(e.ax)) * 2.4


static func eye_dir(e: Dictionary) -> Vector3:
	return Basis.from_euler(Vector3(e.ay, e.ax, 0)) * Vector3.FORWARD


## Where the beam (or the searchlight) meets a wall or the ground.
static func beam_end(e: Dictionary, reach := 110.0) -> Vector3:
	var o := eye_of(e)
	var v := eye_dir(e)
	var s := 1.0
	while s < reach:
		var p := o + v * s
		if City.solid(p):
			return p
		s += 1.0
	return o + v * reach


func _walker(id: int, e: Dictionary, dt: float) -> void:
	if e.state == DEAD:
		return
	var tpos: Vector3 = game.tank_pos
	var to: Vector3 = tpos - e.pos
	to.y = 0
	var d := to.length()
	var clear = d < 150.0 and e.see
	e.cool -= dt
	var want_yaw: float = e.ax
	var want_pitch := -0.42
	var turn := 0.9
	match e.state:
		W_STAGGER:
			want_pitch = 0.35
			if e.t > 2.6:
				e.state = W_HUNT
				e.t = 0.0
		W_PATROL:
			# sweep the light over the street while strolling between crossings
			want_yaw = e.yaw + sin(e.t * 0.55) * 1.0
			want_pitch = -0.40 + 0.12 * sin(e.t * 0.9)
			if _flat(e.pos).distance_to(_flat(e.goal)) < 4.0 or e.path_t <= -20.0:
				e.path_t = 0.0
				var hop := _astar.get_point_connections(_astar.get_closest_point(_flat(e.pos)))
				var pick: Vector2 = _flat(e.pos)
				var bs := INF
				for h in hop:
					var q := _astar.get_point_position(h)
					var s := q.distance_to(_flat(tpos)) * 0.5 + rng.randf() * 45.0
					if s < bs:
						bs = s
						pick = q
				e.goal = City.at(pick.x, pick.y)
			_stride(e, e.goal, 3.0, dt)
			var lit = clear and eye_dir(e).dot((tpos + Vector3(0, 1.5, 0) - eye_of(e)).normalized()) > 0.965
			if lit:
				e.aware += dt * 1.1
			elif clear and d < 70.0:
				e.aware += dt * (0.05 + noise * 0.35 + absf(game.tank_speed) * 0.02)
			elif noise > 0.8 and d < 120.0:
				# heard, not seen: come and look
				e.goal = _nearest_node(tpos)
				e.aware = minf(e.aware + dt * 0.1, 0.6)
			else:
				e.aware = maxf(0.0, e.aware - dt * 0.08)
			if e.aware >= 1.0:
				e.state = W_HUNT
				e.t = 0.0
				e.cool = 2.5
				e.seen = tpos
				e.lost = 0.0
				game.event("toll", [e.pos])
				# its light gives the tank away to the packs
				for p in packs.values():
					if p.phase == "stalk" and p.ids.size() > 0 and enemies.has(p.ids[0]) and enemies[p.ids[0]].pos.distance_to(tpos) < 70.0:
						p.t = 99.0
		W_HUNT:
			if clear:
				e.seen = tpos
				e.lost = 0.0
			else:
				e.lost += dt
			var aim: Vector3 = e.seen + Vector3(0, 1.4, 0) - eye_of(e)
			want_yaw = atan2(-aim.x, -aim.z) + (sin(e.t * 2.0) * 0.4 if e.lost > 1.5 else 0.0)
			want_pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
			# hold a firing distance; crowd the tank only to look round corners
			if not clear:
				_stride(e, e.seen, 4.6, dt)
			elif d > 62.0:
				_stride(e, tpos, 4.2, dt)
			elif d < 20.0:
				_stride(e, e.pos - to.normalized() * 14.0, 4.6, dt)
			else:
				_stride(e, e.pos + Vector3(-to.z, 0, to.x).normalized() * 8.0 * signf(sin(e.t * 0.23 + id)), 1.6, dt)
			if e.lost > 14.0:
				e.state = W_PATROL
				e.aware = 0.3
				e.goal = _nearest_node(e.seen)
			elif clear and e.cool <= 0.0 and d < 96.0 and d > 9.0:
				e.state = W_CHARGE
				e.t = 0.0
				game.event("toll", [e.pos])
			elif d < 9.0 and e.cool <= 0.0:
				e.cool = 3.0
				game.hull_damage(9.0, true, e.pos)
				game.event("stomp", [tpos])
		W_CHARGE:
			# the eye drags behind a moving tank; the last instant is locked
			var aim: Vector3 = tpos + Vector3(0, 0.8, 0) - eye_of(e)
			if e.t < 2.1:
				want_yaw = atan2(-aim.x, -aim.z)
				want_pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
				turn = 1.0
			else:
				want_yaw = e.ax
				want_pitch = e.ay
			if not clear and e.t > 0.8:
				e.state = W_HUNT
				e.cool = 1.5
			elif e.t > 2.6:
				e.state = W_FIRE
				e.t = 0.0
				stats.beams += 1
				game.event("beam", [eye_of(e)])
		W_FIRE:
			var aim: Vector3 = tpos + Vector3(0, 0.8, 0) - eye_of(e)
			want_yaw = atan2(-aim.x, -aim.z)
			want_pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
			turn = 0.16
			var a := eye_of(e)
			var b := beam_end(e)
			if _seg_dist(tpos + Vector3(0, 1.4, 0), a, b) < 2.7:
				game.hull_damage(10.0 * dt, false, a)
				stats.beam_hits += dt
			game.war.beam(a, b)
			for cid in enemies.keys():
				var c: Dictionary = enemies[cid]
				if c.type == CREATURE and c.state != DEAD and _seg_dist(c.pos + Vector3(0, 0.8, 0), a, b) < 1.4:
					if c.kind == SAPPER:
						_detonate(cid, c)
					else:
						kill(cid, Vector3(0, 6, 0))
			if e.t > 1.6:
				e.state = W_HUNT
				e.t = 0.0
				e.cool = rng.randf_range(6.5, 10.0)
	e.path_t -= dt * int(e.state == W_PATROL)
	var dy := clampf(angle_difference(e.ax, want_yaw), -turn * dt, turn * dt)
	e.ax += dy
	e.ay = move_toward(e.ay, clampf(want_pitch, -1.2, 0.4), turn * 0.7 * dt)


func _nearest_node(p: Vector3) -> Vector3:
	var q := _astar.get_point_position(_astar.get_closest_point(_flat(p)))
	return City.at(q.x, q.y)


## The giant keeps to street centres so its legs clear the houses.
func _stride(e: Dictionary, goal: Vector3, speed: float, dt: float) -> void:
	var here := _flat(e.pos)
	var g := _flat(goal)
	if not City.sees(here, g, 3.0):
		var path := _astar.get_point_path(_astar.get_closest_point(here), _astar.get_closest_point(g))
		var i := 0
		while i + 1 < path.size() and City.sees(here, path[i + 1], 3.0):
			i += 1
		if path.size() > 0:
			g = path[i]
	var v := g - here
	if v.length() < 0.6:
		e.vel = Vector3.ZERO
		return
	v = v.normalized() * speed
	var vel := Vector2(e.vel.x, e.vel.z).lerp(v, 1.0 - exp(-1.2 * dt))
	e.vel = Vector3(vel.x, 0, vel.y)
	var p := here + vel * dt
	var i := clampi(roundi(p.x / City.CELL), City.IMIN, City.IMAX)
	var j := clampi(roundi(p.y / City.CELL), City.JMIN, City.JMAX)
	if City.built(i, j):
		p = _push_rect(p, 2.8, Rect2(i * City.CELL - City.BLOCK * 0.5, j * City.CELL - City.BLOCK * 0.5, City.BLOCK, City.BLOCK))
	e.pos = City.at(p.x, p.y)
	e.yaw = lerp_angle(e.yaw, atan2(-vel.x, -vel.y), 1.0 - exp(-0.6 * dt))


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


func _hurt(id: int, e: Dictionary, dmg: float) -> void:
	if e.state == DEAD:
		return
	if marked.has(id):
		dmg *= 1.35
	e.hp -= dmg
	if e.hp <= 0.0:
		kill(id, Vector3(0, 6, 0))
	elif e.type == WALKER:
		if dmg >= 2.0 and e.state != W_STAGGER:
			if e.state == W_CHARGE or e.state == W_FIRE:
				stats.interrupts += 1
			e.state = W_STAGGER
			e.t = 0.0
			e.cool = 4.0
		e.aware = 1.0
		e.seen = game.tank_pos
		e.lost = 0.0
		if e.state == W_PATROL:
			e.state = W_HUNT
			e.t = 0.0


func kill(id: int, impulse := Vector3.ZERO) -> void:
	var e: Dictionary = enemies.get(id, {})
	if e.is_empty() or e.state == DEAD:
		return
	e.state = DEAD
	e.t = 0.0
	e.vel = impulse
	e.slot = -1
	stats.killed += 1
	game.event("enemy_die", [e.pos, e.type])


# ========================================================== machine gun
## Call every frame while the trigger is held. Returns true when a round left.
func fire_mg(from: Vector3, dir: Vector3, dmg := 1.0) -> bool:
	if _mg_t > 0.0 or mg_jam or mg_ammo <= 0:
		return false
	_mg_t = 1.0 / MG_RATE
	mg_ammo -= 1
	mg_heat += 0.045
	noise = maxf(noise, 0.55)
	if mg_heat >= 1.0:
		mg_jam = true
		game.event("mg_jam", [])
	_mg_round(from, dir, 0.004 + mg_heat * 0.009, 0, dmg)
	return true


## The same, for the gun in the front plate.
func fire_bow(from: Vector3, dir: Vector3, dmg := 1.0) -> bool:
	if _bow_t > 0.0 or bow_jam or bow_ammo <= 0:
		return false
	_bow_t = 1.0 / BOW_RATE
	bow_ammo -= 1
	bow_heat += 0.05
	noise = maxf(noise, 0.55)
	if bow_heat >= 1.0:
		bow_jam = true
		game.event("bow_jam", [])
	_mg_round(from, dir, 0.005 + bow_heat * 0.009, 1, dmg)
	return true


## The captain's carbine, from the open hatch.
func fire_rifle(from: Vector3, dir: Vector3, dmg := 2.0) -> bool:
	if _rifle_t > 0.0 or clip_t > 0.0:
		return false
	if clip <= 0:
		clip_t = 1.9
		game.event("clip", [])
		return false
	_rifle_t = 0.27
	clip -= 1
	noise = maxf(noise, 0.4)
	_mg_round(from, dir, 0.003, 2, dmg)
	return true


func _mg_round(from: Vector3, dir: Vector3, sp: float, gun: int, dmg := 1.0) -> void:
	dir = (dir + Vector3(rng.randf_range(-sp, sp), rng.randf_range(-sp, sp), rng.randf_range(-sp, sp))).normalized()
	var reach := 280.0
	var s := 2.0
	while s < reach:
		var p := from + dir * s
		if City.solid(p):
			break
		s += 1.5
	reach = s
	var hit := 0
	var hs := 0
	for id in enemies:
		var e: Dictionary = enemies[id]
		if e.state == DEAD and e.type != CREATURE or e.state == DEAD:
			continue
		var c: Vector3 = e.pos + Vector3(0, 0.95, 0)
		var r := 0.85
		if e.type == TURRET:
			c.y = e.pos.y + 2.8
			r = 1.6
		elif e.type == WALKER:
			c = eye_of(e)
			r = 1.1
		var along := (c - from).dot(dir)
		r += maxf(along - 25.0, 0.0) * 0.006  # a kind hand at long range
		if along > 0.5 and along < reach and (from + dir * along).distance_to(c) < r:
			hit = id
			hs = e.type
			reach = along
	var end := from + dir * reach
	_suppress_pos = end
	_suppress_t = 0.7
	var what := 0
	if hit != 0:
		var e: Dictionary = enemies[hit]
		what = 1 if hs == CREATURE else 2
		if hs == CREATURE:
			e.hp -= dmg * (1.35 if marked.has(hit) else 1.0)
			e.stun = 0.35 if dmg >= 1.0 else 0.1
			game.event("hurt", [hit, dir, 1.0])
			if e.kind == SAPPER:
				_detonate(hit, e)
			elif e.hp <= 0.0:
				kill(hit, dir * 5.0 + Vector3(0, 2.5, 0))
		elif hs == WALKER:
			_hurt(hit, e, 0.05 * dmg)
	game.event("mg", [end, what, gun])


func load_belt() -> void:
	mg_ammo = MG_BELT
	game.event("mg_belt", [])


func load_bow() -> void:
	bow_ammo = BOW_BELT
	game.event("mg_belt", [1])


# ============================================================== shells
func spawn_shell(pos: Vector3, vel: Vector3, kind: int, owner: int) -> void:
	if kind < 2:
		noise = 1.0
	game.event("shell", [pos, vel, kind, owner])


func on_shell(pos: Vector3, vel: Vector3, kind: int, _owner: int) -> void:
	var node := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.18, 1.8) if kind < 2 else Vector3(0.3, 0.3, 1.2)
	node.mesh = bm
	node.material_override = Kit.color_mat(Color(1.0, 0.75, 0.35) if kind != 2 else Color(1.0, 0.25, 0.1), true)
	add_child(node)
	node.position = pos
	Kit.halo(node, Vector3.ZERO, 1.6, Color(1.0, 0.5, 0.2, 0.7))
	Fx.muzzle(self, pos, vel.normalized())
	shells.append({"pos": pos, "vel": vel, "kind": kind, "node": node, "age": 0.0})


func _update_shells(dt: float, authoritative: bool) -> void:
	var done := []
	for s in shells:
		# small steps so nothing is skipped over
		var steps := maxi(int(s.vel.length() * dt / 0.7), 2)
		var hit := false
		for i in steps:
			var h := dt / steps
			s.vel.y -= 9.8 * 0.4 * h
			s.pos += s.vel * h
			s.age += h
			if authoritative and _shell_hits(s):
				hit = true
				break
			if s.pos.y < City.ground(s.pos.x, s.pos.z) or s.age > 6.0:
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
		if p.distance_to(game.tank_pos + Vector3(0, 1.4, 0)) < 2.8:
			game.tank_hit(p)
			explode(p, 3)
			return true
		if game.war.struck(p):
			explode(p, 3)
			return true
	else:
		for id in enemies:
			var e: Dictionary = enemies[id]
			if e.state == DEAD:
				continue
			if e.type == WALKER:
				var dmg := _walker_hit(e, p, s.kind) * (0.3 if s.kind == 4 else 1.0)
				if dmg > 0.0:
					game.event("clang", [p])
					game.event("hurt", [id, s.vel.normalized(), dmg])
					_hurt(id, e, dmg)
					explode(p, s.kind)
					return true
				continue
			var r := 1.7 if e.type == CREATURE else 2.9
			var c: Vector3 = e.pos + Vector3(0, 1.0 if e.type == CREATURE else 2.5, 0)
			if p.distance_to(c) < r:
				if e.type == TURRET:
					if e.hp > (2.0 if s.kind == 0 else 1.0):
						game.event("ricochet", [p])
					game.event("hurt", [id, s.vel.normalized(), 1.0])
					_hurt(id, e, 2.0 if s.kind == 0 else 0.5 if s.kind == 4 else 1.0)
				elif e.kind == SAPPER:
					_detonate(id, e)
				else:
					kill(id, s.vel.normalized() * 10 + Vector3(0, 5, 0))
				explode(p, s.kind)
				return true
	var gy := City.ground(p.x, p.z)
	if p.y > gy and City.solid(p):
		explode(p, s.kind)
		return true
	if p.y < gy + 2.2:
		for r in _small:
			if r.size.x > 2.0 and r.has_point(_flat(p)):
				explode(p, s.kind)
				return true
	return false


## Damage of a shell at p: the eye is the weak spot, the bell shrugs most off.
func _walker_hit(e: Dictionary, p: Vector3, kind: int) -> float:
	if p.distance_to(e.pos + Vector3(0, 13, 0)) > 14.0:
		return 0.0
	if p.distance_to(eye_of(e)) < 1.6:
		return 4.0 if kind == 0 else 2.5
	if p.distance_to(e.pos + Vector3(0, Monsters.WALK_H + 2.2, 0)) < 3.2:
		return 1.5 if kind == 0 else 1.0
	for i in 3:
		var a: float = TAU * i / 3 + PI / 2 - e.yaw
		var out := Vector3(cos(a), 0, sin(a))
		var knee: Vector3 = e.pos + out * 8.2 + Vector3(0, 12.0, 0)
		if minf(_seg_dist(p, e.pos + out * 2.7 + Vector3(0, 13, 0), knee), _seg_dist(p, knee, e.pos + out * 6.6)) < 1.0:
			return 2.0
	return 0.0


func explode(p: Vector3, kind: int) -> void:
	# kind 0 AP, 1 HE, 2 enemy shell into ground, 3 enemy shell on hull,
	# 4 a shell from one of the other tanks
	if kind == 2:
		game.war.burst(p, 4.0)
	elif kind == 4:
		_blast(p, 2.6)
	if kind == 1:
		_blast(p, 8.5)
		if p.distance_to(game.tank_pos) < 7.0:
			game.hull_damage(8.0, true, p)
	game.event("boom", [p, kind])


# ============================================================ client side
## Draws and voices an event. Called on every phone, host included.
func on_event(what: String, a: Array) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	var say := func(n: String, p: Vector3, vol := 1.0, pitch := 1.0, far := 120.0) -> void:
		if sfx:
			sfx.play3d(n, p, self, vol, pitch, far)
	match what:
		"shell":
			on_shell(a[0], a[1], a[2], a[3])
			if a[2] >= 2:  # our own is played by the cabin
				say.call("cannon", a[0], 1.0, 1.1, 220.0)
		"boom":
			Fx.boom(self, a[0], [0.6, 1.0, 0.7, 0.6, 0.8][a[1]])
			if a[1] != 3:
				Fx.dirt(self, a[0], [0.4, 0.75, 0.6, 0.0, 0.5][a[1]])
			say.call("explosion", a[0], 1.0, 1.0, 220.0)
		"enemy_die":
			if a[1] == CREATURE:
				Fx.blood(self, a[0] + Vector3(0, 1, 0), Vector3.UP, 18)
				say.call("scream", a[0])
			elif a[1] == WALKER:
				Fx.boom(self, a[0] + Vector3(0, 13, 0), 1.6)
				say.call("toll", a[0], 1.0, 0.6, 300.0)
			else:
				Fx.boom(self, a[0] + Vector3(0, 2, 0), 1.2)
		"hurt":
			_flinch(a[0], a[1], a[2])
		"squish":
			Fx.blood(self, a[0] + Vector3(0, 0.5, 0), Vector3.UP, 26)
		"clang":
			Fx.sparks(self, a[0], 22)
			say.call("toll", a[0], 0.7, 1.7, 200.0)
		"toll":
			say.call("toll", a[0] + Vector3(0, 13, 0), 1.0, 1.0, 320.0)
		"beam":
			say.call("beam", a[0], 1.0, 1.0, 260.0)
		"howl", "chitter", "growl":
			say.call(what, a[0], 1.0, 1.0, 160.0)
		"stomp":
			Fx.puff(self, a[0], 2.4)
			say.call("stomp", a[0], 1.0, 1.0, 140.0)


## Knock a model about where it was struck, and tear bits off the giant.
func _flinch(id: int, dir: Vector3, dmg: float) -> void:
	var v: Node3D = visuals.get(id)
	var e: Dictionary = enemies.get(id, {})
	if v == null or e.is_empty():
		return
	var loc := dir.rotated(Vector3.UP, -e.yaw)
	v.set_meta("kick", Vector2(-loc.z, loc.x) * (0.55 if e.type == CREATURE else 0.10 + 0.05 * dmg))
	if e.type == CREATURE:
		Fx.blood(self, e.pos + Vector3(0, 1.1, 0), dir, 8)
		Fx.debris(self, e.pos + Vector3(0, 1.3, 0), dir, 2, 0.16)
	elif e.type == WALKER:
		var c: Vector3 = e.pos + Vector3(0, Monsters.WALK_H + 1.5, 0)
		Fx.debris(self, c, dir, 3 + int(dmg * 2.0), 0.7)
		Fx.puff(self, c, 2.0, Color(0.12, 0.11, 0.11, 0.8), 10)
	else:
		Fx.debris(self, e.pos + Vector3(0, 3, 0), dir, 6, 0.5)


func _kick_of(v: Node3D, dt: float) -> Vector2:
	var k: Vector2 = v.get_meta("kick", Vector2.ZERO)
	k *= exp(-5.0 * dt)
	v.set_meta("kick", k)
	return k


func clear_all() -> void:
	enemies.clear()
	packs.clear()
	for s in shells:
		if is_instance_valid(s.node):
			s.node.queue_free()
	shells.clear()
	_suppress_t = 0.0
	noise = 0.0


func snapshot() -> Array:
	var out := []
	for id in enemies:
		var e: Dictionary = enemies[id]
		out.append_array([id, e.type, e.kind, snappedf(e.pos.x, 0.01), snappedf(e.pos.y, 0.01), snappedf(e.pos.z, 0.01), snappedf(e.yaw, 0.01), e.state, snappedf(e.ax, 0.001), snappedf(e.ay, 0.001), snappedf(e.hp / e.max, 0.01)])
	return out


func apply_snapshot(a: Array) -> void:
	var seen := {}
	var i := 0
	while i + STRIDE <= a.size():
		var id: int = a[i]
		seen[id] = true
		var e: Dictionary = enemies.get(id, {})
		var p := Vector3(a[i + 3], a[i + 4], a[i + 5])
		if e.is_empty():
			e = {"id": id, "type": a[i + 1], "kind": a[i + 2], "pos": p, "yaw": a[i + 6], "ax": a[i + 8], "ay": a[i + 9], "t": 0.0, "slot": -1, "vel": Vector3.ZERO, "hp": 1}
			enemies[id] = e
		e.target = p
		e.target_yaw = a[i + 6]
		e.state = a[i + 7]
		e.target_ax = a[i + 8]
		e.target_ay = a[i + 9]
		e.hp = a[i + 10]
		e.max = 1.0
		i += STRIDE
	for id in enemies.keys():
		if not seen.has(id):
			enemies.erase(id)


func render(dt: float) -> void:
	_clock += dt
	if not multiplayer.is_server():
		_update_shells(dt, false)
		var f := 1.0 - exp(-10.0 * dt)
		for e in enemies.values():
			if e.has("target"):
				e.vel = (e.target - e.pos) * 10.0
				e.pos = e.pos.lerp(e.target, f)
				e.yaw = lerp_angle(e.yaw, e.target_yaw, f)
				e.ax = lerp_angle(e.ax, e.target_ax, f)
				e.ay = lerpf(e.ay, e.target_ay, f)
	for id in visuals.keys():
		if not enemies.has(id):
			visuals[id].queue_free()
			visuals.erase(id)
	for id in enemies:
		var e: Dictionary = enemies[id]
		var v: Node3D = visuals.get(id)
		if v == null:
			match e.type:
				CREATURE:
					v = Monsters.creature(id, rng, e.kind)
				TURRET:
					v = Monsters.gun_heap(id, rng)
				WALKER:
					v = Monsters.walker(id, rng)
			add_child(v)
			visuals[id] = v
			v.set_meta("gait", 0.0)
			v.set_meta("last", e.pos)
		v.position = e.pos
		v.rotation.y = e.yaw
		match e.type:
			CREATURE:
				_draw_creature(id, e, v, dt)
			TURRET:
				_draw_turret(e, v, dt)
			WALKER:
				_draw_walker(e, v, dt)


func _draw_creature(id: int, e: Dictionary, v: Node3D, dt: float) -> void:
	var anim: Node3D = v.get_meta("anim")
	var limbs: Array = v.get_meta("limbs")
	var lamp: OmniLight3D = v.get_meta("lamp")
	var halo: Node3D = v.get_meta("halo")
	var moved: float = (e.pos - v.get_meta("last")).length()
	v.set_meta("last", e.pos)
	var gait: float = v.get_meta("gait") + moved * 1.9
	v.set_meta("gait", gait)
	var t := _clock + id
	var k := 1.0 - exp(-9.0 * dt)
	# pose targets
	var pitch := 0.0
	var roll := 0.0
	var y := 0.0
	var light := 0.9
	var pose := [0.0, 0.0, 0.0, 0.0]  # front/back left, front/back right
	match e.state:
		DEAD:
			roll = 2.6
			y = 0.9
			light = 0.0
			pose = [-0.9, 1.0, -1.2, 0.8]
		CLING:
			pitch = -0.55 + sin(t * 9.0) * 0.16
			y = -0.35
			pose = [-1.1 + sin(t * 9.0) * 0.7, 0.4, -1.1 - sin(t * 9.0) * 0.7, 0.4]
		LEAP, THROWN:
			pitch = 0.5 if e.state == LEAP else sin(t * 7.0)
			pose = [1.5, -1.1, 1.5, -1.1]
		_:
			# diagonal gallop; crouched and slow when lurking
			var amp := 0.75 if e.state != LURK else 0.42
			var mv := clampf(moved / maxf(dt, 0.001) / 3.0, 0.0, 1.0)
			pose = [sin(gait) * amp * mv, sin(gait + PI) * amp * mv, sin(gait + PI) * amp * mv, sin(gait) * amp * mv]
			pitch = sin(gait * 2.0) * 0.07 * mv
			if e.state == LURK:
				y = -0.34 + 0.02 * sin(t * 2.0)
				light = 0.12
				pitch += 0.12
			else:
				y = absf(sin(gait)) * 0.14 * mv
			if e.state == FLEE:
				light = 0.4
	var kick := _kick_of(v, dt)
	if e.hp < 2.5 and e.max > 3.5 or e.max == 1.0 and e.hp < 0.4:
		# badly hurt: limps, lamp cutting out
		roll += 0.22 * maxf(sin(gait), 0.0)
		light *= 0.25 + 0.75 * float(fmod(t * 1.7, 0.5) < 0.3)
	pitch += kick.x
	roll += kick.y
	anim.rotation.x = lerpf(anim.rotation.x, pitch, k)
	anim.rotation.z = lerpf(anim.rotation.z, roll, k * (0.5 if e.state == DEAD else 1.0))
	anim.position.y = lerpf(anim.position.y, y, k)
	for i in 4:
		limbs[i].rotation.x = lerpf(limbs[i].rotation.x, pose[i], k)
	lamp.light_energy = lerpf(lamp.light_energy, light, k)
	# a lamp is what gives them away across a valley
	var far := clampf(v.position.distance_to(game.tank_pos) / 38.0, 1.0, 4.5)
	halo.scale = Vector3.ONE * maxf(lamp.light_energy / 0.9 * far, 0.01)
	lamp.visible = far < 3.0


func _draw_turret(e: Dictionary, v: Node3D, dt: float) -> void:
	var anim: Node3D = v.get_meta("anim")
	if e.state == DEAD:
		anim.rotation.z = lerpf(anim.rotation.z, 0.35, 1.0 - exp(-2.0 * dt))
		anim.position.y = lerpf(anim.position.y, -0.9, 1.0 - exp(-1.0 * dt))
		v.get_meta("eye").visible = false


func _draw_walker(e: Dictionary, v: Node3D, dt: float) -> void:
	var body: Node3D = v.get_meta("anim")
	var head: Node3D = v.get_meta("head")
	var eye: Node3D = v.get_meta("eye")
	var spot: SpotLight3D = v.get_meta("spot")
	var mat: StandardMaterial3D = v.get_meta("eye_mat")
	var shaft: ShaderMaterial = v.get_meta("shaft")
	var t := _clock
	var last: Vector3 = v.get_meta("last")
	v.set_meta("last", e.pos)
	var vel: Vector3 = (e.pos - last) / maxf(dt, 0.001)
	if e.state == DEAD:
		# legs fold, the bell comes down and rolls
		var f: float = v.get_meta("fall", 0.0) + dt / 2.4
		if v.get_meta("fall", 0.0) < 1.0 and f >= 1.0:
			on_event("stomp", [e.pos])
			Fx.puff(self, e.pos, 5.0)
		v.set_meta("fall", f)
		var g := minf(f, 1.0) * minf(f, 1.0)
		body.position.y = lerpf(Monsters.WALK_H, 1.5, g)
		body.rotation.x = 1.15 * g
		body.rotation.z = 0.3 * g
		spot.light_energy = 0.0
		eye.visible = false
		Monsters.pose_walker(v, Vector3.ZERO, dt, 1.0)
		if v.has_meta("ray"):
			v.get_meta("ray").visible = false
		return
	var col := Color(1.0, 0.78, 0.42)
	var power := 1.0
	if e.state == W_HUNT:
		col = Color(1.0, 0.42, 0.16)
	elif e.state == W_CHARGE:
		col = Color(1.0, 0.10, 0.04)
		power = 1.2 + 0.6 * sin(t * 26.0)
	elif e.state == W_FIRE:
		col = Color(1.0, 0.25, 0.10)
		power = 2.6
	elif e.state == W_STAGGER:
		power = 0.3 + 0.5 * float(fmod(t, 0.21) < 0.08)
	mat.albedo_color = mat.albedo_color.lerp(col, 1.0 - exp(-6.0 * dt))
	spot.light_color = mat.albedo_color
	spot.light_energy = lerpf(spot.light_energy, 22.0 * power, 1.0 - exp(-12.0 * dt))
	shaft.set_shader_parameter("tint", Vector3(col.r, col.g, col.b))
	shaft.set_shader_parameter("power", 0.16 * power)
	head.rotation.y = angle_difference(e.yaw, e.ax)
	eye.rotation.x = e.ay
	head.rotation.x = (0.28 * sin(t * 5.0) * exp(-fmod(t, 3.0)) if e.state == W_STAGGER else 0.0)
	body.position.y = Monsters.WALK_H + 0.22 * sin(t * 1.7)
	body.rotation.z = lerpf(body.rotation.z, 0.05 * sin(t * 0.9) + (0.22 * sin(t * 6.0) if e.state == W_STAGGER else 0.0), 1.0 - exp(-5.0 * dt))
	# damage stages: smoke, then fire, then a lurching gait
	var hurt: float = 1.0 - e.hp / e.max
	var kick := _kick_of(v, dt)
	body.rotation.x = lerpf(body.rotation.x, kick.x * 2.0, 1.0 - exp(-14.0 * dt))
	body.rotation.z += kick.y * 0.5 + 0.07 * hurt * sin(t * 2.3)
	body.position.y -= 1.6 * hurt * absf(sin(t * 0.85)) * clampf(vel.length() / 3.0, 0.0, 1.0)
	v.set_meta("smoke_t", v.get_meta("smoke_t", 0.0) - dt)
	if hurt > 0.2 and v.get_meta("smoke_t") <= 0.0:
		v.set_meta("smoke_t", lerpf(0.7, 0.16, hurt))
		var top: Vector3 = body.global_position + Vector3(0, 3.0, 0)
		Fx.puff(self, top, 1.2 + hurt * 1.4, Color(0.09, 0.08, 0.08, 0.75), 4)
		if hurt > 0.5:
			Fx.embers(self, body.global_position + Vector3(0, 1.2, 0), 5)
			spot.light_energy *= 0.35 + 0.65 * float(fmod(t, 0.33) < 0.2)
	var chains: Array = v.get_meta("chains")
	for i in chains.size():
		chains[i].rotation = Vector3(0.10 * sin(t * 1.3 + i * 1.7), 0, 0.10 * sin(t * 1.1 + i * 2.3) + clampf(vel.length(), 0, 5) * 0.02)
	for p in Monsters.pose_walker(v, vel, dt, 0.0):
		on_event("stomp", [p])
		if game.has_method("heard"):
			game.heard("stomp", p)
	# the ray itself
	if not v.has_meta("ray"):
		var ray := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.13
		cm.bottom_radius = 0.20
		cm.height = 1.0
		cm.radial_segments = 8
		ray.mesh = cm
		var core := StandardMaterial3D.new()
		core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core.albedo_color = Color(1.0, 0.62, 0.30)
		core.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		core.distance_fade_min_distance = 1.5
		core.distance_fade_max_distance = 9.0
		ray.material_override = core
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ray)
		var glow := MeshInstance3D.new()
		var gm := cm.duplicate()
		gm.top_radius = 0.38
		gm.bottom_radius = 0.62
		glow.mesh = gm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.18, 0.05, 0.38)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 1.5
		m.distance_fade_max_distance = 14.0
		glow.material_override = m
		ray.add_child(glow)
		v.set_meta("ray", ray)
		v.tree_exiting.connect(ray.queue_free)
	var r: MeshInstance3D = v.get_meta("ray")
	r.visible = e.state == W_FIRE
	if r.visible:
		var a := eye_of(e)
		var b := beam_end(e)
		var hull: Vector3 = game.tank_pos + Vector3(0, 1.4, 0)
		var near := Geometry3D.get_closest_point_to_segment(hull, a, b)
		if near.distance_to(hull) < 2.0:
			b = near - (b - a).normalized() * 1.7
		var xf := Kit.along(a, b)
		var w := 0.85 + 0.25 * sin(t * 60.0)
		r.global_transform = Transform3D(Basis(xf.basis.x * w, xf.basis.y * a.distance_to(b), xf.basis.z * w), xf.origin)
		if fmod(t, 0.10) < dt:
			Fx.sparks(self, b, 10)
			Fx.puff(self, b, 1.3, Color(0.16, 0.13, 0.12, 0.8), 5)
			Fx.flash(self, b + Vector3(0, 1.2, 0), Color(1.0, 0.35, 0.12), 6.0, 15.0, 0.16)
