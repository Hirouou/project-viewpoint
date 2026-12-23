class_name CrewAI
extends RefCounted
## Stand-ins for empty posts. They are decent, slower than a good player,
## and they work only through the same controls a player has.

var g: Node  # Game
var order := 0  # player's word to the driver: 0 go, 1 stop, 2 reverse, 3 left, 4 right
var _path := PackedVector2Array()
var _path_t := 0.0
var _path_goal := Vector2.INF
var _back := 0.0
var _stuck := 0.0
var _out_t := 0.0
var _mark_t := 8.0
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
	if not g.manned("ati") or g.demo:
		_gun(dt)
	if not g.manned("cap"):
		_captain(dt)
	if not g.manned("fog") or g.demo:
		_bow(dt)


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
		elif e.type != Combat.CREATURE and e.state != Combat.DEAD and e.pos.distance_to(g.tank_pos) < 125.0 and e.see and absf(g.hull_xf().basis.y.angle_to(Vector3.UP)) < 0.2 and _park_t < 25.0:
			target_far = false
	_back -= dt
	# shake them off, dodge, or reverse out of a dead end
	if clung > 0 and fmod(_wob, 7.0) < 3.4:
		g.input_l = 1.0
		g.input_r = -1.0
		return
	if order > 2:
		g.input_l = -0.55 if order == 3 else 0.55
		g.input_r = -g.input_l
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
	# the bow gun cannot swing: put the nose on whatever is coming
	if g.manned("fog"):
		var foe := _near_creature(36.0)
		if not foe.is_empty():
			var to: Vector3 = foe.pos - g.tank_pos
			var off := angle_difference(g.tank_yaw, atan2(-to.x, -to.z))
			var tw := clampf(off * 1.8, -0.9, 0.9)
			g.input_l = move_toward(g.input_l, -tw, dt * 4.0)
			g.input_r = move_toward(g.input_r, tw, dt * 4.0)
			return
	# a good firing position is worth keeping while there is something to shoot
	if g.armed() and _halt_t < 26.0:
		for e in g.combat.enemies.values():
			if e.type == Combat.CREATURE and e.state != Combat.DEAD and e.see and e.pos.distance_to(g.tank_pos) < 170.0:
				_halt_t += dt
				g.input_l = move_toward(g.input_l, 0.0, dt * 2.0)
				g.input_r = move_toward(g.input_r, 0.0, dt * 2.0)
				return
	_halt_t = maxf(0.0, _halt_t - dt * 0.7)
	var fighting: bool = g.mission.data.steps[mini(g.mission.i, g.mission.data.steps.size() - 1)][0] == "clear"
	_park_t = _park_t + dt if fighting and not target_far else (_park_t + dt if _park_t > 25.0 and _park_t < 33.0 else 0.0)
	if goal == Vector2.INF or (fighting and not target_far):
		g.input_l = move_toward(g.input_l, 0.0, dt * 2.0)
		g.input_r = move_toward(g.input_r, 0.0, dt * 2.0)
		return
	_path_t -= dt
	if _path_t <= 0.0 or goal != _path_goal:
		_path_t = 0.7
		# stay on the chosen way; think again only when it is blocked
		while _path.size() > 1 and (here.distance_to(_path[0]) < 6.0 or here.distance_to(_path[1]) < 160.0 and g.open_line(here, _path[1])):
			_path.remove_at(0)
		if goal != _path_goal or _path.is_empty() or here.distance_to(_path[0]) > 5.0 and not g.open_line(here, _path[0]):
			_path = g.route(goal)
			_path_goal = goal
	var aim := goal
	for i in _path.size():
		if here.distance_to(_path[i]) > 5.0:
			aim = _path[i]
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


var _halt_t := 0.0
var _park_t := 0.0  # how long at this firing position; move on if it leads nowhere


## Direction to a point as the tilted hull feels it.
func _local(v: Vector3) -> Vector3:
	return v * g.ext.global_basis.orthonormalized()


## Stand-ins see late and speak first; with a player on a gun they keep to
## what is about to reach the armour.
func _fair(e: Dictionary, near: float) -> bool:
	if not e.see:
		return false
	var d: float = e.pos.distance_to(g.tank_pos)
	if g.demo and near == 45.0:
		return e.vis > 9.0 or d < 70.0
	if e.type == Combat.CREATURE:
		if g.combat.packs.get(e.pack, {}).get("phase", "") == "camp" and e.vis < 12.0:
			return false
		if g.armed():
			return d < near and e.vis > 2.0
		return e.vis > 1.5
	return e.vis > (6.0 if g.armed() else 2.5)


