class_name Game
extends Node3D
## One mission: the simulation (host), the network glue, the cameras and
## everything the crew feels inside the hull.

signal over(won: bool)

const SHELL_V := 95.0
const POSTS := ["mot", "ati", "cap", "fog"]
const SEAT := {"mot": "driver", "ati": "gunner", "cap": "commander", "fog": "bow"}
const EYE_CTL := {"mot": "visor", "ati": "scope", "cap": "periscope", "fog": "bow_mg"}
const LOAD_AT := Vector3(0.95, 0.0, 1.30)  # behind the breech, rack at the right hand
const LOAD_EYE := Vector3(0.82, 1.62, 1.50)
const RALLY := 15.0
const RALLY_WAIT := 50.0
const STAND := {"mot": TankInt.SEATS.driver.pos, "ati": TankInt.SEATS.gunner.pos, "cap": TankInt.SEATS.commander.pos, "fog": TankInt.SEATS.bow.pos}
## Where the close-up camera sits for each post.
static var FACE := {"mot": Vector3(-0.86, 1.36, -2.78), "ati": Vector3(1.74, 2.06, -0.74), "cap": Vector3(-0.74, 2.70, 1.16), "fog": Vector3(0.90, 1.50, -2.20)}

var story: Dictionary
var data: Dictionary
var save_data: Dictionary
var view: Array
var city: City
var combat: Combat
var war: War
var ext: TankExt
var inner: TankInt
var cam: Camera3D
var optic: Optic
var voice: Voice
var mission: Mission
var crew: CrewAI
var avatars := {}
var hud: Control

# simulation, owned by the host
var tank_pos := City.START
var tank_yaw := 0.0
var tank_speed := 0.0
var yaw_rate := 0.0
var turret_yaw := 0.0
var gun_pitch := 0.0
var peri_yaw := 0.0  # world heading
var peri_pitch := 0.0
var pressure := 0.75
var fire_heat := 0.8
var hull := 100.0
var breech := 0  # 0 empty, 1 armour piercing, 2 high explosive
var want_shell := 0
var ap := 24
var he := 24
var leaks := [false, false, false, false, false]
var input_l := 0.0
var input_r := 0.0
var in_trav := 0.0
var in_elev := 0.0
var mg_hold := false  # the gun on top of the cannon
var bow_hold := false
var bow_pitch := 0.0  # the bow gun only tips; the driver turns it
var ati_gun := 0  # the gunner's eye: 0 cannon, 1 machine gun
# Ana leaves her gun and loads the cannon by hand: rack, breech, block
var fog_up := false
var arm_shell := 0  # what she is carrying
var chamber := 0  # rammed home, breech still open
var load_busy := 0.0
var line := -1.0  # how the held position stands, while there is one
var line_fell := false
var cap_mode := 0  # 0 periscope, 1 out with the carbine, 2 out with binoculars
var cap_fire := false
var cap_wound := 0.0  # seconds before the captain can go out again
var cap_peril := 0.0
var rally_t := 0.0
var rally_cd := 0.0
var goal := Vector2.INF
var hold_left := 0.0
var marks := []
var order := 0  # what the driver NPC was told: 0 go, 1 stop, 2 back
var posts := {"mot": 0, "ati": 0, "cap": 0, "fog": 0}

# this phone
var my_post := "ati"
var eye_in := true  # wants to be at the sight
var lean := 0.0  # 0 sitting back .. 1 eye on glass
var look_yaw := 0.0
var look_pitch := 0.0
var state := "load"  # load, cut, play, down, done
var objective := ""
var notice := ""
var notice_t := 0.0
var title_t := 0.0
var hitmark := 0.0
var hitkill := false
var hurt_dir := []  # [angle, time left]
var shake := 0.0
var flick := 0.0
var fps_low := 0
var _t := 0.0
var _net_t := 0.0
var _calm := 20.0
var _shell_fate := 0  # frames since our shell burst without hitting
var _barks := {}
var _bark_gap := 0.0
var _down_t := 0.0
var _cp := {}
var _grid := AStar2D.new()
var _wheel := Vector2.ZERO
var _spark_t := 0.0
var _burn_t := 0.0
var _press_warned := 0.0
var _charging := false
var _staggered := false
var _wounds := []
# cutscene
var shots := []
var shot := -1
var shot_t := 0.0
var shot_len := 0.0
var _cut_line := 0
var _cut_next := 0.0
var _after := "play"


func setup(story_: Dictionary, idx: int, save_: Dictionary, view_: Array, optic_: Optic) -> void:
	story = story_
	data = story.missions[idx]
	save_data = save_
	view = view_
	optic = optic_
	Look.make_sun(self)
	Look.set_mood(self, data.look)
	city = City.new(int(data.seed), idx)
	city.build(self)
	inner = TankInt.new()
	add_child(inner)
	inner.position = Vector3(0, -200, 0)
	inner.finalize()
	inner.map_draw.game = self
	Look.make_dust(inner)
	ext = TankExt.new()
	add_child(ext)
	Look.make_snow(ext)
	var ear := AudioListener3D.new()
	ext.add_child(ear)
	ear.position = Vector3(0, 2, 0)
	ear.make_current()
	cam = Camera3D.new()
	add_child(cam)
	Look.add_ssao(cam)
	combat = Combat.new()
	combat.name = "Combat"
	add_child(combat)
	combat.ambient_guns = false
	combat.spawn_enabled = false
	combat.setup(self, city)
	war = War.new()
	war.name = "War"
	add_child(war)
	war.setup(self)
	var spot := City.START
	for s in data.steps:
		if s[0] == "go":
			var q := City.node_pos(int(s[1]), int(s[2]))
			spot = Vector3(q.x, 0, q.y)
		elif s[0] == "hold" and float(s[1]) >= 60.0:
			WarModels.fort(self, Vector2(spot.x, spot.z))
	voice = Voice.new()
	add_child(voice)
	voice.set_process(false)
	mission = Mission.new(self, data)
	crew = CrewAI.new(self)
	_build_grid()
	var seeds := {"fog": 0, "cap": 1, "ati": 2, "mot": 3}
	var hats := {"mot": Color(0.24, 0.32, 0.18), "ati": Color(0.26, 0.28, 0.33), "cap": Color(0.45, 0.34, 0.13), "fog": Color(0.45, 0.13, 0.08)}
	for p in POSTS:
		var a := Avatar.new()
		inner.add_child(a)
		a.setup(hats[p], "", seeds[p])
		avatars[p] = a
	_seat_avatars(true)
	inner.visor_cam.environment = null
	checkpoint()


func _build_grid() -> void:
	var closed := {}
	for s in city.blocked:
		closed[[s[0], s[1]]] = true
	for i in city.street_nodes.size():
		_grid.add_point(i, city.street_nodes[i])
	for i in city.street_nodes.size():
		for j in range(i + 1, city.street_nodes.size()):
			var p: Vector2 = city.street_nodes[i]
			var q: Vector2 = city.street_nodes[j]
			if p.distance_to(q) < City.CELL + 1 and not closed.has([p, q]) and not closed.has([q, p]):
				_grid.connect_points(i, j)


func route(to: Vector2) -> PackedVector2Array:
	var here := Vector2(tank_pos.x, tank_pos.z)
	# start from the nearest corner we can actually drive to, not one that is
	# close but behind a barricade
	var first := -1
	var bd := INF
	for i in city.street_nodes.size():
		var d: float = city.street_nodes[i].distance_to(here)
		if d < bd and d < 40.0 and (d < 4.0 or open_line(here, city.street_nodes[i])):
			bd = d
			first = i
	if first < 0:
		first = _grid.get_closest_point(here)
	var r := _grid.get_point_path(first, _grid.get_closest_point(to))
	if r.is_empty() or r[-1].distance_to(to) > 1.0:
		r.append(to)
	# over open ground, straight across
	while r.size() > 1 and here.distance_to(r[1]) < 160.0 and open_line(here, r[1]):
		r.remove_at(0)
	return r


## Straight drive from a to b without clipping houses, wrecks or barricades.
func open_line(a: Vector2, b: Vector2) -> bool:
	if not City.sees(a, b, 2.3):
		return false
	var n := int(a.distance_to(b) / 2.0)
	for s in range(1, n):
		var p := a.lerp(b, float(s) / n)
		for r in combat._small:
			if r.grow(1.6).has_point(p):
				return false
	return true


## Where the driver should steer next, for the compass and signal lamps.
func next_turn() -> Vector2:
	if goal == Vector2.INF:
		return goal
	var here := Vector2(tank_pos.x, tank_pos.z)
	var r := route(goal)
	var aim := goal
	for i in r.size():
		if here.distance_to(r[i]) > 6.0:
			aim = r[i]
			if i == 0 and r.size() > 1 and open_line(here, r[1]):
				aim = r[1]
			break
	return aim


func crew_count() -> int:
	return Net.players.size()


func manned(p: String) -> bool:
	return posts[p] != 0


# ================================================================ events
## Host: something happened that every phone must see or hear.
func event(what: String, a: Array) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_peers().size() > 0:
		_ev.rpc(what, a)
	_on_event(what, a)


