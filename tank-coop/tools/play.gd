extends "res://scripts/main.gd"
## Plays the real game without hands.
##   godot --headless --fixed-fps 20 res://tools/play.tscn -- auto <mission> <max minutes>
##   godot ... --fixed-fps 20 res://tools/play.tscn -- shots <mission> <outdir> <plan>
## plan: "sec:post:in|out,..." seconds of play time after the cutscene; "cN" = cutscene second N

var a: PackedStringArray
var clock := 0.0
var play := 0.0
var cut := 0.0
var downs := 0
var last_i := -1
var step_t := 0.0
var log_ := []
var plan := []
var prev_state := ""
var tele := 0.0
var low := 100.0
var low_line := 100.0

func _ready() -> void:
	super()
	a = OS.get_cmdline_user_args()
	seed(int(a[1]) + 11)
	if a[0] == "shots":
		for p in a[3].split(","):
			plan.append(p)
	if a[0] == "menu":
		return
	if a[0] == "host":
		Net.my_name = "Dono"
		print("host open ", Net.host())
		Net.choose_post("mot")
		Net.players_changed.connect(func():
			print("host sees ", Net.players)
			if Net.players.size() == 2 and Net.players.values()[1].get("post", "") != "" and game == null and not _going:
				_going = true
				Net.start_game(0))
		return
	if a[0] == "client":
		Net.my_name = "Amigo"
		Net.join("127.0.0.1")
		Net.joined.connect(func(): Net.choose_post(a[2] if a.size() > 2 else "ati"))
		return
	Net.solo()
	Net.start_game(int(a[1]))

func _save() -> void:
	pass

func _mission_over(_w: bool) -> void:
	_report("COMPLETE")

func _report(how: String) -> void:
	print("mission ", int(a[1]) + 1, " ", how, " play min ", snappedf(play / 60.0, 0.1), " cut s ", int(cut), " downs ", downs, " step ", game.mission.i, "/", game.data.steps.size(), " lowest hull ", int(low), " lowest line ", int(low_line), " at ", game.tank_pos.round(), " yaw ", snappedf(game.tank_yaw, 0.1), " route ", game.route(game.mission.goal).slice(0, 3) if game.mission.goal != Vector2.INF else [], " clings ", game.combat.stats.clings, " killed ", game.combat.stats.killed, " beams ", game.combat.stats.beams)
	log_.sort_custom(func(x, y): return x[0] > y[0])
	print("   slowest ", log_.slice(0, 4))
	get_tree().quit()

func _menu_shots() -> void:
	clock += 0.05
	var n := int(round(clock * 20.0))
	if n == 40:
		_snap_png("menu")
	for i in 4:
		if n == 50 + i * 60:
			save_data.post = ["ati", "mot", "cap", "fog"][i]
			_posts()
		elif n == 105 + i * 60:
			_snap_png("post%d" % i)
	if n == 292:
		Net.host()
		Net.choose_post("mot")
		_lobby()
	if n == 340:
		_snap_png("lobby")
		get_tree().quit()


