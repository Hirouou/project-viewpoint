class_name Mission
extends RefCounted
## Runs one campaign script, step by step, on the host.

var g: Node  # Game
var data: Dictionary
var i := 0
var t := 0.0
var saved := 0
var spoken := {}  # story steps already heard; not repeated after a retry
var mine := []  # enemies the script put on the map
var ambient := 0.0
var _amb_t := 12.0
var reserve := 0  # more of them, over the next rise
var _reserve_t := 0.0
var _wave_t := 0.0
var _idle_t := 40.0
var _chat := 0
var finished := false
var goal := Vector2.INF
var hold_left := 0.0
var text := ""
var listening := 0.0


func _init(game: Node, d: Dictionary) -> void:
	g = game
	data = d


func restart() -> void:
	i = saved
	t = 0.0
	mine.clear()
	reserve = 0
	goal = Vector2.INF
	hold_left = 0.0
	ambient = 0.0
	# replay state changes that lead up to the checkpoint
	for k in saved:
		var s: Array = data.steps[k]
		if s[0] == "obj":
			text = s[1]
		elif s[0] == "amb":
			ambient = s[1]


func _node(s: Array) -> Vector2:
	return City.node_pos(int(s[1]), int(s[2]))


func _alive() -> int:
	var n := 0
	for id in mine:
		if g.combat.enemies.has(id) and g.combat.enemies[id].state != Combat.DEAD:
			n += 1
	return n


func _threats(r: float) -> int:
	var n := 0
	for e in g.combat.enemies.values():
		if e.state != Combat.DEAD and e.pos.distance_to(g.tank_pos) < r:
			n += 1
	return n


func _pack(n: int, dmin: float, dmax: float, rush: bool) -> void:
	var c: Combat = g.combat
	var p := c._spawn_point(dmin, dmax)
	if not rush and c._is_open(g.tank_pos):
		p = c._spawn_point(105.0, 185.0)
	if p == Vector3.INF:
		p = c._spawn_point(dmin, dmax + 60.0)
	if p == Vector3.INF:
		var q: Vector2 = c._flat(g.tank_pos) + Vector2(0, -60)
		var m := c._nearest_node(Vector3(q.x, 0, q.y))
		p = m
	n += int(g.crew_count() > 2)
	var pid := c.spawn_pack(p, n)
	if rush:
		c.packs[pid].phase = "assault"
	mine.append_array(c.packs[pid].ids)


func update(dt: float) -> void:
	_ambient(dt)
	if finished:
		return
	if i >= data.steps.size():
		if g.voice.quiet():
			finished = true
			g.mission_complete()
		return
	t += dt
	var s: Array = data.steps[i]
	if _run(s, dt):
		i += 1
		t = 0.0


func _run(s: Array, dt: float) -> bool:
	var c: Combat = g.combat
	match s[0]:
		"obj":
			text = s[1]
			g.event("objective", [text])
		"say", "talk":
			if t <= dt * 1.5 and not spoken.has(i):
				spoken[i] = true
				for l in s.slice(1):
					g.event("line", l)
			if s[0] == "talk":
				return t > 0.5 and g.voice.story_done()
		"go":
			goal = _node(s)
			if Vector2(g.tank_pos.x, g.tank_pos.z).distance_to(goal) < 11.0:
				goal = Vector2.INF
				return true
			return false
		"pack":
			_pack(int(s[1]), 50.0, 95.0, false)
			if c._is_open(g.tank_pos):
				reserve += maxi(3, int(s[1]) - 1)
		"near":
			_pack(int(s[1]), 28.0, 60.0, true)
		"camp":
			var p := _node(s)
			mine.append_array(c.packs[c.spawn_pack(City.at(p.x, p.y), int(s[3]), "camp")].ids)
			reserve += 3
		"gun":
			var p := _node(s)
			mine.append(c._add(Combat.TURRET, City.at(p.x + 4.0, p.y - 4.0), PI))
		"giant":
			var p := _node(s)
			mine.append(c.spawn_walker(City.at(p.x, p.y)))
		"toll":
			for id in mine:
				if c.enemies.has(id) and c.enemies[id].type == Combat.WALKER:
					g.event("toll", [c.enemies[id].pos])
					return true
			g.event("toll", [g.tank_pos + Vector3(40, 0, -110)])
		"clear":
			return _clear(dt)
		"hold":
			return _hold(s, dt)
		"wait":
			return t > float(s[1])
		"listen":
			# the crew must sit still and stop shooting
			if absf(g.tank_speed) < 0.35 and c.noise < 0.3:
				listening += dt
			else:
				listening = maxf(0.0, listening - dt * 2.0)
			hold_left = float(s[1]) - listening
			if listening >= float(s[1]):
				listening = 0.0
				hold_left = 0.0
				return true
			return false
		"supply":
			g.resupply()
		"amb":
			ambient = float(s[1])
		"save":
			mine = mine.filter(func(id): return c.enemies.has(id))
			saved = i + 1
			g.checkpoint()
	return true