@rpc("authority", "reliable")
func _ev(what: String, a: Array) -> void:
	_on_event(what, a)


func _on_event(what: String, a: Array) -> void:
	match what:
		"cut":
			_begin_cut(data.cut, "play")
		"skip":
			_end_cut()
		"objective":
			objective = a[0]
			Sfx.play("tick", 0.6)
		"line":
			voice.say(a[0], a[1])
		"bark":
			voice.bark(a[0], a[1], a[2])
		"posts":
			posts = a[0]
			var mine := ""
			for p in POSTS:
				if posts[p] == Net.my_id():
					mine = p
			if mine != "" and mine != my_post:
				my_post = mine
				lean = 0.0
				look_yaw = 0.0
				look_pitch = 0.0
				eye_in = true
			_seat_avatars(true)
		"hit":
			_feel_hit(a[0], a[1], a[2])
		"notice":
			notice = a[0]
			notice_t = 3.5
		"loaded":
			Sfx.play("breech", 0.9)
			breech = a[0]
			chamber = 0
		"loader":
			# up from the bow gun, or back to it
			fog_up = a[0]
			Sfx.play("lever", 0.5)
			if my_post == "fog":
				lean = 0.0
				eye_in = not fog_up
				if fog_up:
					_look_at_work()
				else:
					look_yaw = 0.0
					look_pitch = 0.0
		"armful":
			arm_shell = a[0]
			Sfx.play("shell_load", 0.5, 1.3)
			_look_at_work()
		"ram":
			chamber = a[0]
			arm_shell = 0
			Sfx.play("shell_load", 0.9)
			inner.breech_shell.position.z = 0.95
			inner.breech_shell.create_tween().tween_property(inner.breech_shell, "position:z", 0.35, 0.28)
			_look_at_work()
		"coal":
			Sfx.play("shovel", 0.8)
		"fixed":
			Sfx.play("wrench", 0.8)
		"down":
			state = "down"
			line_fell = a.size() > 0
			_down_t = 0.0
			Sfx.play("lose", 0.9)
			Sfx.play("explosion", 1.0)
			voice.hush()
			shake = 1.6
		"retry":
			state = "play"
			combat.clear_all()
			war.clear()
			for w in _wounds:
				w.queue_free()
			_wounds.clear()
		"done":
			state = "done"
			Sfx.play("win", 0.8)
			if data.has("end"):
				_begin_cut(data.end, "over")
			else:
				title_t = 0.0
				get_tree().create_timer(4.0).timeout.connect(func(): over.emit(true))
		_:
			war.on_event(what, a)
			combat.on_event(what, a)
			if what == "shell" and a[2] == 4:
				war.recoil(a[0])
			_react(what, a)
			if what == "boom" and _shell_fate == 1 and a[1] < 2:
				_shell_fate = 2
			if multiplayer.is_server():
				_talk_about(what, a)


## Local consequences of a combat event: kicks, tracers, hit markers, clangs.
func _react(what: String, a: Array) -> void:
	var near := 0.0
	if a.size() > 0 and a[0] is Vector3:
		near = clampf(1.0 - a[0].distance_to(tank_pos) / 60.0, 0.0, 1.0)
	match what:
		"mg":
			var mine: String = ["ati", "fog", "cap"][a[2]]
			var muzzle: Node3D = [ext.mg_muzzle, ext.bow_muzzle, ext.rifle_muzzle][a[2]]
			if a[2] == 1:
				ext.bow_kick()
				inner.bow_in.position.z = TankInt.BOW_Z + 0.04
			elif a[2] == 0:
				ext.mg_kick()
			else:
				ext.rifle_kick()
			Fx.tracer(combat, muzzle.global_position, a[0])
			# quieter with the head inside, away from the sights
			Sfx.play(["mg", "bow", "carbine"][a[2]], (0.62 if my_post == mine else 0.34) * (1.0 if eye_in else 0.75))
			if a[1] != 1:
				Fx.sparks(combat, a[0], 5)
			if my_post == mine:
				shake = maxf(shake, 0.10)
				if a[1] > 0:
					hitmark = 0.22
					hitkill = false
		"mg_belt":
			Sfx.play("mg_belt", 0.9)
		"clip":
			Sfx.play("mg_belt", 0.6, 1.4)
		"hatch":
			Sfx.play("breech", 0.6, 0.8)
		"rally":
			Sfx.play("radio", 0.6)
		"mg_jam", "bow_jam":
			Sfx.play("hiss", 0.5)
		"shell":
			if a[2] < 2:
				ext.recoil()
				shake = maxf(shake, 0.55)
				Sfx.play("cannon", 1.0)
				Sfx.play("casing", 0.6)
		"hurt":
			if a[2] >= 1.0 and my_post == "ati":
				hitmark = 0.4
				hitkill = false
		"enemy_die":
			if my_post != "mot":
				hitmark = 0.5
				hitkill = true
		"boom":
			shake = maxf(shake, near * near * 0.8)
		"stomp":
			shake = maxf(shake, near * 0.42)
			if near > 0.5:
				_dust(2)
		"bang":
			shake = maxf(shake, 0.22)
			Sfx.play("bang", 0.8)
			_dust(1)
		"cling":
			Sfx.play("hull_hit", 0.6, 1.3)


## Host: pick a spoken reaction, with cooldowns so the crew does not babble.
func bark(key: String, chance := 1.0, cool := 9.0, urgent := false) -> void:
	if not multiplayer.is_server() or _bark_gap > 0.0 and not urgent or _t < _barks.get(key, 0.0) or randf() > chance:
		return
	var set_: Array = story.barks[key]
	var k: int = (save_data.get("b_" + key, randi() % set_.size()) + 1) % set_.size()
	save_data["b_" + key] = k
	_barks[key] = _t + cool
	_bark_gap = 2.0
	event("bark", [set_[k][0], set_[k][1], urgent])


## Host: turn combat events into speech.
func _talk_about(what: String, a: Array) -> void:
	match what:
		"chitter":
			var to: Vector3 = a[0] - tank_pos
			var ang := angle_difference(tank_yaw, atan2(-to.x, -to.z))
			bark("front" if absf(ang) < 0.8 else ("rear" if absf(ang) > 2.4 else ("left" if ang > 0 else "right")), 1.0, 7.0, true)
		"contact":
			var far: float = a[0].distance_to(tank_pos)
			bark("far" if far > 70.0 else "front", 1.0, 12.0, true)
		"cling":
			bark("cling", 1.0, 12.0, true)
		"enemy_die":
			_shell_fate = 0
			if a[1] == Combat.WALKER:
				bark("giantdown", 1.0, 5.0, true)
			elif a[1] == Combat.TURRET:
				bark("gundown", 1.0, 5.0, true)
			else:
				bark("mgkill" if mg_hold or bow_hold else "kill", 0.4, 8.0)
		"squish":
			bark("squish", 0.8, 14.0)
		"mg_jam":
			bark("mgjam", 1.0, 20.0)
		"bow_jam":
			bark("bowjam", 1.0, 20.0)
		"mg_belt":
			bark("belt" if a.is_empty() else "bowbelt", 0.8, 20.0)
		"howl":
			bark("howl", 1.0, 25.0)
		"toll":
			bark("toll", 0.7, 45.0)
		"shell":
			if a[2] < 2:
				bark("fire", 0.45, 9.0)
			elif a[2] == 2:
				bark("gun", 0.8, 30.0, true)
		"clang":
			_shell_fate = 0
		"man_die":
			if a[1].distance_to(tank_pos) < 45.0:
				bark("man", 0.35, 17.0)
		"ally_die":
			bark("ally", 1.0, 5.0, true)
		"arty":
			if a[0].distance_to(tank_pos) < 42.0:
				bark("arty", 0.5, 26.0)
		"plane":
			if a[0] == "fall":
				get_tree().create_timer(2.6).timeout.connect(func():
					if is_inside_tree():
						bark("plane", 1.0, 30.0, true))
		"loader":
			if a[0]:
				bark("loading", 0.6, 24.0)


func hull_damage(amount: float, loud: bool, from := Vector3.INF) -> void:
	if state != "play":
		return
	hull -= amount * 1.25
	_calm = 0.0
	var ang := 0.0
	if from != Vector3.INF:
		var v := from - tank_pos
		ang = angle_difference(tank_yaw, atan2(-v.x, -v.z))
	if loud:
		if cap_mode > 0 and amount > 4.0:
			_wound_captain()
		event("hit", [ang, amount, 0])
		bark("hull", 0.8, 7.0, true)
		if amount > 4.0 and randf() < 0.4:
			_spring_leak()
	elif from != Vector3.INF and from.distance_to(tank_pos) > 8.0:
		_burn_t -= get_process_delta_time()
		if _burn_t <= 0.0:
			_burn_t = 0.3
			event("hit", [ang, 3.0, 1])
			bark("beam", 1.0, 8.0, true)
	if hull < 28.0:
		bark("low", 1.0, 22.0)


