class_name MenuScene
extends Node3D
## The crew at rest: one smoking against the hull, one by the fire, one up on
## the turret, one keeping watch. The camera drifts to whoever is picked.

const AT := Vector3(19.5, 0, 30)
const SHOTS := {
	"": [Vector3(-9.6, 1.55, -6.6), Vector3(-3.6, 1.75, -0.1), 46.0],
	"ati": [Vector3(-5.6, 1.50, -2.9), Vector3(-3.3, 1.42, -0.8), 38.0],
	"fog": [Vector3(-7.6, 1.15, -3.4), Vector3(-5.5, 0.85, -0.2), 38.0],
	"mot": [Vector3(-5.0, 2.7, -5.0), Vector3(-1.6, 3.0, -0.9), 38.0],
	"cap": [Vector3(-6.4, 1.6, -6.7), Vector3(-3.9, 1.45, -4.3), 38.0],
}

var focus := ""
var cam: Camera3D
var ext: TankExt
var crew := {}
var fire: OmniLight3D
var ember: MeshInstance3D
var _smoke: CPUParticles3D
var _t := 0.0
var _from := Vector3.ZERO
var _look := Vector3.ZERO
var _fov := 46.0


func setup(view: Array) -> void:
	Look.make_sun(self)
	Look.set_mood(self, "night")
	City.new(7).build(self, 75.0)
	ext = TankExt.new()
	add_child(ext)
	ext.position = AT
	ext.headlight.light_energy *= 0.6
	Look.make_snow(ext)
	var seeds := {"fog": 0, "cap": 1, "ati": 2, "mot": 3}
	var hats := {"mot": Color(0.24, 0.32, 0.18), "ati": Color(0.26, 0.28, 0.33), "cap": Color(0.45, 0.34, 0.13), "fog": Color(0.45, 0.13, 0.08)}
	var spots := {
		"ati": [Vector3(-2.66, 0.02, -0.9), 1.45],
		"fog": [Vector3(-5.6, 0, 0.35), 0.35],
		"mot": [Vector3(-1.05, 2.18, -0.75), 1.2],
		"cap": [Vector3(-3.9, 0, -4.4), 0.75],
	}
	for p in seeds:
		var a := Avatar.new()
		add_child(a)
		a.setup(hats[p], "", seeds[p])
		a.position = AT + spots[p][0]
		a.rotation.y = spots[p][1]
		crew[p] = a
	_pose()
	# crates, fire, a kettle on a tripod
	var k := Kit.new(12, Kit.T_WOOD, 1.0, 0.02)
	k.boxp(AT + Vector3(-5.62, 0.21, 0.42), Vector3(0.75, 0.42, 0.55), Kit.WOOD, Vector3(0, 0.3, 0))
	k.boxp(AT + Vector3(-6.7, 0.25, -0.5), Vector3(0.6, 0.5, 0.6), Kit.WOOD * 0.8, Vector3(0, 0.8, 0))
	k.boxp(AT + Vector3(-2.95, 0.3, 1.5), Vector3(0.9, 0.6, 0.7), Kit.OLIVE, Vector3(0, 0.2, 0))
	var fp := AT + Vector3(-5.2, 0, -1.25)
	for i in 7:
		var an := TAU * i / 7.0
		k.pipe([fp + Vector3(cos(an) * 0.34, 0.04, sin(an) * 0.34), fp + Vector3(-cos(an) * 0.04, 0.30, 0)], 0.045, Kit.WOOD * 0.45, 5)
	k.tex = Kit.T_IRON
	for i in 3:
		var an := TAU * i / 3.0 + 0.4
		k.pipe([fp + Vector3(cos(an) * 0.55, 0, sin(an) * 0.55), fp + Vector3(0, 1.25, 0)], 0.018, Kit.IRON, 5)
	k.pipe([fp + Vector3(0, 1.25, 0), fp + Vector3(0, 0.78, 0)], 0.008, Kit.IRON, 4)
	k.lathe(Kit.xf(fp + Vector3(0, 0.55, 0)), [Vector2(0.10, 0), Vector2(0.14, 0.05), Vector2(0.13, 0.17), Vector2(0.05, 0.23), Vector2(0.02, 0.26)], 10, Kit.IRON)
	k.tex = Kit.T_CONCRETE
	for i in 10:
		var an := TAU * i / 10.0
		k.ball(Kit.xf(fp + Vector3(cos(an) * 0.5, 0.04, sin(an) * 0.5)), Vector3(0.11, 0.09, 0.10), Kit.CONCRETE * 0.7, 6, 4)
	k.instance(self)
	fire = OmniLight3D.new()
	add_child(fire)
	fire.position = fp + Vector3(0, 0.75, 0)
	fire.light_color = Color(1.0, 0.55, 0.22)
	fire.omni_range = 11.0
	fire.light_cull_mask = 3
	fire.shadow_enabled = false
	var fl := _particles(fp + Vector3(0, 0.12, 0), 26, 0.75, 0.9, 0.16, 0.42, [Color(1, 0.85, 0.45, 0.9), Color(1, 0.4, 0.08, 0.7), Color(0.4, 0.04, 0, 0)], true)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fl.emission_sphere_radius = 0.17
	var em := _particles(fp + Vector3(0, 0.4, 0), 14, 2.6, 1.0, 0.02, 0.05, [Color(1, 0.7, 0.3, 1), Color(1, 0.35, 0.1, 0.9), Color(0.5, 0.05, 0, 0)], true)
	em.spread = 32
	# a soft fill so faces read against the night
	var rim := OmniLight3D.new()
	add_child(rim)
	rim.position = AT + Vector3(-7.5, 3.2, -5.5)
	rim.light_color = Color(0.55, 0.66, 0.95)
	rim.light_energy = 3.2
	rim.omni_range = 11.0
	rim.light_cull_mask = 3
	# the cigarette
	ember = Kit.halo(self, Vector3.ZERO, 0.07, Color(1.0, 0.45, 0.12, 1.0))
	_smoke = _particles(Vector3.ZERO, 16, 2.4, 0.25, 0.03, 0.16, [Color(0.6, 0.6, 0.62, 0.35), Color(0.5, 0.5, 0.52, 0.22), Color(0.4, 0.4, 0.42, 0)], false)
	cam = Camera3D.new()
	add_child(cam)
	Look.add_ssao(cam)
	Look.set_mode(cam, view[0], false)
	cam.cull_mask = 3
	_from = AT + SHOTS[""][0]
	_look = AT + SHOTS[""][1]


