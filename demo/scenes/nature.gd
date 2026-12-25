# Forest and lake. Both variants use the same seeds, so layout and camera match.
extends Node3D

const Lib = preload("res://lib.gd")
const Q = preload("res://quality.gd")

var lake := false
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
const WATER := -0.35


func height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 2.2 + noise.get_noise_2d(x * 4.0, z * 4.0) * 0.25
	h -= (noise.get_noise_2d(0, 0) * 2.2)
	if lake:
		var d := Vector2(x / 19.0, (z + 8.0) / 17.0).length()
		h = lerpf(-2.4, h * 0.6 + 0.25, smoothstep(0.65, 1.15, d))
		h += smoothstep(34.0, 70.0, Vector2(x, z + 8).length()) * (7.0 + noise.get_noise_2d(x * 1.5, z * 1.5) * 9.0)
	else:
		h *= 1.0 - 0.7 * exp(-pow(path_dist(x, z) / 2.0, 2))
	return h


func path_dist(x: float, z: float) -> float:
	return absf(x - sin(z * 0.11) * 2.6 - 0.4)


# Tree positions: identical in both variants.
func spots(count: int, spread: float, gap: float, seed_value: int) -> Array:
	rng.seed = seed_value
	var out: Array = []
	var tries := 0
	while out.size() < count and tries < count * 40:
		tries += 1
		var p := Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, 17.0))
		if not lake and path_dist(p.x, p.y) < 2.6:
			continue
		if lake and (height(p.x, p.y) < 0.15 or (p.y > 2.0 and absf(p.x) < 9.0)):
			continue
		if p.distance_to(Vector2(0, 14)) < 5.0:
			continue
		if out.any(func(q): return q.distance_to(p) < gap):
			continue
		out.append(p)
	return out


func build(after: bool) -> void:
	noise.seed = 7
	noise.frequency = 0.045
	if after:
		_after()
	else:
		_before()
	var cam_y := height(0, 14) + 1.7 if after else 1.7
	if lake:
		cam_y = 2.3
	Lib.camera(self, Vector3(0, cam_y, 15), Vector3(-6 if lake else -2, 0, 0), 62)


# ---------------------------------------------------------------- before
func _before() -> void:
	var env := Lib.environment(self)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	Lib.sun(self, Vector3(-60, 20, 0), Color.WHITE, 1.0)
	var ground := PlaneMesh.new()
	ground.size = Vector2(200, 200)
	Lib.inst(self, ground, Lib.flat(Color(0.28, 0.55, 0.22)))
	if lake:
		var water := CylinderMesh.new()
		water.top_radius = 1.0
		water.bottom_radius = 1.0
		water.height = 0.1
		var m := Lib.inst(self, water, Lib.flat(Color(0.15, 0.4, 0.85), 0.3), Vector3(0, 0.02, -8))
		m.scale = Vector3(16, 1, 14)
	var trunk := Lib.flat(Color(0.4, 0.25, 0.1))
	var crown := Lib.flat(Color(0.13, 0.45, 0.15))
	var trees := spots(200 if lake else 150, 40.0, 2.6, 11)
	for i in trees.size():
		var p: Vector2 = trees[i]
		Lib.cyl(self, 0.22, 0.22, 2.0, Vector3(p.x, 1.0, p.y), trunk, Vector3.ZERO, 12)
		if i % 2 == 0:
			Lib.cyl(self, 1.4, 0.0, 3.6, Vector3(p.x, 3.6, p.y), crown, Vector3.ZERO, 12)
		else:
			Lib.ball(self, 1.4, Vector3(p.x, 3.0, p.y), crown, 12)
	var rock := Lib.flat(Color(0.5, 0.5, 0.52))
	for p in spots(30, 18.0, 2.0, 23):
		Lib.ball(self, 0.35, Vector3(p.x, 0.15, p.y), rock, 10)


