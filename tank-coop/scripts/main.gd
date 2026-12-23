extends Node
## Menu, lobby, loading and the order of the campaign.

const AMBER := Color(1.0, 0.72, 0.30)
const TIPS := [
	"O olho do Sineiro é o ponto fraco. Perfurante nele.",
	"O homem-bomba do barril vermelho explode junto com quem estiver perto.",
	"Bicho em cima do tanque? O motorista gira no lugar até ele cair.",
	"Perto do fim da fita, recarregue antes que eles voltem.",
	"Barulho atrai. Parado e quieto, o tanque some na neblina.",
	"Canhão vazio? Quem está na metralhadora de baixo larga a arma e carrega na mão.",
	"Na defesa, limpe primeiro quem passou dos sacos de areia.",
	"Fique na linha. Longe dela, a posição cai.",
	"Sem carvão não há pressão. Sem pressão o tanque não anda.",
]

var story: Dictionary
var save_data := {"unlocked": 0}
var game: Game
var view: Array
var ui: Control
var idx := 0
var waiting := {}
var _font: Font = preload("res://fonts/VT323.ttf")
var _stencil: Font = preload("res://fonts/BlackOpsOne.ttf")
var _pick := 0


func _ready() -> void:
	DisplayServer.screen_set_keep_on(true)
	story = JSON.parse_string(FileAccess.get_file_as_string("res://story/story.json"))
	if FileAccess.file_exists("user://save.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
		if d is Dictionary:
			save_data.merge(d, true)
	_pick = clampi(int(save_data.unlocked), 0, story.missions.size() - 1)
	Net.game_started.connect(_start_mission)
	Net.players_changed.connect(func():
		if game == null and _screen == "lobby":
			_lobby())
	Net.joined.connect(func(): _lobby())
	Net.join_failed.connect(func(): _menu("Não deu para entrar na sala."))
	Net.host_lost.connect(func():
		_drop_game()
		_menu("A sala foi encerrada."))
	Net.peer_ready.connect(func(id): waiting.erase(id))
	_menu()

var _screen := ""
var camp: MenuScene
var camp_view: Array


func _save() -> void:
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save_data))


# ---------------------------------------------------------------- widgets
func _fresh(name_: String, art := true) -> VBoxContainer:
	_screen = name_
	if ui:
		ui.queue_free()
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.014, 0.011)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	if art:
		bg.visible = false
		_camp()
		camp.focus = ""
		# darken the left so the words read over the scene
		var g := GradientTexture2D.new()
		g.gradient = Gradient.new()
		g.gradient.set_color(0, Color(0.01, 0.007, 0.006, 0.86))
		g.gradient.set_color(1, Color(0, 0, 0, 0))
		var t := TextureRect.new()
		t.texture = g
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.anchor_right = 0.62
		t.anchor_bottom = 1.0
		ui.add_child(t)
	var box := VBoxContainer.new()
	box.anchor_left = 0.06
	box.anchor_right = 0.44
	box.anchor_top = 0.10
	box.anchor_bottom = 0.95
	box.add_theme_constant_override("separation", 9)
	ui.add_child(box)
	return box


func _label(p: Node, s: String, size_: int, col := AMBER, f: Font = null) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", f if f else _font)
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	p.add_child(l)
	return l


func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_content_margin_all(9)
	return s


func _button(p: Node, s: String, cb: Callable, big := false) -> Button:
	var b := Button.new()
	b.text = s
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 66 if big else 54)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 36 if big else 30)
	b.add_theme_color_override("font_color", Color(1, 0.88, 0.66) if big else AMBER)
	b.add_theme_stylebox_override("normal", _style(Color(0.34, 0.10, 0.05, 0.92) if big else Color(0.03, 0.02, 0.016, 0.8), Color(AMBER, 0.6)))
	b.add_theme_stylebox_override("hover", _style(Color(0.40, 0.14, 0.07, 0.95), AMBER))
	b.add_theme_stylebox_override("pressed", _style(Color(0.55, 0.20, 0.08, 1), AMBER))
	b.pressed.connect(func():
		Sfx.play("lever", 0.6)
		cb.call())
	p.add_child(b)
	return b


## The live scene behind the menus.
func _camp() -> void:
	if camp:
		return
	camp_view = Look.make_view(self)
	move_child(camp_view[0], 0)
	camp = MenuScene.new()
	camp_view[1].add_child(camp)
	camp.setup(camp_view)


func _drop_camp() -> void:
	if camp:
		remove_child(camp_view[0])
		camp_view[0].queue_free()
		camp = null
		camp_view = []