func _gun(dt: float) -> void:
	g.mg_hold = false
	if g.combat.mg_ammo <= 0:
		_belt_t += dt
		if _belt_t > 5.0:
			_belt_t = 0.0
			g.combat.load_belt()
	var o: Vector3 = g.ext.gun.global_position
	var best := {}
	var bs := INF
	for e in g.combat.enemies.values():
		if e.state == Combat.DEAD or e.type == Combat.CREATURE and e.state == Combat.CLING:
			continue
		var d: float = e.pos.distance_to(g.tank_pos)
		if d > 165.0 or not _fair(e, 45.0):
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
	var tgt: Vector3 = best.pos + Vector3(0, 1.0, 0) + best.vel * (0.15 + best.pos.distance_to(o) / 95.0)
	if best.type == Combat.TURRET:
		tgt.y = best.pos.y + 2.7
	elif best.type == Combat.WALKER:
		tgt = Combat.eye_of(best) + best.vel * 0.55
	if _aim_t == 0.0:
		var sp := 0.7 + tgt.distance_to(o) * 0.02
		if best.type == Combat.WALKER:
			sp *= 0.62
		_miss = Vector3(randf_range(-sp, sp), randf_range(-sp, sp) * 0.6, randf_range(-sp, sp))
	tgt += _miss
	var v := tgt - o
	var flat := Vector2(v.x, v.z).length()
	v = _local(v)
	flat = Vector2(v.x, v.z).length()
	var yaw := angle_difference(g.turret_yaw, atan2(-v.x, -v.z))
	var drop := 0.5 * 3.92 * pow(flat / 95.0, 2)
	var pitch = atan2(v.y + drop, flat) - g.gun_pitch
	g.in_trav = clampf(yaw * 5.0, -0.8, 0.8)
	g.in_elev = clampf(pitch * 7.0, -0.8, 0.8)
	# swarms get the machine gun, metal gets the cannon
	g.ati_gun = 1 if best.type == Combat.CREATURE and best.pos.distance_to(g.tank_pos) < (62.0 if g.breech > 0 else 95.0) and g.combat.mg_ammo > 0 and not g.combat.mg_jam else 0
	if g.ati_gun == 1:
		_aim_t = 0.0
		g.in_elev = clampf((atan2(v.y - _miss.y - 0.2, flat) - g.gun_pitch) * 7.0, -0.8, 0.8)
		g.mg_hold = absf(yaw) < 0.09 and (g.combat.mg_heat < 0.75 or flat < 10.0) and fmod(_wob, 2.0) < (0.8 if g.armed() else 1.4)
		return
	if absf(yaw) < 0.02 and absf(pitch) < 0.02 and g.breech > 0:
		_aim_t += dt
		if _aim_t > 0.7:
			_aim_t = 0.0
			g.fire()
	elif g.breech == 0:
		_aim_t = 0.0


func _near_creature(reach: float) -> Dictionary:
	var best := {}
	for e in g.combat.enemies.values():
		if e.type != Combat.CREATURE or e.state in [Combat.DEAD, Combat.CLING, Combat.THROWN, Combat.LURK]:
			continue
		var d: float = e.pos.distance_to(g.tank_pos)
		if d < reach and e.see:
			reach = d
			best = e
	return best


