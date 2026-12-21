extends SceneTree
## Renders still shots of the models: godot --path . -s tools/preview.gd -- outdir

var shots := []
var frame := 0
var cam: Camera3D
var out := "res://build"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var root3d := Node3D.new()
	get_root().add_child(root3d)
	Look.make_environment(root3d)
	var city := City.new(1234)
	city.build(root3d)
	var ext := TankExt.new()
	root3d.add_child(ext)
	ext.position = City.START + Vector3(0, 0, -30)
	ext.turret.rotation.y = 0.3
	var inner := TankInt.new()
	root3d.add_child(inner)
	inner.position = Vector3(0, -200, 0)
	inner.finalize()
	inner.ammo_label.text = "PERF 12 · EXPL 08"
	inner.leak_fx[1].emitting = true
	var combat := Combat.new()
	root3d.add_child(combat)
	for i in 3:
		var c = combat._make_creature(i)
		root3d.add_child(c)
		c.position = ext.position + Vector3(-3 + i * 3.5, 0, -14 - i * 2)
		c.rotation.y = PI + 0.4 * i
	var tur = combat._make_turret(9)
	root3d.add_child(tur)
	tur.position = ext.position + Vector3(9, 0, -40)
	tur.rotation.y = 0.6
	var av := Avatar.new()
	inner.add_child(av)
	av.setup(Net.HAT_COLORS[0], "Ivan", 3)
	av.position = TankInt.SEATS.gunner.pos
	av.seated = true
	av.target_pos = av.position
	av.update_anim(0.016)
	var av2 := Avatar.new()
	inner.add_child(av2)
	av2.setup(Net.HAT_COLORS[1], "Olga", 4)
	av2.position = Vector3(-0.3, 0, 0.9)
	av2.target_pos = av2.position
	av2.rotation.y = 2.6
	av2.target_yaw = 2.6
	av2.set_held("coal")
	cam = Camera3D.new()
	cam.fov = 70
	cam.far = 400
	root3d.add_child(cam)
	var I := inner.position
	shots = [
		["interior_driver", I + Vector3(-1.5, 1.25, -2.2), I + Vector3(-1.5, 1.0, -3.4)],
		["interior_back", I + Vector3(-0.5, 1.6, -2.4), I + Vector3(0.6, 1.0, 2.5)],
		["interior_commander", I + Vector3(-1.5, 1.62, 1.5), I + Vector3(0.8, 1.2, -1.2)],
		["interior_furnace", I + Vector3(0.2, 1.5, 0.6), I + Vector3(1.4, 0.8, 2.6)],
		["exterior_tank", ext.position + Vector3(7, 3.5, -9), ext.position + Vector3(0, 1.5, 0)],
		["periscope", ext.position + Vector3(-0.6, 3.4, -0.5), ext.position + Vector3(0, 1.5, -40)],
		["city", ext.position + Vector3(20, 25, 30), ext.position + Vector3(0, 0, -60)],
	]

func _process(_d: float) -> bool:
	frame += 1
	var idx := frame / 8
	if idx >= shots.size():
		return true
	var s = shots[idx]
	cam.global_position = s[1]
	cam.look_at(s[2], Vector3.UP)
	cam.cull_mask = 2 if s[0].begins_with("interior") else 1
	if frame % 8 == 7:
		var img := get_root().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(out)
		img.save_png(out + "/" + s[0] + ".png")
		print("shot ", s[0])
	return false
