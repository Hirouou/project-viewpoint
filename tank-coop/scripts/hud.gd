class_name Hud
extends Control
## Touch controls, subtitles, objective and hit feedback, all drawn by hand.

const AMBER := Color(1.0, 0.72, 0.30)
const DIM := Color(1.0, 0.72, 0.30, 0.45)
const INK := Color(0.03, 0.022, 0.018, 0.72)
const RED := Color(1.0, 0.24, 0.12)
const LABEL := {"mot": "MOTORISTA", "ati": "ATIRADOR", "cap": "COMANDANTE", "fog": "FOGUISTA"}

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
		_aim_pitch = clampf(_aim_pitch + ay * dt * 0.7, -0.5, 0.45)

var _kb := false


func _unhandled_input(e: InputEvent) -> void:
	if g == null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_SPACE:
				_fire(true)
			KEY_F:
				firing = g.my_post == "ati"
			KEY_E:
				g.eye_in = not g.eye_in
			KEY_ESCAPE:
				paused = not paused
	elif e is InputEventKey and not e.pressed and e.physical_keycode in [KEY_SPACE, KEY_F]:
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
	if g.lean >= 1.0 and g.my_post in ["ati", "cap"]:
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
		"bow":
			touches[i] = {"role": "fire", "start": p, "pos": p, "moved": 0.0, "t": _t}
			firing = true
		"ap", "he":
			g.act("want", int(b == "he"))
			Sfx.play("click", 0.6)
		"belt":
			g.act("belt")
		"ord0", "ord1", "ord2":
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
	if g.my_post == "ati" and down:
		g.act("fire")
	elif g.my_post == "cap":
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
			g.look_yaw = clampf(g.look_yaw - rel.x * 0.0042, -2.9, 2.9) if g.my_post != "fog" else wrapf(g.look_yaw - rel.x * 0.0042, -PI, PI)
			g.look_pitch = clampf(g.look_pitch - rel.y * 0.0036, -1.1, 0.8)
		"aim":
			if g.my_post == "ati":
				stick = ((p - k.start) / 130.0).limit_length(1.0)
			else:
				_aim_yaw -= rel.x * 0.0021
				_aim_pitch = clampf(_aim_pitch - rel.y * 0.0018, -0.5, 0.45)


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
		_txt(size * Vector2(0.5, 0.46), "FORNALHA DESTRUÍDA", 58, RED, 1, stencil)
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
			_stoker()
	if g.my_post != "fog":
		_box("eye", Rect2(18, 146, 200, 48), "OLHAR O TANQUE" if g.eye_in else "VOLTAR À MIRA" if g.my_post != "mot" else "VOLTAR AO VISOR", false, AMBER, 26)
	if g.posts.mot == 0:
		for i in 3:
			_box("ord%d" % i, Rect2(18, 204 + i * 50, 126, 44), ["SEGUIR", "PARAR", "RÉ"][i], g.order == i, AMBER, 24)
	_marker()
	if g.hitmark > 0.0 and g.lean >= 1.0:
		var c := size * Vector2(0.5, 0.47)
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
	# the gunner's buttons sit close to the middle
	var maxw := size.x * (0.38 if g.my_post == "ati" and g.state == "play" else 0.66)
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
	if g.notice_t > 0.0:
		_txt(Vector2(size.x * 0.5, 146), g.notice, 32, Color(1, 0.9, 0.6, minf(g.notice_t, 1.0)), 1)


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
	var names := ["VAZIO", "PERFURANTE", "EXPLOSIVA"]
	var ready_ := g.breech > 0
	_box("fire", Rect2(size.x - 196, size.y - 262, 170, 150), "FOGO", ready_, RED, 46)
	_txt(Vector2(size.x - 111, size.y - 272), names[g.breech], 26, AMBER if ready_ else RED, 1)
	_box("ap", Rect2(size.x - 372, size.y - 180, 164, 62), "PERF %d" % g.ap, g.want_shell == 0)
	_box("he", Rect2(size.x - 372, size.y - 252, 164, 62), "EXPL %d" % g.he, g.want_shell == 1)
	# the bow gun: hold to fire where the sight points, while it can reach
	var c := g.combat
	var low := c.bow_ammo < 30
	_box("bow", Rect2(size.x - 372, size.y - 354, 164, 92), "METRALHA" if g.bow_ok else "FORA DO ARCO", firing, RED if g.bow_ok else DIM, 32 if g.bow_ok else 23)
	_box("belt", Rect2(size.x - 372, size.y - 408, 164, 46), "FITA %d" % c.bow_ammo, low, RED if low else AMBER)
	_bar(Vector2(size.x - 372, size.y - 424), 164, c.bow_heat, "TRAVOU" if c.bow_jam else "CALOR", RED if c.bow_heat > 0.7 or c.bow_jam else AMBER)
	_stick()


