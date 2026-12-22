extends SceneTree
## Bright, neutral turntable of single models to catch geometry bugs.
## godot --path . -s tools/inspect.gd -- outdir name
var frame := 0
var cam: Camera3D
var out := ""
var what := ""
var d := 10.0
var h := 2.0
var ty := 1.5
var subject: Node3D

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	what = a[1]
	var w := Node3D.new()
	get_root().add_child(w)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.5, 0.55)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.7
	we.environment = e
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 1.2
	w.add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	match what:
		"tank":
			subject = TankExt.new()
			d = 9.5; h = 4.0
		"walker":
			subject = Monsters.walker(5, rng)
			d = 26.0; h = 9.0; ty = 8.0
		"creature":
			subject = Monsters.creature(1, rng)
			d = 3.6; h = 1.9; ty = 1.0
		"sapper", "howler":
			subject = Monsters.creature(1, rng, 1 if what == "sapper" else 2)
			d = 3.8; h = 2.0; ty = 1.2
		"heap":
			subject = Monsters.gun_heap(4, rng)
			d = 10.0; h = 4.5; ty = 2.5
		"avatar0", "avatar1", "avatar2":
			subject = Avatar.new()
			subject.setup(Color(0.6, 0.16, 0.1), "", int(what.substr(6)))
			d = 2.3; h = 1.5; ty = 1.0
	w.add_child(subject)
	cam = Camera3D.new()
	cam.cull_mask = 3
	cam.fov = 50
	w.add_child(cam)

func _process(_dt: float) -> bool:
	frame += 1
	var i := (frame - 1) / 3
	if i >= 4:
		return true
	var a: float = [0.6, 2.2, 3.8, 5.4][i]
	cam.position = Vector3(-sin(a) * d, h, -cos(a) * d)
	cam.look_at(Vector3(0, ty, 0))
	if frame % 3 == 0:
		get_root().get_texture().get_image().save_png("%s/%s_%d.png" % [out, what, i])
	return false