# ---------------------------------------------------------------- after
func _after() -> void:
	var env := Lib.environment(self, "kloofendal_48d_partly_cloudy_puresky.hdr")
	env.background_energy_multiplier = 0.9
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_color = Color(0.45, 0.55, 0.4)
	env.ambient_light_energy = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.ssao_enabled = true
	env.ssao_intensity = 2.5
	env.ssil_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.7, 0.72)
	env.fog_density = 0.004 if lake else 0.007
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.004 if lake else 0.009
	env.volumetric_fog_albedo = Color(0.9, 0.92, 0.85)
	env.volumetric_fog_anisotropy = 0.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.06
	var yaw := -38.0 if lake else -152.0
	Lib.sun(self, Vector3(-28 if lake else -36, yaw if lake else 112, 0), Color(1.0, 0.86, 0.62), 2.3)

	_terrain()
	var leaf := _leaf_mat(_leaf_texture(false), Color(0.9, 1.0, 0.75))
	var needle := _leaf_mat(_leaf_texture(true), Color(0.85, 0.95, 0.85))
	var bark := Lib.pbr("bark_brown_02", 1.0, Color(0.85, 0.8, 0.75), false)
	var broad: Array = []
	var pines: Array = []
	var broad_far: Array = []
	var pines_far: Array = []
	for i in 3:
		broad.append(_broadleaf(100 + i))
		pines.append(_pine(200 + i))
		if Q.optimise:
			broad_far.append(_broadleaf(100 + i, true))
			pines_far.append(_pine(200 + i, true))
	var trees := spots(200 if lake else 150, 40.0, 2.6, 11)
	if lake:
		trees.append_array(spots(420, 68.0, 2.4, 57).filter(func(p): return Vector2(p.x, p.y + 8).length() > 30.0))
	else:
		trees.append_array(spots(260, 62.0, 2.8, 57).filter(func(p): return p.length() > 22.0))
	for i in trees.size():
		var p: Vector2 = trees[i]
		var is_pine: bool = i % 2 == 0 or (lake and i % 5 != 1)
		var kind: Array = (pines if is_pine else broad)[i % 3]
		var s := rng.randf_range(0.8, 1.35)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s))
		var at := Transform3D(basis, Vector3(p.x, height(p.x, p.y) - 0.1, p.y))
		for part in kind:
			var mi := Lib.inst(self, part[0], bark if part[1] == "bark" else (needle if part[1] == "needle" else leaf))
			mi.transform = at
			if Q.optimise:
				mi.visibility_range_end = 30.0
		if Q.optimise:
			for part in (pines_far if is_pine else broad_far)[i % 3]:
				var mi := Lib.inst(self, part[0], bark if part[1] == "bark" else (needle if part[1] == "needle" else leaf))
				mi.transform = at
				mi.visibility_range_begin = 30.0
				if p.distance_to(Vector2(0, 15)) > 48.0:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_undergrowth(leaf)
	_rocks()
	if not lake:
		_logs(bark)
	if lake:
		_water()
		_reeds()


