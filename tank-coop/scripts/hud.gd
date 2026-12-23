class_name Hud
extends Control
## Touch controls, subtitles, objective and hit feedback, all drawn by hand.

const AMBER := Color(1.0, 0.72, 0.30)
const DIM := Color(1.0, 0.72, 0.30, 0.45)
const INK := Color(0.03, 0.022, 0.018, 0.72)
const RED := Color(1.0, 0.24, 0.12)
const LABEL := {"mot": "MOTORISTA", "ati": "CANHÃO", "cap": "CAPITÃO", "fog": "METRALHA"}

signal quit

var g: Game
var font: Font = preload("res://fonts/VT323.ttf")
var stencil: Font = preload("res://fonts/BlackOpsOne.ttf")
var touches := {}  # index -> {role, start, pos, moved, t}
var lev_l := 0.0
var lev_r := 0.0
var stick := Vector2.ZERO
var firing := false
var paused := false
var _t := 0.0
var _btn := {}  # name -> Rect2, rebuilt every frame
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _last_post := ""
var _last_mode := 0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


## What this phone's hands are doing, for the post it holds.
func controls() -> Array:
	match g.my_post:
		"mot":
			return [lev_l, lev_r, 0.0, 0.0]
		"ati":
			return [-stick.x, -stick.y, 1.0 if firing else 0.0, 0.0]
		"cap":
			return [_aim_yaw, _aim_pitch, 1.0 if firing else 0.0, 0.0]
		"fog":
			return [0.0, g.bow_pitch, 1.0 if firing else 0.0, 0.0]
	return [0.0, 0.0, 0.0, 0.0]


func _process(dt: float) -> void:
	_t += dt
	if g == null:
		return
	if g.my_post != _last_post:
		_last_post = g.my_post
		lev_l = 0.0
		lev_r = 0.0
		stick = Vector2.ZERO
		firing = false
		_aim_yaw = g.peri_yaw
		_aim_pitch = g.peri_pitch
		touches.clear()
	_keys(dt)
	if g.my_post == "cap":
		if g.cap_mode != _last_mode:
			_last_mode = g.cap_mode
			firing = false
			if g.cap_mode == 0:
				_aim_pitch = clampf(_aim_pitch, -0.5, 0.45)
		g.peri_yaw = _aim_yaw
		g.peri_pitch = _aim_pitch
	queue_redraw()


func _keys(dt: float) -> void:
	# keyboard, for trying the game on a computer
	var ax := Input.get_axis("ui_left", "ui_right") + float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var ay := Input.get_axis("ui_down", "ui_up") + float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var held := false
	for k in touches.values():
		held = held or k.role in ["sl", "sr", "aim"]
	if g.my_post == "mot" and (ax != 0.0 or ay != 0.0 or _kb):
		_kb = ax != 0.0 or ay != 0.0
		lev_l = clampf(ay + ax, -1, 1)
		lev_r = clampf(ay - ax, -1, 1)
	elif g.my_post == "ati" and not held:
		stick = Vector2(ax, -ay).limit_length(1.0)
	elif g.my_post == "cap" and (ax != 0.0 or ay != 0.0):
		_aim_yaw -= ax * dt * 1.2
		_aim_pitch = clampf(_aim_pitch + ay * dt * 0.7, -1.15 if g.cap_mode > 0 else -0.5, 0.6)
	elif g.my_post == "fog" and ay != 0.0:
		g.bow_pitch = clampf(g.bow_pitch + ay * dt * 0.3, -0.16, 0.26)

var _kb := false


