# The same scene before the skill: same places, same gun model, same camera.
# Flat colours, simple shapes, engine default light, no maps, straight-line reload.
extends RefCounted


static func flat(c: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func many(main: Node3D, mesh: Mesh, mat: Material, list: Array, lift: float, size: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		var p: Array = list[i]
		var s: float = p[7] * size
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), Vector3(p[0], p[1] + lift * s, p[2])))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	main.add_child(mi)


static func build(main: Node3D) -> void:
	var w: Dictionary = main.world
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09
	trunk.bottom_radius = 0.12
	trunk.height = 1.4
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.3
	crown.height = 6.0
	crown.radial_segments = 10
	var ball := SphereMesh.new()
	ball.radius = 0.8
	ball.height = 1.3
	ball.radial_segments = 10
	ball.rings = 6
	for n in w.places:
		var l: Array = w.places[n]
		if n in ["fir_a", "fir_b", "fir_c"]:
			many(main, trunk, flat(Color(0.4, 0.26, 0.13)), l, 0.7, 1.0)
			many(main, crown, flat(Color(0.16, 0.42, 0.17)), l, 4.0, 1.0)
		elif n.begins_with("fir_sapling"):
			many(main, crown, flat(Color(0.2, 0.5, 0.2)), l, 3.0, 0.17)
		elif n.begins_with("rock") or n.begins_with("boulder"):
			many(main, ball, flat(Color(0.5, 0.5, 0.5)), l, 0.2, 1.0)
	for s in w.meshes.ground.lods[0]:
		var mi := MeshInstance3D.new()
		mi.mesh = main.mesh([s])
		mi.material_override = flat(Color(0.33, 0.5, 0.2))
		main.add_child(mi)
	var plane := PlaneMesh.new()
	plane.size = Vector2(170, 120)
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = flat(Color(0.18, 0.42, 0.75), 0.4)
	water.position = Vector3(0, 0, -47)
	main.add_child(water)
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	main.add_child(we)
	main.env = env
	main.sun = DirectionalLight3D.new()
	main.sun.rotation_degrees = Vector3(-50, -30, 0)
	main.add_child(main.sun)
