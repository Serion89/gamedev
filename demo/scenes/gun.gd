# Still life: the pistol on cloth. "before" is the box model.
extends Node3D

const Lib = preload("res://lib.gd")
const Pistol = preload("res://pistol.gd")
const Q = preload("res://quality.gd")


func build(after: bool) -> void:
	var env := Lib.environment(self, "studio_small_08.hdr" if after else "")
	if not after:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.6, 0.65, 0.72)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = 0.5
		Lib.sun(self, Vector3(-55, 30, 0), Color.WHITE, 0.9)
		var pl := PlaneMesh.new()
		pl.size = Vector2(3, 3)
		Lib.inst(self, pl, Lib.flat(Color(0.5, 0.58, 0.7)))
		var g := Node3D.new()
		add_child(g)
		_box_gun(g)
		_lay(g)
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.05, 0.055, 0.07)
		env.background_energy_multiplier = 1.15
		env.sky_rotation = Vector3(0, deg_to_rad(75.0), 0)
		env.ambient_light_energy = 0.6
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.0
		env.ssao_radius = 0.02
		env.ssao_intensity = 2.0
		env.ssil_radius = 0.1
		env.glow_intensity = 0.25
		env.ssr_max_steps = 64
		var key := SpotLight3D.new()
		key.position = Vector3(0.45, 0.7, 0.3)
		add_child(key)
		key.look_at(Vector3.ZERO)
		key.spot_range = 2.0
		key.spot_angle = 32
		key.light_energy = 2.6
		key.light_specular = 0.12
		key.light_color = Color(1.0, 0.95, 0.88)
		key.light_size = 0.06
		key.shadow_enabled = true
		key.shadow_bias = 0.01
		var cloth := Lib.pbr("fabric_pattern_07", 9.0, Color(0.55, 0.62, 0.78))
		cloth.albedo_texture = null
		cloth.albedo_color = Color(0.2, 0.25, 0.36)
		cloth.normal_scale = 1.4
		var sheet := SurfaceTool.new()
		sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
		var fold := FastNoiseLite.new()
		fold.frequency = 2.2
		var n: int = [40, 90, 160, 260][Q.level]
		for z in n + 1:
			for x in n + 1:
				var p := Vector2(x, z) / n * 1.6 - Vector2(0.8, 0.8)
				var away := smoothstep(0.1, 0.34, Vector2(p.x * 1.1, p.y * 0.9).length())
				var h := (fold.get_noise_2d(p.x * 0.7 + p.y, p.y * 0.5) * 0.028) * away
				sheet.set_uv(p * 8.0)
				sheet.add_vertex(Vector3(p.x, h, p.y))
		for z in n:
			for x in n:
				var i := z * (n + 1) + x
				for k in [i, i + 1, i + n + 2, i, i + n + 2, i + n + 1]:
					sheet.add_index(k)
		sheet.generate_normals()
		sheet.generate_tangents()
		Lib.inst(self, sheet.commit(), cloth)
		var gun := Pistol.new()
		add_child(gun)
		var mag := gun.magazine()
		gun.add_child(mag)
		mag.position = Pistol.MAG_SEAT
		_lay(gun)
	Lib.camera(self, Vector3(0, 0.3, 0.165), Vector3(-60, 0, 0), 38)


# On its right side, muzzle to the lower left, as in the reference pose.
func _lay(g: Node3D) -> void:
	var flat := Basis(Vector3.BACK, deg_to_rad(-90.0))
	g.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(128.0)) * flat, Vector3(-0.005, 0.0205, 0.0))
	g.position += Vector3(0.012, 0, -0.01)


func _box_gun(g: Node3D) -> void:
	var steel := Lib.flat(Color(0.55, 0.55, 0.57))
	var frame := Lib.flat(Color(0.2, 0.2, 0.22))
	Lib.box(g, Vector3(0.027, 0.026, 0.205), Vector3(0, 0.024, -0.04), steel)
	Lib.box(g, Vector3(0.028, 0.02, 0.19), Vector3(0, 0.002, -0.03), frame)
	Lib.box(g, Vector3(0.03, 0.11, 0.05), Vector3(0, -0.06, 0.042), frame, 0.0, Vector3(-10, 0, 0))
	Lib.box(g, Vector3(0.01, 0.005, 0.055), Vector3(0, -0.045, -0.022), frame)
	Lib.box(g, Vector3(0.01, 0.04, 0.005), Vector3(0, -0.026, -0.05), frame)
	Lib.box(g, Vector3(0.007, 0.025, 0.006), Vector3(0, -0.02, -0.02), steel)