## Caught outside: he drops back in and stays there for a while.
func _wound_captain() -> void:
	cap_mode = 0
	cap_wound = 12.0
	cap_peril = 0.0
	event("hatch", [0])
	event("notice", ["CAPITÃO FERIDO"])
	bark("capwound", 1.0, 5.0, true)


func tank_hit(p: Vector3) -> void:
	hull_damage(9.0, true, p)


func _spring_leak() -> void:
	var k := randi() % leaks.size()
	if not leaks[k]:
		leaks[k] = true
		bark("leak", 1.0, 20.0)


func fix_leak(k: int) -> void:
	if leaks[k]:
		leaks[k] = false
		event("fixed", [k])


func add_coal() -> void:
	fire_heat = minf(1.0, fire_heat + 0.16)
	event("coal", [])


## One movement of the loader's job. They only work in order, and each
## takes the time it takes.
func loader(what: String, kind := 0) -> void:
	if load_busy > 0.0 or state != "play":
		return
	match what:
		"up":
			if not fog_up:
				load_busy = 0.8
				bow_hold = false
				event("loader", [true])
		"down":
			if fog_up:
				_put_back()
				load_busy = 0.7
				event("loader", [false])
		"pick":
			if not fog_up or breech != 0 or chamber != 0 or arm_shell == kind:
				return
			_put_back()
			if (ap if kind == 1 else he) <= 0:
				return
			if kind == 1:
				ap -= 1
			else:
				he -= 1
			load_busy = 0.65
			event("armful", [kind])
		"ram":
			if fog_up and arm_shell != 0 and chamber == 0 and breech == 0:
				load_busy = 0.55
				event("ram", [arm_shell])
		"close":
			if fog_up and chamber != 0:
				load_busy = 0.35
				event("loaded", [chamber])
				bark("loaded", 0.5, 11.0, true)


func _put_back() -> void:
	if arm_shell == 1:
		ap += 1
	elif arm_shell == 2:
		he += 1
	arm_shell = 0


## 0 .. 1, how far the next round has got.
func load_part() -> float:
	return 1.0 if breech > 0 else 0.78 if chamber > 0 else 0.5 if arm_shell > 0 else 0.2 if fog_up else 0.0


## A burst close by, as felt through the hull.
func jolt(at: Vector3, power: float, reach: float) -> void:
	var n := clampf(1.0 - at.distance_to(tank_pos) / reach, 0.0, 1.0)
	shake = maxf(shake, n * n * power)
	if n > 0.45 and lean < 1.0 and state == "play":
		_dust(2)
		flick = maxf(flick, 0.25)


func _reset_gun() -> void:
	fog_up = false
	arm_shell = 0
	chamber = 0
	load_busy = 0.0
	breech = 1


func resupply() -> void:
	ap = 24
	he = 24
	combat.mg_ammo = Combat.MG_BELT
	combat.bow_ammo = Combat.BOW_BELT
	hull = minf(100.0, hull + 35.0)
	event("notice", ["MUNIÇÃO REABASTECIDA"])


func fire() -> void:
	if breech == 0 or state != "play":
		return
	var kind := breech - 1
	breech = 0
	var fwd := -ext.gun.global_basis.z.normalized()
	var from: Vector3 = ext.gun.global_position + fwd * 5.2
	var dir := fwd
	if manned("ati"):
		# the sight and the bore meet at 60 m
		dir = (ext.cam_scope.global_position - ext.cam_scope.global_basis.z * 60.0 - from).normalized()
	_shell_fate = 1
	combat.spawn_shell(from, dir * SHELL_V, kind, 0)


func checkpoint() -> void:
	_cp = {"pos": tank_pos, "yaw": tank_yaw}
	if state == "play" and mission.saved > 0:
		event("notice", ["PONTO DE CONTROLE"])


func mission_complete() -> void:
	event("done", [])


func ready_to_start() -> void:
	# the host hands out posts: gunner first, then driver, commander, stoker
	var p := {"mot": 0, "ati": 0, "cap": 0, "fog": 0}
	for id in Net.players:
		var w: String = Net.players[id].get("post", "")
		if w in POSTS and p[w] == 0:
			p[w] = id
	for id in Net.players:
		if not id in p.values():
			for w in ["ati", "mot", "fog", "cap"]:
				if p[w] == 0:
					p[w] = id
					break
	event("posts", [p])
	event("cut", [])


# ============================================================ player input
## Ask the host for something: switch post, load, fire, shovel...
func act(what: String, arg = 0) -> void:
	if multiplayer.is_server():
		_do(Net.my_id(), what, arg)
	else:
		_act.rpc_id(1, what, arg)


@rpc("any_peer", "reliable")
func _act(what: String, arg) -> void:
	if multiplayer.is_server():
		_do(multiplayer.get_remote_sender_id(), what, arg)


func _post_of(id: int) -> String:
	for p in POSTS:
		if posts[p] == id:
			return p
	return ""


func _do(id: int, what: String, arg) -> void:
	var post := _post_of(id)
	match what:
		"skip":
			if id == 1 and state == "cut":
				event("skip", [])
		"post":
			if arg in POSTS and posts[arg] == 0 and crew_count() == 1:
				Net.players[id].post = arg
				var p := posts.duplicate()
				if post != "":
					p[post] = 0
				p[arg] = id
				input_l = 0.0
				input_r = 0.0
				in_trav = 0.0
				in_elev = 0.0
				mg_hold = false
				bow_hold = false
				cap_fire = false
				event("posts", [p])
		"fire":
			if post == "ati" and ati_gun == 0:
				if breech == 0:
					event("notice", ["CARREGANDO"])
				else:
					fire()
		"order":
			if not manned("mot"):
				crew.order = clampi(int(arg), 0, 4)
				var who: Array = [["cap", "!Beto, segue em frente!"], ["cap", "!Beto, para o tanque!"], ["cap", "!Beto, dá ré!"], ["cap", "!Beto, vira pra esquerda!"], ["cap", "!Beto, vira pra direita!"]][crew.order]
				event("bark", [who[0], who[1], true])
				order = crew.order
		"want":
			if post == "ati":
				want_shell = clampi(int(arg), 0, 1)
		"gun":
			if post == "ati":
				ati_gun = clampi(int(arg), 0, 1)
				mg_hold = false
		"belt":
			if post == "ati" and combat.mg_ammo < Combat.MG_BELT:
				combat.load_belt()
			elif post == "fog" and combat.bow_ammo < Combat.BOW_BELT:
				combat.load_bow()
			elif post == "cap" and combat.clip < Combat.CLIP and combat.clip_t <= 0.0:
				combat.clip_t = 1.9
				event("clip", [])
		"hatch":
			if post == "cap":
				go_out(clampi(int(arg), 0, 2))
		"spot":
			if post == "cap" and cap_mode == 2:
				spot()
		"rally":
			if post == "cap":
				rally()
		"mark":
			if post == "cap" and arg is Vector2:
				marks = [[arg.x, arg.y]]
		"loader":
			if post == "fog" and arg is Array and arg.size() == 2:
				loader(str(arg[0]), clampi(int(arg[1]), 0, 2))
		"coal":
			if post == "fog":
				add_coal()
		"leak":
			if post == "fog" and int(arg) >= 0 and int(arg) < leaks.size():
				fix_leak(int(arg))


## The captain opens the hatch, or comes back in.
func go_out(mode: int) -> void:
	if mode == cap_mode:
		return
	if mode > 0 and cap_wound > 0.0:
		event("notice", ["FERIDO: ESPERE %d s" % ceili(cap_wound)])
		return
	if (mode > 0) != (cap_mode > 0):
		event("hatch", [mode])
		if mode > 0:
			bark("hatch", 0.7, 25.0)
	cap_mode = mode
	cap_fire = false
	cap_peril = 0.0
	peri_pitch = clampf(peri_pitch, -0.5, 0.45)


## Whatever the binoculars are on becomes a target for the whole crew.
func spot() -> void:
	var o: Vector3 = ext.cam_hatch.global_position
	var d := Basis.from_euler(Vector3(peri_pitch, peri_yaw, 0)) * Vector3.FORWARD
	var best := 0
	var ba := 0.10
	for id in combat.enemies:
		var e: Dictionary = combat.enemies[id]
		if e.state == Combat.DEAD or combat.marked.has(id):
			continue
		var c := Combat.eye_of(e) if e.type == Combat.WALKER else e.pos as Vector3 + Vector3(0, 1.4, 0)
		if c.distance_to(o) > 260.0 or not Combat.in_sight(e, tank_pos):
			continue
		var ang := d.angle_to(c - o)
		if ang < ba:
			ba = ang
			best = id
	if best == 0:
		event("notice", ["NADA PARA MARCAR"])
		return
	mark_enemy(best)


func mark_enemy(id: int) -> void:
	combat.marked[id] = 25.0
	event("notice", ["ALVO MARCADO"])
	bark("mark", 0.9, 9.0)


func rally() -> void:
	if rally_cd > 0.0:
		return
	rally_t = RALLY
	rally_cd = RALLY_WAIT
	event("rally", [])
	event("notice", ["NO MEU COMANDO"])
	bark("rally", 1.0, 1.0, true)


