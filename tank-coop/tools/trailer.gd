extends Node
## Films the trailer with the game's own world, crew and enemies.
## Camp shots and street shots need separate runs.
##   godot ... --fixed-fps 24 res://tools/trailer.tscn -- <outdir> <full|test> shot,shot,...
## Writes <shot>_0000.jpg.. and <shot>.json (sound cues: time, name, distance, extra).

const FPS := 24.0

## shot -> [seconds, preroll seconds, mood, inside]
const SHOTS := {
	"city": [5.0, 1.0, "dawn"], "beacon": [4.0, 1.0, "night"],
	"camp": [5.0, 1.0, "camp"], "smoker": [2.5, 1.0, "camp"], "ana": [2.5, 1.0, "camp"], "stinger": [7.0, 1.0, "camp"],
	"furnace": [2.0, 0.5, "dawn"], "wheels": [2.0, 1.0, "dawn"], "roll": [3.0, 2.0, "dawn"],
	"seat": [4.0, 0.5, "grey"], "scan": [4.0, 1.0, "dusk"], "listen": [3.0, 0.5, "fog"], "lurk": [2.5, 0.5, "night"], "pounce": [0.625, 0.2, "night"],
	"mgside": [2.0, 1.0, "night"], "mgpov": [2.0, 1.5, "dusk"], "load": [1.0, 0.5, "dusk"], "cannon": [1.5, 1.0, "dusk"], "gunheap": [1.5, 1.0, "dusk"],
	"cling": [1.5, 1.0, "night"], "hit": [1.5, 0.5, "dusk"], "pack": [1.0, 1.0, "red"],
	"giant": [5.0, 1.5, "red"], "aim": [2.0, 1.0, "red"], "struck": [2.0, 0.5, "red"], "faces": [2.0, 0.5, "red"], "beam": [2.0, 0.6, "red"], "burn": [1.5, 0.5, "red"], "again": [1.5, 0.5, "red"],
	"charge": [1.0, 1.0, "red"], "tracers": [1.0, 1.0, "night"], "bow": [1.0, 1.0, "night"], "levers": [1.0, 0.5, "red"], "three": [1.5, 1.0, "red"], "broadside": [1.0, 0.6, "red"], "scream": [0.5, 0.5, "red"], "last": [2.5, 1.0, "red"],
}

var out := ""
var test := false
var queue: Array = []
var reel: Reel
var camp: MenuScene
var view: Array
var shot := ""
var n := 0
var t := 0.0


func _ready() -> void:
	process_priority = 50
	var a := OS.get_cmdline_user_args()
	out = a[0]
	test = a[1] == "test"
	queue = Array(a[2].split(","))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	seed(4)
	Net.solo()
	var layer := CanvasLayer.new()
	view = Look.make_view(self)
	add_child(layer)
	if SHOTS[queue[0]][2] == "camp":
		camp = MenuScene.new()
		view[1].add_child(camp)
		camp.setup(view)
		for c in camp.get_children():
			if c is OmniLight3D and c != camp.fire:
				c.light_energy = 1.3
	else:
		var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://story/story.json"))
		story.missions[0].seed = 7
		var optic := Optic.new()
		layer.add_child(optic)
		optic.set_anchors_preset(Control.PRESET_TOP_LEFT)
		optic.scale = Vector2.ONE * 1.5
		optic.size = Vector2(get_window().size) / 1.5
		reel = Reel.new()
		view[1].add_child(reel)
		reel.setup(story, 0, {}, view, optic)
		reel.start_reel()
	_next()


func _next() -> void:
	if queue.is_empty():
		get_tree().quit()
		return
	shot = queue.pop_front()
	n = 0
	t = -SHOTS[shot][1]
	if reel:
		reel.begin(shot, SHOTS[shot])


func _process(_d: float) -> void:
	if shot == "":
		return
	var dt := 1.0 / FPS
	if t < 0.0 and t + dt >= 0.0:
		t = 0.0
	if reel:
		reel.step(t, dt)
	else:
		_camp_shot()
	view[1].render_target_update_mode = SubViewport.UPDATE_DISABLED if t < -0.13 else SubViewport.UPDATE_ALWAYS
	if t >= 0.0:
		var total := int(SHOTS[shot][0] * FPS)
		if not test or n in [int(total * 0.12), int(total * 0.5), int(total * 0.9)]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%04d.jpg" % [out, shot, n], 0.96)
		n += 1
		if n >= total:
			if reel:
				var f := FileAccess.open("%s/%s.json" % [out, shot], FileAccess.WRITE)
				f.store_string(JSON.stringify(reel.cues))
			_next()
			return
	t += dt