const JOBS := {
	"ati": ["CANHÃO", "Gira a torre. Troca entre o canhão e a metralhadora de cima.", "Caio"],
	"mot": ["MOTORISTA", "Dirige com as duas alavancas e sacode os bichos.", "Beto"],
	"cap": ["CAPITÃO", "Periscópio, binóculo e arma na escotilha. Marca alvos e dá o ritmo.", "Amaro"],
	"fog": ["METRALHADORA", "Aponta para onde o tanque vira. Também carrega o canhão na mão.", "Ana"],
}


## Choose what to do in the tank. The others do the rest.
func _posts() -> void:
	var b := _fresh("posts")
	_label(b, "SEU POSTO", 60, AMBER, _stencil)
	var mine: String = save_data.get("post", "ati")
	camp.focus = mine
	var d: Label
	var buttons := {}
	for p in ["ati", "mot", "cap", "fog"]:
		var bt := _button(b, JOBS[p][0], func():
			save_data.post = p
			_posts(), p == mine)
		buttons[p] = bt
	d = _label(b, JOBS[mine][1] + " Os outros três postos ficam com a tripulação, e você pode trocar durante a missão.", 27, Color(0.92, 0.86, 0.76))
	_button(b, "PARTIR", func():
		_save()
		Net.solo()
		Net.players[1].post = save_data.get("post", "ati")
		Net.start_game(_pick), true)
	_button(b, "Voltar", func(): _menu())


# ---------------------------------------------------------------- screens
func _menu(msg := "") -> void:
	Net.stop_listening()
	Net.leave()
	var b := _fresh("menu")
	_label(b, "FORNALHA", 76, AMBER, _stencil)
	_label(b, "Quatro pessoas, um tanque a vapor e uma cidade que anda.", 28, Color(0.86, 0.80, 0.70))
	if msg != "":
		_label(b, msg, 28, Color(1, 0.45, 0.3))
	var m: Dictionary = story.missions[_pick]
	_button(b, ("CONTINUAR: " if _pick > 0 else "JOGAR: ") + str(m.title).to_upper(), _posts, true)
	_button(b, "JOGAR COM AMIGOS", _friends)
	if int(save_data.unlocked) > 0:
		_button(b, "ESCOLHER MISSÃO", _missions)
	Sfx.stop_loops()
	Sfx.loop("wind", 0.3)
	Sfx.loop("furnace", 0.25)


func _missions() -> void:
	var b := _fresh("missions")
	_label(b, "MISSÕES", 60, AMBER, _stencil)
	for i in mini(int(save_data.unlocked) + 1, story.missions.size()):
		_button(b, "%d. %s" % [i + 1, story.missions[i].title], func():
			_pick = i
			_menu())
	_button(b, "Voltar", func(): _menu())


func _friends() -> void:
	var b := _fresh("friends")
	Net.start_listening()
	_label(b, "JOGAR COM AMIGOS", 54, AMBER, _stencil)
	_label(b, "Todos no mesmo Wi-Fi. Um cria a sala, os outros entram.", 28, Color(0.86, 0.80, 0.70))
	var n := LineEdit.new()
	n.text = save_data.get("name", "")
	n.placeholder_text = "Seu nome"
	n.max_length = 12
	n.add_theme_font_override("font", _font)
	n.add_theme_font_size_override("font_size", 32)
	n.text_changed.connect(func(t):
		save_data.name = t
		Net.my_name = t if t.strip_edges() != "" else "Tanquista")
	Net.my_name = n.text if n.text.strip_edges() != "" else "Tanquista"
	b.add_child(n)
	_button(b, "CRIAR SALA", func():
		_save()
		if Net.host() == OK:
			_lobby()
		else:
			_menu("Não consegui abrir a sala."), true)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	b.add_child(list)
	_button(b, "Voltar", func(): _menu())
	var tm := Timer.new()
	tm.wait_time = 1.0
	tm.autostart = true
	ui.add_child(tm)
	var refresh := func():
		for c in list.get_children():
			c.queue_free()
		if Net.found.is_empty():
			_label(list, "Procurando salas por perto...", 28, Color(0.7, 0.62, 0.52))
		for ip in Net.found:
			var r: Dictionary = Net.found[ip]
			_button(list, "ENTRAR: %s (%d/4)" % [r.name, r.count], func():
				_save()
				Net.join(ip)
				_label(b, "Entrando...", 28))
	tm.timeout.connect(refresh)
	refresh.call()


