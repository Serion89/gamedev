# The hero scene in Godot. Everything comes from the shared pack made by ../source.
#
#   godot --path . --resolution 1600x900 -- --pack=C:/path/pack --out=C:/path/out [--level=high] [--time=1.2] [--frames=0:168] [--no-gun]
extends Node3D

const CELL := 12.0
var opt := {"pack": "", "out": "", "level": "high", "time": "0", "frames": "", "cam": ""}
var blob: PackedByteArray
var world: Dictionary
var mats := {}
var reload: Node3D
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var view: SubViewport
var mirror: Camera3D
var level := 2


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	level = ["low", "mid", "high", "extreme"].find(opt.level)
	world = JSON.parse_string(FileAccess.get_file_as_string(opt.pack + "/world.json"))
	blob = FileAccess.get_file_as_bytes(opt.pack + "/world.bin")
	if opt.has("base"):
		load("res://base.gd").build(self)
		world.materials = {}
		world.places = {}
		world.meshes = {"ground": {"lods": [[]]}}
	for n in world.materials:
		mats[n] = material(n, world.materials[n])
	for n in world.places:
		scatter(world.meshes[n], world.places[n])
	var ground: Array = world.meshes.ground.lods[0]
	for s in ground:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh([s])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	cam = Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, world.ground_at_camera + 1.68, 0)
	cam.fov = 52
	cam.set_meta("base", Vector3(-3.5, 0, 0))
	cam.rotation_degrees = cam.get_meta("base")
	cam.near = 0.03
	cam.far = 600
	if opt.cam != "":
		var c := Array(opt.cam.split(",")).map(func(v): return float(v))
		cam.position = Vector3(c[0], c[1], c[2])
		cam.rotation_degrees = Vector3(c[3], c[4], 0)
	if not opt.has("base"):
		light()
		probe()
		water()
		quality()
	if not opt.has("no-gun") and FileAccess.file_exists(opt.pack + "/reload.json"):
		reload = load("res://reload.gd").new()
		cam.add_child(reload)
		reload.build(self, opt.pack)
		reload.pose(float(opt.time))
	run()


func tex(file: String, normal := false) -> Texture2D:
	var img := Image.load_from_file(opt.pack + "/tex/" + file)
	img.generate_mipmaps(normal)
	img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL if normal else Image.COMPRESS_SOURCE_SRGB)
	return ImageTexture.create_from_image(img)