func _unhandled_input(e: InputEvent) -> void:
	if g == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE:
				_fire(true)
			KEY_Q:
				if g.my_post == "ati":
					g.act("gun", 1 - g.ati_gun)
				elif g.my_post == "cap":
					g.act("hatch", (g.cap_mode + 1) % 3)
			KEY_R:
				g.act("belt")
			KEY_E:
				g.eye_in = not g.eye_in
			KEY_ESCAPE:
				paused = not paused
	elif e is InputEventKey and not e.pressed and e.physical_keycode == KEY_SPACE:
		firing = false
	elif e is InputEventScreenTouch:
		var p := _local(e.position)
		if e.pressed:
			_press(e.index, p)
		else:
			_release(e.index, p)
	elif e is InputEventScreenDrag:
		_drag(e.index, _local(e.position), e.relative)


func _local(p: Vector2) -> Vector2:
	return p


func _press(i: int, p: Vector2) -> void:
	if paused:
		if _btn.has("resume") and _btn.resume.has_point(p):
			paused = false
		elif _btn.has("leave") and _btn.leave.has_point(p):
			quit.emit()
		return
	if g.state == "cut":
		if _btn.has("skip") and _btn.skip.has_point(p):
			g.act("skip")
		return
	for b in _btn:
		if _btn[b].has_point(p) and _button(b, i, p):
			return
	var role := "look"
	if g.lean >= 1.0 and g.my_post in ["ati", "cap", "fog"]:
		role = "aim"
	touches[i] = {"role": role, "start": p, "pos": p, "moved": 0.0, "t": _t}


func _button(b: String, i: int, p: Vector2) -> bool:
	match b:
		"sl", "sr":
			touches[i] = {"role": b, "start": p, "pos": p, "moved": 0.0, "t": _t}
			_slide(b, p)
		"pause":
			paused = true
		"eye":
			g.eye_in = not g.eye_in
			Sfx.play("lever", 0.4)
		"fire":
			touches[i] = {"role": "fire", "start": p, "pos": p, "moved": 0.0, "t": _t}
			_fire(true)
		"gun0", "gun1":
			g.act("gun", int(b.substr(3)))
			g.eye_in = true
			firing = false
			Sfx.play("lever", 0.5)
		"cap0", "cap1", "cap2":
			g.act("hatch", int(b.substr(3)))
			g.eye_in = true
		"load0", "load1", "load2":
			g.act("loader", ["down" if b == "load0" else "pick", int(b.substr(4))])
		"spot", "rally":
			g.act(b)
		"ap", "he":
			g.act("want", int(b == "he"))
			Sfx.play("click", 0.6)
		"belt":
			g.act("belt")
		"ord0", "ord1", "ord2", "ord3", "ord4":
			g.act("order", int(b.substr(3)))
		_:
			if b.begins_with("post_"):
				g.act("post", b.trim_prefix("post_"))
				Sfx.play("click", 0.6)
			elif b.begins_with("do_"):
				g.use(b.trim_prefix("do_"))
			else:
				return false
	return true


func _fire(down: bool) -> void:
	if g.my_post == "ati" and g.ati_gun == 0:
		if down:
			g.act("fire")
	elif g.my_post == "cap" and g.cap_mode == 2:
		if down:
			g.act("spot")
	elif g.my_post != "mot":
		firing = down


func _release(i: int, p: Vector2) -> void:
	if not touches.has(i):
		return
	var k: Dictionary = touches[i]
	touches.erase(i)
	match k.role:
		"fire":
			firing = false
		"aim":
			stick = Vector2.ZERO
		"sl", "sr":
			# levers stay where they are left; near the middle they fall to stop
			if absf(lev_l) < 0.18:
				lev_l = 0.0
			if absf(lev_r) < 0.18:
				lev_r = 0.0
		"look":
			if k.moved < 14.0 and _t - k.t < 0.4:
				g.tap_inside(p)