func _lobby() -> void:
	Net.stop_listening()
	var b := _fresh("lobby")
	_label(b, "SALA", 60, AMBER, _stencil)
	for p in ["ati", "mot", "cap", "fog"]:
		var who := ""
		var me := false
		for id in Net.players:
			if Net.players[id].get("post", "") == p:
				who = Net.players[id].name
				me = id == Net.my_id()
		if me:
			camp.focus = p
		_button(b, "%s: %s" % [JOBS[p][0], who if who != "" else JOBS[p][2] + " (IA)"], func(): Net.choose_post(p), me)
	var idle := []
	for id in Net.players:
		if Net.players[id].get("post", "") == "":
			idle.append(Net.players[id].name)
	if not idle.is_empty():
		_label(b, "Sem posto ainda: " + ", ".join(idle), 27, Color(0.9, 0.7, 0.5))
	if Net.is_host():
		_button(b, "COMEÇAR: " + str(story.missions[_pick].title).to_upper(), func(): Net.start_game(_pick), true)
	else:
		_label(b, "Esperando o dono da sala começar.", 28)
	_button(b, "Sair", func(): _menu())


func _loading(i: int) -> void:
	var m: Dictionary = story.missions[i]
	var b := _fresh("loading", false)
	_label(b, "MISSÃO %d" % (i + 1), 32, Color(0.86, 0.80, 0.70))
	_label(b, str(m.title).to_upper(), 66, AMBER, _stencil)
	_label(b, m.place, 32, Color(0.95, 0.9, 0.8))
	_label(b, m.brief, 32, Color(0.86, 0.80, 0.70))
	_label(b, "", 20)
	_label(b, TIPS[i % TIPS.size()], 28, Color(0.72, 0.62, 0.48))
	_label(b, "Carregando...", 28, AMBER)


# ------------------------------------------------------------------- game
func _drop_game() -> void:
	if view:
		view[0].get_parent().remove_child(view[0])
		view[0].queue_free()
		view = []
	if game:
		if is_instance_valid(game.hud):
			game.hud.queue_free()
		if is_instance_valid(game.optic):
			game.optic.queue_free()
	game = null
	Sfx.stop_loops()


func _start_mission(i: int) -> void:
	idx = i
	_drop_game()
	_loading(i)
	waiting = {}
	if Net.is_host():
		for id in Net.players:
			if id != 1:
				waiting[id] = true
	_drop_camp()
	# let the loading screen reach the glass before the heavy work
	for k in 3:
		await get_tree().process_frame
	view = Look.make_view(self)
	move_child(view[0], 0)
	var optic := Optic.new()
	add_child(optic)
	var g := Game.new()
	g.name = "Game"
	view[1].add_child(g)
	g.setup(story, i, save_data, view, optic)
	var hud := Hud.new()
	add_child(hud)
	hud.g = g
	g.hud = hud
	g.over.connect(_mission_over)
	hud.quit.connect(func():
		_drop_game()
		_menu())
	game = g
	_lighten()
	move_child(ui, get_child_count() - 1)
	if Net.is_host():
		var t := 0.0
		while not waiting.is_empty() and t < 25.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		if game != g:
			return
		g.ready_to_start()
	else:
		Net.im_ready.rpc_id(1)
		while is_instance_valid(g) and g.state == "load":
			await get_tree().process_frame
	if ui:
		ui.queue_free()
		ui = null
		_screen = ""


func _mission_over(_won: bool) -> void:
	var next := idx + 1
	save_data.unlocked = mini(maxi(int(save_data.unlocked), next), story.missions.size() - 1)
	_pick = mini(next, story.missions.size() - 1)
	_save()
	if next < story.missions.size():
		if Net.is_host():
			Net.start_game(next)
	else:
		_drop_game()
		_credits()


func _credits() -> void:
	var b := _fresh("credits")
	_label(b, "FORNALHA", 80, AMBER, _stencil)
	_label(b, "Fim da campanha.", 38, Color(0.95, 0.9, 0.8))
	_label(b, "Vozes sintetizadas com Supertonic 3 (Supertone, OpenRAIL-M). Tiros gravados: The Free Firearm Sound Library, rubberduck e kurt (CC0). Fontes VT323 e Black Ops One (OFL). Feito em Godot.", 25, Color(0.7, 0.62, 0.52))
	_button(b, "VOLTAR AO MENU", func(): _menu(), true)


var _slow := 0.0
var _level := 0


func _process(dt: float) -> void:
	if game == null or view.is_empty() or game.state != "play" or _level >= 3:
		return
	_slow = maxf(0.0, _slow + (dt if dt > 1.0 / 26.0 else -dt * 0.5))
	if _slow > 4.0:
		_slow = 0.0
		_level += 1
		_lighten()


func _lighten() -> void:
	if _level >= 1:
		for c in game.cam.get_children():
			c.visible = false
	if _level >= 2:
		for c in game.get_children():
			if c is DirectionalLight3D:
				c.shadow_enabled = false
	if _level >= 3:
		view[0].stretch_shrink = 3
