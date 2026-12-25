# Shared helpers for the demo scenes.
# Loaded with preload so the demo runs without an editor import pass.
extends RefCounted

const Q = preload("res://quality.gd")
static var _cache := {}


static func tex(file: String) -> ImageTexture:
	if not _cache.has(file):
		var path := ProjectSettings.globalize_path("res://cc0/" + file)
		var sharp := path.replace(".jpg", "_2k.jpg")
		var img := Image.load_from_file(sharp if Q.level == 3 and FileAccess.file_exists(sharp) else path)
		img.generate_mipmaps()
		_cache[file] = ImageTexture.create_from_image(img)
	return _cache[file]


static func flat(color: Color, rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func pbr(asset: String, scale := 1.0, tint := Color.WHITE, triplanar := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(asset + "_diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = tex(asset + "_nor.jpg")
	m.roughness_texture = tex(asset + "_rough.jpg")
	m.ao_enabled = true
	m.ao_texture = tex(asset + "_ao.jpg")
	m.uv1_scale = Vector3.ONE * scale
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func inst(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, bevel := 0.0, rot := Vector3.ZERO) -> MeshInstance3D:
	if bevel <= 0.0:
		var b := BoxMesh.new()
		b.size = size
		return inst(parent, b, mat, pos, rot)
	return inst(parent, rounded_box(size, bevel), mat, pos, rot)


static func cyl(parent: Node3D, bottom: float, top: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 24) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = height
	c.radial_segments = sides
	return inst(parent, c, mat, pos, rot)


static func ball(parent: Node3D, radius: float, pos: Vector3, mat: Material, sides := 24) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2
	s.radial_segments = sides
	s.rings = sides / 2
	return inst(parent, s, mat, pos)


# A box with rounded edges and smooth normals, so edges catch light.
static func rounded_box(size: Vector3, radius: float, steps := 3) -> ArrayMesh:
	var half := size / 2.0
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * 0.99)
	var inner := half - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		for side in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var line := func(a: int) -> Array:
				var out := []
				for i in steps + 1:
					out.append(-half[a] + r * i / steps)
				for i in steps + 1:
					out.append(half[a] - r + r * i / steps)
				return out
			var us: Array = line.call(u)
			var vs: Array = line.call(v)
			var point := func(a: float, b: float) -> void:
				var p := Vector3.ZERO
				p[axis] = side * half[axis]
				p[u] = a
				p[v] = b
				var core := p.clamp(-inner, inner)
				var n := (p - core).normalized()
				st.set_normal(n)
				st.set_uv(Vector2(a, b))
				st.add_vertex(core + n * r)
			for i in us.size() - 1:
				for j in vs.size() - 1:
					var quad := [[us[i], vs[j]], [us[i + 1], vs[j]], [us[i + 1], vs[j + 1]], [us[i], vs[j + 1]]]
					var order := [0, 2, 1, 0, 3, 2] if side > 0 else [0, 1, 2, 0, 2, 3]
					for k in order:
						point.call(quad[k][0], quad[k][1])
	st.generate_tangents()
	return st.commit()


static func environment(parent: Node3D, hdri := "") -> Environment:
	var env := Environment.new()
	if hdri != "":
		var pano := PanoramaSkyMaterial.new()
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://cc0/" + hdri))
		pano.panorama = ImageTexture.create_from_image(img)
		var sky := Sky.new()
		sky.sky_material = pano
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	return env


static func sun(parent: Node3D, rot: Vector3, color: Color, energy: float, shadows := true) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = shadows
	l.directional_shadow_max_distance = 80
	parent.add_child(l)
	return l


static func camera(parent: Node3D, pos: Vector3, rot: Vector3, fov := 60.0) -> Camera3D:
	var c := Camera3D.new()
	c.position = pos
	c.rotation_degrees = rot
	c.fov = fov
	parent.add_child(c)
	c.make_current()
	return c