func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 260
	var size := 180.0
	for z in n + 1:
		for x in n + 1:
			var px := -size / 2 + size * x / n
			var pz := -size / 2 + size * z / n
			var h := height(px, pz)
			var moss := clampf(noise.get_noise_2d(px * 3.0 + 40, pz * 3.0) * 1.6 + 0.45, 0, 1)
			var col := Color(0.82, 0.78, 0.68).lerp(Color(0.5, 0.72, 0.34), moss)
			if not lake:
				col = col.lerp(Color(1.25, 1.05, 0.82), 1.0 - smoothstep(0.7, 1.8, path_dist(px, pz) + noise.get_noise_2d(px * 9, pz * 9)))
			elif h < WATER + 0.5:
				col = Color(0.85, 0.72, 0.52).lerp(Color(0.3, 0.34, 0.24), smoothstep(WATER, WATER - 1.2, h))
			st.set_color(col)
			st.set_uv(Vector2(px, pz) * 0.33)
			st.add_vertex(Vector3(px, h, pz))
	for z in n:
		for x in n:
			var i := z * (n + 1) + x
			for k in [i, i + 1, i + n + 2, i, i + n + 2, i + n + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	var m := Lib.pbr("forrest_ground_01", 1.0, Color(0.62, 0.6, 0.55), false)
	m.vertex_color_use_as_albedo = true
	Lib.inst(self, st.commit(), m)


func _leaf_texture(needles: bool) -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.22, 0.36, 0.1, 0.0))
	var r := RandomNumberGenerator.new()
	r.seed = 5 if needles else 9
	var blob := func(c: Vector2, dir: Vector2, len: float, wid: float, col: Color) -> void:
		var side := dir.orthogonal()
		for y in range(int(c.y - len), int(c.y + len) + 1):
			for x in range(int(c.x - len), int(c.x + len) + 1):
				if x < 0 or y < 0 or x > 255 or y > 255:
					continue
				var d := Vector2(x, y) - c
				var a := d.dot(dir) / len
				var b := d.dot(side) / wid
				if a * a + b * b <= 1.0:
					img.set_pixel(x, y, col.darkened(0.25) if absf(b) < 0.12 else col.lightened(b * 0.08))
	if needles:
		for i in range(12, 244, 3):
			var t := i / 256.0
			var reach := 90.0 * (1.0 - t * 0.75)
			for s in [-1.0, 1.0]:
				var dir := Vector2(s, -0.55 + r.randf_range(-0.25, 0.25)).normalized()
				var col := Color.from_hsv(r.randf_range(0.27, 0.33), 0.6, r.randf_range(0.2, 0.4))
				blob.call(Vector2(128, 256 - i) + dir * reach * 0.5, dir, reach * 0.55, 3.0, col)
		for y in range(20, 250):
			for x in range(125, 131):
				img.set_pixel(x, y, Color(0.22, 0.16, 0.09))
	else:
		for i in 190:
			var p := Vector2(128, 128) + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 108
			var col := Color.from_hsv(r.randf_range(0.21, 0.29), r.randf_range(0.6, 0.8), r.randf_range(0.3, 0.58))
			blob.call(p, Vector2.from_angle(r.randf() * TAU), r.randf_range(10, 16), r.randf_range(4.5, 7), col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _leaf_mat(t: ImageTexture, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.85
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.45, 0.12)
	return m


func _tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.FORWARD).normalized()
	var other := dir.cross(side)
	var sides := 8
	var p := func(i: int, top: bool) -> void:
		var ang := TAU * i / sides
		var n := side * cos(ang) + other * sin(ang)
		st.set_normal(n)
		st.set_uv(Vector2(float(i) / sides * 2.0, (b.y if top else a.y) * 0.6))
		st.add_vertex((b + n * rb) if top else (a + n * ra))
	for i in sides:
		for v in [[i, false], [i + 1, false], [i + 1, true], [i, false], [i + 1, true], [i, true]]:
			p.call(v[0], v[1])


# A card of leaves. Normals point away from the crown centre for a soft crown.
func _card(st: SurfaceTool, centre: Vector3, x: Vector3, y: Vector3, crown: Vector3, shade := 0.5) -> void:
	# inner leaves darker, every card with its own tint
	var depth := clampf(centre.distance_to(crown) / 2.6, 0.45, 1.0)
	st.set_color(Color(0.8, 0.9, 0.7).lerp(Color(1.15, 1.05, 0.75), shade) * depth)
	var n := (centre - crown).normalized().lerp(Vector3.UP, 0.35).normalized()
	for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
		st.set_normal(n)
		st.set_uv(Vector2(v[0], 1 - v[1]))
		st.add_vertex(centre + x * (v[0] - 0.5) + y * (v[1] - 0.5))


func _rand_dir(r: RandomNumberGenerator) -> Vector3:
	return Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()


func _broadleaf(s: int, far := false) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = s
	var wood := SurfaceTool.new()
	var leaves := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips: Array = []
	var grow := [null]
	grow[0] = func(from: Vector3, dir: Vector3, len: float, rad: float, depth: int) -> void:
		var mid := from + dir * len * 0.5 + _rand_dir(r) * len * 0.08
		var to := from + dir * len
		_tube(wood, from, mid, rad, rad * 0.85)
		_tube(wood, mid, to, rad * 0.85, rad * 0.65)
		if depth == 0:
			tips.append(to)
			return
		for i in 3:
			var d := (dir * 0.8 + _rand_dir(r) * 0.9 + Vector3.UP * 0.25).normalized()
			grow[0].call(to if i < 2 else mid, d, len * 0.72, rad * 0.55, depth - 1)
	grow[0].call(Vector3.ZERO, Vector3.UP, 2.4, 0.26, 3)
	var crown := Vector3(0, 4.2, 0)
	for t in tips:
		var big := 1.3 if far else 0.92
		for i in 4 if far else 8:
			var c: Vector3 = t + _rand_dir(r) * 0.55
			var x := _rand_dir(r) * big
			_card(leaves, c, x, x.cross(_rand_dir(r)).normalized() * big, crown, r.randf())
	wood.generate_tangents()
	return [[wood.commit(), "bark"], [leaves.commit(), "leaf"]]


