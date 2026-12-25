# A small room. Same furniture positions and camera in both variants.
extends Node3D

const Lib = preload("res://lib.gd")
const W := 5.0
const H := 2.9
const D := 5.6
var good := false
var baked := false   # light for a bake: no screen-space or live bounce, no fake fill lamp
var rng := RandomNumberGenerator.new()


func build(after: bool) -> void:
	good = after
	rng.seed = 4
	if after:
		_light_after()
	else:
		_light_before()
	_shell()
	if after:
		# thick outer shell so the sun cannot leak through the seams
		b(Vector3(W + 1.4, 0.8, D + 1.0), Vector3(0, H + 0.6, -0.2), mat("wall"), 0.0)
	_table(Vector3(0.1, 0, -0.5))
	_chair(Vector3(-0.85, 0, -0.45), 80)
	_chair(Vector3(0.3, 0, -1.4), -5)
	_shelf(Vector3(-2.3, 0, -1.3))
	_sideboard(Vector3(0.9, 0, -2.5))
	if after:
		_dress()
		_outside()
	Lib.camera(self, Vector3(1.55, 1.55, 2.35), Vector3(-9, 30, 0), 68)


func mat(kind: String) -> Material:
	if not good:
		var flats := {"floor": Color(0.55, 0.38, 0.22), "wall": Color(0.85, 0.83, 0.78), "wood": Color(0.45, 0.28, 0.14), "dark": Color(0.3, 0.18, 0.1), "cloth": Color(0.7, 0.2, 0.2), "metal": Color(0.6, 0.6, 0.62)}
		return Lib.flat(flats[kind])
	match kind:
		"floor": return Lib.pbr("wood_floor_deck", 0.55, Color(0.75, 0.66, 0.56))
		"wall": return Lib.pbr("painted_plaster_wall", 0.5, Color(0.8, 0.74, 0.62))
		"wood": return Lib.pbr("wood_table_001", 0.9, Color(0.85, 0.7, 0.55))
		"dark": return Lib.pbr("wood_table_001", 1.1, Color(0.42, 0.3, 0.22))
		"cloth": return Lib.pbr("fabric_pattern_07", 2.2, Color(0.8, 0.45, 0.35))
		_:
			var m := Lib.pbr("metal_plate", 2.0, Color(0.75, 0.6, 0.4))
			m.metallic = 0.85
			return m


# Sharp box before, bevelled after.
func b(size: Vector3, pos: Vector3, m: Material, bevel := 0.012, rot := Vector3.ZERO) -> void:
	Lib.box(self, size, pos, m, bevel if good else 0.0, rot)


func _light_before() -> void:
	var env := Lib.environment(self)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.7, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.45
	var l := OmniLight3D.new()
	l.position = Vector3(0, 2.6, 0)
	l.omni_range = 8
	l.light_energy = 1.0
	add_child(l)


func _light_after() -> void:
	var env := Lib.environment(self, "kloofendal_48d_partly_cloudy_puresky.hdr")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.34, 0.45)
	env.ambient_light_energy = 0.5
	env.background_energy_multiplier = 0.2
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.3
	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 3.0
	env.ssil_enabled = not baked
	env.sdfgi_enabled = not baked
	env.sdfgi_min_cell_size = 0.08
	env.sdfgi_energy = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_hdr_threshold = 1.1
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.025
	env.volumetric_fog_length = 5.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	var sun := Lib.sun(self, Vector3(-32, -112, 0), Color(1.0, 0.8, 0.55), 3.2)
	sun.directional_shadow_max_distance = 20
	sun.light_volumetric_fog_energy = 1.2
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.45, 1.22, -0.55)
	lamp.light_color = Color(1.0, 0.66, 0.34)
	lamp.light_energy = 1.7
	lamp.omni_range = 4.5
	lamp.shadow_enabled = true
	lamp.light_size = 0.05
	add_child(lamp)
	if baked:
		var probe := ReflectionProbe.new()
		probe.position = Vector3(0, H / 2, -0.2)
		probe.size = Vector3(W + 0.1, H + 0.1, D + 0.1)
		probe.box_projection = true
		probe.interior = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		add_child(probe)
		return
	var sky_fill := OmniLight3D.new()
	sky_fill.position = Vector3(-2.0, 1.7, 0.3)
	sky_fill.light_color = Color(0.6, 0.72, 1.0)
	sky_fill.light_energy = 1.0
	sky_fill.omni_range = 4.0
	add_child(sky_fill)