@rpc("any_peer", "unreliable_ordered")
func _input_rpc(a: Array) -> void:
	if multiplayer.is_server() and a.size() == 4:
		_take_input(_post_of(multiplayer.get_remote_sender_id()), a)


func _take_input(post: String, a: Array) -> void:
	match post:
		"mot":
			input_l = clampf(float(a[0]), -1, 1)
			input_r = clampf(float(a[1]), -1, 1)
		"ati":
			in_trav = clampf(float(a[0]), -1, 1)
			in_elev = clampf(float(a[1]), -1, 1)
			mg_hold = float(a[2]) > 0.5 and ati_gun == 1
		"fog":
			bow_pitch = clampf(float(a[1]), -0.16, 0.26)
			bow_hold = float(a[2]) > 0.5 and not fog_up and load_busy <= 0.0
		"cap":
			peri_yaw = float(a[0])
			peri_pitch = clampf(float(a[1]), -1.15 if cap_mode > 0 else -0.5, 0.6)
			cap_fire = float(a[2]) > 0.5


## Tapping things inside the hull.
func tap_inside(screen: Vector2) -> void:
	if lean > 0.05 or state != "play":
		return
	var vp: SubViewport = view[1]
	var p := screen * Vector2(vp.size) / hud.size
	var from := cam.project_ray_origin(p)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(p) * 4.5, 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider.has_meta("ctl"):
		return
	use(hit.collider.get_meta("ctl"))


func use(c: String) -> void:
	match c:
		"seat_driver":
			act("post", "mot")
		"seat_gunner":
			act("post", "ati")
		"seat_commander":
			act("post", "cap")
		"seat_bow":
			act("post", "fog")
		"visor", "scope", "periscope", "bow_mg":
			if EYE_CTL[my_post] == c:
				eye_in = true
		"coax":
			if my_post == "ati":
				act("gun", 1)
				eye_in = true
		"hatch":
			if my_post == "cap":
				act("hatch", 1)
				eye_in = true
		"trigger":
			act("fire")
		"coal":
			if my_post == "fog":
				act("coal")
		"load":
			work_gun()
		"rack_ap", "rack_he":
			if my_post == "fog":
				act("loader", ["pick" if fog_up else "up", 1 if c == "rack_ap" else 2])
		"breech":
			if my_post == "fog":
				work_gun()
	if c.begins_with("leak") and my_post == "fog":
		act("leak", int(c.trim_prefix("leak")))


## The next thing the loader's hands should do.
func work_gun() -> void:
	if not fog_up:
		act("loader", ["up", 0])
	elif breech != 0:
		act("loader", ["down", 0])
	elif chamber != 0:
		act("loader", ["close", 0])
	elif arm_shell != 0:
		act("loader", ["ram", 0])
	else:
		act("loader", ["pick", want_shell + 1])


## Turn her head to whatever comes next.
func _look_at_work() -> void:
	_guide = Vector2(-1.28, -0.30) if arm_shell == 0 and chamber == 0 and breech == 0 else Vector2(0.44, -0.12)
	_guide_t = 0.7

var _guide := Vector2.ZERO
var _guide_t := 0.0
var _rise := 0.0


# ============================================================== main loop
func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_t += dt
	voice.step(delta)
	title_t += dt
	notice_t -= dt
	hitmark -= dt
	shake *= exp(-4.2 * dt)
	flick = maxf(0.0, flick - dt)
	for h in hurt_dir:
		h[1] -= dt
	hurt_dir = hurt_dir.filter(func(h): return h[1] > 0.0)
	if state == "cut":
		_run_cut(dt)
	elif state in ["play", "down"]:
		if multiplayer.is_server():
			host_step(dt)
			_net_t -= dt
			if _net_t <= 0.0 and multiplayer.get_peers().size() > 0:
				_net_t = 1.0 / 15.0
				_snap.rpc(_pack_state(), combat.snapshot(), war.snapshot())
		else:
			_net_t -= dt
			if _net_t <= 0.0:
				_net_t = 1.0 / 20.0
				_input_rpc.rpc_id(1, hud.controls())
			tank_pos += Vector3(-sin(tank_yaw), 0, -cos(tank_yaw)) * tank_speed * dt
			tank_yaw += yaw_rate * dt
	if state != "cut":
		_draw_world(dt)
		_camera(dt)
	_sounds(dt)


func host_step(dt: float) -> void:
	if state == "down":
		_down_t += dt
		if _down_t > 5.0:
			tank_pos = _cp.pos
			tank_yaw = _cp.yaw
			tank_speed = 0.0
			turret_yaw = 0.0
			hull = 100.0
			pressure = 0.75
			fire_heat = 0.85
			ap = maxi(ap, 14)
			he = maxi(he, 14)
			leaks = [false, false, false, false, false]
			combat.mg_ammo = Combat.MG_BELT
			combat.mg_heat = 0.0
			combat.bow_ammo = Combat.BOW_BELT
			combat.bow_heat = 0.0
			combat.marked.clear()
			cap_mode = 0
			cap_wound = 0.0
			_reset_gun()
			event("retry", [])
			mission.restart()
			event("objective", [mission.text])
		return
	_bark_gap -= dt
	for p in POSTS:
		if posts[p] != 0 and not Net.players.has(posts[p]):
			# a friend dropped out: the crew's own hand takes the post back
			var q := posts.duplicate()
			q[p] = 0
			input_l = 0.0
			input_r = 0.0
			mg_hold = false
			bow_hold = false
			cap_fire = false
			event("posts", [q])
			event("notice", ["A tripulação assumiu o posto vago"])
	if hud:
		_take_input(_post_of(1), hud.controls())
	crew.update(dt)
	_drive(dt)
	turret_yaw = wrapf(turret_yaw + signf(in_trav) * pow(absf(in_trav), 1.6) * (1.0 if ati_gun == 1 else 0.68) * dt, -PI, PI)
	gun_pitch = clampf(gun_pitch + signf(in_elev) * pow(absf(in_elev), 1.6) * 0.34 * dt, -0.2, 0.42)
	_place_ext(dt)
	_guns(dt)
	# steam
	fire_heat = maxf(0.05, fire_heat - dt * 0.011)
	var lost := 0
	for l in leaks:
		lost += int(l)
	pressure = clampf(pressure + (fire_heat - pressure) * 0.10 * dt - lost * 0.020 * dt - absf(tank_speed) * 0.0012 * dt, 0.05, 1.0)
	if pressure < 0.3:
		bark("press", 1.0, 30.0)
	combat.noise = maxf(combat.noise, absf(tank_speed) * 0.045)
	combat.host_update(dt)
	war.step(dt)
	_watch(dt)
	mission.update(dt)
	goal = mission.goal
	hold_left = mission.hold_left
	line = mission.line
	# patching up in the lulls
	_calm += dt
	if _calm > 9.0:
		hull = minf(100.0, hull + dt * 1.4)
	if hull <= 0.0 and state == "play":
		event("down", [])


## The stand-ins hold back when a player has a gun of their own.
func _hand(p: String) -> float:
	if manned(p):
		return 1.0
	return 0.4 if armed() else 0.8


## Is any player behind a gun?
func armed() -> bool:
	return soft or manned("ati") or manned("fog") or manned("cap") and cap_mode == 1


func hull_xf() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(_tilt.x, tank_yaw, _tilt.y)), tank_pos)


## Settle the hull on the slope under its tracks.
func _settle(dt: float) -> void:
	var f := Vector2(-sin(tank_yaw), -cos(tank_yaw))
	var r := Vector2(-f.y, f.x)
	var o := Vector2(tank_pos.x, tank_pos.z)
	var hf := City.ground(o.x + f.x * 2.4, o.y + f.y * 2.4)
	var hb := City.ground(o.x - f.x * 2.4, o.y - f.y * 2.4)
	var hl := City.ground(o.x - r.x * 1.5, o.y - r.y * 1.5)
	var hr := City.ground(o.x + r.x * 1.5, o.y + r.y * 1.5)
	var want := Vector2(atan2(hf - hb, 4.8), atan2(hr - hl, 3.0))
	var y := maxf(City.ground(o.x, o.y), (hf + hb + hl + hr) * 0.25)
	if dt <= 0.0 or absf(y - tank_pos.y) > 2.0:
		_tilt = want
		tank_pos.y = y
	else:
		_tilt = _tilt.lerp(want, 1.0 - exp(-6.0 * dt))
		tank_pos.y = lerpf(tank_pos.y, y, 1.0 - exp(-14.0 * dt))

var _tilt := Vector2.ZERO
var demo := false  # tests: the crew plays the player's gun, for filming
var soft := false  # tests: behave as if a player held a gun