func _pine(s: int, far := false) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = s
	var wood := SurfaceTool.new()
	var leaves := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tall := r.randf_range(7.5, 9.5)
	_tube(wood, Vector3.ZERO, Vector3(0, tall * 0.5, 0), 0.24, 0.14)
	_tube(wood, Vector3(0, tall * 0.5, 0), Vector3(0, tall, 0), 0.14, 0.03)
	var y := 1.7
	var turn := 0.0
	while y < tall:
		var reach := lerpf(2.5, 0.45, (y - 1.7) / (tall - 1.7))
		var ring := 6 if far else 7
		for i in ring:
			turn += TAU / ring + 0.17
			var out := Vector3(cos(turn), -0.28 + r.randf_range(-0.1, 0.1), sin(turn)).normalized()
			var side := out.cross(Vector3.UP).normalized()
			var base := Vector3(0, y + r.randf_range(-0.15, 0.15), 0)
			_card(leaves, base + out * reach * 0.5, side * reach * (1.05 if far else 0.85), out * reach, Vector3(0, y - 1.0, 0), r.randf())
		y += 0.38 if far else 0.3
	_card(leaves, Vector3(0, tall, 0), Vector3(0.7, 0, 0), Vector3(0, 1.1, 0), Vector3(0, tall - 1, 0))
	_card(leaves, Vector3(0, tall, 0), Vector3(0, 0, 0.7), Vector3(0, 1.1, 0), Vector3(0, tall - 1, 0))
	wood.generate_tangents()
	return [[wood.commit(), "bark"], [leaves.commit(), "needle"]]


