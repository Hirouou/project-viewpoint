extends SceneTree
## Combat without the game around it: a scripted crew drives and shoots so the
## enemy brains can be measured and filmed.
##   godot --headless --path . -s tools/battle.gd -- stats <seed> <seconds> [idle]
##   godot --path . ... -s tools/battle.gd -- film <scene> <outdir>

class Crew extends Node:
	var tank_pos := City.START
	var tank_yaw := 0.0
	var tank_speed := 0.0
	var yaw_rate := 0.0
	var turret_yaw := 0.0
	var hull := 100.0
	var damage := {}
	var marks := []
	var city: City
	var combat: Combat
	var ext: TankExt
	var log_ := {}
	func heard(n: String, p: Vector3) -> void:
		marks.append([now, n, p.distance_to(tank_pos), 0])
	func crew_count() -> int: return 3
	func hull_damage(a: float, loud: bool, _p := Vector3.INF) -> void:
		hull -= a
		damage[loud] = damage.get(loud, 0.0) + a
	func tank_hit(_p: Vector3) -> void:
		hull_damage(9.0, true)
	var now := 0.0
	func event(n: String, a: Array) -> void:
		var at: Vector3 = a[0] if a.size() > 0 and a[0] is Vector3 else tank_pos
		marks.append([now, n, at.distance_to(tank_pos), a[2] if n == "shell" else (a[1] if n in ["boom", "mg", "enemy_die"] else 0)])
		log_[n] = log_.get(n, 0) + 1
		if n == "mg" and ext:
			ext.mg_kick()
			Fx.tracer(combat, ext.mg_muzzle.global_position, a[0])
			if a[1] == 1:
				Fx.blood(combat, a[0], Vector3.UP, 6)
			else:
				Fx.sparks(combat, a[0], 5)
		combat.on_event(n, a)

var mode := "stats"
var crew := Crew.new()
var combat: Combat
var city: City
var t := 0.0
var limit := 120.0
var idle := false
var grid := AStar2D.new()
var peri := 0.0
var peri_pitch := 0.0
var reload := 3.0
var frame := 0
var phases := {}
var bad := 0
# filming
var scene := ""
var out := ""
var view: Array
var cam: Camera3D
var optic: Optic
var giant := 0

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	mode = a[0]
	var seed_ := 7
	if mode == "stats":
		seed_ = int(a[1])
		limit = float(a[2])
		idle = a.size() > 3
	else:
		scene = a[1]
		out = a[2]

func _setup() -> void:
	var root: Node = get_root()
	if mode == "film":
		view = Look.make_view(get_root())
		root = Node3D.new()
		view[1].add_child(root)
		Look.make_sun(root)
		optic = Optic.new()
		get_root().add_child(optic)
	city = City.new(7 if mode == "film" else int(OS.get_cmdline_user_args()[1]))
	crew.city = city
	get_root().add_child(crew)
	combat = Combat.new()
	root.add_child(combat)
	crew.combat = combat
	combat.setup(crew, city)
	combat.rng.seed = 5
	var closed := {}
	for s in city.blocked:
		closed[[s[0], s[1]]] = true
	for i in city.street_nodes.size():
		grid.add_point(i, city.street_nodes[i])
	for i in city.street_nodes.size():
		for j in range(i + 1, city.street_nodes.size()):
			var p: Vector2 = city.street_nodes[i]
			var q: Vector2 = city.street_nodes[j]
			if p.distance_to(q) < City.CELL + 1 and not closed.has([p, q]) and not closed.has([q, p]):
				grid.connect_points(i, j)
	if mode == "film":
		city.build(root)
		crew.ext = TankExt.new()
		root.add_child(crew.ext)
		Look.make_snow(crew.ext)
		cam = Camera3D.new()
		root.add_child(cam)
		Look.add_ssao(cam)
		combat.spawn_enabled = false
		_stage()