func _particles(at: Vector3, n: int, life: float, v: float, s0: float, s1: float, ramp: Array, add: bool) -> CPUParticles3D:
	var p := Fx._burst(self, at, n, life, Vector3.UP, 12, v * 0.6, v, s0, s1, Vector3(0.05, 0.25, 0), ramp, "puff" if s1 > 0.06 else "halo", add)
	p.one_shot = false
	p.explosiveness = 0.0
	# _burst arranges for its node to be freed; this one stays
	p.set_meta("keep", true)
	return p


func _pose() -> void:
	var a: Avatar = crew.ati
	# back against the track guard, one boot up on the wheel
	a.rotation.x = 0.13
	a.legs[0].rotation.x = 0.25
	a.legs[1].rotation.x = 0.75
	a.knees[1].rotation.x = -1.25
	a.knees[0].rotation.x = -0.05
	a.arms[0].rotation.x = -0.1
	a.elbows[0].rotation.x = 1.0
	var f: Avatar = crew.fog
	f.body.position.y = -0.40
	for i in 2:
		f.legs[i].rotation.x = 1.42
		f.legs[i].rotation.y = 0.16 * (1 - 2 * i)
		f.knees[i].rotation.x = -1.35
		f.arms[i].rotation.x = 0.75
		f.elbows[i].rotation.x = 0.55
	f.body.rotation.x = -0.14
	var m: Avatar = crew.mot
	for i in 2:
		m.legs[i].rotation.x = 1.30
		m.knees[i].rotation.x = -1.1
		m.arms[i].rotation.x = -0.45
		m.elbows[i].rotation.x = 0.1
	m.body.rotation.x = 0.16
	var c: Avatar = crew.cap
	c.legs[0].rotation.z = -0.07
	c.legs[1].rotation.z = 0.07
	c.arms[0].rotation.x = -0.35
	c.arms[1].rotation.x = -0.35
	c.elbows[0].rotation.x = 0.7
	c.elbows[1].rotation.x = 0.7