func _stick() -> void:
	for k in touches.values():
		if k.role == "aim" and g.my_post == "ati":
			draw_arc(k.start, 92, 0, TAU, 40, DIM, 2)
			draw_circle(k.start + stick * 92, 30, Color(AMBER, 0.35))


func _commander() -> void:
	_box("fire", Rect2(size.x - 196, size.y - 262, 170, 150), "ATIRAR", firing, RED, 40)
	_box("belt", Rect2(size.x - 372, size.y - 180, 164, 62), "FITA %d" % g.combat.mg_ammo, g.combat.mg_ammo < 30, RED if g.combat.mg_ammo < 30 else AMBER)
	_bar(Vector2(size.x - 196, size.y - 280), 170, g.combat.mg_heat, "TRAVOU" if g.combat.mg_jam else "CALOR", RED if g.combat.mg_heat > 0.7 or g.combat.mg_jam else AMBER)


## The stoker works with the real objects; tags show what is worth touching.
func _stoker() -> void:
	var tags := []
	if g.held == "":
		if g.fire_heat < 0.8:
			tags.append(["coal", "CARVÃO"])
		if g.breech == 0:
			tags.append(["rack_ap", "PERFURANTE" + (" (pedida)" if g.want_shell == 0 else "")])
			tags.append(["rack_he", "EXPLOSIVA" + (" (pedida)" if g.want_shell == 1 else "")])
	elif g.held == "coal":
		tags.append(["furnace", "JOGAR NA FORNALHA"])
	else:
		tags.append(["breech", "CARREGAR"])
	for i in g.leaks.size():
		if g.leaks[i]:
			tags.append(["leak%d" % i, "FECHAR VÁLVULA"])
	var fwd := -g.cam.global_basis.z
	var edge := 0
	for t in tags:
		var p: Vector3 = g.inner.ctl[t[0]].global_position
		var v := p - g.cam.global_position
		var s := Vector2.ZERO
		if v.normalized().dot(fwd) > 0.45:
			s = g.cam.unproject_position(p) * size / Vector2(g.view[1].size)
		if s != Vector2.ZERO and Rect2(90, 170, size.x - 180, size.y - 280).has_point(s):
			_box("do_" + t[0], Rect2(s - Vector2(96, 24), Vector2(192, 48)), t[1], true, AMBER, 23)
		else:
			# out of view: a tab on the side to turn towards
			var side := v.normalized().dot(g.cam.global_basis.x)
			var x := size.x - 226.0 if side > 0 else 16.0
			_box("do_" + t[0], Rect2(x, 380 + edge * 56, 210, 48), ("%s >" if side > 0 else "< %s") % t[1], false, AMBER, 22)
			edge += 1
	var hands := {"": "Mãos livres", "coal": "Pá cheia de carvão", "AP": "Projétil perfurante", "HE": "Projétil explosivo"}
	_txt(Vector2(size.x * 0.5, size.y - 24), hands[g.held], 28, AMBER, 1)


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