func material(n: String, d: Dictionary) -> Material:
	if d.alpha:
		var m := ShaderMaterial.new()
		m.shader = load("res://foliage.gdshader")
		m.set_shader_parameter("color_map", tex(d.color))
		m.set_shader_parameter("normal_map", tex(n + "_n.jpg", true))
		m.set_shader_parameter("arm_map", tex(n + "_m.jpg"))
		m.set_shader_parameter("leaf", d.leaf)
		return m
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(d.color)
	m.normal_enabled = true
	m.normal_texture = tex(n + "_n.jpg", true)
	var arm := tex(n + "_m.jpg")
	m.ao_enabled = true
	m.ao_texture = arm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = arm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 1.0
	m.metallic_texture = arm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func mesh(subs: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in subs:
		var at := int(s.at)
		var n := int(s.verts)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = blob.slice(at, at + n * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = blob.slice(at + n * 12, at + n * 24).to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = blob.slice(at + n * 24, at + n * 32).to_vector2_array()
		var idx := blob.slice(at + n * 32, at + n * 32 + int(s.indices) * 4).to_int32_array()
		for i in range(0, idx.size(), 3):   # Godot front faces are clockwise
			var t := idx[i + 1]
			idx[i + 1] = idx[i + 2]
			idx[i + 2] = t
		a[Mesh.ARRAY_INDEX] = idx
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.generate_tangents()
		st.commit(out)
		if mats.has(s.mat):
			out.surface_set_material(out.get_surface_count() - 1, mats[s.mat])
	return out


# One MultiMesh per cell and LOD, switched by distance. Cells are 3 m near the player and 12 m further out,
# because the distance is measured to the cell and a near tree must not get a far LOD.
func scatter(m: Dictionary, list: Array) -> void:
	var cells := {}
	for p in list:
		var size := CELL if Vector2(p[0], p[2]).length() > 24.0 else 3.0
		var key := Vector3(floor(p[0] / size), size, floor(p[2] / size))
		if not cells.has(key):
			cells[key] = []
		var b := Basis(Quaternion(p[3], p[4], p[5], p[6])).scaled(Vector3.ONE * p[7])
		cells[key].append(Transform3D(b, Vector3(p[0], p[1], p[2])))
	var reach: float = [0.6, 0.8, 1.0, 1.5][level]
	var begin := 0.0
	for k in m.lods.size():
		var end: float = m.ends[k] * reach * (1.6 if k == 0 else 1.0)   # measured to the middle of the tree, which is high up
		var me := mesh(m.lods[k])
		for key in cells:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = me
			mm.instance_count = cells[key].size()
			for i in cells[key].size():
				mm.set_instance_transform(i, cells[key][i])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_begin = begin
			mi.visibility_range_end = end
			add_child(mi)
		begin = end


func light() -> void:
	env = Environment.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = ImageTexture.create_from_image(Image.load_from_file(opt.pack + "/sky.hdr"))
	var sky := Sky.new()
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var l: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(opt.pack + "/light.json"))
	env.sky_rotation.y = deg_to_rad(l.godot_sky_yaw)
	env.background_energy_multiplier = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.45
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.ssao_radius = 0.8
	env.ssao_intensity = 2.2
	env.ssil_radius = 4.0
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.volumetric_fog_density = 0.0026
	env.volumetric_fog_sky_affect = 0.45
	env.volumetric_fog_albedo = Color(0.9, 0.93, 1.0)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 90
	env.volumetric_fog_detail_spread = 1.6
	RenderingServer.environment_set_volumetric_fog_volume_size(160, 128)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	env.volumetric_fog_ambient_inject = 0.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	add_child(sun)
	var d: Array = l.to_sun
	sun.look_at_from_position(Vector3.ZERO, -Vector3(d[0], d[1], d[2]))
	var shaft_tex := tex("shaft.png")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in l.blockers:
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(Vector3(q[k][0], q[k][1], q[k][2]))
	var trunks := MeshInstance3D.new()
	trunks.mesh = st.commit()
	var both := StandardMaterial3D.new()
	both.cull_mode = BaseMaterial3D.CULL_DISABLED
	trunks.material_override = both
	trunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(trunks)
	for q in l.shafts:                        # soft additive sheets of light between the trunks
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.disable_fog = true
		sm.albedo_texture = shaft_tex
		sm.albedo_color = Color(1.0, 0.84, 0.62) * q.power * 2.5
		var qs := SurfaceTool.new()
		qs.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in [0, 1, 2, 0, 2, 3]:
			qs.set_uv([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][k])
			qs.add_vertex(Vector3(q.at[k][0], q.at[k][1], q.at[k][2]))
		var qm := MeshInstance3D.new()
		qm.mesh = qs.commit()
		qm.material_override = sm
		qm.layers = 4
		qm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(qm)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 3.0
	sun.shadow_enabled = true
	sun.light_specular = 0.55
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 1.6
	sun.light_angular_distance = 0.55 if level >= 2 else 0.0   # contact hardening: sharp at the touch, soft further away
	sun.light_volumetric_fog_energy = 2.6


# The gun reflects the forest around it, not open sky.
func probe() -> void:
	var p := ReflectionProbe.new()
	p.size = Vector3(60, 40, 60)
	p.max_distance = 200
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.enable_shadows = true
	p.cull_mask = 1
	add_child(p)
	p.position = cam.position


func water() -> void:
	view = SubViewport.new()
	view.size = Vector2i(get_viewport().get_visible_rect().size * [0.25, 0.5, 0.5, 1.0][level])
	view.msaa_3d = Viewport.MSAA_DISABLED
	add_child(view)
	mirror = Camera3D.new()
	mirror.cull_mask = 1
	mirror.far = 600
	var clear := env.duplicate()   # linear mirror: the main camera tone maps once
	clear.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	clear.tonemap_exposure = 1.0
	clear.adjustment_enabled = false
	clear.volumetric_fog_enabled = false
	clear.glow_enabled = false
	clear.ssao_enabled = false
	mirror.environment = clear
	view.use_hdr_2d = true
	view.add_child(mirror)
	var waves := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	waves.width = 512
	waves.height = 512
	waves.noise = fn
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 5.0
	var m := ShaderMaterial.new()
	m.shader = load("res://water.gdshader")
	m.set_shader_parameter("waves", waves)
	m.set_shader_parameter("mirror", view.get_texture())
	var plane := PlaneMesh.new()
	plane.size = Vector2(170, 120)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	mi.position = Vector3(0, 0, -47)
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func quality() -> void:
	var v := get_viewport()
	v.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	v.use_taa = level >= 2
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_DISABLED, Viewport.MSAA_4X][level]
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level < 2 else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][level], false)
	RenderingServer.directional_soft_shadow_filter_set_quality([1, 2, 3, 5][level])
	sun.directional_shadow_max_distance = [40.0, 70.0, 110.0, 160.0][level]
	sun.directional_shadow_split_1 = 0.012   # the first cascade is for the gun and the hands
	sun.directional_shadow_split_2 = 0.10
	sun.directional_shadow_split_3 = 0.4
	env.ssao_enabled = level >= 1
	env.ssil_enabled = level >= 2
	env.glow_enabled = level >= 1
	env.volumetric_fog_enabled = level >= 2
	if opt.has("upscale"):
		v.use_taa = false
		v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		v.scaling_3d_scale = float(opt.upscale)


func _process(_d: float) -> void:
	if mirror == null:
		return
	mirror.fov = cam.fov
	var p := cam.global_position
	mirror.global_position = Vector3(p.x, -p.y, p.z)
	mirror.global_rotation = Vector3(-cam.global_rotation.x, cam.global_rotation.y, 0)


func shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(opt.out + "/" + file + ".png")


func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for i in 90:
		await get_tree().process_frame
	if opt.frames != "":                       # picture sequence: first:last:step at 60 fps
		var r: PackedStringArray = opt.frames.split(":")
		for f in range(int(r[0]), int(r[1]), int(r[2])):
			reload.pose(f / 60.0)
			for i in 14:
				await get_tree().process_frame
			await shot("f%03d" % f)
	else:
		await shot("hero_" + opt.level)
	if opt.has("bench"):
		var ms: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 600:
			if reload:
				reload.pose(fmod(i / 60.0, 2.8))
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			ms.append((now - last) / 1000.0)
			last = now
		ms.sort()
		print("BENCH godot,%s,%.3f,%.3f,%d,%d,%d" % [opt.level, ms[300], ms[594],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
	get_tree().quit()
