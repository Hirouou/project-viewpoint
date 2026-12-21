class_name Avatar
extends Node3D
## Chunky low-poly crew member: ushanka hat, headphones, padded coat.

var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var head: Node3D
var body: Node3D
var held: Node3D
var _walk := 0.0
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var target_pitch := 0.0
var seated := false


func setup(hat: Color, pname: String, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var coat = [Color(0.3, 0.27, 0.2), Color(0.24, 0.22, 0.2), Color(0.32, 0.24, 0.16)][seed_ % 3]
	var skin = [Color(0.8, 0.6, 0.48), Color(0.62, 0.44, 0.32), Color(0.45, 0.3, 0.22)][rng.randi() % 3]
	body = Node3D.new()
	add_child(body)
	var bk := Kit.new(seed_)
	bk.boxp(Vector3(0, 1.15, 0), Vector3(0.48, 0.62, 0.3), coat)
	bk.boxp(Vector3(0, 0.88, 0), Vector3(0.5, 0.12, 0.32), Color(0.12, 0.1, 0.08))
	bk.boxp(Vector3(0, 1.3, -0.16), Vector3(0.2, 0.2, 0.03), coat * 0.8)
	bk.boxp(Vector3(0.12, 1.2, 0.17), Vector3(0.22, 0.32, 0.1), Color(0.25, 0.22, 0.15))
	bk.instance(body, false, 2)
	head = Node3D.new()
	body.add_child(head)
	head.position = Vector3(0, 1.52, 0)
	var hk := Kit.new(seed_ + 1)
	hk.boxp(Vector3(0, 0.12, 0), Vector3(0.26, 0.28, 0.26), skin)
	hk.boxp(Vector3(0, 0.1, -0.135), Vector3(0.05, 0.07, 0.04), skin * 0.9)
	hk.boxp(Vector3(-0.065, 0.16, -0.132), Vector3(0.04, 0.03, 0.01), Color(0.05, 0.04, 0.03))
	hk.boxp(Vector3(0.065, 0.16, -0.132), Vector3(0.04, 0.03, 0.01), Color(0.05, 0.04, 0.03))
	hk.boxp(Vector3(0, 0.035, -0.132), Vector3(0.12, 0.025, 0.01), Color(0.3, 0.15, 0.12))
	if rng.randf() < 0.5:
		hk.boxp(Vector3(0, 0.07, -0.135), Vector3(0.14, 0.035, 0.02), Color(0.2, 0.12, 0.08))
	# ushanka
	hk.boxp(Vector3(0, 0.3, 0.0), Vector3(0.32, 0.14, 0.32), hat)
	hk.boxp(Vector3(0, 0.28, -0.17), Vector3(0.3, 0.1, 0.06), hat * 0.8)
	hk.boxp(Vector3(-0.17, 0.12, 0.02), Vector3(0.05, 0.22, 0.22), hat * 0.85)
	hk.boxp(Vector3(0.17, 0.12, 0.02), Vector3(0.05, 0.22, 0.22), hat * 0.85)
	# headphones
	hk.boxp(Vector3(-0.2, 0.12, 0.02), Vector3(0.05, 0.11, 0.11), Color(0.08, 0.08, 0.08))
	hk.boxp(Vector3(0.2, 0.12, 0.02), Vector3(0.05, 0.11, 0.11), Color(0.08, 0.08, 0.08))
	hk.boxp(Vector3(0, 0.39, 0.02), Vector3(0.4, 0.03, 0.04), Color(0.08, 0.08, 0.08))
	hk.instance(head, false, 2)
	for s in [-1, 1]:
		var leg := Node3D.new()
		body.add_child(leg)
		leg.position = Vector3(s * 0.12, 0.85, 0)
		var lk := Kit.new(seed_ + 3)
		lk.boxp(Vector3(0, -0.4, 0), Vector3(0.17, 0.8, 0.2), Color(0.18, 0.18, 0.16))
		lk.boxp(Vector3(0, -0.8, -0.04), Vector3(0.18, 0.12, 0.28), Color(0.08, 0.06, 0.05))
		lk.instance(leg, false, 2)
		legs.append(leg)
		var arm := Node3D.new()
		body.add_child(arm)
		arm.position = Vector3(s * 0.31, 1.4, 0)
		var ak := Kit.new(seed_ + 4)
		ak.boxp(Vector3(0, -0.28, 0), Vector3(0.13, 0.56, 0.15), coat * 0.95)
		ak.boxp(Vector3(0, -0.6, 0), Vector3(0.1, 0.1, 0.1), skin)
		ak.instance(arm, false, 2)
		arms.append(arm)
	var lab := Label3D.new()
	lab.text = pname
	lab.font_size = 28
	lab.pixel_size = 0.004
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.modulate = Color(hat.r + 0.3, hat.g + 0.3, hat.b + 0.3)
	lab.position = Vector3(0, 2.05, 0)
	lab.layers = 2
	add_child(lab)
	held = Node3D.new()
	body.add_child(held)
	held.position = Vector3(0, 1.1, -0.35)


func set_held(item: String) -> void:
	for c in held.get_children():
		c.queue_free()
	if item == "":
		return
	var k := Kit.new(5)
	if item == "coal":
		k.boxp(Vector3(0, 0, -0.2), Vector3(0.25, 0.03, 0.3), Kit.IRON)
		k.boxp(Vector3(0, 0.06, -0.2), Vector3(0.18, 0.08, 0.2), Color(0.05, 0.05, 0.05))
		k.rod(Vector3(0, 0, 0), Vector3(0, 0.1, 0.5), 0.03, Kit.WOOD)
	else:
		k.cyl(Kit.xf(Vector3.ZERO, Vector3(PI * 0.5, 0, 0)), 0.07, 0.07, 0.6, 8, Kit.BRASS)
		k.cyl(Kit.xf(Vector3(0, 0, -0.38), Vector3(PI * 0.5, 0, 0)), 0.065, 0.0, 0.2, 8, Kit.RED if item == "HE" else Color(0.3, 0.3, 0.3))
	k.instance(held, false, 2)


func update_anim(delta: float) -> void:
	var prev := position
	position = position.lerp(target_pos, 1.0 - exp(-12.0 * delta))
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, clampf(target_pitch, -0.6, 0.6), 1.0 - exp(-10.0 * delta))
	var spd := (position - prev).length() / maxf(delta, 0.001)
	if seated:
		legs[0].rotation.x = 1.4
		legs[1].rotation.x = 1.4
		body.position.y = -0.35
		arms[0].rotation.x = 0.9
		arms[1].rotation.x = 0.9
		return
	body.position.y = 0.0
	if spd > 0.2:
		_walk += delta * 9.0
	else:
		_walk = lerpf(_walk, roundf(_walk / PI) * PI, 0.2)
	var sw := sin(_walk) * 0.6
	legs[0].rotation.x = sw
	legs[1].rotation.x = -sw
	var carrying := held.get_child_count() > 0
	arms[0].rotation.x = 1.2 if carrying else -sw * 0.8
	arms[1].rotation.x = 1.2 if carrying else sw * 0.8
