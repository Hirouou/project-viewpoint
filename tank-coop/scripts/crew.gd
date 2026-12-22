class_name CrewAI
extends RefCounted
## Stand-ins for empty posts. They are decent, slower than a good player,
## and they work only through the same controls a player has.

var g: Node  # Game
var order := 0  # player's word to the driver: 0 go, 1 stop, 2 reverse
var _path := PackedVector2Array()
var _path_t := 0.0
var _back := 0.0
var _stuck := 0.0
var _load_t := 0.0
var _coal_t := 0.0
var _leak_t := 0.0
var _belt_t := 0.0
var _bow_belt_t := 0.0
var _aim_t := 0.0
var _wob := 0.0
var _scan := 0.0
var _miss := Vector3.ZERO


func _init(game: Node) -> void:
	g = game


func update(dt: float) -> void:
	_wob += dt
	if not g.manned("mot"):
		_drive(dt)
	if not g.manned("ati"):
		_gun(dt)
	if not g.manned("cap"):
		_mg(dt)
	if not g.manned("fog"):
		_stoke(dt)


func _drive(dt: float) -> void:
	var here := Vector2(g.tank_pos.x, g.tank_pos.z)
	var goal: Vector2 = g.mission.goal
	var clung := 0
	var charging := false
	var target_far := true
	for e in g.combat.enemies.values():
		if e.type == Combat.CREATURE and e.state == Combat.CLING:
			clung += 1
		elif e.type == Combat.WALKER and e.state in [Combat.W_CHARGE, Combat.W_FIRE]:
			charging = true
		elif e.type != Combat.CREATURE and e.state != Combat.DEAD and e.pos.distance_to(g.tank_pos) < 62.0 and City.sees(here, Vector2(e.pos.x, e.pos.z)):
			target_far = false
	_back -= dt
	# shake them off, dodge, or reverse out of a dead end
	if clung > 0 and fmod(_wob, 7.0) < 3.4:
		g.input_l = 1.0
		g.input_r = -1.0
		return
	if order > 0:
		g.input_l = -0.8 if order == 2 else move_toward(g.input_l, 0.0, dt * 3.0)
		g.input_r = -0.8 if order == 2 else move_toward(g.input_r, 0.0, dt * 3.0)
		return
	if _back > 0.0:
		g.input_l = -0.7
		g.input_r = -1.0
		return
	if charging:
		g.input_l = -1.0
		g.input_r = -1.0
		return
	var fighting: bool = g.mission.data.steps[mini(g.mission.i, g.mission.data.steps.size() - 1)][0] == "clear"
	if goal == Vector2.INF or (fighting and not target_far):
		g.input_l = move_toward(g.input_l, 0.0, dt * 2.0)
		g.input_r = move_toward(g.input_r, 0.0, dt * 2.0)
		return
	_path_t -= dt
	if _path_t <= 0.0:
		_path_t = 1.0
		_path = g.route(goal)
	var aim := goal
	for i in _path.size():
		if here.distance_to(_path[i]) > 5.0:
			aim = _path[i]
			if i == 0 and _path.size() > 1 and g.open_line(here, _path[1]):
				aim = _path[1]
			break
	var v := aim - here
	var diff := angle_difference(g.tank_yaw, atan2(-v.x, -v.y))
	var turn := clampf(diff * 2.2, -1.0, 1.0)
	var fwd := clampf(1.15 - absf(diff) * 1.5, 0.0, 0.86)
	g.input_l = move_toward(g.input_l, clampf(fwd - turn, -1, 1), dt * 3.0)
	g.input_r = move_toward(g.input_r, clampf(fwd + turn, -1, 1), dt * 3.0)
	if fwd > 0.4 and absf(g.tank_speed) < 0.4:
		_stuck += dt
		if _stuck > 2.5:
			_stuck = 0.0
			_back = 2.0
	else:
		_stuck = 0.0