func _guns(dt: float) -> void:
	rally_t -= dt
	rally_cd -= dt
	cap_wound -= dt
	if mg_hold and ati_gun == 1:
		var m: Vector3 = ext.mg_muzzle.global_position
		var c: Transform3D = ext.cam_mg.global_transform
		combat.fire_mg(m, (c.origin - c.basis.z * 90.0 - m).normalized(), _hand("ati"))
	if bow_hold:
		var m: Vector3 = ext.bow_muzzle.global_position
		var c: Transform3D = ext.cam_bow.global_transform
		combat.fire_bow(m, (c.origin - c.basis.z * 70.0 - m).normalized(), _hand("fog"))
	if cap_fire and cap_mode == 1:
		var c: Transform3D = ext.cam_hatch.global_transform
		# from the eye, so that something right on the armour can be hit
		combat.fire_rifle(c.origin, -c.basis.z, 2.0 * _hand("cap"))
	load_busy -= dt * (1.7 if rally_t > 0.0 else 1.0)
	if breech == 0 and not fog_up and manned("fog") and combat.enemies.size() > 0:
		bark("need", 1.0, 11.0, true)
	# claws on the armour reach whoever is standing in the hatch
	if cap_mode > 0:
		var near := 0
		for e in combat.enemies.values():
			if e.type == Combat.CREATURE and e.state == Combat.CLING:
				near += 1
		cap_peril = clampf(cap_peril + dt * (0.09 * near if near > 0 else -0.4), 0.0, 1.0)
		if cap_peril >= 1.0:
			_wound_captain()


func _drive(dt: float) -> void:
	var power := clampf(pressure * 1.6, 0.25, 1.0) * (1.2 if rally_t > 0.0 else 1.0)
	var want := (input_l + input_r) * 0.5 * 5.2 * power
	if want < 0.0:
		want *= 0.7
	# she labours uphill and runs away downhill
	want *= clampf(1.0 - _tilt.x * signf(want) * 1.3, 0.55, 1.35)
	tank_speed = move_toward(tank_speed, want, (2.2 if absf(want) > absf(tank_speed) else 4.0) * dt)
	yaw_rate = lerpf(yaw_rate, clampf((input_r - input_l) * 0.42, -0.62, 0.62) * power, 1.0 - exp(-4.0 * dt))
	tank_yaw = wrapf(tank_yaw + yaw_rate * dt, -PI, PI)
	var p := Vector2(tank_pos.x, tank_pos.z) + Vector2(-sin(tank_yaw), -cos(tank_yaw)) * tank_speed * dt
	var q := p
	for o in city.obstacles:
		if o.grow(2.4).has_point(q):
			q = combat._push_rect(q, 2.3, o)
	if q.distance_to(p) > 0.012 and absf(tank_speed) > 1.6:
		tank_speed *= 0.4
		Sfx.play("scrape", 0.5)
		shake = maxf(shake, 0.3)
		if manned("mot"):
			bark("stuck", 0.6, 25.0)
	tank_pos = Vector3(q.x, tank_pos.y, q.y)


## Notice slow changes worth talking about.
func _watch(_dt: float) -> void:
	var charging := false
	var stag := false
	for e in combat.enemies.values():
		if e.type == Combat.WALKER:
			charging = charging or e.state == Combat.W_CHARGE
			stag = stag or e.state == Combat.W_STAGGER
		elif e.type == Combat.CREATURE and e.kind == Combat.SAPPER and e.state != Combat.DEAD and e.pos.distance_to(tank_pos) < 34.0:
			var ph: Dictionary = combat.packs.get(e.pack, {})
			if ph.get("phase", "") == "assault":
				bark("sapper", 1.0, 26.0, true)
	if charging and not _charging:
		bark("charge", 1.0, 6.0, true)
	if stag and not _staggered:
		bark("eye", 1.0, 5.0, true)
	_charging = charging
	_staggered = stag
	if _shell_fate > 1:
		_shell_fate += 1
		if _shell_fate > 4:
			_shell_fate = 0
			bark("miss", 0.5, 14.0)


## Open with the sight on the first enemies, not on the sky.
func _first_look() -> void:
	_settle(0.0)
	for s in data.steps.slice(0, 9):
		if s[0] == "camp":
			var q := City.node_pos(int(s[1]), int(s[2]))
			var v := (City.at(q.x, q.y, 1.0) - tank_pos - Vector3(0, 2.4, 0)) * Basis.from_euler(Vector3(_tilt.x, tank_yaw, _tilt.y))
			turret_yaw = atan2(-v.x, -v.z)
			gun_pitch = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.2, 0.42)
			peri_yaw = tank_yaw + turret_yaw
			return


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _wounds:
		_wounds.clear()


# ================================================================ network
func _pack_state() -> Array:
	var bits := 0
	for i in leaks.size():
		bits |= int(leaks[i]) << i
	return [tank_pos.x, tank_pos.z, tank_yaw, tank_speed, yaw_rate, turret_yaw, gun_pitch, peri_yaw, peri_pitch, pressure, fire_heat, hull, breech, ap, he, combat.mg_ammo, combat.mg_heat, combat.mg_jam, bits, want_shell, goal, hold_left, input_l, input_r, order, combat.bow_ammo, combat.bow_heat, combat.bow_jam, ati_gun, [fog_up, arm_shell, chamber, line], cap_mode, cap_wound, cap_peril, rally_t, rally_cd, bow_pitch, combat.clip, combat.clip_t, combat.marked.keys()]


@rpc("authority", "unreliable_ordered")
func _snap(a: Array, foes: Array, front: Array) -> void:
	if state == "load" or state == "cut":
		return
	var p := Vector3(a[0], tank_pos.y, a[1])
	tank_pos = p if tank_pos.distance_to(p) > 6.0 else tank_pos.lerp(p, 0.35)
	tank_yaw = lerp_angle(tank_yaw, a[2], 0.35)
	tank_speed = a[3]
	yaw_rate = a[4]
	turret_yaw = lerp_angle(turret_yaw, a[5], 0.6)
	gun_pitch = lerpf(gun_pitch, a[6], 0.6)
	if my_post != "cap":
		peri_yaw = lerp_angle(peri_yaw, a[7], 0.6)
		peri_pitch = lerpf(peri_pitch, a[8], 0.6)
	pressure = a[9]
	fire_heat = a[10]
	hull = a[11]
	breech = a[12]
	ap = a[13]
	he = a[14]
	combat.mg_ammo = a[15]
	combat.mg_heat = a[16]
	combat.mg_jam = a[17]
	for i in leaks.size():
		leaks[i] = bool(int(a[18]) >> i & 1)
	want_shell = a[19]
	goal = a[20]
	hold_left = a[21]
	input_l = a[22]
	input_r = a[23]
	order = a[24]
	combat.bow_ammo = a[25]
	combat.bow_heat = a[26]
	combat.bow_jam = a[27]
	ati_gun = a[28]
	fog_up = a[29][0]
	arm_shell = a[29][1]
	chamber = a[29][2]
	line = a[29][3]
	cap_mode = a[30]
	cap_wound = a[31]
	cap_peril = a[32]
	rally_t = a[33]
	rally_cd = a[34]
	if my_post != "fog":
		bow_pitch = lerpf(bow_pitch, a[35], 0.6)
	combat.clip = a[36]
	combat.clip_t = a[37]
	combat.marked.clear()
	for id in a[38]:
		combat.marked[id] = 1.0
	combat.apply_snapshot(foes)
	war.apply(front)


# ============================================================ presentation
func _place_ext(dt: float) -> void:
	var rough := clampf(absf(tank_speed) / 5.0, 0.0, 1.0)
	_settle(dt)
	ext.position = tank_pos + Vector3(0, 0.03 * sin(_t * 9.0) * rough, 0)
	ext.rotation = Vector3(_tilt.x + 0.010 * sin(_t * 5.3) * rough, tank_yaw, _tilt.y + 0.012 * sin(_t * 4.1) * rough)
	ext.animate(tank_speed, yaw_rate, turret_yaw, gun_pitch, peri_yaw - tank_yaw - turret_yaw, absf(input_l + input_r) * 0.5, dt, peri_pitch)
	ext.bow.rotation.x = bow_pitch
	ext.hatch(cap_mode, my_post == "cap" and state != "cut", dt)


func _draw_world(dt: float) -> void:
	if not multiplayer.is_server() or state == "down":
		_place_ext(dt)
	combat.render(dt)
	war.render(dt)
	_wheel.x += in_trav * dt * 5.0
	_wheel.y += in_elev * dt * 5.0
	_cabin(dt)


