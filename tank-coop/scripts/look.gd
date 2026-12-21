class_name Look
extends RefCounted
## Shared lighting / atmosphere setup: cold overcast outside, warm inside.


static func make_environment(parent: Node) -> WorldEnvironment:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.38, 0.42)
	sm.sky_horizon_color = Color(0.58, 0.58, 0.6)
	sm.ground_bottom_color = Color(0.3, 0.3, 0.32)
	sm.ground_horizon_color = Color(0.58, 0.58, 0.6)
	sm.sun_angle_max = 0.0
	sm.sky_curve = 0.25
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.45, 0.52)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.56, 0.6)
	env.fog_density = 0.018
	env.fog_sky_affect = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.78, 0.8, 0.86)
	sun.light_energy = 0.75
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	sun.light_cull_mask = 1
	sun.shadow_enabled = false
	parent.add_child(sun)
	return we


static func make_snow(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	parent.add_child(p)
	p.amount = 260
	p.lifetime = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(30, 1, 30)
	p.position = Vector3(0, 14, 0)
	p.direction = Vector3(0.2, -1, 0.1)
	p.spread = 15
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.6, -0.4, 0.2)
	p.local_coords = false
	p.preprocess = 5.0
	var m := BoxMesh.new()
	m.size = Vector3(0.07, 0.07, 0.07)
	m.material = Kit.color_mat(Color(0.92, 0.93, 0.97), true)
	p.mesh = m
	return p
