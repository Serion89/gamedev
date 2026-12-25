# The baked room, drawn in real time. Files come from build.py, bake.py and post.py.
extends Node3D

const DIR := "res://../"
const SOLID := preload("res://baked.gdshader")
const CLOTH := preload("res://baked_cloth.gdshader")  # the same, seen from both sides
var info: Dictionary


func _ready() -> void:
	info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "room.json"))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(DIR + "room.glb"), state)
	var room := doc.generate_scene(state)
	add_child(room)
	var img := Image.load_from_file(ProjectSettings.globalize_path(DIR + "light.exr"))
	var light := ImageTexture.create_from_image(img)
	var tris := 0
	for mi: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			tris += mi.mesh.surface_get_array_index_len(s) / 3
			mi.set_surface_override_material(s, _material(mi.mesh.surface_get_material(s), mi.name != "Room", light))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if mi.name == "Shell":  # thick outer walls: stop the sun, and fill hairline gaps with dark
			var dark := StandardMaterial3D.new()
			dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dark.albedo_color = Color(0.02, 0.02, 0.02)
			mi.material_override = dark
		if mi.name == "Bulb":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("room triangles: ", tris)
	_lights()
	var cam := Camera3D.new()
	cam.transform = _from_blender(info["cam"])
	cam.fov = info["fov"]
	cam.near = 0.03
	add_child(cam)
	cam.make_current()
	print("camera pos ", cam.position, " rot ", cam.rotation_degrees, " fov ", cam.fov)


func _material(src: BaseMaterial3D, per_vertex: bool, light: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CLOTH if src.resource_name in ["linen", "shade"] else SOLID
	var own: Dictionary = info["mats"].get(src.resource_name, {})
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo_color", src.albedo_color)
	m.set_shader_parameter("rough_tex", src.roughness_texture)
	m.set_shader_parameter("rough", src.roughness * (own.get("rough", 1.0) if src.roughness_texture else 1.0))
	# the grille of the sideboard is painted, not bare metal
	m.set_shader_parameter("metal", 0.0 if src.resource_name == "WoodenTable_03" else src.metallic)
	m.set_shader_parameter("metal_from_tex", src.metallic_texture != null and not own.has("uvscale") and not own.has("rough"))
	if src.normal_enabled:
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("normal_scale", src.normal_scale)
	m.set_shader_parameter("light_map", light)
	m.set_shader_parameter("per_vertex", per_vertex)
	if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		m.set_shader_parameter("cut", 0.5)
	if src.resource_name == "shade":  # lit from inside: keep its weave and warmth below white
		m.set_shader_parameter("light_tint", Vector3(0.34, 0.215, 0.105))
	if src.resource_name == "bulb":
		m.set_shader_parameter("glow", 30.0)
	return m


func _lights() -> void:
	var sun := DirectionalLight3D.new()
	var d: Array = info["sun_dir"]
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(d[0], d[2], -d[1]))
	var c: Array = info["sun_color"]
	sun.light_color = Color(c[0], c[1], c[2]).linear_to_srgb()
	sun.light_energy = info["sun_energy"]
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 9.0
	var env := Environment.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(DIR + "src/sky.hdr")))
	env.sky = Sky.new()
	env.sky.sky_material = pano
	env.background_mode = Environment.BG_SKY
	env.sky_rotation = Vector3(0, deg_to_rad(info["sky_rot"] + 90.0), 0)
	env.background_energy_multiplier = 2.6
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 4.3
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var p := ReflectionProbe.new()
	p.position = Vector3(0.0, 1.3, -0.2)
	p.size = Vector3(5.7, 2.9, 5.7)
	p.box_projection = true
	p.interior = false
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(p)


# Blender: z up. Godot: y up.
func _from_blender(m: Array) -> Transform3D:
	var col := func(i: int) -> Vector3: return Vector3(m[0][i], m[2][i], -m[1][i])
	return Transform3D(Basis(col.call(0), col.call(1), col.call(2)), col.call(3))