## Gauges, levers, lamps, steam and the wear of battle.
func _cabin(dt: float) -> void:
	inner.animate(dt, absf(tank_speed) / 5.0 + 0.15, _wheel.x, _wheel.y, fire_heat, hull < 30.0, 0.02 + shake * 0.35)
	inner.lever_l.rotation.x = lerpf(inner.lever_l.rotation.x, -input_l * 0.5, 1.0 - exp(-10.0 * dt))
	inner.lever_r.rotation.x = lerpf(inner.lever_r.rotation.x, -input_r * 0.5, 1.0 - exp(-10.0 * dt))
	inner.peri_tube.rotation.y = wrapf(peri_yaw - tank_yaw, -PI, PI)
	inner.bow_in.rotation.x = bow_pitch
	inner.bow_in.position.z = lerpf(inner.bow_in.position.z, TankInt.BOW_Z, 1.0 - exp(-30.0 * dt))
	var shiver := shake * 0.5 * sin(_t * 70.0)
	var vals := {"drv_pressure": pressure, "drv_speed": absf(tank_speed) / 6.0, "drv_hull": hull / 100.0, "boiler": pressure, "mg_heat": combat.mg_heat, "bow_heat": combat.bow_heat, "bearing": fposmod(-turret_yaw, TAU) / TAU}
	for n in vals:
		inner.needles[n].rotation.z = lerp_angle(inner.needles[n].rotation.z, TankInt.gauge_angle(vals[n]) + shiver, 1.0 - exp(-7.0 * dt))
	inner.lamps.gun_ready.visible = breech > 0
	inner.lamps.gun_fire.visible = breech == 0 and fmod(_t, 0.6) < 0.3
	var turn := next_turn() if int(_t * 4.0) != int((_t - dt) * 4.0) else _last_turn
	_last_turn = turn
	var d := 0.0
	if turn != Vector2.INF:
		var v := turn - Vector2(tank_pos.x, tank_pos.z)
		d = angle_difference(tank_yaw, atan2(-v.x, -v.y))
	inner.lamps.drv_sig_stop.visible = turn == Vector2.INF
	inner.lamps.drv_sig_fwd.visible = turn != Vector2.INF and absf(d) < 0.4
	inner.lamps.drv_sig_left.visible = turn != Vector2.INF and d >= 0.4
	inner.lamps.drv_sig_right.visible = turn != Vector2.INF and d <= -0.4
	inner.breech_shell.visible = chamber > 0
	inner.breech_door.position.y = lerpf(inner.breech_door.position.y, 1.55 if breech > 0 else 1.30, 1.0 - exp(-14.0 * dt))
	_carry(dt)
	inner.ammo_label.text = "PERF %02d EXPL %02d" % [ap, he]
	inner.furnace_door.rotation.y = PI + (1.5 if fire_heat < 0.5 else 0.7)
	for i in leaks.size():
		inner.leak_fx[i].emitting = leaks[i]
	# lamps gutter after a hit
	if flick > 0.0:
		var on := float(sin(_t * 47.0) * sin(_t * 31.0) > 0.1)
		inner.bulb.light_energy *= on * 0.8
		inner.alarm_light.light_energy = maxf(inner.alarm_light.light_energy, 1.6 * (1.0 - on))
	# a dying tank smokes and spits sparks
	_spark_t -= dt
	if _spark_t <= 0.0 and hull < 62.0 and state != "cut":
		_spark_t = lerpf(0.35, 2.4, hull / 62.0)
		var at := Vector3(randf_range(-2.0, 2.0), randf_range(1.5, 2.2), randf_range(-2.6, 0.5))
		_in_burst(at, 7, [Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.15, 1), Color(0.6, 0.1, 0, 0)], 0.5, 1.0, 3.5, 0.02, 0.05, Vector3(0, -7, 0), "halo", true)
		_in_burst(at, 5, [Color(0.08, 0.07, 0.065, 0.5), Color(0.08, 0.07, 0.065, 0.35), Color(0.06, 0.05, 0.05, 0)], 2.6, 0.1, 0.5, 0.25, 0.7, Vector3(0, 0.15, 0), "puff", false)
	_work(dt)
	for a in avatars:
		var av: Avatar = avatars[a]
		var talking: bool = not voice.now.is_empty() and voice.now[0] == a
		av.target_pitch = (0.10 * sin(_t * 13.0) if talking else 0.03 * sin(_t * 1.3 + av.position.x)) - shake * 0.5
		av.update_anim(dt)
		av.body.rotation.z = shake * 0.22 * sin(_t * 23.0 + av.position.z * 3.0)

var _last_turn := Vector2.INF
var close_on := ""  # whose face the camera is on this frame


## Everybody's hands on their own controls.
func _work(_dt: float) -> void:
	if avatars.is_empty():
		return
	var back := inner.global_transform.affine_inverse()
	var on := func(n: Node3D, p: Vector3) -> Vector3: return back * (n.global_transform * p)
	avatars.mot.hands = [on.call(inner.lever_l, Vector3(0, 0.70, 0.03)), on.call(inner.lever_r, Vector3(0, 0.70, 0.03))]
	_loader_body(on)
	_gunner_hands(on)
	var out := cap_mode > 0
	avatars.cap.target_pos = STAND.cap + (Vector3(0, 0.95, -0.1) if out else Vector3.ZERO)
	avatars.cap.seated = not out
	if close_on == "cap" or out:
		avatars.cap.hands = [Vector3.INF, Vector3.INF]
	else:
		avatars.cap.hands = [on.call(inner.peri_tube, Vector3(-0.25, -0.2, 0.03)), on.call(inner.peri_tube, Vector3(0.25, -0.2, 0.03))]
		avatars.cap.look_yaw = clampf(wrapf(peri_yaw - tank_yaw, -PI, PI), -0.9, 0.9)
	if close_on != "ati":
		avatars.ati.look_yaw = 0.0
	if close_on != "fog":
		avatars.fog.look_yaw = 0.0
	if close_on != "mot":
		avatars.mot.look_yaw = clampf((input_r - input_l) * 0.3, -0.4, 0.4)
	close_on = ""


## Traverse and elevation, or the next round: rack behind him, breech on his left.
func _gunner_hands(on: Callable) -> void:
	var a: Avatar = avatars.ati
	var lh: Vector3 = on.call(inner.wheel_trav, Vector3(0.215, 0, 0.09))
	var rh: Vector3 = on.call(inner.wheel_elev, Vector3(0.18, 0, 0.09))
	if ati_gun == 1:
		lh = on.call(inner.coax, Vector3(0, -0.10, 0.56))
	a.hands = [lh, rh]


## At the bow gun, or on her feet behind the cannon with a shell in her arms.
func _loader_body(on: Callable) -> void:
	var a: Avatar = avatars.fog
	a.seated = not fog_up
	a.target_pos = LOAD_AT if fog_up else STAND.fog
	var item := ["", "AP", "HE"][arm_shell] as String
	if item != _in_hand:
		_in_hand = item
		a.set_held(item)
	if not fog_up:
		a.target_yaw = 0.0
		a.hands = [on.call(inner.bow_in, Vector3(-0.09, -0.02, 0.42)), on.call(inner.bow_in, Vector3(0, -0.10, 0.60))]
	elif arm_shell > 0:
		a.target_yaw = 0.46
		a.hands = [Vector3.INF, Vector3.INF]
	elif chamber > 0 or breech > 0:
		a.target_yaw = 0.46
		a.hands = [on.call(inner.breech_door, Vector3(0.10, 0, 0.08)), on.call(inner.breech_door, Vector3(0.36, 0, 0.04))]
	else:
		a.target_yaw = -1.2
		var y := 0.95 if want_shell == 1 else 1.40
		a.hands = [Vector3(2.2, y, 0.55), Vector3(2.2, y, 0.95)]


## The loader's own view of the shell she is carrying.
func _carry(_dt: float) -> void:
	if _armful == null:
		_armful = Node3D.new()
		cam.add_child(_armful)
		_armful.position = Vector3(0.02, -0.25, -0.62)
		for he_ in [false, true]:
			var m := TankInt.shell_kit(he_).instance(_armful, false, 2)
			m.rotation = Vector3(0, -PI * 0.5 - 0.12, 0)
		var k := Kit.new(8, Kit.T_LEATHER, 2.2, 0.006)
		for s in [-1, 1]:
			var w := Vector3(s * 0.16, -0.09, 0.10 - s * 0.07)
			k.ball(Kit.xf(w, Vector3(0, 0, s * 0.5)), Vector3(0.055, 0.07, 0.075), Color(0.24, 0.16, 0.11), 8, 5)
			for f in 4:
				k.pipe([w + Vector3(0, 0.02, -0.05 + f * 0.028), w + Vector3(-s * 0.04, 0.0, -0.05 + f * 0.028), w + Vector3(-s * 0.075, 0.04, -0.05 + f * 0.028)], 0.016, Color(0.22, 0.15, 0.10), 5)
			k.tex = Kit.T_CLOTH
			k.pipe([w + Vector3(s * 0.01, -0.02, 0.04), w + Vector3(s * 0.12, -0.16, 0.30)], 0.065, Color(0.36, 0.30, 0.22), 8)
			k.tex = Kit.T_LEATHER
		k.instance(_armful, false, 2)
	_armful.visible = arm_shell > 0 and my_post == "fog" and fog_up and state == "play"
	_armful.get_child(0).visible = arm_shell == 1
	_armful.get_child(1).visible = arm_shell == 2
	_armful.position.y = -0.25 + 0.008 * sin(_t * 3.0) - maxf(load_busy, 0.0) * 0.25

var _armful: Node3D

var _in_hand := ""


func _in_burst(at: Vector3, n: int, ramp: Array, life: float, v0: float, v1: float, s0: float, s1: float, grav: Vector3, tex: String, add: bool) -> void:
	var p := Fx._burst(inner, at, n, life, Vector3.UP, 80, v0, v1, s0, s1, grav, ramp, tex, add)
	p.layers = 2