func _shell() -> void:
	b(Vector3(W, 0.2, D), Vector3(0, -0.1, -0.2), mat("floor"), 0.0)
	b(Vector3(W + 0.4, 0.2, D), Vector3(0, H + 0.1, -0.2), mat("wall"), 0.0)
	b(Vector3(W, H, 0.2), Vector3(0, H / 2, -3.1), mat("wall"), 0.0)
	b(Vector3(0.2, H, D), Vector3(W / 2 + 0.1, H / 2, -0.2), mat("wall"), 0.0)
	b(Vector3(W, H, 0.2), Vector3(0, H / 2, 2.7), mat("wall"), 0.0)
	# left wall with a real window opening, so the sun comes through it
	var x := -W / 2 - 0.1
	b(Vector3(0.2, 0.9, D), Vector3(x, 0.45, -0.2), mat("wall"), 0.0)
	b(Vector3(0.2, 0.6, D), Vector3(x, 2.6, -0.2), mat("wall"), 0.0)
	b(Vector3(0.2, 1.4, 2.6), Vector3(x, 1.6, -1.7), mat("wall"), 0.0)
	b(Vector3(0.2, 1.4, 1.6), Vector3(x, 1.6, 1.8), mat("wall"), 0.0)
	var frame := mat("dark")
	for z in [-0.4, 0.3, 1.0]:
		b(Vector3(0.1, 1.4, 0.06), Vector3(x + 0.05, 1.6, z), frame)
	for y in [0.93, 1.6, 2.27]:
		b(Vector3(0.1, 0.06, 1.46), Vector3(x + 0.05, y, 0.3), frame)


func _table(at: Vector3) -> void:
	b(Vector3(1.3, 0.05, 0.85), at + Vector3(0, 0.75, 0), mat("wood"))
	for x in [-0.56, 0.56]:
		for z in [-0.34, 0.34]:
			b(Vector3(0.07, 0.73, 0.07), at + Vector3(x, 0.365, z), mat("dark"))
	if good:
		for z in [-0.34, 0.34]:
			b(Vector3(1.05, 0.08, 0.025), at + Vector3(0, 0.67, z), mat("dark"), 0.006)