## Looks round, names targets, and climbs out with the carbine when
## something is on the armour where no other gun can reach.
func _captain(dt: float) -> void:
	g.cap_fire = false
	var heavy := 0
	var foes := 0
	var danger := false
	for id in g.combat.enemies:
		var e: Dictionary = g.combat.enemies[id]
		if e.state == Combat.DEAD:
			continue
		if e.type == Combat.CREATURE:
			foes += int(e.pos.distance_to(g.tank_pos) < 40.0)
			continue
		if e.pos.distance_to(g.tank_pos) < 170.0:
			danger = true
			if not g.combat.marked.has(id) and e.see:
				heavy = id
	_mark_t -= dt
	if heavy != 0 and _mark_t <= 0.0:
		_mark_t = 14.0
		g.mark_enemy(heavy)
	if g.rally_cd <= 0.0 and (g.hull < 55.0 and danger or foes >= 4):
		g.rally()
	var tgt := {}
	for e in g.combat.enemies.values():
		if e.type == Combat.CREATURE and e.state == Combat.CLING:
			tgt = e
			break
	if tgt.is_empty():
		tgt = _near_creature(13.0 if g.armed() else (32.0 if g.cap_mode == 1 else 27.0))
	if tgt.is_empty() or g.cap_wound > 0.0 or g.hull < 25.0 or g.cap_peril > 0.7:
		_out_t -= dt
		if g.cap_mode > 0 and (_out_t <= 0.0 or g.cap_peril > 0.7):
			g.go_out(0)
		_scan += dt * 0.5
		g.peri_yaw = lerp_angle(g.peri_yaw, g.tank_yaw + sin(_scan) * 1.8, 1.0 - exp(-1.2 * dt))
		g.peri_pitch = lerpf(g.peri_pitch, 0.0, 1.0 - exp(-2.0 * dt))
		return
	_out_t = 2.5
	if g.cap_mode != 1:
		_climb += dt
		if _climb > 0.9:
			_climb = 0.0
			g.go_out(1)
		return
	var from: Vector3 = g.ext.cam_hatch.global_position
	var v: Vector3 = tgt.pos + Vector3(0, 0.95, 0) - from
	v = _local(v)
	var want: float = g.tank_yaw + atan2(-v.x, -v.z)
	g.peri_yaw += clampf(angle_difference(g.peri_yaw, want), -3.6 * dt, 3.6 * dt)
	g.peri_pitch = lerpf(g.peri_pitch, atan2(v.y, Vector2(v.x, v.z).length()), 1.0 - exp(-7.0 * dt))
	g.cap_fire = absf(angle_difference(g.peri_yaw, want)) < 0.1 and fmod(_wob, 1.9) < 1.5

var _climb := 0.0


## An empty cannon comes before her own gun. True while she is away from it.
func _load(dt: float) -> bool:
	var empty: bool = g.breech == 0 and (g.ap + g.he > 0 or g.arm_shell > 0 or g.chamber > 0)
	if not empty and not g.fog_up:
		return false
	if g.load_busy > 0.0:
		_hand_t = 0.0
		return true
	_hand_t += dt * (1.6 if g.rally_t > 0.0 else 1.0)
	if not empty:
		# stay by the breech a moment: the next one may be wanted at once
		if _hand_t > 2.6:
			g.loader("down")
		return true
	if _hand_t < (0.25 if not g.fog_up else 0.42):
		return true
	_hand_t = 0.0
	if not g.fog_up:
		g.loader("up")
	elif g.chamber > 0:
		g.loader("close")
	elif g.arm_shell > 0:
		g.loader("ram")
	else:
		var kind: int = g.want_shell + 1
		if (g.ap if kind == 1 else g.he) <= 0:
			kind = 3 - kind
		g.loader("pick", kind)
	return true

var _hand_t := 0.0


## Bow gun: valves first, then the fire, then whatever crosses the nose.
func _bow(dt: float) -> void:
	g.bow_hold = false
	if g.fire_heat < 0.72:
		_coal_t += dt
		if _coal_t > 2.6:
			_coal_t = 0.0
			g.add_coal()
	if _load(dt):
		return
	for k in g.leaks.size():
		if g.leaks[k]:
			_leak_t += dt
			if _leak_t > 6.0:
				_leak_t = 0.0
				g.fix_leak(k)
			return
	if g.combat.bow_ammo <= 0:
		_bow_belt_t += dt
		if _bow_belt_t > 6.0:
			_bow_belt_t = 0.0
			g.combat.load_bow()
	var from: Vector3 = g.ext.bow_muzzle.global_position
	for e in g.combat.enemies.values():
		if e.type != Combat.CREATURE or e.state in [Combat.DEAD, Combat.CLING, Combat.THROWN]:
			continue
		var v := _local(e.pos + Vector3(0, 0.95, 0) - from)
		var flat := Vector2(v.x, v.z).length()
		if flat > (22.0 if g.armed() else 60.0) or not _fair(e, 24.0) or absf(atan2(-v.x, -v.z)) > 0.06 + 0.8 / maxf(flat, 1.0):
			continue
		g.bow_pitch = clampf(atan2(v.y, flat), -0.16, 0.26)
		g.bow_hold = g.combat.bow_heat < 0.75 and fmod(_wob, 1.7) < (0.6 if g.armed() else 1.0)
		return
