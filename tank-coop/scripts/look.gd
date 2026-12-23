class_name Look
extends RefCounted
## Lighting, atmosphere and the low-res "film" pipeline.

const FOG := Color(0.150, 0.162, 0.185)


static func env_outside() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sky.sky_material = sm
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.54, 0.62)
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = FOG
	env.fog_light_energy = 1.0
	env.fog_density = 0.016
	env.fog_sky_affect = 0.0
	return env


static func env_inside() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.42, 0.28)
	env.ambient_light_energy = 0.20
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	env.fog_enabled = true
	env.fog_light_color = Color(0.030, 0.016, 0.009)
	env.fog_density = 0.05
	env.tonemap_white = 3.0
	return env


static func make_sun(parent: Node) -> DirectionalLight3D:
	var we := WorldEnvironment.new()
	we.environment = env_outside()
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.80, 0.84, 0.92)
	sun.light_energy = 0.85
	sun.rotation = Vector3(deg_to_rad(-32), deg_to_rad(52), 0)
	sun.light_cull_mask = 1
	sun.light_specular = 0.6
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.75
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90
	parent.add_child(sun)
	return sun


## Low-resolution 3D view + film grade. Returns [container, viewport].
static func make_view(parent: Node, shrink := 2) -> Array:
	var c := SubViewportContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.stretch = true
	c.stretch_shrink = shrink
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/post.gdshader")
	c.material = m
	parent.add_child(c)
	var v := SubViewport.new()
	v.own_world_3d = true
	v.audio_listener_enable_3d = true
	c.name = "View"
	v.name = "Vp"
	v.positional_shadow_atlas_size = 1024
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	c.add_child(v)
	return [c, v]


## Full-screen contact-shadow quad that rides on a camera.
static func add_ssao(cam: Camera3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ssao.gdshader")
	m.render_priority = -50
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3.ONE * -1000, Vector3.ONE * 2000)
	mi.layers = 3
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(mi)
	mi.position = Vector3(0, 0, -1)
	return mi


## Switch a camera and the grade between crew compartment and street.
static func set_mode(cam: Camera3D, container: SubViewportContainer, inside: bool) -> void:
	cam.cull_mask = 2 if inside else 1
	cam.environment = env_inside() if inside else null
	cam.near = 0.03 if inside else 0.1
	cam.far = 20.0 if inside else 620.0
	var m: ShaderMaterial = container.material
	m.set_shader_parameter("exposure", 1.35 if inside else 1.45)
	m.set_shader_parameter("saturation", 0.66 if inside else 0.72)
	m.set_shader_parameter("shadow_tint", Vector3(1.0, 0.86, 0.74) if inside else Vector3(0.94, 0.98, 1.06))
	m.set_shader_parameter("vignette", 1.0 if inside else 0.8)
	m.set_shader_parameter("levels", 40.0)


static func make_snow(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	parent.add_child(p)
	p.amount = 500
	p.lifetime = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 5, 22)
	p.position = Vector3(0, 8, -12)
	p.direction = Vector3(0.5, -1, 0.1)
	p.spread = 20
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0.7, -0.4, 0.2)
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.10
	p.local_coords = false
	p.preprocess = 5.0
	p.mesh = QuadMesh.new()
	p.mesh.material = Kit.sprite_mat("halo", false, Color(0.72, 0.76, 0.84, 0.9))
	return p


static func make_dust(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	parent.add_child(p)
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.2, 1.1, 3.0)
	p.position = Vector3(0, 1.3, 0)
	p.gravity = Vector3.ZERO
	p.spread = 180
	p.initial_velocity_min = 0.01
	p.initial_velocity_max = 0.06
	p.scale_amount_min = 0.006
	p.scale_amount_max = 0.014
	p.mesh = QuadMesh.new()
	p.mesh.material = Kit.sprite_mat("halo", true, Color(1.0, 0.6, 0.3, 0.45))
	p.layers = 2
	return p


## Time of day and weather per mission: fog colour, fog density, sky gloom,
## horizon glow, sun colour, sun strength, ambient strength.
const MOODS := {
	"dawn": [Color(0.165, 0.155, 0.165), 0.0046, 0.9, Color(0.16, 0.07, 0.03), Color(0.95, 0.80, 0.66), 0.75, 0.85],
	"grey": [Color(0.17, 0.18, 0.20), 0.0042, 1.15, Color(0, 0, 0), Color(0.80, 0.84, 0.92), 0.95, 1.05],
	"fog": [Color(0.13, 0.135, 0.14), 0.0120, 0.7, Color(0, 0, 0), Color(0.72, 0.76, 0.82), 0.45, 0.85],
	"night": [Color(0.045, 0.055, 0.080), 0.0055, 0.34, Color(0.0, 0.0, 0.0), Color(0.55, 0.66, 0.95), 0.40, 0.50],
	"red": [Color(0.19, 0.095, 0.065), 0.0052, 0.75, Color(0.30, 0.07, 0.02), Color(1.0, 0.56, 0.38), 0.80, 0.75],
	"dusk": [Color(0.15, 0.115, 0.115), 0.0042, 0.7, Color(0.30, 0.12, 0.04), Color(1.0, 0.68, 0.46), 0.95, 0.70],
}


static func set_mood(root: Node, mood: String) -> void:
	var m: Array = MOODS[mood]
	for c in root.get_children():
		if c is WorldEnvironment:
			var e: Environment = c.environment
			e.fog_light_color = m[0]
			e.fog_density = m[1]
			e.ambient_light_energy = m[6]
			var sm: ShaderMaterial = e.sky.sky_material
			sm.set_shader_parameter("gloom", m[2])
			sm.set_shader_parameter("glow", m[3])
			sm.set_shader_parameter("haze", Vector3(m[0].r, m[0].g, m[0].b) * 1.05 / m[2])
		elif c is DirectionalLight3D:
			c.light_color = m[4]
			c.light_energy = m[5]