func _drive(dt: float) -> void:
	var here := Vector2(crew.tank_pos.x, crew.tank_pos.z)
	var goal := Vector2(18, -558)
	var path := grid.get_point_path(grid.get_closest_point(here), grid.get_closest_point(goal))
	var aim := goal
	for p in path:
		if p.distance_to(here) > 5.0:
			aim = p
			if path.size() > 1 and p == path[0] and City.sees(here, path[1], 2.0):
				aim = path[1]
			break
	var v := aim - here
	var want := atan2(-v.x, -v.y)
	var diff := angle_difference(crew.tank_yaw, want)
	crew.yaw_rate = clampf(diff * 1.5, -0.6, 0.6)
	# shake clingers off
	for e in combat.enemies.values():
		if e.type == 0 and e.state == Combat.CLING and fmod(t, 9.0) > 6.5:
			crew.yaw_rate = 0.6
	crew.tank_yaw += crew.yaw_rate * dt
	crew.tank_speed = move_toward(crew.tank_speed, 0.0 if idle else (4.5 if absf(diff) < 0.5 else 1.0), 2.0 * dt)
	crew.tank_pos += Vector3(-sin(crew.tank_yaw), 0, -cos(crew.tank_yaw)) * crew.tank_speed * dt

func _shoot(dt: float) -> void:
	# cannon: slow turret, prefers the big things
	var o := crew.tank_pos + Vector3(0, 2.5, 0)
	var best := {}
	var bs := INF
	var near := {}
	var ns := INF
	for e in combat.enemies.values():
		if e.state == Combat.DEAD:
			continue
		var d: float = e.pos.distance_to(crew.tank_pos)
		if d > 90 or not City.sees(Vector2(o.x, o.z), Vector2(e.pos.x, e.pos.z)) and e.type != Combat.TURRET or e.state == Combat.CLING:
			continue
		var s := d - (60 if e.type == Combat.WALKER else 0) - (20 if e.type == Combat.TURRET else 0)
		if s < bs:
			bs = s
			best = e
		if e.type == Combat.CREATURE and d < ns and d < (22.0 if e.state == Combat.LURK else 50.0) and absf(angle_difference(peri, atan2(-(e.pos.x - o.x), -(e.pos.z - o.z)))) < 1.0:
			ns = d
			near = e
	reload -= dt
	if not best.is_empty():
		var tgt: Vector3 = Combat.eye_of(best) if best.type == Combat.WALKER else best.pos + Vector3(0, 1.0 if best.type == 0 else 2.6, 0)
		var v := tgt - o
		var want := atan2(-v.x, -v.z) - crew.tank_yaw
		var df := angle_difference(crew.turret_yaw, want)
		crew.turret_yaw += clampf(df, -0.55 * dt, 0.55 * dt)
		if absf(df) < 0.02 and reload < 0.0 and v.length() > 7.0:
			reload = 7.0
			var fl := v.length() / 95.0
			var err := v.length() * 0.012
			var vel := (v + Vector3(randf_range(-err, err), randf_range(-err, err), randf_range(-err, err))) / fl + Vector3(0, 0.5 * 9.8 * 0.4 * fl, 0)
			combat.spawn_shell(o + v.normalized() * 5.0, vel, 0 if best.type != 0 else 1, 0)
			if crew.ext:
				crew.ext.recoil()
	if near.is_empty():
		peri += dt * 0.7
	else:
		var from := crew.tank_pos + Vector3(-0.1, 3.4, 0)
		var v: Vector3 = near.pos + near.vel * 0.05 + Vector3(0, 0.9, 0) - from
		var want := atan2(-v.x, -v.z)
		peri += clampf(angle_difference(peri, want), -1.8 * dt, 1.8 * dt)
		peri_pitch = atan2(v.y, Vector2(v.x, v.z).length())
		if absf(angle_difference(peri, want)) < 0.05 and v.length() < 55.0 and (combat.mg_heat < 0.8 or v.length() < 14):
			combat.fire_mg(from, Basis.from_euler(Vector3(peri_pitch + sin(t * 2.3) * 0.025, peri + sin(t * 1.7) * 0.05, 0)) * Vector3.FORWARD)
	if combat.mg_ammo <= 0:
		combat.load_belt()