func _scatter(mesh: Mesh, mat: Material, clumps: int, per: int, radius: float, s_min: float, s_max: float, seed_value: int, reach := 0.0, shadow := true) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var list: Array[Transform3D] = []
	var made := 0
	clumps = int(clumps * Q.density())
	while made < clumps:
		var c := Vector2(r.randf_range(-24, 24), r.randf_range(-30, 17))
		if not lake and path_dist(c.x, c.y) < 1.5:
			continue
		if height(c.x, c.y) < (WATER + 0.15 if lake else -9.0):
			continue
		made += 1
		for i in per:
			var p := c + Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * radius
			var h := height(p.x, p.y)
			if (lake and h < WATER + 0.1) or (not lake and path_dist(p.x, p.y) < 1.1):
				continue
			var b := Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(s_min, s_max))
			list.append(Transform3D(b, Vector3(p.x, h - 0.03, p.y)))
	# One batch is one culling unit. Cells let the engine skip what is behind
	# the camera or too far away.
	var cells := {}
	for t in list:
		var key := Vector2i((Vector2(t.origin.x, t.origin.z) / 9.0).floor()) if Q.optimise else Vector2i.ZERO
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	for key in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[key].size()
		for i in cells[key].size():
			mm.set_instance_transform(i, cells[key][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = mat
		if Q.optimise:
			if reach > 0.0:
				node.visibility_range_end = reach
			if not shadow:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


func _tuft(blades: int, tall: float, wide: float, spread: float, seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := r.randf() * TAU
		var lean := Vector3(cos(a), 0, sin(a))
		var side := lean.cross(Vector3.UP) * wide
		var base := lean * r.randf() * spread
		var h := tall * r.randf_range(0.6, 1.0)
		var mid := base + lean * h * 0.18 + Vector3.UP * h * 0.65
		var tip := base + lean * h * 0.55 + Vector3.UP * h * 0.9
		for v in [base - side, mid - side * 0.6, base + side, base + side, mid - side * 0.6, mid + side * 0.6, mid - side * 0.6, tip, mid + side * 0.6]:
			st.set_normal((Vector3.UP + lean * 0.3).normalized())
			st.set_color(Color(0.35, 0.45, 0.2).lerp(Color(1, 1, 0.75), clampf(v.y / tall, 0, 1)))
			st.add_vertex(v)
	return st.commit()


func _undergrowth(leaf: StandardMaterial3D) -> void:
	var grass := Lib.flat(Color(0.42, 0.56, 0.2), 0.9)
	grass.vertex_color_use_as_albedo = true
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.backlight_enabled = true
	grass.backlight = Color(0.3, 0.4, 0.1)
	_scatter(_tuft(18, 0.3, 0.009, 0.14, 1), grass, 2600, 12, 0.8, 0.5, 1.3, 31, 48.0, false)
	_scatter(_tuft(9, 0.75, 0.055, 0.1, 2), grass, 90, 5, 0.8, 0.5, 0.9, 41, 48.0, false)
	_scatter(_fern(5), grass, 230, 3, 0.9, 0.6, 1.25, 43, 48.0)
	var bush := SurfaceTool.new()
	bush.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 34:
		var c := Vector3(r.randf_range(-0.6, 0.6), r.randf_range(0.1, 0.75), r.randf_range(-0.6, 0.6))
		var x := _rand_dir(r) * 0.55
		_card(bush, c, x, x.cross(_rand_dir(r)).normalized() * 0.55, Vector3(0, 0.1, 0))
	_scatter(bush.commit(), leaf, 130, 3, 1.3, 0.4, 1.1, 51)


# Arching fronds with paired leaflets.
func _fern(seed_value: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in 9:
		var a := TAU * f / 9.0 + r.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP)
		var long := r.randf_range(0.45, 0.65)
		for i in 16:
			var t := (i + 1) / 17.0
			var spine := out * long * t + Vector3.UP * long * (1.25 * t - 1.15 * t * t)
			var wide := 0.13 * sin(PI * pow(t, 0.7)) + 0.008
			var tilt := out * wide * 0.35 - Vector3.UP * wide * 0.22
			for s in [-1.0, 1.0]:
				for v in [spine - out * 0.013, spine + side * s * wide + tilt, spine + out * 0.013]:
					st.set_normal((Vector3.UP + out * 0.25).normalized())
					st.set_color(Color(0.5, 0.72, 0.32).lerp(Color(0.85, 1.05, 0.5), t))
					st.add_vertex(v)
	return st.commit()


func _logs(bark: Material) -> void:
	for l in [[Vector2(-4.6, 7.2), 24.0, 0.26, 3.4], [Vector2(6.8, 4.5), -52.0, 0.32, 4.2], [Vector2(-8.0, -3.0), 70.0, 0.24, 3.8], [Vector2(3.6, 10.6), 12.0, 0.16, 1.9]]:
		var p: Vector2 = l[0]
		if lake and height(p.x, p.y) < WATER + 0.2:
			continue
		var dir: Vector2 = Vector2.from_angle(deg_to_rad(l[1])) * l[3] / 2.0
		var a := Vector3(p.x - dir.x, height(p.x - dir.x, p.y - dir.y) + l[2] * 0.55, p.y - dir.y)
		var b := Vector3(p.x + dir.x, height(p.x + dir.x, p.y + dir.y) + l[2] * 0.45, p.y + dir.y)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tube(st, a, b, l[2], l[2] * 0.85)
		st.generate_tangents()
		Lib.inst(self, st.commit(), bark)
		var face := Lib.cyl(self, l[2] * 0.98, l[2] * 0.98, 0.02, a, Lib.flat(Color(0.24, 0.185, 0.12), 0.95))
		face.look_at_from_position(a, b, Vector3.UP)
		face.rotate_object_local(Vector3.RIGHT, PI / 2)


func _rock_mesh(seed_value: int) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.9
	var sphere := SphereMesh.new()
	sphere.radial_segments = 32
	sphere.rings = 16
	sphere.radius = 0.5
	sphere.height = 1.0
	var st := SurfaceTool.new()
	st.create_from(sphere, 0)
	var arr := st.commit_to_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts:
		var p := v * (1.0 + n.get_noise_3dv(v * 2.0) * 0.55 + n.get_noise_3dv(v * 7.0) * 0.12)
		out.add_vertex(Vector3(p.x, p.y * 0.7, p.z))
	for i in idx:
		out.add_index(i)
	out.generate_normals()
	return out.commit()


func _rocks() -> void:
	var m := Lib.pbr("mossy_rock", 0.7)
	_scatter(_rock_mesh(1), m, 45, 4, 1.0, 0.15, 0.9, 61)
	_scatter(_rock_mesh(2), m, 14, 1, 0.5, 0.9, 1.7, 71)
	if lake:
		var r := RandomNumberGenerator.new()
		r.seed = 81
		for i in 150:
			var a := r.randf() * TAU
			var x := cos(a) * 19.0 * r.randf_range(0.82, 0.98)
			var z := sin(a) * 17.0 * r.randf_range(0.82, 0.98) - 8.0
			var mi := Lib.inst(self, _rock_mesh(3 + i % 3), m, Vector3(x, maxf(height(x, z), WATER - 0.1), z), Vector3(0, r.randf() * 360, 0))
			mi.scale = Vector3.ONE * r.randf_range(0.2, 0.9)


func _reeds() -> void:
	var m := Lib.flat(Color(0.5, 0.55, 0.22), 0.9)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := _tuft(22, 1.3, 0.018, 0.18, 4)
	var r := RandomNumberGenerator.new()
	r.seed = 91
	for i in 110:
		var a := r.randf() * TAU
		var x := cos(a) * 19.0 * r.randf_range(0.84, 0.92)
		var z := sin(a) * 17.0 * r.randf_range(0.84, 0.92) - 8.0
		if z > 4.0 and absf(x) < 6.0:
			continue
		Lib.inst(self, mesh, m, Vector3(x, maxf(height(x, z), WATER - 0.3), z), Vector3(0, r.randf() * 360, 0))


# Water with a planar reflection: a second camera mirrored below the surface.
var _mirror: Camera3D
var _view: SubViewport


func _water() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(get_viewport().get_visible_rect().size * [0.25, 0.5, 1.0, 1.0][Q.level])
	if Q.level == 0:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE  # filled once the camera is placed
	add_child(_view)
	_mirror = Camera3D.new()
	_mirror.cull_mask = 1
	_view.add_child(_mirror)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform sampler2D mirror : source_color, filter_linear;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen : hint_screen_texture, filter_linear;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 a = texture(waves, world.xz * 0.09 + TIME * vec2(0.012, 0.007)).rgb * 2.0 - 1.0;
	vec3 b = texture(waves, world.xz * 0.23 - TIME * vec2(0.009, 0.015)).rgb * 2.0 - 1.0;
	vec2 bump = (a.xy + b.xy) * 0.5;
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thick = max(0.0, -v.z / v.w + VERTEX.z);
	vec3 below = texture(screen, SCREEN_UV + bump * 0.02 * clamp(thick, 0.0, 1.0)).rgb;
	vec3 water = mix(below * vec3(0.55, 0.75, 0.65), vec3(0.012, 0.045, 0.04), clamp(thick / 1.8, 0.0, 1.0));
	vec3 refl = texture(mirror, vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + bump * 0.025).rgb;
	float fres = 0.08 + 0.92 * pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 3.0);
	float foam = (1.0 - smoothstep(0.02, 0.22, thick)) * smoothstep(-0.2, 0.5, a.x + b.y);
	ALBEDO = vec3(0.0);
	EMISSION = mix(mix(water, refl, clamp(fres, 0.0, 0.9)), vec3(0.55, 0.6, 0.55), foam * 0.6);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
	var waves := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.035
	waves.noise = fn
	waves.seamless = true
	waves.as_normal_map = true
	waves.bump_strength = 3.0
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("waves", waves)
	m.set_shader_parameter("mirror", _view.get_texture())
	var plane := PlaneMesh.new()
	plane.size = Vector2(52, 48)
	var mi := Lib.inst(self, plane, m, Vector3(0, WATER, -8))
	mi.layers = 2


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _mirror == null or cam == null:
		return
	if Q.level == 0 and _mirror.has_meta("done") and _mirror.get_meta("done") == cam.global_transform:
		return
	_mirror.set_meta("done", cam.global_transform)
	if Q.level == 0:
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mirror.fov = cam.fov
	_mirror.environment = cam.get_world_3d().environment
	_mirror.global_position = Vector3(cam.global_position.x, 2.0 * WATER - cam.global_position.y, cam.global_position.z)
	_mirror.global_rotation = Vector3(-cam.global_rotation.x, cam.global_rotation.y, 0)
