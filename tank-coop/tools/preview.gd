extends SceneTree
## Still shots of the models with the real render pipeline.
## godot --path . --rendering-driver opengl3 -s tools/preview.gd -- outdir [filter]

var shots := []
var frame := 0
var cam: Camera3D
var view: Array
var inner: TankInt
var out := "res://build"
var only := ""
var optic: Optic
var clip := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		only = args[1]
		if only.begins_with("clip_"):
			clip = only.substr(5)
	DirAccess.make_dir_recursive_absolute(out)
	view = Look.make_view(get_root())
	optic = Optic.new()
	get_root().add_child(optic)
	var w := Node3D.new()
	view[1].add_child(w)
	Look.make_sun(w)
	var t0 := Time.get_ticks_msec()
	inner = TankInt.new()
	w.add_child(inner)
	inner.position = Vector3(0, -200, 0)
	Look.make_dust(inner).layers = 2
	print("interior tris ", inner._k.tris(), " ms ", Time.get_ticks_msec() - t0)
	inner.visor_view.world_3d = view[1].world_3d
	inner.ammo_label.text = "PERF 12 EXPL 08"
	inner.lever_l.rotation.x = -0.25
	inner.lever_r.rotation.x = 0.12
	inner.needles.drv_pressure.rotation.z = TankInt.gauge_angle(0.62)
	inner.needles.boiler.rotation.z = TankInt.gauge_angle(0.62)
	inner.needles.drv_speed.rotation.z = TankInt.gauge_angle(0.3)
	inner.needles.drv_hull.rotation.z = TankInt.gauge_angle(0.8)
	inner.lamps.drv_sig_fwd.visible = true
	inner.lamps.gun_ready.visible = true
	inner.furnace_door.rotation.y = PI + 1.5
	cam = Camera3D.new()
	w.add_child(cam)
	Look.add_ssao(cam)
	inner.finalize()
	_world(w)
	var I := inner.position
	var S := TankInt.SEATS
	shots = [
		["in_driver", I + S.driver.eye, I + Vector3(-1.45, 1.18, -3.3), 68],
		["in_bow", I + S.bow.eye, I + Vector3(1.45, 1.05, -2.6), 68],
		["in_gunner", I + S.gunner.eye, I + Vector3(1.32, 1.74, -1.05), 68],
		["in_commander", I + S.commander.eye, I + Vector3(-1.25, 1.12, 0.2), 68],
		["in_gunpost", I + Vector3(-1.42, 1.74, 1.78), I + Vector3(-1.48, 1.86, 1.1), 62],
		["in_loader", I + Vector3(-0.15, 1.6, 1.55), I + Vector3(0.75, 1.42, 0.0), 68],
		["in_furnace", I + Vector3(0.35, 1.5, 0.75), I + Vector3(1.15, 0.95, 2.5), 68],
		["in_wide", I + Vector3(-0.55, 1.65, -1.9), I + Vector3(0.2, 1.2, 1.5), 78],
	]
	_more_shots()
	if only != "" and clip == "":
		shots = shots.filter(func(s): return s[0].contains(only))

var tank: TankExt