func _camp_shot() -> void:
	var A := MenuScene.AT
	var c := camp.cam
	c.h_offset = 0.0
	match shot:
		"camp":
			var f := smoothstep(-0.2, 1.2, t / 5.0)
			c.position = A + Vector3(-13.0, 1.0, -7.5).lerp(Vector3(-10.2, 1.5, -5.2), f)
			c.look_at(A + Vector3(-2.8, 1.75, -0.6))
			c.fov = 42
		"smoker":
			camp._t = 1.0 + t  # mid-drag
			c.position = A + Vector3(-4.35 + t * 0.06, 1.56, -0.25)
			c.look_at(A + Vector3(-2.75, 1.58, -0.80))
			c.fov = 34
		"ana":
			c.position = A + Vector3(-6.9 + t * 0.08, 0.75, -2.55)
			c.look_at(A + Vector3(-5.6, 0.98, 0.3))
			c.fov = 34
		"stinger":
			c.position = A + Vector3(-8.9, 1.05, -3.6 + t * 0.05)
			c.look_at(A + Vector3(-3.6, 1.45, -0.2))
			c.fov = 46


## The game world with the mission logic taken out and a director put in.
class Reel extends Game:
	var cues := []
	var now := 0.0
	var name_ := ""
	var done_ := {}
	var g1 := 0
	var rim: OmniLight3D
	var fill: OmniLight3D
	var base := Vector3(18, 0, 6)

	func _process(_d: float) -> void:
		pass

	func bark(_k: String, _c := 1.0, _d := 9.0, _u := false) -> void:
		pass

	func heard(w: String, p: Vector3) -> void:
		cue(w, p.distance_to(cam.global_position) if not _inside else p.distance_to(tank_pos))

	func cue(w: String, dist := 0.0, x := 0.0) -> void:
		if now >= -0.05:
			cues.append([maxf(now, 0.0), w, dist, x])

	var _inside := false

	func _on_event(what: String, a: Array) -> void:
		var d := 0.0
		if a.size() > 0 and a[0] is Vector3:
			d = a[0].distance_to(tank_pos if _inside else cam.global_position)
		var x := 0.0
		if a.size() > 2 and what == "shell":
			x = a[2]
		elif a.size() > 1 and what in ["boom", "mg", "enemy_die", "hit"]:
			x = a[1]
		cue(what, d, x)
		super(what, a)

	func hull_damage(amount: float, loud: bool, from := Vector3.INF) -> void:
		if loud:
			var v: Vector3 = from - tank_pos
			event("hit", [angle_difference(tank_yaw, atan2(-v.x, -v.z)), amount, 0])

	func tank_hit(p: Vector3) -> void:
		hull_damage(12.0, true, p)

	func start_reel() -> void:
		state = "play"
		rim = OmniLight3D.new()
		add_child(rim)
		rim.light_cull_mask = 1
		rim.omni_range = 16.0
		fill = OmniLight3D.new()
		inner.add_child(fill)
		fill.light_cull_mask = 2
		fill.layers = 2
		fill.omni_range = 3.5
		Sfx.process_mode = Node.PROCESS_MODE_DISABLED

	## True once, when the shot clock passes `at`.
	func at(k: String, when: float) -> bool:
		if now >= when - 0.001 and not done_.has(k):
			done_[k] = true
			return true
		return false

	func begin(s: String, spec: Array) -> void:
		name_ = s
		cues = []
		done_ = {}
		combat.clear_all()
		for v in combat.visuals.values():
			v.queue_free()
		combat.visuals.clear()
		for c in combat.get_children():
			if c is CPUParticles3D:
				c.queue_free()
		Look.set_mood(self, spec[2])
		tank_pos = base
		tank_yaw = 0.0
		tank_speed = 0.0
		yaw_rate = 0.0
		turret_yaw = 0.0
		gun_pitch = 0.0
		peri_yaw = 0.0
		peri_pitch = 0.0
		hull = 100.0
		input_l = 0.0
		input_r = 0.0
		leaks = [false, false, false, false, false]
		shake = 0.0
		flick = 0.0
		breech = 1
		load_t = 0.0
		cap_mode = 0
		ati_gun = 0
		bow_pitch = 0.0
		lean = 0.0
		look_yaw = 0.0
		look_pitch = 0.0
		eye_in = false
		optic.mode = ""
		rim.light_energy = 0.0
		fill.light_energy = 0.0
		combat.mg_ammo = 200
		combat.mg_heat = 0.0
		combat.mg_jam = false
		combat.rng.seed = 5
		ext.visible = true
		ext.headlight.light_energy = 9.0
		cam.h_offset = 0.0
		for w in _wounds:
			w.queue_free()
		_wounds.clear()
		my_post = "fog"
		_seat_avatars(true)
		for p in POSTS:
			avatars[p].visible = true
			avatars[p].set_held("")
		view[0].material.set_shader_parameter("danger", 0.0)
		now = -spec[1]
		_inside = false

	func light(p: Vector3, c: Color, e: float) -> void:
		rim.position = p
		rim.light_color = c
		rim.light_energy = e

	func look(from: Vector3, to: Vector3, fov: float, inside := false) -> void:
		_inside = inside
		Look.set_mode(cam, view[0], inside)
		cam.global_position = from
		cam.look_at(to)
		cam.fov = fov
		if inside:
			view[0].material.set_shader_parameter("exposure", 1.9)
		var j := Vector3(sin(_t * 41.0), cos(_t * 33.0), 0.5 * sin(_t * 27.0)) * shake * 0.028
		# a hand on the camera
		cam.rotation += j + Vector3(sin(_t * 1.7), sin(_t * 1.3 + 1.0), 0) * 0.0035

	func giant_at(p: Vector3, st: int, hp := 18.0) -> Dictionary:
		var id := combat.spawn_walker(p)
		var e: Dictionary = combat.enemies[id]
		e.yaw = PI
		e.ax = PI
		e.ay = -0.35
		e.state = st
		e.hp = hp
		e.cool = 99.0
		g1 = id
		return e

	func beast(p: Vector3, kind := 0, st := Combat.RUN) -> Dictionary:
		var id := combat._add(Combat.CREATURE, p, PI, kind)
		combat.enemies[id].state = st
		return combat.enemies[id]

	func run_beasts(v: float, dt: float) -> void:
		for e in combat.enemies.values():
			if e.type == Combat.CREATURE and e.state == Combat.RUN:
				e.vel = Vector3(0, 0, v)
				e.pos.z += v * dt

	func drive(v: float, dt: float) -> void:
		tank_speed = v
		input_l = clampf(v / 4.0, -1.0, 1.0)
		input_r = input_l
		tank_pos += Vector3(-sin(tank_yaw), 0, -cos(tank_yaw)) * v * dt

	func fire_at(p: Vector3, kind := 0) -> void:
		var o := tank_pos + Vector3(0, 2.4, 0)
		o += (p - o).normalized() * 6.4
		var fl := (p - o).length() / SHELL_V
		combat.spawn_shell(o, (p - o) / fl + Vector3(0, 0.5 * 9.8 * 0.4 * fl, 0), kind, 0)

	func aim(p: Vector3, k := 1.0) -> void:
		var v: Vector3 = p - (tank_pos + Vector3(0, 2.4, 0))
		turret_yaw = lerp_angle(turret_yaw, atan2(-v.x, -v.z) - tank_yaw, k)
		gun_pitch = lerpf(gun_pitch, atan2(v.y, Vector2(v.x, v.z).length()), k)

	## Lay the cannon, and the machine gun riding on it, and fire the latter.
	func mg_at(p: Vector3) -> void:
		ati_gun = 1
		aim(p, 0.25)
		combat.mg_heat = 0.2
		var m := ext.mg_muzzle.global_position
		combat.fire_mg(m, (p - m).normalized())

	func nearest() -> Vector3:
		var b := Vector3(18, 1, -30)
		var bd := INF
		for e in combat.enemies.values():
			if e.type == Combat.CREATURE and e.state != Combat.DEAD and e.pos.distance_to(tank_pos) < bd:
				bd = e.pos.distance_to(tank_pos)
				b = e.pos + Vector3(0, 0.95, 0)
		return b

	var _open := false

	## The hull cut open lengthways: everybody in their own place.
	func section(t: float, side: float, x0: float, x1: float, fov: float) -> void:
		var I := inner.position
		# two of the cabin's own lamps, moved to the camera's side of the cut
		for q in [[fill, Vector3(side * 2.2, 2.0, -1.0), 2.4], [inner.visor_light, Vector3(side * 2.2, 2.35, 0.55), 2.0]]:
			q[0].position = q[1]
			q[0].light_color = Color(1.0, 0.80, 0.58)
			q[0].light_energy = q[2]
			q[0].omni_range = 6.0
			q[0].shadow_enabled = true
			q[0].shadow_bias = 0.03
		for p in POSTS:
			avatars[p].visible = true
		var z := lerpf(x0, x1, smoothstep(0.0, 3.0, t))
		look(I + Vector3(side * 7.4, 2.05, z), I + Vector3(0, 1.72, z), fov, true)
		if not _open:
			# the near wall is cut away in the material; moving the near plane
			# instead would make the renderer drop every lamp
			_open = true
			var m := Kit.mat(true)
			var sh := Shader.new()
			sh.code = m.shader.code.replace("void fragment() {", "void fragment() {\n	if ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).x * %.1f > 2.25) discard;" % side)
			m.shader = sh
		view[0].material.set_shader_parameter("exposure", 1.5)

	func close(who: String, t: float, fov: float) -> void:
		for p in POSTS:
			avatars[p].visible = true
		look(inner.position + FACE[who], inner.position, fov, true)
		face_cam(who, 0.02 * t, fov)
		fill.position = FACE[who] + Vector3(0.05, 0.25, 0.0)
		fill.light_color = Color(1.0, 0.70, 0.45)
		fill.light_energy = 0.32

	func step(t: float, dt: float) -> void:
		now = t
		cam.near = 0.05
		_t += dt
		shake = maxf(0.0, shake - dt * 1.5)
		flick = maxf(0.0, flick - dt)
		var first := at("first", -99.0)
		var sim := false
		var I := inner.position
		var pov := false
		match name_:
			"city":
				if first:
					tank_pos = Vector3(18, 0, -34)
				drive(-0.0, dt)
				tank_speed = 2.4
				tank_pos.z += -2.4 * dt * 0.0
				var f := smoothstep(-1.0, 6.0, t)
				look(Vector3(lerpf(31, 24, f), lerpf(19, 12.5, f), lerpf(40, 24, f)), Vector3(17, lerpf(5.5, 4.0, f), -40), 46)
			"beacon":
				# only the light, never the body
				if first:
					giant_at(Vector3(18, 0, -54), Combat.W_PATROL)
					ext.visible = false
				var e: Dictionary = combat.enemies[g1]
				e.pos.z += 2.0 * dt
				e.ax = PI + 0.75 * sin(t * 0.95 - 1.3)
				e.ay = -0.13
				look(Vector3(15.6, 1.3, 12 - t * 0.5), Vector3(18.5, 6.0, -40), 48)
				view[0].material.set_shader_parameter("exposure", 1.5)
			"furnace":
				breech = 1
				fire_heat = lerpf(0.35, 1.0, smoothstep(0.0, 1.0, t))
				look(I + Vector3(-0.35 + t * 0.05, 1.62, 0.82), I + Vector3(0.95, 1.18, 1.55), 62, true)
				fill.position = Vector3(0.75, 1.55, 0.75)
				fill.light_color = Color(1.0, 0.48, 0.16)
				fill.light_energy = 0.4
			"wheels":
				drive(clampf((t + 0.2) * 1.6, 0.0, 2.6), dt)
				light(tank_pos + Vector3(-5.0, 2.0, -2.0), Color(1.0, 0.72, 0.45), 4.0)
				look(tank_pos + Vector3(-3.7, 0.62, -3.2), tank_pos + Vector3(-1.7, 0.75, -0.2), 44)
			"roll":
				if first:
					tank_pos = Vector3(18, 0, 24)
				drive(3.6, dt)
				look(Vector3(20.9, 0.42, 7.0), tank_pos + Vector3(0.2, 1.9 + 0.12 * t, -1.0), 50)
				shake = maxf(shake, 0.05 + 0.25 * clampf(1.0 - absf(tank_pos.z - 7.0) / 9.0, 0.0, 1.0))
			"seat":
				# the point of the game: look round the cabin, then put your eye to the glass
				my_post = "mot"
				avatars.mot.visible = false
				drive(2.6, dt)
				look_yaw = lerpf(-0.75, 0.0, smoothstep(0.0, 1.7, t))
				look_pitch = lerpf(0.05, -0.06, smoothstep(0.0, 1.7, t))
				eye_in = t > 2.0
				pov = true
			"scan":
				my_post = "cap"
				lean = 1.0
				eye_in = true
				pov = true
				cap_mode = 2
				peri_yaw = 0.16 - 0.24 * smoothstep(1.4, 3.6, t)
				peri_pitch = -0.055
				if t < 1.4:
					# the captain, out in the cold with his glasses up
					pov = false
					my_post = "fog"
					optic.mode = ""
					peri_pitch = 0.0
					var hp: Vector3 = ext.cam_hatch.global_position
					look(hp + Vector3(-1.5 + 0.12 * t, 0.12, -2.1), hp + Vector3(0.05, -0.22, 0), 34)
					light(hp + Vector3(-1.8, 0.9, -1.6), Color(1.0, 0.70, 0.42), 1.8)
				if first:
					beast(Vector3(16.6, 0, -24), 0, Combat.LURK)
					beast(Vector3(18.6, 0, -31), 0, Combat.LURK)
					beast(Vector3(17.4, 0, -36), 1, Combat.LURK)
				if t > 2.6:
					for e in combat.enemies.values():
						e.state = Combat.RUN
						e.vel = Vector3(3.6, 0, 0)
						e.pos.x += 3.6 * dt
			"listen":
				if at("bell", 0.5):
					cue("toll", 30)
					_dust(4)
					shake = 0.5
					flick = 0.5
				fire_heat = 0.95
				breech = 1
				section(t, -1.0, -0.75, -0.35, 27)
			"lurk":
				if first:
					ext.headlight.light_energy = 0.0
					tank_pos = Vector3(18, 0, 60)
					for i in 9:
						beast(Vector3(13.6 + fmod(i * 4.7, 9.0), 0, -6.0 - i * 2.3), [0, 0, 2, 0, 1][i % 5], Combat.LURK)
				look(Vector3(17.4, 1.35, 5.0 - t * 0.9), Vector3(18, 1.35, -14), 40)
				view[0].material.set_shader_parameter("exposure", 1.9)
				for q in 4:
					if at("c%d" % q, 0.2 + q * 0.55):
						cue("chitter", 5 + q * 2)
			"pounce":
				if first:
					ext.headlight.light_energy = 0.0
					tank_pos = Vector3(18, 0, 60)
					beast(Vector3(18.2, 0, -8.5))
					beast(Vector3(15.8, 0, -13))
					beast(Vector3(20.8, 0, -12))
				run_beasts(9.0, dt)
				var e: Dictionary = combat.enemies.values()[0]
				if t > 0.35:
					e.state = Combat.LEAP
					e.pos.z += 14.0 * dt
					e.pos.y = 1.7 * sin(clampf((t - 0.35) / 0.65, 0, 1) * 1.7)
				light(Vector3(18, 2.4, 2.5), Color(1.0, 0.72, 0.42), 5.0)
				look(Vector3(18, 1.35, 2.2), e.pos + Vector3(0, 1.2, 0), 56)
				if at("s", 0.3):
					cue("scream", 1)
			"mgside", "tracers", "bow":
				if first:
					for i in 7:
						beast(Vector3(14.5 + fmod(i * 3.1, 7.0), 0, -22 - i * 3.0), [0, 0, 0, 2][i % 4])
				run_beasts(5.0, dt)
				drive(1.4, dt)
				if t > -0.4 and name_ != "bow":
					mg_at(nearest())
				elif t > -0.4:
					var n := nearest()
					combat.bow_heat = 0.2
					if combat._bow_t <= 0.0:
						combat.fire_bow(ext.bow_muzzle.global_position, (n - ext.bow_muzzle.global_position).normalized())
				var m := ext.mg_muzzle.global_position
				if name_ == "bow":
					m = ext.bow_muzzle.global_position
					look(m + Vector3(-0.75, 0.15, -1.7), m + Vector3(0.05, 0.10, 0.6), 50)
					light(m + Vector3(-1.2, 0.9, -1.6), Color(1.0, 0.72, 0.45), 1.6)
				elif name_ == "mgside":
					look(m + Vector3(-1.9, 0.35, -0.5), m + Vector3(0.0, 0.0, 0.25), 46)
				else:
					look(m + Vector3(1.3, 0.55, 2.6), m + Vector3(-0.6, -0.9, -9), 52)
				if name_ != "bow":
					light(tank_pos + Vector3(-5, 5, 4), Color(0.55, 0.66, 0.95), 2.5)
			"mgpov":
				my_post = "ati"
				lean = 1.0
				eye_in = true
				pov = true
				if first:
					for i in 8:
						beast(Vector3(14.0 + fmod(i * 3.7, 8.0), 0, -16 - i * 3.0), [0, 0, 0, 0, 2][i % 5])
				run_beasts(5.5, dt)
				drive(0.8, dt)
				if t > -1.0:
					mg_at(nearest())
			"load":
				breech = 0
				state = "play"
				load_t = LOAD_TIME * (0.55 + 0.1 * t)
				if first:
					avatars.ati.rotation.y = 1.35
				look(I + Vector3(0.62 - 0.05 * t, 2.12, 1.25), I + Vector3(1.12, 1.62, 0.0), 60, true)
				fill.position = Vector3(-0.1, 1.9, 0.5)
				fill.light_color = Color(1.0, 0.62, 0.34)
				fill.light_energy = 0.32
				if at("b", 0.55):
					cue("breech")
					shake = 0.25
			"cannon":
				if first:
					turret_yaw = -0.35
				drive(1.6, dt)
				gun_pitch = 0.05
				look(tank_pos + Vector3(5.4, 1.35, -7.4), tank_pos + Vector3(0.6, 2.5, -2.2), 50)
				light(tank_pos + Vector3(6, 3, -3), Color(1.0, 0.66, 0.40), 3.0)
				if at("fire", 0.5):
					fire_at(tank_pos + Vector3(20, 6, -56), 1)
			"gunheap":
				if first:
					ext.visible = false
					tank_pos = Vector3(18, 0, 26)
					combat._add(Combat.TURRET, Vector3(19.5, 0, -16), PI)
				look(Vector3(14.4 + t * 0.3, 1.1, -4.2), Vector3(19.0, 3.0, -16), 50)
				light(Vector3(14.5, 4, -10), Color(1.0, 0.6, 0.35), 4.0)
				if at("fire", 0.15):
					fire_at(Vector3(19.5, 2.6, -16), 0)
				if at("bb", 0.42):
					Fx.boom(combat, Vector3(19.5, 2.0, -16), 1.5)
					cue("boom", 8, 1)
			"cling":
				if first:
					for i in 5:
						var e := beast(tank_pos, [0, 0, 2, 0, 0][i], Combat.CLING)
						e.slot = i
				# the captain up in his hatch, picking them off his own armour
				cap_mode = 1
				yaw_rate = 0.32
				tank_yaw += yaw_rate * dt
				peri_yaw = tank_yaw + (0.9 if t < 0.7 else -0.7)
				peri_pitch = -0.5
				if t > 0.0:
					combat.fire_rifle(ext.cam_hatch.global_position, -ext.cam_hatch.global_basis.z)
				drive(1.0, dt)
				for e in combat.enemies.values():
					var s: Vector3 = Combat.SLOTS[e.slot]
					e.pos = tank_pos + s.rotated(Vector3.UP, tank_yaw)
					e.yaw = atan2(-(tank_pos.x - e.pos.x), -(tank_pos.z - e.pos.z))
				light(tank_pos + Vector3(-4, 5, -6), Color(1.0, 0.70, 0.42), 5.0)
				look(tank_pos + Vector3(-5.1, 3.4, -2.9), tank_pos + Vector3(0, 1.9, 0.2), 60)
				for q in 3:
					if at("b%d" % q, 0.1 + q * 0.5):
						cue("bang", 2)
			"hit":
				my_post = "ati"
				drive(0.8, dt)
				if at("h", 0.25):
					hull_damage(14.0, true, tank_pos + Vector3(-12, 0, -4))
				if at("h2", 1.0):
					hull_damage(9.0, true, tank_pos + Vector3(-10, 0, 9))
				hull = 58
				section(t, 1.0, -0.35, -0.35, 23)
			"pack":
				if first:
					ext.visible = false
					tank_pos = Vector3(18, 0, 60)
					for i in 11:
						beast(Vector3(13.4 + fmod(i * 3.9, 9.2), 0, -8 - i * 1.7), [0, 0, 2, 0, 0][i % 5])
				run_beasts(6.5, dt)
				look(Vector3(17.6, 0.5, 6.0), Vector3(18, 1.5, -8), 58)
				if at("g", 0.0):
					cue("howl", 4)
			"giant":
				if first:
					giant_at(Vector3(18.0, 0, -41), Combat.W_PATROL)
				var e: Dictionary = combat.enemies[g1]
				e.pos.z += 4.6 * dt
				e.ax = PI + 0.35 * sin(t * 0.8 + 2.4)
				e.ay = -0.30 - 0.10 * smoothstep(2.0, 4.5, t)
				if at("see", 3.6):
					e.state = Combat.W_HUNT
					cue("toll", 12)
				var f := smoothstep(0.6, 4.6, t)
				look(tank_pos + Vector3(4.3, 0.8, 0.6 - 0.3 * t), Vector3(17.4, lerpf(3.0, 13.2, f), e.pos.z), lerpf(50, 64, f))
			"aim":
				my_post = "ati"
				lean = 1.0
				eye_in = true
				pov = true
				if first:
					giant_at(Vector3(17.5, 0, -44), Combat.W_HUNT)
				var e: Dictionary = combat.enemies[g1]
				var v: Vector3 = tank_pos - e.pos
				e.ax = atan2(-v.x, -v.z)
				e.pos.x += 0.8 * dt
				aim(Combat.eye_of(e) + Vector3(0.7 * sin(t * 1.9 + 0.6), 0.5 * cos(t * 2.3), 0) * clampf(1.2 - t, 0.0, 1.0), 0.18 if t > -0.9 else 1.0)
				if at("fire", 1.25):
					fire_at(Combat.eye_of(e))
			"struck", "again":
				if first:
					ext.visible = false
					giant_at(Vector3(18, 0, -30), Combat.W_HUNT, 18.0 if name_ == "struck" else 7.5)
				var e: Dictionary = combat.enemies[g1]
				var s := 1.0 if name_ == "struck" else -1.0
				if at("fire", 0.05):
					fire_at(Combat.eye_of(e))
				if e.state == Combat.W_STAGGER:
					e.pos.z -= 1.6 * dt
				var p := e.pos as Vector3
				look(Vector3(18 + 4.6 * s, 5.0, -10.5 - t * 0.6), Vector3(p.x - 0.4 * s, 13.4, p.z + 1.0), 48)
				light(Vector3(18 + 7 * s, 9, -19), Color(1.0, 0.55, 0.35), 5.0)
			"faces":
				close("ati", t, 40.0)
				hull = 70
				if at("st", 1.2):
					cue("stomp", 12)
					shake = 0.4
					_dust(2)
			"beam":
				if first:
					var e := giant_at(Vector3(17.6, 0, -24), Combat.W_CHARGE)
					e.t = 0.0
				var e: Dictionary = combat.enemies[g1]
				if t > -0.1:
					if at("bm", 0.0):
						e.state = Combat.W_FIRE
						cue("beam", 6)
				var ea: Vector3 = Combat.eye_of(e)
				var tgt := Vector3(18 - 5.0 + 5.6 * smoothstep(0.0, 1.5, t), 0.4, lerpf(-9.0, tank_pos.z, smoothstep(0.0, 1.5, t)))
				var v: Vector3 = tgt - ea
				e.ax = atan2(-v.x, -v.z)
				e.ay = atan2(v.y, Vector2(v.x, v.z).length())
				drive(-2.5, dt)
				look(tank_pos + Vector3(4.4, 1.6, 8.8), tank_pos + Vector3(-0.5, 5.0, -16), 58)
				if t > 1.0:
					shake = 0.5
			"burn":
				hull = 24
				if at("h", 0.1):
					hull_damage(16.0, true, tank_pos + Vector3(2, 0, -14))
				if at("h2", 0.8):
					hull_damage(10.0, true, tank_pos + Vector3(-12, 0, -2))
					leaks[1] = true
				close("cap", t, 46.0)
				view[0].material.set_shader_parameter("danger", 0.18)
			"charge":
				if first:
					tank_pos = Vector3(18, 0, 14)
				drive(5.6, dt)
				look(tank_pos + Vector3(-3.9, 0.7, -8.2), tank_pos + Vector3(0.4, 2.2, 0), 60)
				light(tank_pos + Vector3(-5, 3, -7), Color(1.0, 0.5, 0.3), 4.0)
				shake = maxf(shake, 0.25)
			"levers":
				my_post = "mot"
				avatars.mot.visible = false
				drive(4.6, dt)
				input_r = 1.0 if t < 0.4 else -0.9
				input_l = 1.0
				shake = maxf(shake, 0.22)
				look(I + Vector3(-1.45, 1.42, -1.72), I + Vector3(-1.45, 1.05, -2.75), 66, true)
			"three":
				if first:
					ext.visible = false
					giant_at(Vector3(18, 0, -30), Combat.W_HUNT)
					giant_at(Vector3(33, 0, -31), Combat.W_HUNT)
					giant_at(Vector3(25, 0, -62), Combat.W_HUNT)
				for e in combat.enemies.values():
					e.pos.z += 3.6 * dt
				look(Vector3(16.4, 0.9, 5.0), Vector3(25.0, 9.2, -34), 62)
			"broadside":
				if first:
					turret_yaw = 0.0
				look(tank_pos + Vector3(-1.9, 2.3, -10.8), tank_pos + Vector3(0.1, 2.5, 0), 46)
				gun_pitch = 0.03
				if at("fire", 0.4):
					fire_at(tank_pos + Vector3(0, 8, -80), 0)
			"scream":
				if first:
					tank_pos = Vector3(18, 0, 60)
					beast(Vector3(18, 0, 0.6))
				run_beasts(1.4, dt)
				light(Vector3(16.6, 2.4, 3.2), Color(1.0, 0.45, 0.25), 7.0)
				look(Vector3(18.35, 1.25, 3.2), combat.enemies.values()[0].pos + Vector3(0, 1.35, 0), 50)
				if at("s", 0.0):
					cue("scream", 1)
			"last":
				if first:
					giant_at(Vector3(18, 0, -26), Combat.W_CHARGE, 7.0)
				var e: Dictionary = combat.enemies[g1]
				var v: Vector3 = tank_pos + Vector3(0, 1.4, 0) - Combat.eye_of(e)
				e.ax = atan2(-v.x, -v.z)
				e.ay = atan2(v.y, Vector2(v.x, v.z).length())
				aim(Combat.eye_of(e), 0.10 if t > -0.9 else 1.0)
				look(tank_pos + Vector3(-5.4 + 0.25 * t, 1.0, 7.0), Vector3(18.4, 8.0, -14), 58)
				if at("fire", 2.1):
					fire_at(Combat.eye_of(e))
					cue("whiteout")
		if name_ in ["cannon", "gunheap", "aim", "struck", "again", "broadside", "last", "mgside", "tracers", "mgpov", "bow"]:
			sim = true
		if sim:
			combat._mg_t -= dt
			combat._bow_t -= dt
			combat._update_shells(dt, true)
			for id in combat.enemies.keys():
				var e: Dictionary = combat.enemies[id]
				e.t += dt
				if e.type == Combat.CREATURE and e.state == Combat.DEAD:
					e.vel = e.vel * 0.94
		if not (_inside or pov):
			inner.visor_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			inner.map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		elif not pov:
			inner.visor_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_place_ext(dt)
		combat.render(dt)
		if _inside or pov:
			_cabin(dt)
			inner.visor_cam.global_transform = ext.cam_visor.global_transform
			if name_ == "listen" and now > 0.6:
				var f := smoothstep(0.6, 1.1, now)
				for p in POSTS:
					avatars[p].head.rotation.x = 0.42 * f
		if pov:
			_camera(dt)
			_inside = lean < 1.0