func _clear(dt: float) -> bool:
	var c: Combat = g.combat
	var left := _alive()
	# just when it looks quiet, the next lot comes over the hill
	if reserve > 0 and left <= 1:
		_reserve_t += dt
		if _reserve_t > 5.0:
			_reserve_t = 0.0
			var n := mini(reserve, 6)
			reserve -= n
			_pack(n, 60.0, 110.0, false)
		return false
	if left == 0:
		mine.clear()
		goal = Vector2.INF
		if t > 6.0:
			g.bark("clear")
		return t > 1.5
	# lead the crew to guns and giants, which do not come looking for them
	goal = Vector2.INF
	var bd := INF
	for id in mine:
		var e: Dictionary = c.enemies.get(id, {})
		if e.is_empty() or e.state == Combat.DEAD:
			continue
		var d: float = e.pos.distance_to(g.tank_pos)
		var camp: bool = e.type == Combat.CREATURE and c.packs.has(e.pack) and c.packs[e.pack].phase == "camp"
		if (e.type != Combat.CREATURE or camp) and d < bd:
			bd = d
			goal = Vector2(e.pos.x, e.pos.z)
		# stragglers that lost their nerve slip away
		if e.type == Combat.CREATURE and not camp and t > 50.0 and d > 45.0 and left <= 2:
			c.enemies.erase(id)
		elif e.type == Combat.CREATURE and t > 25.0 and c.packs.has(e.pack) and c.packs[e.pack].phase == "stalk":
			c.packs[e.pack].t = maxf(c.packs[e.pack].t, 19.0)
	return false


func _hold(s: Array, dt: float) -> bool:
	var secs := float(s[1])
	var power := float(s[2])
	if t <= dt * 1.5:
		text = s[3]
		g.event("objective", [text])
		_wave_t = 6.0
	hold_left = maxf(secs - t, 0.0)
	_wave_t -= dt
	if _wave_t <= 0.0 and hold_left > 14.0:
		_wave_t = lerpf(34.0, 17.0, power)
		if _threats(120.0) < 3 + int(power * 7.0):
			_pack(3 + int(power * 2.6), 45.0, 95.0, false)
	if hold_left <= 0.0:
		for id in mine:
			var e: Dictionary = g.combat.enemies.get(id, {})
			if not e.is_empty() and e.type == Combat.CREATURE and e.pos.distance_to(g.tank_pos) > 40.0:
				g.combat.enemies.erase(id)
		if _threats(40.0) == 0 or t > secs + 25.0:
			mine.clear()
			return true
	return false


## Loose packs on the road, and small talk when nothing is happening.
func _ambient(dt: float) -> void:
	if ambient > 0.0 and not finished:
		_amb_t -= dt * (0.4 + ambient)
		if _amb_t <= 0.0:
			_amb_t = 38.0
			if _threats(130.0) < 3:
				var p: Vector3 = g.combat._spawn_point(90.0 if g.combat._is_open(g.tank_pos) else 55.0, 170.0)
				if p != Vector3.INF:
					g.combat.spawn_pack(p, 3 + int(ambient * 3.0))
	if _threats(120.0) > 0 or not g.voice.quiet() or hold_left > 0.0:
		_idle_t = maxf(_idle_t, 14.0)
		return
	_idle_t -= dt
	if _idle_t <= 0.0:
		_idle_t = 48.0
		var chats: Array = g.story.chats
		var k: int = g.save_data.get("chat", 0)
		if k < chats.size() and randf() < 0.75:
			g.save_data.chat = k + 1
			for l in chats[k]:
				g.event("line", l)
		else:
			g.bark("idle")