func _process(d: float) -> void:
	super(d)
	if a[0] == "menu":
		_menu_shots()
		return
	if a[0] in ["host", "client"]:
		_net_test(d)
		return
	if game == null:
		return
	var dt := 0.05
	clock += dt
	if game.state == "cut":
		cut += dt
	elif game.state == "play" or game.state == "down":
		play += dt
		step_t += dt
	if game.state == "down" and prev_state != "down":
		downs += 1
	prev_state = game.state
	low = minf(low, game.hull)
	if a[0] == "shots" and game.state == "cut" and cut > 20.0 and not _dbg:
		_dbg = true
		print("DBG cam ", game.cam.position - game.inner.position, " rot ", game.cam.rotation, " fog ", game.avatars.fog.position, " head ", game.inner.to_local(game.avatars.fog.head.global_position), " ati ", game.avatars.ati.position, " cap ", game.avatars.cap.position)
	if game.line >= 0.0:
		low_line = minf(low_line, game.line)
	if a[0] == "demo":
		game.demo = true
		if a.size() > 3:
			# a tour of the posts: "sec:post,sec:post"
			for q in a[3].split(","):
				var w: PackedStringArray = q.split(":")
				if play >= float(w[0]) and play < float(w[0]) + 0.2 and game.my_post != w[1]:
					game.act("post", w[1])
					if w[1] == "fog":
						game.breech = 0
			game.eye_in = not (game.my_post == "fog" and game.fog_up)
		else:
			game.eye_in = not (play > 1.0 and play < 5.0)
		if game.state == "cut" and a.size() < 5:
			game.act("skip")
		if game.state == "play" and fmod(play, 10.0) < 0.05:
			print("demo ", int(play), " calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " killed ", game.combat.stats.killed)
		if play > float(a[2]):
			get_tree().quit()
	elif a[0] == "auto":
		if game.state == "play" and game.posts.ati != 0:
			game.event("posts", [{"mot": 0, "ati": 0, "cap": 0, "fog": 0}])
			game.soft = a.size() > 3
		if game.mission.i != last_i:
			if last_i >= 0 and last_i < game.data.steps.size():
				log_.append([snappedf(step_t, 1), last_i, game.data.steps[last_i].slice(0, 3 if game.data.steps[last_i][0] not in ["say", "talk"] else 1)])
			last_i = game.mission.i
			print("tick m", a[1], " step ", last_i, " min ", snappedf(play / 60.0, 0.1), " downs ", downs, " wall ", Time.get_ticks_msec() / 1000)
			step_t = 0.0
		if step_t > 100.0 and fmod(step_t, 60.0) < 0.05:
			var near := []
			for e in game.combat.enemies.values():
				if e.state != Combat.DEAD:
					near.append([e.type, e.state, int(e.pos.distance_to(game.tank_pos)), e.see, snappedf(e.hp, 0.1), game.combat.packs.get(e.pack, {}).get("phase", "")])
			print("tick m", a[1], " WAIT step ", last_i, " ", int(step_t), "s wall ", Time.get_ticks_msec() / 1000, " pos ", game.tank_pos.round(), " goal ", game.mission.goal, " spd ", snappedf(game.tank_speed, 0.1), " in ", game.input_l, "/", game.input_r, " tilt ", game._tilt, " gun ", snappedf(game.gun_pitch, 0.01), " he ", game.he, " ap ", game.ap, " foes ", near.slice(0, 6))
		if play > float(a[2]) * 60.0:
			_report("TIMEOUT")
	else:
		_shots()

func _shots() -> void:
	if plan.is_empty():
		get_tree().quit()
		return
	var p: PackedStringArray = plan[0].split(":")
	if p[0].begins_with("f") and cut > 19.5:
		# "f1.2_1.4_-2.6": try another place for the camera on Ana
		var v := p[0].substr(1).split("_")
		Game.FACE.fog = Vector3(float(v[0]), float(v[1]), float(v[2]))
		tele += 1.0
		if int(tele) % 3 == 0:
			_snap_png("face_" + p[0])
			plan.pop_front()
		return
	if p[0].begins_with("f"):
		return
	if p[0].begins_with("c"):
		if cut >= float(p[0].substr(1)):
			_snap_png("cut_" + p[0])
			plan.pop_front()
		return
	if game.state == "cut":
		game.act("skip")
		return
	if game.state != "play":
		return
	var at := float(p[0])
	if play >= at - 1.6 and game.my_post != p[1]:
		game.act("post", p[1])
	game.eye_in = p[2] == "in"
	if p.size() > 3 and play >= at - 0.4 and tele != at:
		tele = at
		match p[3]:
			"up", "pick", "ram":
				game.breech = 0
				game.fog_up = true
				game.chamber = 1 if p[3] == "ram" else 0
				game.arm_shell = 1 if p[3] == "pick" else 0
				game._look_at_work()
			"fall":
				game.war.plane_down(75.0)
			"hit":
				game.hull_damage(12.0, true, game.tank_pos + Vector3(-9, 0, -14))
			"mg", "hatch", "bino", "pack":
				# foes ahead, and the weapon in question in hand
				var f := Vector3(-sin(game.tank_yaw), 0, -cos(game.tank_yaw))
				for i in 4:
					var id: int = game.combat._add(Combat.CREATURE, game.tank_pos + f * (17 + i * 4) + Vector3(i - 1.5, 0, 0), game.tank_yaw + PI, [0, 0, 1, 2][i])
					game.combat.enemies[id].state = Combat.RUN
				if p[3] == "mg":
					game.act("gun", 1)
				elif p[3] != "pack":
					game.hud._aim_yaw = game.tank_yaw
					game.act("hatch", 1 if p[3] == "hatch" else 2)
				game.hud.firing = p[3] != "bino"
			"hurt":
				game.hull = 24.0
				game.hull_damage(9.0, true, game.tank_pos + Vector3(12, 0, -4))
	if play >= at:
		_snap_png("%s_%s_%s" % [p[0], p[1], p[2]])
		plan.pop_front()

func _snap_png(n: String) -> void:
	get_viewport().get_texture().get_image().save_png("%s/m%s_%s.png" % [a[2], a[1], n])


var _going := false
var _nt := 0.0
var _said := {}

func _once(k: String, t: float) -> bool:
	if _nt >= t and not _said.has(k):
		_said[k] = true
		return true
	return false

## Two copies on one machine: the friend gunner aims, fires, tries to swap
## posts, then quits; the host must see all of it.
func _net_test(d: float) -> void:
	if game == null or game.state == "load":
		return
	_nt += d
	if a[0] == "host":
		if _once("skip", 1.0):
			game.act("skip")
		for t in [3, 9, 11, 12, 14, 20, 26]:
			if _once("h%d" % t, t):
				print("HOST t", t, " ", game.state, " posts ", game.posts, " turret ", snappedf(game.turret_yaw, 0.01), " breech ", game.breech, " pos ", game.tank_pos.round(), " foes ", game.combat.enemies.size(), " gun ", game.ati_gun, " cap ", game.cap_mode, " clip ", game.combat.clip, " belt ", game.combat.mg_ammo)
		if a.size() > 2 and _once("shot", 7.0):
			game.breech = 0
		if _once("foe", 8.0):
			game.combat.spawn_pack(game.tank_pos + Vector3(0, 0, -40), 4)
		if _once("q", 28.0):
			get_tree().quit()
	else:
		if _nt > 3.0 and _nt < 8.0:
			game.hud.stick = Vector2(0.8, 0)
			game.hud.touches[9] = {"role": "aim", "start": Vector2.ZERO, "pos": Vector2.ZERO, "moved": 0.0, "t": 0.0}
		if _once("rel", 8.0):
			game.hud.touches.clear()
			game.hud.stick = Vector2.ZERO
		if a.size() > 2 and a[2] == "cap":
			if _once("out", 8.2):
				game.act("hatch", 1)
			game.hud.firing = _nt > 9.0 and _nt < 13.0
		elif a.size() > 2 and a[2] == "fog":
			# one press of the big button for each movement
			for k in 5:
				if _once("w%d" % k, 9.0 + k * 1.1):
					game.work_gun()
					print("CLIENT press ", k, " up ", game.fog_up, " arm ", game.arm_shell, " chamber ", game.chamber, " breech ", game.breech)
		elif _once("mg", 9.0):
			game.act("gun", 1)
			game.hud.firing = true
		if _once("fire", 8.5):
			game.act("fire")
		if _once("swap", 9.5):
			game.act("post", "cap")
		for t in [3, 9, 14]:
			if _once("c%d" % t, t):
				print("CLIENT t", t, " ", game.state, " post ", game.my_post, " turret ", snappedf(game.turret_yaw, 0.01), " breech ", game.breech, " pos ", game.tank_pos.round(), " foes ", game.combat.enemies.size(), " gun ", game.ati_gun, " cap ", game.cap_mode, " clip ", game.combat.clip, " belt ", game.combat.mg_ammo)
		if _once("q", 17.0):
			get_tree().quit()
var _dbg := false