func _dust(n: int) -> void:
	for i in n:
		_in_burst(Vector3(randf_range(-1.8, 1.8), 2.35, randf_range(-2.4, 2.2)), 9, [Color(0.30, 0.24, 0.18, 0.55), Color(0.26, 0.21, 0.16, 0.4), Color(0.2, 0.16, 0.12, 0)], 1.5, 0.05, 0.4, 0.05, 0.22, Vector3(0, -1.6, 0), "puff", false)


## A blow lands on the hull: everyone inside sees where, hears it and rattles.
func _feel_hit(ang: float, amount: float, burning: int) -> void:
	var f := clampf(amount / 14.0, 0.2, 1.0)
	shake = maxf(shake, 0.45 + f if burning == 0 else 0.3)
	flick = maxf(flick, 0.35 + f * 0.9)
	hurt_dir.append([ang, 1.3])
	if burning == 0:
		Sfx.play("hull_hit", 0.7 + 0.4 * f, 1.0 - 0.2 * f)
		_deaf = maxf(_deaf, f)
		_dust(3 + int(f * 3))
	else:
		Sfx.play("scrape", 0.5, 1.5)
	# where that is on the inside wall
	var d := Vector2(-sin(ang), -cos(ang))
	var k := minf(2.2 / maxf(absf(d.x), 0.01), (2.75 if d.y < 0 else 1.7) / maxf(absf(d.y), 0.01))
	var at := Vector3(d.x * k, randf_range(1.25, 1.95), d.y * k)
	var inward := Vector3(-d.x, 0, -d.y)
	var p := Fx._burst(inner, at, 16 + int(f * 20), 0.7, (inward + Vector3(0, 0.3, 0)).normalized(), 38, 2.5, 7.0, 0.02, 0.06, Vector3(0, -8, 0), [Color(1, 0.95, 0.7, 1), Color(1, 0.5, 0.12, 1), Color(0.6, 0.08, 0, 0)], "halo", true)
	p.layers = 2
	_in_burst(at + inward * 0.15, 9, [Color(0.16, 0.14, 0.13, 0.7), Color(0.12, 0.11, 0.10, 0.45), Color(0.1, 0.09, 0.08, 0)], 2.2, 0.2, 1.0, 0.25, 0.7, Vector3(0, 0.25, 0), "puff", false)
	var l := OmniLight3D.new()
	inner.add_child(l)
	l.position = at + inward * 0.3
	l.light_color = Color(1.0, 0.5, 0.2)
	l.light_energy = 4.0 * f + 1.5
	l.omni_range = 3.2
	l.light_cull_mask = 2
	l.layers = 2
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.7)
	tw.tween_callback(l.queue_free)
	if amount < 4.0 and burning == 0:
		return
	# a red-hot dent that cools and stays
	var kit := Kit.new(randi() % 999)
	kit.lathe(Transform3D(Basis(Quaternion(Vector3.UP, inward)), Vector3.ZERO), [Vector2(0.0, 0.10), Vector2(0.05, 0.07), Vector2(0.10, 0.03), Vector2(0.15, 0.0)], 7, Color(1.0, 0.45, 0.12))
	var mi: MeshInstance3D = kit.instance(inner, true, 2)
	mi.position = at
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.40, 0.11, 0.02)
	mi.material_override = m
	var tw2 := mi.create_tween()
	tw2.tween_property(m, "albedo_color", Color(0.16, 0.02, 0.005), 2.5)
	tw2.tween_property(m, "albedo_color", Color(0.018, 0.012, 0.010), 5.0)
	_wounds.append(mi)
	if _wounds.size() > 14:
		_wounds.pop_front().queue_free()

var _deaf := 0.0


func _seat_avatars(snap: bool) -> void:
	for p in POSTS:
		var a: Avatar = avatars[p]
		a.target_pos = STAND[p]
		a.target_yaw = 0.0
		a.look_yaw = 0.0
		a.hands = [Vector3.INF, Vector3.INF]
		a.set_held("")
		a.seated = true
		if snap:
			a.position = a.target_pos
			a.rotation.y = a.target_yaw
		a.visible = p != my_post


func _eye() -> Vector3:
	if my_post == "fog" and _rise > 0.0:
		var f := smoothstep(0.0, 1.0, _rise)
		return TankInt.SEATS.bow.eye.lerp(LOAD_EYE, f) + Vector3(-0.35, 0, 0.0) * sin(f * PI)
	return TankInt.SEATS[SEAT[my_post]].eye


func _camera(dt: float) -> void:
	var want := 1.0 if eye_in and state == "play" and not (my_post == "fog" and fog_up) else 0.0
	_rise = move_toward(_rise, 1.0 if fog_up else 0.0, dt / 0.6)
	if _rise > 0.0 and my_post == "fog":
		want = 0.0
		_guide_t -= dt
		if _guide_t > 0.0:
			look_yaw = lerp_angle(look_yaw, _guide.x, 1.0 - exp(-8.0 * dt))
			look_pitch = lerpf(look_pitch, _guide.y, 1.0 - exp(-8.0 * dt))
	lean = move_toward(lean, want, dt / 0.38)
	var jolt := Vector3(sin(_t * 61.0), cos(_t * 53.0), sin(_t * 47.0)) * shake
	var c: ShaderMaterial = view[0].material
	c.set_shader_parameter("danger", clampf(1.0 - hull / 45.0, 0.0, 1.0) * (0.7 + 0.3 * sin(_t * 4.0)))
	if lean >= 1.0:
		var how := optic_mode()
		var node: Node3D = {"visor": ext.cam_visor, "scope": ext.cam_scope, "coax": ext.cam_mg, "peri": ext.cam_peri, "rifle": ext.cam_hatch, "bino": ext.cam_hatch, "port": ext.cam_bow}[how]
		cam.global_transform = node.global_transform
		cam.rotation += jolt * 0.022
		cam.fov = {"visor": 64.0, "scope": 27.0, "coax": 50.0, "peri": 44.0, "rifle": 62.0, "bino": 13.0, "port": 54.0}[how]
		if optic.mode != how:
			optic.mode = how
		optic.heading = -cam.global_rotation.y
		optic.dist = _range_ahead() if my_post != "mot" else 0.0
		optic.pressure = pressure
		Look.set_mode(cam, view[0], false)
		inner.visor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		inner.map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	optic.mode = ""
	inner.visor_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	inner.map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	inner.visor_cam.global_transform = ext.cam_visor.global_transform
	Look.set_mode(cam, view[0], true)
	var pos := inner.position + _eye()
	var rot := Vector3(look_pitch, look_yaw, 0)
	var fov := 72.0
	if lean > 0.0:
		var f := smoothstep(0.0, 1.0, lean)
		var target: Vector3 = inner.ctl[EYE_CTL[my_post]].global_position
		var dir := (target - pos).normalized()
		var tr := Vector3(asin(clampf(dir.y, -1, 1)), atan2(-dir.x, -dir.z), 0)
		pos = pos.lerp(target - dir * 0.16, f)
		rot = Vector3(lerpf(rot.x, tr.x, f), lerp_angle(rot.y, tr.y, f), 0)
		fov = lerpf(72.0, 46.0, f)
	var rough := clampf(absf(tank_speed) / 5.0, 0.0, 1.0)
	cam.global_position = pos + jolt * 0.045 + Vector3(sin(_t * 17.0), sin(_t * 23.0), 0) * 0.003 * rough
	cam.global_rotation = rot + jolt * 0.035
	cam.fov = fov


## Which glass, or which gun, this phone is looking along.
func optic_mode() -> String:
	match my_post:
		"mot":
			return "visor"
		"ati":
			return "coax" if ati_gun == 1 else "scope"
		"fog":
			return "port"
	return ["peri", "rifle", "bino"][cap_mode]


func _range_ahead() -> float:
	var o := cam.global_position
	var d := -cam.global_basis.z
	var s := 3.0
	while s < 300.0:
		var p := o + d * s
		if City.solid(p):
			return s
		for e in combat.enemies.values():
			if e.state != Combat.DEAD and p.distance_to(e.pos + Vector3(0, 13.0 if e.type == Combat.WALKER else 1.2, 0)) < 2.5:
				return s
		s += 2.0
	return 300.0