func _chair(at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation_degrees.y = yaw
	add_child(root)
	var part := func(size: Vector3, pos: Vector3, m: Material) -> void:
		Lib.box(root, size, pos, m, 0.012 if good else 0.0)
	part.call(Vector3(0.46, 0.05, 0.46), Vector3(0, 0.46, 0), mat("wood"))
	for x in [-0.2, 0.2]:
		for z in [-0.2, 0.2]:
			part.call(Vector3(0.045, 0.45, 0.045), Vector3(x, 0.225, z), mat("dark"))
		part.call(Vector3(0.045, 0.52, 0.045), Vector3(x, 0.72, -0.2), mat("dark"))
	part.call(Vector3(0.44, 0.14, 0.03), Vector3(0, 0.9, -0.2), mat("wood"))
	if good:
		part.call(Vector3(0.44, 0.06, 0.025), Vector3(0, 0.7, -0.2), mat("wood"))
		part.call(Vector3(0.4, 0.05, 0.4), Vector3(0, 0.505, 0.01), mat("cloth"))


func _shelf(at: Vector3) -> void:
	for y in [0.05, 0.55, 1.05, 1.55, 2.05]:
		b(Vector3(0.36, 0.04, 1.2), at + Vector3(0, y, 0), mat("dark"), 0.008)
	for z in [-0.6, 0.6]:
		b(Vector3(0.38, 2.1, 0.05), at + Vector3(0, 1.05, z), mat("dark"), 0.008)
	for level in [0.57, 1.07, 1.57]:
		var z := -0.55
		while z < 0.5:
			if not good:
				b(Vector3(0.24, 0.32, 0.1), at + Vector3(0, level + 0.17, z + 0.1), Lib.flat(Color(0.2, 0.3, 0.6)))
				z += 0.3
				continue
			var wide := rng.randf_range(0.03, 0.07)
			var tall := rng.randf_range(0.22, 0.38)
			var col := Color.from_hsv(rng.randf_range(0.0, 0.6), rng.randf_range(0.35, 0.65), rng.randf_range(0.18, 0.5))
			var lean := 12.0 if rng.randf() < 0.1 else 0.0
			b(Vector3(0.24, tall, wide), at + Vector3(rng.randf_range(-0.03, 0.03), level + tall / 2 + 0.02, z + wide / 2), Lib.flat(col, 0.65), 0.006, Vector3(lean, 0, 0))
			z += wide + (0.14 if rng.randf() < 0.12 else 0.005)


func _sideboard(at: Vector3) -> void:
	b(Vector3(1.5, 0.75, 0.45), at + Vector3(0, 0.45, 0), mat("wood"))
	for x in [-0.68, 0.68]:
		b(Vector3(0.07, 0.1, 0.4), at + Vector3(x, 0.05, 0), mat("dark"))
	if good:
		b(Vector3(1.58, 0.04, 0.5), at + Vector3(0, 0.845, 0), mat("dark"))
		for x in [-0.37, 0.37]:
			b(Vector3(0.68, 0.6, 0.02), at + Vector3(x, 0.44, 0.23), mat("wood"), 0.008)
			Lib.ball(self, 0.022, at + Vector3(x * 0.25, 0.48, 0.26), mat("metal"))


# Something to see through the window.
func _outside() -> void:
	b(Vector3(16, 0.2, 24), Vector3(-10.8, -0.5, 0), Lib.pbr("forrest_ground_01", 0.4, Color(0.3, 0.42, 0.2)), 0.0)
	var nature = load("res://scenes/nature.gd").new()
	var bark := Lib.pbr("bark_brown_02", 1.0, Color(0.6, 0.55, 0.5), false)
	var needle: StandardMaterial3D = nature._leaf_mat(nature._leaf_texture(true), Color(0.8, 0.95, 0.75))
	var r := RandomNumberGenerator.new()
	r.seed = 8
	for i in 16:
		var at := Vector3(-8.5 - r.randf() * 9.0, -0.5, r.randf_range(-13, 5))
		for part in nature._pine(300 + i % 3):
			var mi := Lib.inst(self, part[0], bark if part[1] == "bark" else needle, at, Vector3(0, r.randf() * 360.0, 0))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nature.free()


func _dress() -> void:
	# skirting, ceiling beams
	b(Vector3(W, 0.1, 0.03), Vector3(0, 0.05, -2.985), mat("dark"), 0.008)
	b(Vector3(0.03, 0.1, D), Vector3(2.485, 0.05, -0.2), mat("dark"), 0.008)
	b(Vector3(0.03, 0.1, D), Vector3(-2.485, 0.05, -0.2), mat("dark"), 0.008)
	for z in [-2.2, -0.7, 0.8]:
		b(Vector3(W, 0.16, 0.18), Vector3(0, H - 0.08, z), mat("dark"), 0.02)
	# curtains: folds made of cylinders
	var cloth := mat("cloth")
	for side in [-0.62, 1.22]:
		for i in 6:
			Lib.cyl(self, 0.065, 0.045, 1.75, Vector3(-2.4 + (i % 2) * 0.05, 1.5, side + (i - 2.5) * 0.07), cloth, Vector3.ZERO, 16)
	Lib.cyl(self, 0.018, 0.018, 2.4, Vector3(-2.37, 2.4, 0.3), mat("metal"), Vector3(90, 0, 0))
	# rug
	var rug := Lib.pbr("fabric_pattern_07", 1.4, Color(0.55, 0.25, 0.2))
	b(Vector3(2.4, 0.012, 1.8), Vector3(0.05, 0.007, -0.55), rug, 0.004)
	var inner := Lib.pbr("fabric_pattern_07", 2.0, Color(0.8, 0.66, 0.45))
	b(Vector3(1.9, 0.014, 1.3), Vector3(0.05, 0.009, -0.55), inner, 0.004)
	# lamp on the table: base, chimney, shade glowing
	var brass := mat("metal")
	var lamp := Vector3(0.45, 0.775, -0.55)
	Lib.cyl(self, 0.09, 0.07, 0.04, lamp + Vector3(0, 0.02, 0), brass)
	Lib.ball(self, 0.075, lamp + Vector3(0, 0.1, 0), brass)
	Lib.cyl(self, 0.012, 0.012, 0.2, lamp + Vector3(0, 0.24, 0), brass)
	var shade := Lib.flat(Color(0.95, 0.75, 0.45), 0.9)
	shade.emission_enabled = true
	shade.emission = Color(1.0, 0.6, 0.25)
	shade.emission_energy_multiplier = 1.4
	var sm := CylinderMesh.new()
	sm.bottom_radius = 0.17
	sm.top_radius = 0.09
	sm.height = 0.19
	sm.cap_top = false
	sm.cap_bottom = false
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	Lib.inst(self, sm, shade, lamp + Vector3(0, 0.45, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# traces of use: mug, plate, papers, open book
	var clay := Lib.flat(Color(0.75, 0.72, 0.66), 0.25)
	Lib.cyl(self, 0.042, 0.046, 0.1, Vector3(-0.22, 0.825, -0.28), clay)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.02
	handle.outer_radius = 0.033
	Lib.inst(self, handle, clay, Vector3(-0.17, 0.83, -0.28), Vector3(90, 0, 0))
	Lib.cyl(self, 0.11, 0.13, 0.015, Vector3(0.05, 0.783, -0.7), clay)
	Lib.ball(self, 0.04, Vector3(0.03, 0.825, -0.7), Lib.flat(Color(0.6, 0.12, 0.08), 0.35))
	Lib.ball(self, 0.037, Vector3(0.1, 0.822, -0.66), Lib.flat(Color(0.75, 0.55, 0.1), 0.35))
	var paper := Lib.flat(Color(0.85, 0.8, 0.68), 0.9)
	for i in 4:
		b(Vector3(0.21, 0.002, 0.29), Vector3(-0.4 + i * 0.015, 0.777 + i * 0.002, -0.55), paper, 0.0, Vector3(0, -18 + i * 9, 0))
	for s in [-1.0, 1.0]:
		b(Vector3(0.15, 0.022, 0.21), Vector3(0.15 + s * 0.077, 0.79, -0.28), paper, 0.006, Vector3(0, 0, s * 4))
	# sideboard things
	var glaze := Lib.flat(Color(0.12, 0.3, 0.32), 0.15)
	Lib.ball(self, 0.13, Vector3(0.45, 0.99, -2.5), glaze)
	Lib.cyl(self, 0.045, 0.07, 0.12, Vector3(0.45, 1.14, -2.5), glaze)
	var leafm := Lib.flat(Color(0.2, 0.36, 0.14), 0.7)
	Lib.cyl(self, 0.11, 0.14, 0.2, Vector3(1.45, 0.965, -2.5), Lib.flat(Color(0.55, 0.28, 0.17), 0.8))
	for i in 46:
		var a := rng.randf() * TAU
		var leaf := Lib.ball(self, 0.06, Vector3(1.45 + cos(a) * rng.randf() * 0.17, 1.1 + rng.randf() * 0.3, -2.5 + sin(a) * rng.randf() * 0.17), leafm, 8)
		leaf.scale = Vector3(1.0, 0.25, 0.55)
		leaf.rotation_degrees = Vector3(rng.randf_range(-40, 40), rng.randf() * 360, rng.randf_range(-40, 40))
	# pictures
	for p in [[Vector3(0.6, 1.75, -2.98), Vector2(0.75, 0.55), 0.55], [Vector3(1.45, 1.68, -2.98), Vector2(0.4, 0.5), 0.08]]:
		var size: Vector2 = p[1]
		b(Vector3(size.x, size.y, 0.04), p[0], mat("dark"), 0.012)
		b(Vector3(size.x - 0.09, size.y - 0.09, 0.01), p[0] + Vector3(0, 0, 0.022), Lib.flat(Color(0.75, 0.68, 0.52)), 0.0)
		b(Vector3(size.x - 0.2, (size.y - 0.2) * 0.45, 0.01), p[0] + Vector3(0, -0.06, 0.026), Lib.flat(Color.from_hsv(p[2], 0.4, 0.35)), 0.0)
		Lib.ball(self, 0.04, p[0] + Vector3(size.x * 0.12, size.y * 0.13, 0.02), Lib.flat(Color(0.75, 0.4, 0.2))).scale = Vector3(1, 1, 0.15)
