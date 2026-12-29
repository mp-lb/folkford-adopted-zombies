class_name Street
extends Node3D
## Loads the baked street, assigns materials by name, and sets up sun, sky, fog and collision.

const DIR := "res://content/street/"
const TEX := "res://content/textures/"
const LOOK := {
	brick = {desat = 0.15, gain = 0.72}, plaster = {peel = 1.0}, concrete = {}, setts = {wet = 1.0, dirt = 0.5}, slabs = {wet = 0.55, dirt = 0.6},
	metal = {metal = 0.1, dirt = 0.5, gain = 1.7}, panel = {dirt = 0.12}, wood = {dirt = 0.7}, glass = {dirt = 0.3}, dark = {dirt = 0.4}, signs = {dirt = 0.7}, sandbag = {dirt = 0.45},
}
static var info: Dictionary

static func tex(path: String) -> Texture2D: return load(path) if ResourceLoader.exists(path) else null

static func surface(shader: Shader, mat: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	var a := tex(TEX + mat + "_a.png")
	m.set_shader_parameter("albedo_tex", a if a else tex(TEX + mat + ".png"))
	m.set_shader_parameter("normal_tex", tex(TEX + mat + "_n.png"))
	m.set_shader_parameter("orm_tex", tex(TEX + mat + "_o.png"))
	m.set_shader_parameter("pano_tex", tex(DIR + "pano.png"))
	return m

static func load_info() -> void:
	if not info: info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "street.json"))

func _ready() -> void:
	load_info()
	var scene: Node3D = load(DIR + "street.glb").instantiate()
	add_child(scene)
	var world := load("res://shaders/world.gdshader")
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var lm := tex(DIR + "lm_%s.png" % mi.name)
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i).resource_name
			var m: ShaderMaterial
			if mat == "glow":
				m = ShaderMaterial.new(); m.shader = load("res://shaders/glow.gdshader")
			elif mat == "graffiti":
				m = ShaderMaterial.new(); m.shader = load("res://shaders/decal.gdshader"); m.set_shader_parameter("albedo_tex", tex(TEX + "graffiti.png"))
			else:
				m = surface(world, mat)
				m.set_shader_parameter("grime_tex", tex(TEX + "grime.png"))
				if mat == "plaster": m.set_shader_parameter("under_tex", tex(TEX + "brick_a.png"))
				for k in LOOK.get(mat, {}): m.set_shader_parameter(k, LOOK[mat][k])
			if lm: m.set_shader_parameter("lightmap", lm)
			else: m.set_shader_parameter("lm_max", 0.16)  # the far skyline is lit flat
			mi.set_surface_override_material(i, m)
		if mi.name == "far": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_light(self)
	_collide()

## Sun, sky, fog and camera look, shared by every map. Baked maps need no ambient light.
static func add_light(to: Node3D, ambient := 0.0) -> void:
	load_info()
	var d: Array = info.sun
	var sun := DirectionalLight3D.new()
	to.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(d[0], d[2], -d[1]))
	sun.light_color = Color(info.sun_color[0], info.sun_color[1] * 0.94, info.sun_color[2] * 0.84).linear_to_srgb()
	sun.light_energy = info.sun_energy * 0.85
	sun.shadow_enabled = true
	sun.light_cull_mask &= ~City.SHADED
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 155.0  # the whole length of the district, before the fade over the last fifth
	sun.directional_shadow_split_1 = 0.11
	sun.directional_shadow_blend_splits = true  # no visible line where sharp shadows give way to coarse ones
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.radiance_size = Sky.RADIANCE_SIZE_64
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sm.set_shader_parameter("sky_tex", tex(DIR + "sky.png"))
	e.sky.sky_material = sm
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.79, 0.90)
	e.ambient_light_energy = ambient
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.3
	e.tonemap_agx_contrast = 1.0
	e.fog_enabled = true
	e.fog_light_color = Color(0.80, 0.77, 0.72)
	e.fog_light_energy = 0.85
	# Haze only far off. If it starts at the player's feet, shaded walls go from grey to dark as one walks up to them,
	# which looks as if the light were changing.
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_density = 0.72
	e.fog_depth_begin = 25.0
	e.fog_depth_end = 320.0
	e.fog_depth_curve = 1.0
	e.fog_sun_scatter = 0.12
	e.fog_sky_affect = 0.0
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.glow_bloom = 0.0  # only lamps and the sun glow, or the whole picture brightens when a sunny wall comes into view
	e.glow_hdr_threshold = 1.8
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.0
	e.adjustment_saturation = 1.0
	var we := WorldEnvironment.new()
	we.environment = e
	to.add_child(we)

func _collide() -> void:
	var sb := StaticBody3D.new()
	add_child(sb)
	for b: Array in info.boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(b[1][0], b[1][2], b[1][1])
		cs.shape = bs
		cs.position = Vector3(b[0][0], b[0][2], -b[0][1])
		cs.rotation.y = deg_to_rad(b[2])
		sb.add_child(cs)