func _process(_d: float) -> bool:
	if combat == null:
		_setup()
		return false
	if mode == "film":
		return _film()
	var dt := 1.0 / 30.0
	for i in 30:
		t += dt
		_drive(dt)
		_shoot(dt)
		combat.host_update(dt)
		for p in combat.packs.values():
			phases[p.phase] = phases.get(p.phase, 0) + 1
		for e in combat.enemies.values():
			if e.type != Combat.TURRET and e.state != Combat.DEAD and e.state != Combat.CLING and City.block_at(e.pos.x, e.pos.z, -0.3):
				bad += 1
			if is_nan(e.pos.x):
				bad += 1000
	if t > limit:
		print("seed ", OS.get_cmdline_user_args()[1], " idle ", idle, " z ", int(crew.tank_pos.z), " hull ", int(crew.hull), " quiet/loud ", crew.damage, " in-wall ", bad)
		print("  ", combat.stats)
		print("  phases ", phases, " events ", crew.log_)
		return true
	return false

func _stage() -> void:
	combat.enemies.clear()
	crew.tank_pos = Vector3(18, 0, 6)
	match scene:
		"metralhadora":
			var pid := combat.spawn_pack(Vector3(19, 0, -24), 6)
			combat.packs[pid].phase = "assault"
			combat.packs[pid].plan_t = 1.0
			peri = 0.25
			var p2 := combat.spawn_pack(Vector3(15, 0, -44), 5)
			combat.packs[p2].phase = "assault"
		"gigante", "raio":
			giant = combat.spawn_walker(Vector3(18, 0, -54))
			var e: Dictionary = combat.enemies[giant]
			e.state = Combat.W_HUNT
			e.yaw = PI
			e.ax = PI
			e.cool = 2.2
			e.seen = crew.tank_pos
			if scene == "raio":
				e.cool = 0.3
		"mira":
			giant = combat.spawn_walker(Vector3(17, 0, -46))
			var e: Dictionary = combat.enemies[giant]
			e.state = Combat.W_HUNT
			e.yaw = PI
			e.ax = PI
			e.hp = 5.0
			e.cool = 0.4
		"emboscada":
			var pid := combat.spawn_pack(Vector3(21, 0, -20), 6)
			combat.packs[pid].phase = "assault"
			crew.turret_yaw = 1.5