func _gun(dt: float) -> void:
	g.bow_hold = false
	if g.combat.bow_ammo <= 0:
		_bow_belt_t += dt
		if _bow_belt_t > 6.0:
			_bow_belt_t = 0.0
			g.combat.load_bow()
	var o: Vector3 = g.ext.gun.global_position
	var best := {}
	var bs := INF
	for e in g.combat.enemies.values():
		if e.state == Combat.DEAD or e.type == Combat.CREATURE and e.state == Combat.CLING:
			continue
		var d: float = e.pos.distance_to(g.tank_pos)
		if d > 95.0 or not City.sees(Vector2(o.x, o.z), Vector2(e.pos.x, e.pos.z)):
			continue
		if e.type == Combat.CREATURE and (e.state == Combat.LURK and d > 28.0 or d < 9.0):
			continue
		var s: float = d - [0.0, 40.0, 60.0][e.type] - (30.0 if e.type == Combat.CREATURE and e.kind == Combat.SAPPER else 0.0)
		if s < bs:
			bs = s
			best = e
	if best.is_empty():
		_aim_t = 0.0
		g.in_trav = clampf(angle_difference(g.turret_yaw, 0.35 * sin(_wob * 0.2)), -0.3, 0.3)
		g.in_elev = clampf(-g.gun_pitch * 4.0, -1, 1)
		return
	var kind := 1 if best.type == Combat.CREATURE else 0
	g.want_shell = kind
	var tgt: Vector3 = best.pos + Vector3(0, 1.0, 0) + best.vel * 0.4
	if best.type == Combat.TURRET:
		tgt.y = 2.7
	elif best.type == Combat.WALKER:
		tgt = Combat.eye_of(best) + best.vel * 0.55
	if _aim_t == 0.0:
		var sp := 0.7 + tgt.distance_to(o) * 0.022
		if best.type == Combat.WALKER:
			sp *= 0.62
		_miss = Vector3(randf_range(-sp, sp), randf_range(-sp, sp) * 0.6, randf_range(-sp, sp))
	tgt += _miss
	var v := tgt - o
	var flat := Vector2(v.x, v.z).length()
	var yaw := angle_difference(g.turret_yaw, atan2(-v.x, -v.z) - g.tank_yaw)
	var drop := 0.5 * 3.92 * pow(flat / 95.0, 2)
	var pitch = atan2(v.y + drop, flat) - g.gun_pitch
	g.in_trav = clampf(yaw * 5.0, -0.8, 0.8)
	g.in_elev = clampf(pitch * 7.0, -0.8, 0.8)
	# close in, the bow gun works while the cannon is being fed
	if best.type == Combat.CREATURE and absf(yaw) < 0.07 and bs < 46.0 and g.bow_ok:
		g.bow_hold = g.combat.bow_heat < 0.75 and fmod(_wob, 1.7) < 0.9
	if absf(yaw) < 0.02 and absf(pitch) < 0.02 and g.breech > 0:
		_aim_t += dt
		if _aim_t > 0.7:
			_aim_t = 0.0
			g.fire()
	elif g.breech == 0:
		_aim_t = 0.0


func _mg(dt: float) -> void:
	g.mg_hold = false
	var from: Vector3 = g.ext.mg_muzzle.global_position
	var near := {}
	var ns := 44.0
	for e in g.combat.enemies.values():
		if e.type != Combat.CREATURE or e.state in [Combat.DEAD, Combat.CLING, Combat.THROWN]:
			continue
		var d: float = e.pos.distance_to(g.tank_pos)
		if e.state == Combat.LURK and d > 24.0:
			continue
		if e.kind == Combat.SAPPER:
			d -= 15.0
		if d < ns and City.sees(Vector2(from.x, from.z), Vector2(e.pos.x, e.pos.z)):
			ns = d
			near = e
	if g.combat.mg_ammo <= 0:
		_belt_t += dt
		if _belt_t > 5.0:
			_belt_t = 0.0
			g.combat.load_belt()
		return
	if near.is_empty():
		_scan += dt * 0.5
		g.peri_yaw = lerp_angle(g.peri_yaw, g.tank_yaw + sin(_scan) * 1.8, 1.0 - exp(-1.2 * dt))
		g.peri_pitch = lerpf(g.peri_pitch, 0.0, 1.0 - exp(-2.0 * dt))
		return
	var v: Vector3 = near.pos + near.vel * 0.08 + Vector3(0, 0.9, 0) - from
	var want := atan2(-v.x, -v.z) + sin(_wob * 1.9) * 0.10
	g.peri_yaw += clampf(angle_difference(g.peri_yaw, want), -2.0 * dt, 2.0 * dt)
	g.peri_pitch = lerpf(g.peri_pitch, atan2(v.y, Vector2(v.x, v.z).length()) + sin(_wob * 2.7) * 0.02, 1.0 - exp(-8.0 * dt))
	g.mg_hold = absf(angle_difference(g.peri_yaw, want)) < 0.08 and (g.combat.mg_heat < 0.75 or ns < 10.0) and fmod(_wob, 2.0) < 1.0


func _stoke(dt: float) -> void:
	# a leak first, then the gun, then the fire
	for k in g.leaks.size():
		if g.leaks[k]:
			_leak_t += dt
			if _leak_t > 6.0:
				_leak_t = 0.0
				g.fix_leak(k)
			return
	if g.breech == 0:
		_load_t += dt
		if _load_t > 4.6:
			_load_t = 0.0
			g.load_shell(1 if g.want_shell == 0 else 2)
		return
	if g.fire_heat < 0.72:
		_coal_t += dt
		if _coal_t > 2.6:
			_coal_t = 0.0
			g.add_coal()