func _world(w: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	var fg = load("res://tools/fake_game.gd").new()
	fg.city = City.new(7)
	get_root().add_child(fg)
	inner.map_draw.game = fg
	if not (only.substr(0, 3) in ["in_", "sec", "fc_"] or clip == "tripulacao"):
		City.new(7).build(w)
	print("city ms ", Time.get_ticks_msec() - t0)
	tank = TankExt.new()
	w.add_child(tank)
	tank.position = City.START + Vector3(-1.5, 0, -30)
	tank.turret.rotation.y = 0.35
	tank.gun.rotation.x = 0.06
	Look.make_snow(tank)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var spots := [Vector3(16.5, 0, -6), Vector3(21.5, 0, -13), Vector3(14, 0, -22)]
	for i in 3:
		var c = Monsters.creature(i, rng)
		w.add_child(c)
		c.position = spots[i]
		c.rotation.y = PI + [0.5, -0.3, 0.1][i]
	var h = Monsters.gun_heap(4, rng)
	w.add_child(h)
	h.position = Vector3(60, 0, 18)
	h.rotation.y = PI
	# the crew at their posts, hands on the controls
	var I := inner
	var on := func(n: Node3D, p: Vector3) -> Vector3: return I.to_local(n.global_transform * p)
	var hold := [
		[Vector3(-0.02, 1.36, 0.80), Vector3(0.09, 1.70, 0.79)],
		[on.call(I.lever_l, Vector3(0, 0.7, 0.03)), on.call(I.lever_r, Vector3(0, 0.7, 0.03))],
		[on.call(I.wheel_trav, Vector3(0.215, 0, 0.09)), on.call(I.wheel_elev, Vector3(0.18, 0, 0.09))],
		[on.call(I.peri_tube, Vector3(-0.25, -0.2, 0.03)), on.call(I.peri_tube, Vector3(0.25, -0.2, 0.03))]]
	if only.begins_with("sec"):
		for z in [-2.0, 0.0, 1.9]:
			for x in [-1.9, 1.9]:
				inner._light(Vector3(x, 1.9, z), Color(1.0, 0.72, 0.48), 2.4, 3.2)
	for i in 4:
		var a := Avatar.new()
		inner.add_child(a)
		a.setup([Color(0.6, 0.16, 0.1), Color(0.18, 0.34, 0.42), Color(0.62, 0.45, 0.14), Color(0.42, 0.42, 0.36)][i], "", i)
		a.position = TankInt.SEATS[["bow", "driver", "gunner", "commander"][i]].pos
		a.seated = true
		a.hands = hold[i]
		a.visible = not only in ["in_driver", "in_gunner", "in_bow", "in_commander"]
		a.rotation.y = -0.45 if i == 0 else 0.0
		a.target_pos = a.position
		a.target_yaw = a.rotation.y
		a.look_yaw = [0.3, -0.6, 0.6, -0.8][i] if only.begins_with("fc_") else 0.0
		avas.append(a)
	inner.visor_cam.global_transform = tank.cam_visor.global_transform

var avas := []

func _more_shots() -> void:
	var T := tank.position
	var I := inner.position
	shots.append_array([
		["in_face0", I + Vector3(-0.35, 1.68, 0.95), I + Vector3(-0.35, 1.60, 0.35), 40],
		["in_face1", I + Vector3(-0.62, 1.68, -0.62), I + Vector3(-0.4, 1.60, -1.2), 40],
		["in_face2", I + Vector3(0.0, 1.68, 0.95), I + Vector3(0.0, 1.60, 1.55), 40],
		["sec_left", I + Vector3(-8.2, 2.3, -0.3), I + Vector3(0, 1.72, -0.3), 42, 5.95],
		["sec_right", I + Vector3(8.2, 2.3, -0.3), I + Vector3(0, 1.72, -0.3), 42, 5.95],
		["sec_wide", I + Vector3(0.6, 2.25, -2.3), I + Vector3(-0.7, 1.75, 1.3), 80],
		["fc_mot", I + Vector3(-0.86, 1.36, -2.78), I + Vector3(-1.45, 1.22, -2.13), 44],
		["fc_ati", I + Vector3(0.98, 2.08, -0.71), I + Vector3(1.45, 1.88, -0.03), 44],
		["fc_cap", I + Vector3(-0.74, 2.70, 1.16), I + Vector3(-1.45, 2.68, 1.50), 46],
		["fc_fog", I + Vector3(1.98, 1.38, -2.74), I + Vector3(1.45, 1.22, -1.71), 44],
		["ex_bow", T + Vector3(3.6, 1.7, -7.4), T + Vector3(0.5, 2.1, -1.5), 38],
		["ex_tank", T + Vector3(-4.6, 2.3, -7.8), T + Vector3(0, 1.9, 0), 55],
		["ex_tank2", T + Vector3(4.2, 2.0, -7.6), T + Vector3(0, 2.0, 0), 55],
		["ex_street", Vector3(18, 2.4, 4), Vector3(17, 4.2, -60), 60],
		["ex_creature", Vector3(15.2, 1.2, -2.6), Vector3(16.5, 1.15, -6), 50],
		["ex_gun", Vector3(57.5, 1.8, 26.5), Vector3(60, 3.2, 18), 60],
		["ex_op_visor", tank.cam_visor, "visor", 62],
		["ex_op_scope", tank.cam_scope, "scope", 24],
		["ex_op_peri", tank.cam_peri, "peri", 42],
		["ex_block", Vector3(-18, 2.6, -8), Vector3(-26, 7, -60), 65],
	])

func _pose(s: Array) -> void:
	if s[1] is Node3D:
		cam.global_transform = s[1].global_transform
		optic.mode = s[2]
		optic.heading = -cam.global_rotation.y
		optic.dist = 84
	else:
		cam.global_position = s[1]
		cam.look_at(s[2], Vector3.UP)
		optic.mode = ""
	cam.fov = s[3]
	Look.set_mode(cam, view[0], s[0].substr(0, 3) in ["in_", "sec", "fc_"])
	cam.near = s[4] if s.size() > 4 else 0.05


func _process(d: float) -> bool:
	if clip != "":
		return _clip()
	frame += 1
	var idx := (frame - 1) / 10
	if idx >= shots.size():
		return true
	var s = shots[idx]
	inner.animate(minf(d, 0.05), 0.5, 0.6, 1.1, 0.7, false)
	for a in avas:
		a.update_anim(0.1)
	inner.visor_cam.global_transform = tank.cam_visor.global_transform
	_pose(s)
	if frame % 10 == 0:
		get_root().get_texture().get_image().save_png(out + "/" + s[0] + ".png")
		print("shot ", s[0])
	return false


## Moving sequences, one PNG per frame at 20 fps: -- outdir clip_<name>
func _clip() -> bool:
	var dt := 0.05
	var t := frame * dt
	frame += 1
	if frame > 80:
		return true
	var I := inner.position
	if clip != "fogo" and clip != "tripulacao":
		tank.position.z -= 4.2 * dt
	tank.position.y = 0.03 * sin(t * 9.0)
	tank.rotation.x = 0.010 * sin(t * 5.3)
	tank.rotation.z = 0.012 * sin(t * 4.1)
	tank.animate(4.2 if clip != "fogo" else 0.0, 0.0, 0.0 if clip != "fora" else 0.3 * sin(t), 0.04, 0.3 * sin(t * 0.8), 0.7, dt)
	inner.animate(dt, 0.7, t * 1.5, sin(t) * 2.0, 0.7, false, 0.04)
	inner.lever_l.rotation.x = -0.3 + 0.08 * sin(t * 2.0)
	inner.lever_r.rotation.x = -0.3 - 0.08 * sin(t * 2.0)
	inner.visor_cam.global_transform = tank.cam_visor.global_transform
	var shake := Vector3(sin(t * 17.0), sin(t * 23.0), 0) * 0.004
	match clip:
		"motorista":
			var look := Vector3(-1.45 + 0.5 * sin(t * 0.9), 1.18 + 0.12 * sin(t * 0.6), -3.3)
			_pose(["in_", I + TankInt.SEATS.driver.eye + shake, I + look, 70])
		"tripulacao":
			for a in avas:
				a.target_pitch = 0.1 * sin(t * 1.4)
				a.update_anim(dt)
			var a2 := lerpf(-0.5, 0.7, t / 4.0)
			_pose(["in_", I + Vector3(-0.35 + 0.2 * sin(a2), 1.62, 1.15) + shake, I + Vector3(-0.35 + 0.5 * a2, 1.5, 0.0), 62])
		"visor":
			_pose(["ex_", tank.cam_visor, "visor", 62])
		"fora":
			_pose(["ex_", tank.position + Vector3(lerpf(-4.6, 4.4, t / 4.0), 2.0, -8.0), tank.position + Vector3(0, 1.9, 0), 55])
	get_root().get_texture().get_image().save_png("%s/%s_%03d.png" % [out, clip, frame])
	return false