func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	if not touches.has(i):
		return
	var k: Dictionary = touches[i]
	k.pos = p
	k.moved += rel.length()
	match k.role:
		"sl", "sr":
			_slide(k.role, p)
		"look":
			g.look_yaw = clampf(g.look_yaw - rel.x * 0.0042, -2.9, 2.9)
			g.look_pitch = clampf(g.look_pitch - rel.y * 0.0036, -1.1, 0.8)
		"aim":
			if g.my_post == "ati":
				stick = ((p - k.start) / 130.0).limit_length(1.0)
			elif g.my_post == "fog":
				g.bow_pitch = clampf(g.bow_pitch - rel.y * 0.0012, -0.16, 0.26)
			else:
				# slower through the binoculars, quicker over the carbine
				var q: float = [1.0, 1.5, 0.35][g.cap_mode]
				_aim_yaw -= rel.x * 0.0021 * q
				_aim_pitch = clampf(_aim_pitch - rel.y * 0.0018 * q, -1.15 if g.cap_mode > 0 else -0.5, 0.6)


func _slide(b: String, p: Vector2) -> void:
	var r: Rect2 = _btn.get(b, Rect2(0, 0, 1, 1))
	var v := clampf(-(p.y - r.get_center().y) / (r.size.y * 0.42), -1, 1)
	if absf(v) < 0.12:
		v = 0.0
	if b == "sl":
		lev_l = v
	else:
		lev_r = v


# ---------------------------------------------------------------- drawing
func _txt(p: Vector2, s: String, size_: int, c := AMBER, align := 0, f: Font = null) -> void:
	var fo := f if f else font
	var w := fo.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var o := Vector2(-w * 0.5 * align, 0)
	draw_string_outline(fo, p + o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 5, Color(0, 0, 0, 0.75 * c.a))
	draw_string(fo, p + o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, c)


func _box(n: String, r: Rect2, label: String, on := false, col := AMBER, size_ := 26) -> void:
	_btn[n] = r
	draw_rect(r, Color(col.r * 0.35, col.g * 0.25, col.b * 0.2, 0.7) if on else INK)
	draw_rect(r, Color(col, 0.9 if on else 0.5), false, 2.0)
	_txt(r.get_center() + Vector2(0, size_ * 0.3), label, size_, Color(1, 0.9, 0.7) if on else col, 1)


func _draw() -> void:
	_btn.clear()
	if g == null:
		return
	if paused:
		_draw_pause()
		return
	if g.state == "cut":
		_letterbox()
		_box("skip", Rect2(size.x - 170, 12, 150, 44), "PULAR", false, DIM)
		_subtitles(size.y - 22)
		return
	if g.state == "load":
		return
	# black blink while the eye moves to the glass
	var f := smoothstep(0.72, 1.0, g.lean) if g.lean < 1.0 else 0.0
	if f > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, f))
	_hurt()
	if g.state == "down":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.0, 0.0, clampf(g._down_t * 0.4 if g.multiplayer.is_server() else 0.7, 0, 0.92)))
		_txt(size * Vector2(0.5, 0.46), "A LINHA CAIU" if g.line_fell else "FORNALHA DESTRUÍDA", 58, RED, 1, stencil)
		_txt(size * Vector2(0.5, 0.56), "Voltando ao último ponto de controle", 30, AMBER, 1)
		return
	if g.state == "done":
		_txt(size * Vector2(0.5, 0.46), "MISSÃO CUMPRIDA", 60, AMBER, 1, stencil)
		_txt(size * Vector2(0.5, 0.55), str(g.data.title), 32, AMBER, 1)
		_subtitles(size.y - 60)
		return
	_top()
	_status()
	match g.my_post:
		"mot":
			_lever("sl", Rect2(24, size.y * 0.36, 118, size.y * 0.48), lev_l, "ESQ")
			_lever("sr", Rect2(size.x - 142, size.y * 0.36, 118, size.y * 0.48), lev_r, "DIR")
		"ati":
			_gunner()
		"cap":
			_commander()
		"fog":
			_bow_gunner()
	if not g.fog_up or g.my_post != "fog":
		_box("eye", Rect2(18, 146, 200, 48), "OLHAR O TANQUE" if g.eye_in else "VOLTAR À MIRA" if g.my_post != "mot" else "VOLTAR AO VISOR", false, AMBER, 26)
	if g.posts.mot == 0:
		for i in (5 if g.my_post == "fog" else 3):
			_box("ord%d" % i, Rect2(18, 204 + i * 50, 126, 44), ["SEGUIR", "PARAR", "RÉ", "< VIRAR", "VIRAR >"][i], g.order == i, AMBER, 24)
	_contacts()
	_targets()
	_marker()
	if g.hitmark > 0.0 and g.lean >= 1.0:
		var c := size * Vector2(0.5, 0.5)
		var col := RED if g.hitkill else Color(1, 1, 1)
		col.a = clampf(g.hitmark * 5.0, 0, 1)
		for a in [0.785, 2.356, 3.927, 5.498]:
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * 14, c + d * (34 if g.hitkill else 26), col, 4)
	_title()
	_subtitles(size.y - 92 if g.lean >= 1.0 else size.y - 58)