func _sounds(dt: float) -> void:
	_deaf = maxf(0.0, _deaf - dt * 0.45)
	var outside = lean >= 1.0 or state == "cut" and shot >= 0 and shots[shot][0] != "crew"
	Sfx.muffle(lerpf(9000.0 if outside else 1500.0, 260.0, sqrt(_deaf)))
	var duck := 0.55 if not voice.now.is_empty() else 1.0
	var on := 0.0 if state in ["load", "done"] else 1.0
	var effort := clampf((absf(input_l) + absf(input_r)) * 0.5, 0.0, 1.0)
	Sfx.loop("engine", (0.20 + 0.30 * effort) * duck * on, 0.75 + 0.55 * clampf(absf(tank_speed) / 5.0, 0, 1) + 0.1 * effort)
	Sfx.loop("tracks", 0.42 * clampf(absf(tank_speed) / 4.0, 0.0, 1.0) * duck * on, 0.7 + absf(tank_speed) * 0.09)
	Sfx.loop("wind", (0.24 if outside else 0.05) * on)
	Sfx.loop("furnace", (0.05 if outside else 0.2) * duck * on)
	Sfx.loop("hiss", (0.3 if true in leaks else 0.0) * duck * on)
	Sfx.loop("alarm", (0.22 if hull < 30.0 and state == "play" else 0.0) * duck)
	var dread := 0.0
	for e in combat.enemies.values():
		if e.type == Combat.WALKER and e.state != Combat.DEAD:
			dread = maxf(dread, clampf(1.3 - e.pos.distance_to(tank_pos) / 120.0, 0.0, 1.0))
	Sfx.loop("drone", (0.15 + 0.4 * dread) * on)
	Sfx.loop("front", war.level * (0.62 if outside else 0.26) * duck * on)


# ================================================================ cutscene
func _begin_cut(list: Array, after: String) -> void:
	shots = list
	_after = after
	shot = -1
	state = "cut"
	optic.mode = ""
	combat.clear_all()
	war.clear()
	war.set_scene(0, 0, 0.0)
	cap_mode = 0
	ati_gun = 0
	_reset_gun()
	_next_shot()


func _next_shot() -> void:
	shot += 1
	if shot >= shots.size():
		_end_cut()
		return
	shot_t = 0.0
	_cut_line = 1
	_cut_next = 0.35
	shot_len = 0.9
	for l in shots[shot].slice(1):
		shot_len += Voice.length(l[0], l[1]) + 0.28
	shot_len = maxf(shot_len, 5.4 if shots[shot][0] == "fall" else 3.6)
	combat.clear_all()
	tank_yaw = 0.0
	tank_speed = 0.0
	tank_pos = City.at(18, 30)
	input_l = 0.0
	input_r = 0.0
	war.clear()
	war.set_scene(0, 0, 0.0)
	match shots[shot][0]:
		"war", "fall":
			# the crew's side of the line going forward
			war.set_scene(20, 2, 0.9)
			war._front = Vector2(0, -1)
			war._head = Vector2(0, -1)
			for i in 15:
				war.men[-i - 1] = war._man(-i - 1, City.at(18 + (i % 5 - 2) * 4.2 + sin(i * 2.1) * 1.5, 32 - (i / 5) * 6.0 + cos(i * 1.7) * 2.0))
			for i in 2:
				war._enter(i)
				war.tanks[i].pos = City.at(18 + War.SPOT[i].x * 0.7, 26 - i * 7)
			if shots[shot][0] == "fall":
				war.plane_down(58.0, 1.7)
		"giant":
			var id := combat.spawn_walker(City.at(18, -62 + 12 * (shot % 2)))
			combat.enemies[id].yaw = PI
			combat.enemies[id].ax = PI
			tank_pos = City.at(18, 66)
		"creatures":
			for i in 5:
				var id := combat._add(Combat.CREATURE, City.at(15.5 + (i * 2.3 if i < 3 else i * 1.1), -14 - i * 3.4), PI, [0, 0, 2, 0, 1][i])
				combat.enemies[id].state = Combat.RUN
			tank_pos = City.at(18, 66)
		"gun":
			combat._add(Combat.TURRET, City.at(20.5, -14), PI)
			tank_pos = City.at(18, 66)
		"street":
			tank_pos = City.at(18, 66)
	_place_ext(0.0)


func _run_cut(dt: float) -> void:
	shot_t += dt
	var s: Array = shots[shot]
	if _cut_line < s.size() and shot_t >= _cut_next:
		var l: Array = s[_cut_line]
		voice.hush()
		voice._start(l[0], l[1], true)
		_cut_next = shot_t + Voice.length(l[0], l[1]) + 0.28
		_cut_line += 1
	var f := shot_t / shot_len
	var inside: bool = s[0] == "crew"
	var x := -1.0 if shot % 2 else 1.0
	match s[0]:
		"street":
			cam.position = City.at(18 + 2.6 * x, lerpf(46, 36, f), lerpf(1.7, 3.4, f))
			cam.look_at(City.at(18 - 14 * x, -150, lerpf(12.0, 7.0, f)))
			cam.fov = 58
		"giant":
			for e in combat.enemies.values():
				e.vel = Vector3(0, 0, 3.0)
				e.pos = City.at(e.pos.x, e.pos.z + 3.0 * dt)
				e.ax = PI + 0.5 * sin(shot_t * 0.9)
				e.ay = -0.35
				cam.position = City.at(18 + 4.4 * x, -12, 1.5)
				cam.look_at(Vector3(e.pos.x, e.pos.y + lerpf(7.0, 11.0, f), e.pos.z))
			cam.fov = 62
		"creatures":
			for e in combat.enemies.values():
				e.vel = Vector3(0, 0, 4.4)
				e.pos = City.at(e.pos.x, e.pos.z + 4.4 * dt)
			cam.position = City.at(18 + 3.2 * x, lerpf(2, 6, f), 1.0)
			cam.look_at(City.at(18, -8, 1.4))
			cam.fov = 55
		"gun":
			for e in combat.enemies.values():
				e.yaw = PI + 0.5 * sin(shot_t * 0.5)
			cam.position = City.at(18 - 2.0 * x, lerpf(-3.5, -5.5, f), 1.2)
			cam.look_at(City.at(20.5, -14, 3.0))
			cam.fov = 58
		"war", "fall":
			tank_speed = 2.4
			tank_pos.z -= tank_speed * dt
			_settle(dt)
			goal = Vector2(18, -300)
			war.step(dt)
			if s[0] == "war":
				cam.position = City.at(18 + 9.5 * x, tank_pos.z - 13.0, lerpf(1.5, 2.6, f))
				cam.look_at(City.at(18 - 3.0 * x, tank_pos.z + 2.0, 1.6))
				cam.fov = 60
			else:
				cam.position = City.at(18 + 5.0 * x, tank_pos.z + 9.0, 4.2)
				cam.look_at(City.at(18, tank_pos.z - 50.0, lerpf(26.0, 6.0, smoothstep(0.1, 0.75, f))))
				cam.fov = 66
			cam.rotation += Vector3(sin(_t * 61.0), cos(_t * 53.0), 0) * shake * 0.02
		"tank":
			tank_speed = 2.6
			input_l = 0.6
			input_r = 0.6
			tank_pos.z -= tank_speed * dt
			_settle(dt)
			cam.position = City.at(tank_pos.x + lerpf(4.8, 3.4, f) * x, tank_pos.z - 7.6, lerpf(1.0, 2.0, f))
			cam.look_at(tank_pos + Vector3(0, 1.9, 0))
			cam.fov = 54
		"crew":
			_crew_shot(f)
	_place_ext(dt)
	combat.render(dt)
	war.render(dt)
	_cabin(dt)
	inner.visor_cam.global_transform = ext.cam_visor.global_transform
	Look.set_mode(cam, view[0], inside)
	if shot_t >= shot_len:
		_next_shot()


## Whoever speaks gets the close-up.
func _crew_shot(f: float) -> void:
	var who := "" if voice.now.is_empty() else str(voice.now[0])
	if who == "":
		who = _last_face
	_last_face = who
	for p in POSTS:
		avatars[p].visible = true
		avatars[p].seated = true
	if who == "rad":
		cam.global_position = inner.position + Vector3(0.35 + 0.1 * f, 1.95, -1.75)
		cam.look_at(inner.position + Vector3(-0.75, 1.75, 1.3))
		cam.fov = 74
	else:
		face_cam(who, 0.10 if shot % 2 else 0.0, 46 - 4 * f)


## Close on one of the crew, at work in their own place.
func face_cam(who: String, side: float, fov: float) -> void:
	close_on = who
	var a: Avatar = avatars[who]
	var at: Vector3 = inner.to_local(a.head.global_position) + Vector3(0, 0.12, 0)
	var eye: Vector3 = FACE[who] + Vector3(side, side * 0.3, 0)
	a.look_yaw = clampf(angle_difference(a.rotation.y, atan2(-(eye.x - at.x), -(eye.z - at.z))) * 0.92, -1.15, 1.15)
	cam.global_position = inner.position + eye + Vector3(0.03 * sin(_t * 0.7), 0.01 * sin(_t * 1.9), 0)
	cam.look_at(inner.position + at)
	cam.fov = fov

var _last_face := "cap"


func _end_cut() -> void:
	voice.hush()
	combat.clear_all()
	war.clear()
	war.set_scene(0, 0, 0.0)
	if _after == "over":
		state = "done"
		over.emit(true)
		return
	tank_pos = City.at(City.START.x, City.START.z)
	tank_yaw = 0.0
	tank_speed = 0.0
	input_l = 0.0
	input_r = 0.0
	gun_pitch = -0.05
	state = "play"
	_first_look()
	title_t = 0.0
	checkpoint()
	_seat_avatars(true)
	lean = 0.0
	eye_in = true