func _film() -> bool:
	frame += 1
	var n: int = {"metralhadora": 130, "gigante": 150, "raio": 110, "mira": 130, "emboscada": 120}[scene]
	if frame > n:
		var f := FileAccess.open("%s/%s.json" % [out, scene], FileAccess.WRITE)
		f.store_string(JSON.stringify(crew.marks))
		return true
	var dt := 0.05
	t += dt
	crew.now = t
	match scene:
		"metralhadora":
			crew.tank_speed = 1.5
			_gunner_only(dt)
		"gigante":
			crew.tank_speed = 1.0 if t < 3.0 else -2.0
		"raio":
			crew.tank_speed = move_toward(crew.tank_speed, -3.5, dt * 1.5)
			crew.turret_yaw = 0.1
		"emboscada":
			crew.tank_speed = 2.5
		"mira":
			var e: Dictionary = combat.enemies.get(giant, {})
			if not e.is_empty() and e.state != Combat.DEAD:
				var v := Combat.eye_of(e) - (crew.tank_pos + Vector3(0, 2.4, 0))
				var w := atan2(-v.x, -v.z)
				crew.turret_yaw = lerp_angle(crew.turret_yaw, w + 0.03 * sin(t * 1.4), 0.12)
				peri_pitch = lerpf(peri_pitch, atan2(v.y, Vector2(v.x, v.z).length()), 0.12)
				if frame == 62:
					crew.ext.recoil()
					var o := crew.tank_pos + Vector3(0, 2.4, 0) + v.normalized() * 5.0
					var u := Combat.eye_of(e) - o
					var fl := u.length() / 95.0
					combat.spawn_shell(o, u / fl + Vector3(0, 0.5 * 9.8 * 0.4 * fl, 0), 0, 0)
	crew.tank_yaw += crew.yaw_rate * dt
	crew.tank_pos.z -= crew.tank_speed * dt
	for i in 2:
		combat.host_update(dt / 2)
	combat.render(dt)
	var x := crew.ext
	x.position = crew.tank_pos + Vector3(0, 0.03 * sin(t * 9.0), 0)
	x.rotation = Vector3(0.008 * sin(t * 5.3), crew.tank_yaw, 0.009 * sin(t * 4.1))
	x.animate(crew.tank_speed, 0.0, crew.turret_yaw, peri_pitch if scene == "mira" else 0.03, peri - crew.tank_yaw - crew.turret_yaw, 0.7, dt, peri_pitch if scene != "mira" else 0.0)
	var node: Node3D = null
	match scene:
		"metralhadora":
			node = x.cam_peri
			optic.mode = "peri"
			cam.fov = 38
		"gigante":
			node = x.cam_visor
			optic.mode = "visor"
			cam.fov = 66
		"mira":
			node = x.cam_scope
			optic.mode = "scope"
			cam.fov = 26
		"raio":
			cam.position = crew.tank_pos + Vector3(4.6, 1.5, 9.5)
			cam.look_at(crew.tank_pos + Vector3(0, 4.6, -14))
			cam.fov = 62
		"emboscada":
			cam.position = crew.tank_pos + Vector3(3.9, 2.1, -7.6).rotated(Vector3.UP, 0.1 + t * 0.06)
			cam.look_at(crew.tank_pos + Vector3(0, 1.4, -1.5))
			cam.fov = 58
	if node:
		cam.global_transform = node.global_transform
		optic.heading = -cam.global_rotation.y
		optic.dist = crew.tank_pos.distance_to(combat.enemies[giant].pos) if combat.enemies.has(giant) else 40.0
	var kick := 0.0
	for m in crew.marks:
		var age: float = t - m[0]
		if m[1] in ["boom", "stomp", "shell"] and age < 0.5:
			kick += 0.02 * exp(-age * 7.0) * clampf(30.0 / (m[2] + 5.0), 0, 2)
	cam.rotation += Vector3(sin(t * 51.0), cos(t * 43.0), 0) * kick
	Look.set_mode(cam, view[0], false)
	if frame > 1:
		get_root().get_texture().get_image().save_png("%s/%s_%03d.png" % [out, scene, frame])
	return false

func _gunner_only(dt: float) -> void:
	var from := crew.tank_pos + Vector3(-0.1, 3.4, 0)
	var near := {}
	var ns := INF
	for e in combat.enemies.values():
		var d: float = e.pos.distance_to(crew.tank_pos)
		if e.type == 0 and e.state != Combat.DEAD and e.state != Combat.CLING and d < ns:
			ns = d
			near = e
	if near.is_empty():
		return
	var v: Vector3 = near.pos + near.vel * 0.04 + Vector3(0, 0.95, 0) - from
	peri = lerp_angle(peri, atan2(-v.x, -v.z), 0.22)
	peri_pitch = lerpf(peri_pitch, clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.5, 0.2), 0.22)
	if t > 0.9 and fmod(t, 1.5) < 1.15 and not combat.mg_jam:
		combat.fire_mg(from, Basis.from_euler(Vector3(peri_pitch, peri, 0)) * Vector3.FORWARD)