func _process(dt: float) -> void:
	_t += dt
	ext.animate(0.0, 0.0, 0.12, 0.04, 0.25 * sin(_t * 0.15), 0.1, dt)
	fire.light_energy = 5.2 * (0.85 + 0.12 * sin(_t * 11.0) * sin(_t * 7.3) + 0.08 * sin(_t * 23.0))
	for p in crew:
		var a: Avatar = crew[p]
		a._blink -= dt
		if a._blink < -0.13:
			a._blink = randf_range(1.5, 5.0)
		for l in a.lids:
			l.rotation.x = -0.25 if a._blink < 0.0 else 0.35
		a.body.scale.y = 1.0 + 0.006 * sin(_t * 1.6 + a.position.x)
	# a drag every few seconds: hand up, ember flares, hand down, smoke
	var at: Avatar = crew.ati
	var c := fmod(_t, 7.5)
	var up := smoothstep(0.0, 0.9, c) * (1.0 - smoothstep(2.4, 3.3, c))
	at.arms[1].rotation.x = lerpf(0.1, 0.62, up)
	at.arms[1].rotation.z = lerpf(0.0, -0.35, up)
	at.elbows[1].rotation.x = lerpf(0.7, 2.25, up)
	at.head.rotation = Vector3(lerpf(-0.05, 0.16, smoothstep(3.0, 4.0, c) * (1.0 - smoothstep(5.0, 6.5, c))), 0.25 * sin(_t * 0.4), 0)
	var tip: Vector3 = at.elbows[1].to_global(Vector3(-0.03, -0.42, -0.10))
	ember.global_position = tip
	ember.scale = Vector3.ONE * (0.8 + 1.1 * up * float(c > 0.9 and c < 2.4))
	_smoke.global_position = tip
	var f: Avatar = crew.fog
	for i in 2:
		f.elbows[i].rotation.x = 0.55 + 0.12 * sin(_t * 1.8 + i * 1.5)
	f.head.rotation = Vector3(-0.12, 0.2 * sin(_t * 0.31), 0)
	var m: Avatar = crew.mot
	m.knees[0].rotation.x = -1.1 + 0.28 * sin(_t * 1.9)
	m.knees[1].rotation.x = -1.1 - 0.28 * sin(_t * 1.9)
	m.head.rotation = Vector3(0.22 + 0.05 * sin(_t * 0.6), 0.35 * sin(_t * 0.23), 0)
	var k: Avatar = crew.cap
	k.head.rotation.y = 0.65 * sin(_t * 0.27)
	var s: Array = SHOTS[focus]
	var w := 1.0 - exp(-2.6 * dt)
	_from = _from.lerp(AT + s[0], w)
	_look = _look.lerp(AT + s[1], w)
	_fov = lerpf(_fov, s[2], w)
	cam.position = _from + Vector3(0.18 * sin(_t * 0.21), 0.05 * sin(_t * 0.33), 0)
	cam.look_at(_look)
	cam.fov = _fov
	# the menu sits on the left, so push the picture to the right
	cam.h_offset = -_from.distance_to(_look) * 0.27
