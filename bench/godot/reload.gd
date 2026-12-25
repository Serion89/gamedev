# Plays the baked reload: rigid parts plus two skinned gloves. Child of the camera.
extends Node3D

var data: Dictionary
var nodes := {}
var skels := {}


func build(main: Node3D, pack: String) -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(pack + "/reload.json"))
	var keep: PackedByteArray = main.blob
	main.blob = FileAccess.get_file_as_bytes(pack + "/reload.bin")
	for n in data.materials:
		var m: StandardMaterial3D
		if main.opt.has("base"):
			m = load("res://base.gd").flat({"pistol": Color(0.3, 0.3, 0.32), "glove": Color(0.85, 0.63, 0.5), "sleeve": Color(0.25, 0.35, 0.6)}[n])
		else:
			m = main.material(n, data.materials[n])
		if n != "pistol" and not main.opt.has("base"):
			m.rim_enabled = true
			m.rim = 0.12
			m.rim_tint = 0.7
		main.mats[n] = m
	for n in data.meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = main.mesh(data.meshes[n].lods[0])
		add_child(mi)
		mi.layers = 4   # not in the mirror or the probe
		nodes[n] = mi
	for side in ["right", "left"]:
		var sk := Skeleton3D.new()
		for b in data.bones:
			sk.add_bone(b)
		add_child(sk)
		skels[side] = sk
	var bind := Skin.new()
	for i in data.bones.size():
		bind.add_bind(i, Transform3D.IDENTITY)
	for n in data.skins:
		var s: Dictionary = data.skins[n]
		var mi := MeshInstance3D.new()
		mi.mesh = skinned(main.blob, s)
		mi.mesh.surface_set_material(0, main.mats[s.mat])
		mi.skin = bind
		mi.extra_cull_margin = 2.0
		mi.layers = 4
		skels[s.hand].add_child(mi)
		mi.skeleton = NodePath("..")
	main.blob = keep


func skinned(b: PackedByteArray, s: Dictionary) -> ArrayMesh:
	var at := int(s.at)
	var n := int(s.verts)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = b.slice(at, at + n * 12).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = b.slice(at + n * 12, at + n * 24).to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = b.slice(at + n * 24, at + n * 32).to_vector2_array()
	a[Mesh.ARRAY_BONES] = b.slice(at + n * 32, at + n * 48).to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = b.slice(at + n * 48, at + n * 64).to_float32_array()
	var idx := b.slice(at + n * 64, at + n * 64 + int(s.indices) * 4).to_int32_array()
	for i in range(0, idx.size(), 3):
		var t := idx[i + 1]
		idx[i + 1] = idx[i + 2]
		idx[i + 2] = t
	a[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.generate_tangents()
	return st.commit()


func pose(t: float) -> void:
	var f := clampi(roundi(t * data.fps), 0, int(data.frames) - 1)
	for n in nodes:
		var r: Array = data.tracks[n][f]
		nodes[n].transform = Transform3D(Basis(Quaternion(r[3], r[4], r[5], r[6]).normalized()), Vector3(r[0], r[1], r[2]))
		nodes[n].visible = data.show[n][f] == 1
	for side in skels:
		var rows: Array = data.hands[side][f]
		for i in rows.size():
			var r: Array = rows[i]
			skels[side].set_bone_pose_position(i, Vector3(r[0], r[1], r[2]))
			skels[side].set_bone_pose_rotation(i, Quaternion(r[3], r[4], r[5], r[6]).normalized())
	var c: Array = data.camera[f]
	get_parent().rotation_degrees = get_parent().get_meta("base", Vector3.ZERO) + Vector3(c[0], c[1], c[2])