func _letterbox() -> void:
	var h := size.y * 0.115
	draw_rect(Rect2(0, 0, size.x, h), Color.BLACK)
	draw_rect(Rect2(0, size.y - h, size.x, h), Color.BLACK)
	var f := 1.0 - clampf(g.shot_t / 0.35, 0, 1) + clampf((g.shot_t - g.shot_len + 0.3) / 0.3, 0, 1)
	if f > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, minf(f, 1.0)))


func _subtitles(y: float) -> void:
	if g.voice.now.is_empty():
		return
	var who: String = g.voice.now[0]
	var s := Voice.clean(g.voice.now[1])
	var name_: String = Voice.NAMES[who] + ": "
	var fs := 31
	var words := s.split(" ")
	var lines := [""]
	# buttons sit close to the middle
	var maxw := size.x * (0.38 if g.my_post != "mot" and g.state == "play" else 0.66)
	for w in words:
		var tryl: String = (lines[-1] + " " + w).strip_edges()
		var wide := font.get_string_size(name_ + tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if wide > maxw and lines[-1] != "":
			lines.append(w)
		else:
			lines[-1] = tryl
	y -= (lines.size() - 1) * 30
	for i in lines.size():
		var pre := name_ if i == 0 else ""
		var wp := font.get_string_size(pre, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var wt := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := size.x * 0.5 - (wp + wt) * 0.5
		if pre != "":
			_txt(Vector2(x, y), pre, fs, Voice.COLORS[who])
		_txt(Vector2(x + wp, y), lines[i], fs, Color(0.96, 0.93, 0.86))
		y += 30


func _title() -> void:
	if g.title_t > 7.5:
		return
	var a := clampf(g.title_t * 2.0, 0, 1) * clampf(7.5 - g.title_t, 0, 1)
	var n := int(g.title_t * 26.0)
	_txt(Vector2(size.x * 0.15, size.y * 0.60), str(g.data.title).to_upper().substr(0, n), 54, Color(AMBER, a), 0, stencil)
	_txt(Vector2(size.x * 0.15, size.y * 0.66), str(g.data.place).substr(0, maxi(n - 12, 0)), 32, Color(0.95, 0.9, 0.8, a))
	_txt(Vector2(size.x * 0.15, size.y * 0.71), "Tanque Fornalha, quatro tripulantes".substr(0, maxi(n - 30, 0)), 28, Color(0.8, 0.75, 0.65, a))


func _top() -> void:
	var x := 14.0
	for p in Game.POSTS:
		var owner_: int = g.posts[p]
		var mine: bool = p == g.my_post
		var lab: String = LABEL[p]
		if owner_ == 0:
			lab = {"mot": "BETO", "ati": "CAIO", "cap": "AMARO", "fog": "ANA"}[p] + " (IA)" if Net.players.size() > 1 else lab
		if owner_ != 0 and not mine:
			lab = Net.pname(owner_).to_upper().substr(0, 10)
		_box("post_" + p, Rect2(x, 12, 138, 40), lab, mine, AMBER if owner_ == 0 or mine else Color(0.5, 0.6, 0.5), 23)
		x += 144
	_box("pause", Rect2(size.x - 62, 12, 48, 40), "II", false, DIM)
	if g.objective != "":
		_txt(Vector2(size.x - 78, 40), "", 26)
		var w := font.get_string_size(g.objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		_txt(Vector2(size.x - 80 - w, 42), g.objective, 27, Color(0.97, 0.92, 0.82))
	if g.hold_left > 0.0:
		_txt(Vector2(size.x * 0.5, 104), "%d:%02d" % [int(g.hold_left) / 60, int(g.hold_left) % 60], 50, RED if g.hold_left < 11 else AMBER, 1)
	if g.line >= 0.0:
		_bar(Vector2(size.x * 0.5 - 130, 124), 260, g.line / 100.0, "", RED if g.line < 40.0 and fmod(_t, 0.5) < 0.25 else Color(0.62, 0.78, 0.45))
		_txt(Vector2(size.x * 0.5 - 142, 135), "LINHA", 24, Color(0.9, 0.85, 0.75), 2)
	if g.notice_t > 0.0:
		_txt(Vector2(size.x * 0.5, 146 if g.line < 0.0 else 172), g.notice, 32, Color(1, 0.9, 0.6, minf(g.notice_t, 1.0)), 1)


func _bar(p: Vector2, w: float, v: float, label: String, col: Color) -> void:
	_txt(p + Vector2(0, -5), label, 22, Color(0.9, 0.85, 0.75, 0.9))
	draw_rect(Rect2(p, Vector2(w, 9)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(p, Vector2(w * clampf(v, 0, 1), 9)), col)
	for i in 4:
		draw_line(p + Vector2(w * (i + 1) / 5.0, 0), p + Vector2(w * (i + 1) / 5.0, 9), Color(0, 0, 0, 0.8), 2)


func _status() -> void:
	var h := g.hull / 100.0
	var blink := h < 0.3 and fmod(_t, 0.5) < 0.25
	_bar(Vector2(18, 84), 170, h, "CASCO", Color(1, 0.8, 0.7) if blink else (RED if h < 0.35 else Color(0.80, 0.77, 0.68)))
	_bar(Vector2(18, 122), 170, g.pressure, "PRESSÃO", AMBER if g.pressure > 0.3 else RED)


func _lever(n: String, r: Rect2, v: float, label: String) -> void:
	_btn[n] = r
	draw_rect(r, Color(0.03, 0.022, 0.018, 0.45))
	draw_rect(r, DIM, false, 2)
	var c := r.get_center()
	draw_line(Vector2(c.x, r.position.y + 18), Vector2(c.x, r.end.y - 18), DIM, 4)
	draw_line(Vector2(r.position.x + 20, c.y), Vector2(r.end.x - 20, c.y), DIM, 2)
	var y := c.y - v * r.size.y * 0.42
	draw_rect(Rect2(c.x - 44, y - 21, 88, 42), Color(0.45, 0.10, 0.06, 0.95))
	draw_rect(Rect2(c.x - 44, y - 21, 88, 42), Color(1.0, 0.55, 0.35), false, 2)
	for i in 3:
		draw_line(Vector2(c.x - 26, y - 9 + i * 9), Vector2(c.x + 26, y - 9 + i * 9), Color(0.2, 0.03, 0.02), 2)
	_txt(Vector2(c.x, r.position.y - 8), label, 24, DIM, 1)


func _gunner() -> void:
	var c := g.combat
	var mg := g.ati_gun == 1
	_box("gun0", Rect2(size.x - 372, size.y - 330, 164, 58), "CANHÃO", not mg, AMBER, 28)
	_box("gun1", Rect2(size.x - 196, size.y - 330, 170, 58), "METRALHA", mg, AMBER, 28)
	if mg:
		_mg_panel("ATIRAR", c.mg_ammo, c.mg_heat, c.mg_jam, 30)
	else:
		var names := ["", "PERFURANTE", "EXPLOSIVA"]
		var ready_ := g.breech > 0
		_box("fire", Rect2(size.x - 196, size.y - 230, 170, 118), "FOGO", ready_, RED, 46)
		if ready_:
			_txt(Vector2(size.x - 111, size.y - 240), names[g.breech], 26, AMBER, 1)
		else:
			_bar(Vector2(size.x - 196, size.y - 240), 170, g.load_part(), "FECHANDO" if g.chamber > 0 else "GRANADA VINDO" if g.arm_shell > 0 else "ANA NO CANHÃO" if g.fog_up else "VAZIO", RED)
		_box("ap", Rect2(size.x - 372, size.y - 174, 164, 62), "PERF %d" % g.ap, g.want_shell == 0)
		_box("he", Rect2(size.x - 372, size.y - 246, 164, 62), "EXPL %d" % g.he, g.want_shell == 1)
	_stick()


## Trigger, belt and barrel heat, the same for every automatic weapon.
func _mg_panel(label: String, ammo: int, heat: float, jam: bool, low: int) -> void:
	_box("fire", Rect2(size.x - 196, size.y - 230, 170, 118), label, firing, RED, 40)
	_box("belt", Rect2(size.x - 372, size.y - 174, 164, 62), "FITA %d" % ammo, ammo < low, RED if ammo < low else AMBER)
	_bar(Vector2(size.x - 196, size.y - 240), 170, heat, "TRAVOU" if jam else "CALOR", RED if heat > 0.7 or jam else AMBER)


func _stick() -> void:
	for k in touches.values():
		if k.role == "aim" and g.my_post == "ati":
			draw_arc(k.start, 92, 0, TAU, 40, DIM, 2)
			draw_circle(k.start + stick * 92, 30, Color(AMBER, 0.35))


## Periscope, carbine, binoculars, and the word that hurries everyone up.
func _commander() -> void:
	var m := g.cap_mode
	var hurt: bool = g.cap_wound > 0.0
	for i in 3:
		var lab: String = ["PERISCÓPIO", "ARMA", "BINÓCULO"][i]
		if i > 0 and hurt:
			lab = "FERIDO %d" % ceili(g.cap_wound)
		_box("cap%d" % i, Rect2(size.x - 372, size.y - 386 + i * 54, 164, 48), lab, m == i, RED if i > 0 and hurt else AMBER, 26)
	if g.rally_t > 0.0:
		_box("rally", Rect2(size.x - 196, size.y - 386, 170, 102), "RITMO %d" % ceili(g.rally_t), true, AMBER, 32)
	elif g.rally_cd > 0.0:
		_box("rally", Rect2(size.x - 196, size.y - 386, 170, 102), "%d s" % ceili(g.rally_cd), false, DIM, 32)
	else:
		_box("rally", Rect2(size.x - 196, size.y - 386, 170, 102), "COMANDO", false, AMBER, 32)
	match m:
		1:
			var c := g.combat
			_box("fire", Rect2(size.x - 196, size.y - 230, 170, 118), "ATIRAR", firing, RED, 40)
			_box("belt", Rect2(size.x - 372, size.y - 174, 164, 62), "RECARGA" if c.clip_t > 0.0 else "PENTE %d" % c.clip, c.clip < 3, RED if c.clip < 3 else AMBER)
		2:
			_box("spot", Rect2(size.x - 196, size.y - 230, 170, 118), "MARCAR", false, RED, 40)
	if m > 0 and g.cap_peril > 0.05:
		_bar(Vector2(size.x * 0.5 - 110, size.y * 0.70), 220, g.cap_peril, "ELES VÃO TE PEGAR", RED)


## The bow gun, plus the fire and the valves she looks after from her seat.
func _bow_gunner() -> void:
	var c := g.combat
	var y := size.y - 330.0
	if g.fog_up:
		_loader()
		y = size.y - 396.0
	else:
		_mg_panel("ATIRAR", c.bow_ammo, c.bow_heat, c.bow_jam, 30)
		var call_ := g.breech == 0 and fmod(_t, 0.7) < 0.45
		_box("do_load", Rect2(size.x - 372, size.y - 322, 346, 62), "CARREGAR O CANHÃO", g.breech == 0, RED if call_ else AMBER, 30)
		y = size.y - 396.0
	_box("do_coal", Rect2(size.x - 372, size.y - 246, 164, 62) if not g.fog_up else Rect2(size.x - 196, size.y - 146, 170, 56), "CARVÃO", g.fire_heat < 0.55, RED if g.fire_heat < 0.4 else AMBER)
	for i in g.leaks.size():
		if g.leaks[i]:
			_box("do_leak%d" % i, Rect2(size.x - 372, y, 346, 58), "FECHAR VAZAMENTO", true, RED, 28)
			y -= 66


## On her feet behind the cannon. One big button for the next movement; the
## rack and the breech can be tapped as well.
func _loader() -> void:
	var step := "VOLTAR À METRALHA"
	var hint := "Canhão pronto"
	if g.breech == 0:
		if g.chamber > 0:
			step = "FECHAR"
			hint = "Feche a culatra"
		elif g.arm_shell > 0:
			step = "EMPURRAR"
			hint = "Empurre a granada para dentro"
		else:
			step = "PEGAR"
			hint = "O atirador quer %s" % ("EXPLOSIVA" if g.want_shell == 1 else "PERFURANTE")
	_txt(Vector2(size.x * 0.5, size.y * 0.27), hint, 34, Color(1, 0.9, 0.7), 1)
	if step == "PEGAR":
		var w := fmod(_t, 0.7) < 0.45
		_box("load1", Rect2(size.x - 372, size.y - 322, 346, 78), "PERFURANTE  %d" % g.ap, g.want_shell == 0, RED if w and g.want_shell == 0 else AMBER, 34)
		_box("load2", Rect2(size.x - 372, size.y - 234, 346, 78), "EXPLOSIVA  %d" % g.he, g.want_shell == 1, RED if w and g.want_shell == 1 else AMBER, 34)
		_box("load0", Rect2(size.x - 372, size.y - 146, 164, 56), "LARGAR", false, DIM, 26)
	else:
		_box("do_load", Rect2(size.x - 372, size.y - 322, 346, 166), step, g.breech == 0, RED if g.breech == 0 else AMBER, 46 if g.breech == 0 else 34)
	_bar(Vector2(size.x * 0.5 - 130, size.y * 0.30), 260, g.load_part(), "", AMBER)


## Small amber ticks over anything in plain view and far away: at this
## distance a phone screen hides what a man's eyes would catch.
func _contacts() -> void:
	if g.lean < 1.0:
		return
	_seen_t -= get_process_delta_time()
	if _seen_t <= 0.0:
		_seen_t = 0.35
		_seen.clear()
		for id in g.combat.enemies:
			var e: Dictionary = g.combat.enemies[id]
			if e.state != Combat.DEAD and e.pos.distance_to(g.tank_pos) > 38.0 and Combat.in_sight(e, g.tank_pos):
				_seen.append(id)
	var last := Vector2.INF
	for id in _seen:
		var e: Dictionary = g.combat.enemies.get(id, {})
		if e.is_empty() or e.state == Combat.DEAD or g.combat.marked.has(id):
			continue
		var p: Vector3 = e.pos + Vector3(0, [2.4, 5.4, 19.0][e.type], 0)
		if g.cam.is_position_behind(p):
			continue
		var s := g.cam.unproject_position(p) * size / Vector2(g.view[1].size)
		if Rect2(Vector2(60, 60), size - Vector2(120, 160)).has_point(s):
			draw_colored_polygon(PackedVector2Array([s, s + Vector2(-8, -12), s + Vector2(8, -12)]), Color(1.0, 0.72, 0.25, 0.85))
			if s.distance_to(last) < 90.0:
				continue
			last = s
			_txt(s - Vector2(0, 17), "%d m" % int(e.pos.distance_to(g.tank_pos)), 20, Color(1.0, 0.8, 0.45, 0.8), 1)

var _seen := []
var _seen_t := 0.0


## Red brackets on whatever the captain has marked.
func _targets() -> void:
	if g.lean < 1.0:
		return
	for id in g.combat.marked:
		var e: Dictionary = g.combat.enemies.get(id, {})
		if e.is_empty() or e.state == Combat.DEAD:
			continue
		var p: Vector3 = Combat.eye_of(e) if e.type == Combat.WALKER else e.pos + Vector3(0, 1.2, 0)
		if g.cam.is_position_behind(p):
			continue
		var s := g.cam.unproject_position(p) * size / Vector2(g.view[1].size)
		if not Rect2(Vector2(60, 60), size - Vector2(120, 160)).has_point(s):
			continue
		for a in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var q: Vector2 = s + a * 26
			draw_line(q, q - Vector2(a.x * 14, 0), RED, 3)
			draw_line(q, q - Vector2(0, a.y * 14), RED, 3)


## Bearing to the next corner, on the compass line.
func _marker() -> void:
	if g._last_turn == Vector2.INF:
		return
	var here := Vector2(g.tank_pos.x, g.tank_pos.z)
	var v: Vector2 = g._last_turn - here
	var ref := g.tank_yaw
	if g.lean >= 1.0:
		ref = g.cam.global_rotation.y
	var d := angle_difference(ref, atan2(-v.x, -v.y))
	var x := size.x * 0.5 - clampf(d / 1.0, -1, 1) * size.x * 0.22
	var y := 78.0
	var c := Color(1, 0.85, 0.4)
	draw_colored_polygon(PackedVector2Array([Vector2(x, y + 10), Vector2(x - 11, y - 6), Vector2(x + 11, y - 6)]), c)
	_txt(Vector2(x, y + 32) if g.hold_left <= 0.0 else Vector2(x, y - 10), "%d m" % int(here.distance_to(g.goal)) if g.goal != Vector2.INF else "", 24, c, 1)


## Red wedges pointing at whatever just struck the hull.
func _hurt() -> void:
	var c := size * Vector2(0.5, 0.47)
	var ref := 0.0
	if g.lean >= 1.0:
		ref = angle_difference(g.tank_yaw, g.cam.global_rotation.y)
	else:
		ref = g.look_yaw
	for h in g.hurt_dir:
		var a: float = -(h[0] - ref) - PI * 0.5
		var col := Color(1.0, 0.16, 0.06, clampf(h[1], 0, 1) * 0.85)
		var r := size.y * 0.33
		draw_arc(c, r, a - 0.30, a + 0.30, 18, col, 15)
		draw_arc(c, r + 15, a - 0.16, a + 0.16, 12, col, 11)
	if not g.hurt_dir.is_empty():
		var s: float = clampf(g.hurt_dir[-1][1] - 0.8, 0, 0.5)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0.06, 0.02, s * 0.5))


func _draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.82))
	_txt(size * Vector2(0.5, 0.3), "FORNALHA", 72, AMBER, 1, stencil)
	_box("resume", Rect2(size.x * 0.5 - 160, size.y * 0.42, 320, 70), "CONTINUAR", true, AMBER, 36)
	_box("leave", Rect2(size.x * 0.5 - 160, size.y * 0.56, 320, 70), "SAIR PARA O MENU", false, AMBER, 32)
