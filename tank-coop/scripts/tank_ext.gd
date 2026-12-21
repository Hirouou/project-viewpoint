class_name TankExt
extends Node3D
## The steam tank as seen from outside. Forward is -Z.

var turret: Node3D
var gun: Node3D  # pitches
var barrel: Node3D  # recoils
var periscope: Node3D
var muzzle: Node3D
var cam_visor: Node3D
var cam_scope: Node3D
var cam_peri: Node3D
var wheels: Array[Node3D] = []
var smoke: CPUParticles3D
var snow_kick: Array[CPUParticles3D] = []
var headlight: SpotLight3D
var flesh: Array[Node3D] = []


func _init() -> void:
	name = "TankExt"
	var k := Kit.new(4)
	k.grime_h = 1.6
	var hull := Color(0.3, 0.27, 0.22)
	# lower hull and sloped glacis
	k.boxp(Vector3(0, 1.05, 0.2), Vector3(3.0, 1.1, 6.4), hull)
	k.extrude(Kit.xf(Vector3(0, 1.05, -3.35), Vector3(0, PI * 0.5, 0)), PackedVector2Array([Vector2(-0.3, -0.55), Vector2(0.25, -0.55), Vector2(0.25, 0.55), Vector2(-0.6, 0.55)]), 3.0, hull * 0.95)
	k.boxp(Vector3(0, 1.75, 0.6), Vector3(3.6, 0.3, 6.0), hull * 1.08)
	# boiler bulge at the rear with rivet bands
	k.cyl(Kit.xf(Vector3(0, 2.2, 2.6), Vector3(PI * 0.5, 0, 0)), 1.15, 1.15, 2.2, 10, Kit.RUST)
	for z in [1.7, 2.6, 3.5]:
		k.cyl(Kit.xf(Vector3(0, 2.2, z), Vector3(PI * 0.5, 0, 0)), 1.22, 1.22, 0.14, 10, Kit.IRON)
	k.cyl(Kit.xf(Vector3(0.6, 3.6, 3.1)), 0.32, 0.38, 2.0, 8, Kit.IRON)
	k.cyl(Kit.xf(Vector3(0.6, 4.65, 3.1)), 0.5, 0.36, 0.25, 8, Kit.IRON)
	# side skirts, fenders, stowage
	for s in [-1, 1]:
		k.boxp(Vector3(s * 1.75, 1.3, 0.3), Vector3(0.12, 0.8, 7.0), hull * 0.9)
		for i in 5:
			k.boxp(Vector3(s * 1.82, 1.3, -2.6 + i * 1.4), Vector3(0.04, 0.7, 0.08), Kit.IRON)
		k.boxp(Vector3(s * 1.5, 1.98, -1.8), Vector3(0.6, 0.35, 1.2), Color(0.25, 0.22, 0.14))
		k.boxp(Vector3(s * 1.5, 1.98, -0.4), Vector3(0.6, 0.35, 0.9), Kit.WOOD * 0.7)
		# hanging chains
		for c in 7:
			k.boxp(Vector3(s * 1.86, 1.0 - c * 0.12, -1.0 + (c % 2) * 0.05), Vector3(0.05, 0.14, 0.1), Kit.IRON, Vector3(0, c * 1.3, 0))
	# driver visor block
	k.boxp(Vector3(-0.8, 1.72, -3.05), Vector3(0.9, 0.35, 0.4), hull * 0.8)
	k.boxp(Vector3(-0.8, 1.72, -3.26), Vector3(0.7, 0.07, 0.05), Color(0.02, 0.02, 0.02))
	# rivets on glacis
	for x in range(-6, 7):
		k.boxp(Vector3(x * 0.22, 1.6, -3.0), Vector3(0.06, 0.06, 0.06), Kit.IRON)
	# tracks (static links) - road wheels are separate so they spin
	for s in [-1, 1]:
		k.boxp(Vector3(s * 1.95, 0.42, 0.2), Vector3(0.7, 0.18, 7.6), Kit.IRON)
		k.boxp(Vector3(s * 1.95, 1.48, 0.2), Vector3(0.7, 0.12, 7.0), Kit.IRON)
		for i in 26:
			k.boxp(Vector3(s * 1.95, 0.32, -3.5 + i * 0.29), Vector3(0.72, 0.06, 0.12), Kit.IRON * 1.4)
	var hull_mi := k.instance(self)
	hull_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for s in [-1, 1]:
		for i in 6:
			var w := Node3D.new()
			add_child(w)
			w.position = Vector3(s * 1.95, 0.85, -2.6 + i * 1.1)
			var wk := Kit.new(10 + i)
			wk.cyl(Kit.xf(Vector3.ZERO, Vector3(0, 0, PI * 0.5)), 0.48, 0.48, 0.5, 8, Kit.IRON * 1.6)
			wk.boxp(Vector3(0, 0, 0), Vector3(0.52, 0.12, 0.7), Kit.RUST)
			wk.instance(w)
			wheels.append(w)
	# turret
	turret = Node3D.new()
	add_child(turret)
	turret.position = Vector3(0, 1.9, -0.4)
	var tk := Kit.new(6)
	tk.grime_h = 0.0
	tk.cyl(Kit.xf(Vector3(0, 0.5, 0)), 1.55, 1.3, 1.0, 8, hull * 1.05)
	tk.boxp(Vector3(0, 0.55, -1.3), Vector3(1.2, 0.8, 0.8), hull)
	tk.boxp(Vector3(0, 0.55, 1.5), Vector3(1.8, 0.7, 0.6), hull * 0.9)
	tk.cyl(Kit.xf(Vector3(0.7, 1.1, 0.5)), 0.42, 0.42, 0.25, 8, Kit.IRON)
	for a in 8:
		var ang := a * TAU / 8.0
		tk.boxp(Vector3(cos(ang) * 1.42, 0.75, sin(ang) * 1.42), Vector3(0.08, 0.08, 0.08), Kit.IRON)
	tk.boxp(Vector3(-0.9, 0.95, 1.3), Vector3(0.05, 0.9, 0.05), Kit.IRON)
	tk.instance(turret)
	gun = Node3D.new()
	turret.add_child(gun)
	gun.position = Vector3(0, 0.55, -1.6)
	barrel = Node3D.new()
	gun.add_child(barrel)
	var gk := Kit.new(8)
	gk.cyl(Kit.xf(Vector3(0, 0, -2.4), Vector3(PI * 0.5, 0, 0)), 0.14, 0.16, 4.6, 8, Kit.IRON * 1.5)
	gk.cyl(Kit.xf(Vector3(0, 0, -0.3), Vector3(PI * 0.5, 0, 0)), 0.32, 0.32, 0.7, 8, hull)
	gk.boxp(Vector3(0, 0, -4.75), Vector3(0.42, 0.3, 0.5), Kit.IRON * 1.2)
	for z in [-1.4, -2.6, -3.6]:
		gk.cyl(Kit.xf(Vector3(0, 0, z), Vector3(PI * 0.5, 0, 0)), 0.2, 0.2, 0.15, 8, Kit.RUST)
	gk.instance(barrel)
	muzzle = Node3D.new()
	barrel.add_child(muzzle)
	muzzle.position = Vector3(0, 0, -5.1)
	cam_scope = Node3D.new()
	gun.add_child(cam_scope)
	cam_scope.position = Vector3(0.45, 0.25, -0.2)
	periscope = Node3D.new()
	turret.add_child(periscope)
	periscope.position = Vector3(-0.6, 1.0, 0.4)
	var pk := Kit.new(9)
	pk.boxp(Vector3(0, 0.25, 0), Vector3(0.35, 0.5, 0.35), Kit.IRON)
	pk.boxp(Vector3(0, 0.45, -0.18), Vector3(0.3, 0.14, 0.05), Color(0.6, 0.75, 0.8))
	pk.instance(periscope)
	cam_peri = Node3D.new()
	periscope.add_child(cam_peri)
	cam_peri.position = Vector3(0, 0.45, -0.25)
	cam_visor = Node3D.new()
	add_child(cam_visor)
	cam_visor.position = Vector3(-0.8, 1.72, -3.35)
	# headlamp + glow
	var lk := Kit.new(3)
	lk.boxp(Vector3(1.1, 1.75, -3.2), Vector3(0.35, 0.3, 0.2), Color(1.0, 0.85, 0.55))
	lk.instance(self, true)
	headlight = SpotLight3D.new()
	add_child(headlight)
	headlight.position = Vector3(1.1, 1.8, -3.4)
	headlight.light_color = Color(1.0, 0.82, 0.55)
	headlight.light_energy = 3.0
	headlight.spot_range = 40
	headlight.spot_angle = 24
	headlight.layers = 1
	headlight.light_cull_mask = 1
	headlight.rotation.x = -0.12
	# chimney smoke
	smoke = CPUParticles3D.new()
	add_child(smoke)
	smoke.position = Vector3(0.6, 4.8, 3.1)
	smoke.amount = 40
	smoke.lifetime = 4.0
	smoke.local_coords = false
	smoke.direction = Vector3(0, 1, 0.3)
	smoke.spread = 12
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.5
	smoke.gravity = Vector3(0.3, 0.4, 0.6)
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 1.6
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.4))
	sc.add_point(Vector2(1, 2.6))
	smoke.scale_amount_curve = sc
	var grad := Gradient.new()
	grad.set_color(0, Color(0.1, 0.09, 0.09, 0.9))
	grad.set_color(1, Color(0.35, 0.35, 0.37, 0.0))
	smoke.color_ramp = grad
	var sm := BoxMesh.new()
	sm.size = Vector3(0.9, 0.9, 0.9)
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	smoke.mesh = sm
	for s in [-1, 1]:
		var p := CPUParticles3D.new()
		add_child(p)
		p.position = Vector3(s * 1.95, 0.4, 3.6)
		p.amount = 20
		p.lifetime = 0.8
		p.local_coords = false
		p.direction = Vector3(0, 1, 1)
		p.spread = 30
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(0, -9, 0)
		var pm := BoxMesh.new()
		pm.size = Vector3(0.18, 0.18, 0.18)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Kit.SNOW
		pm.material = pmat
		p.mesh = pm
		p.emitting = false
		snow_kick.append(p)


func animate(speed: float, yaw_rate: float, turret_yaw: float, gun_pitch: float, peri_yaw: float, throttle: float, delta: float) -> void:
	turret.rotation.y = turret_yaw
	gun.rotation.x = gun_pitch
	periscope.rotation.y = peri_yaw
	for i in wheels.size():
		var side := -1.0 if i < 6 else 1.0
		var v := speed + side * yaw_rate * 1.9
		wheels[i].rotation.x -= v / 0.48 * delta
	smoke.amount_ratio = clampf(0.35 + absf(throttle) * 0.65, 0.0, 1.0)
	smoke.initial_velocity_max = 3.0 + absf(throttle) * 3.0
	for p in snow_kick:
		p.emitting = absf(speed) > 1.0
	barrel.position.z = lerpf(barrel.position.z, 0.0, 1.0 - exp(-4.0 * delta))


func recoil() -> void:
	barrel.position.z = 0.6
