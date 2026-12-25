# Mesh builders for the detailed props: chamfered extrusion and blended capsules.
extends RefCounted


static func _tri(st: SurfaceTool, p: Array, n: Array) -> void:
	# Godot draws clockwise faces; swap when the winding disagrees with the normal.
	var face: Vector3 = (p[2] - p[0]).cross(p[1] - p[0])
	var order := [0, 1, 2] if face.dot(n[0] + n[1] + n[2]) >= 0.0 else [0, 2, 1]
	for i in order:
		st.set_normal(n[i])
		st.set_uv((Vector2(p[i].z, p[i].y) if absf(n[i].x) > 0.6 else Vector2(p[i].z - p[i].y, p[i].x)) * 20.0)
		st.add_vertex(p[i])


# Side profile in millimetres (x forward, y up), centred on the YZ plane.
static func extrude(profile: Array, width: float, bevel := 0.8, shift := 0.0) -> ArrayMesh:
	var pts := fillet(profile, 2.2)
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	var n := pts.size()
	var edge: Array[Vector2] = []
	for i in n:
		var d := (pts[(i + 1) % n] - pts[i]).normalized()
		edge.append(Vector2(d.y, -d.x))
	var inner := PackedVector2Array()
	for i in n:
		var a := edge[(i + n - 1) % n]
		var b := edge[i]
		var mid := (a + b).normalized()
		inner.append(pts[i] - mid * bevel / maxf(mid.dot(b), 0.45))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(p: Vector2, x: float) -> Vector3:
		return Vector3(x + shift, p.y, -p.x) * 0.001
	var dir := func(v: Vector2, x := 0.0) -> Vector3:
		return Vector3(x, v.y, -v.x).normalized()
	var half := width / 2.0
	for i in n:
		var j := (i + 1) % n
		var before := edge[(i + n - 1) % n]
		var after := edge[j]
		var ni := (edge[i] + before).normalized() if edge[i].dot(before) > 0.8 else edge[i]
		var nj := (edge[i] + after).normalized() if edge[i].dot(after) > 0.8 else edge[i]
		var o := [at.call(pts[i], half - bevel), at.call(pts[j], half - bevel), at.call(pts[j], bevel - half), at.call(pts[i], bevel - half)]
		_tri(st, [o[0], o[1], o[2]], [dir.call(ni), dir.call(nj), dir.call(nj)])
		_tri(st, [o[0], o[2], o[3]], [dir.call(ni), dir.call(nj), dir.call(ni)])
		for s in [1.0, -1.0]:
			var c := [at.call(pts[i], s * (half - bevel)), at.call(pts[j], s * (half - bevel)), at.call(inner[j], s * half), at.call(inner[i], s * half)]
			var ci: Vector3 = dir.call(ni, s)
			var cj: Vector3 = dir.call(nj, s)
			_tri(st, [c[0], c[1], c[2]], [ci, cj, cj])
			_tri(st, [c[0], c[2], c[3]], [ci, cj, ci])
	var faces := Geometry2D.triangulate_polygon(pts)  # the inset can cross itself, the outline cannot
	for k in range(0, faces.size(), 3):
		for s in [1.0, -1.0]:
			var side := Vector3(s, 0, 0)
			_tri(st, [at.call(inner[faces[k]], s * half), at.call(inner[faces[k + 1]], s * half), at.call(inner[faces[k + 2]], s * half)], [side, side, side])
	st.generate_tangents()
	return st.commit()


# Replaces every corner of a closed profile by a short curve.
static func fillet(profile: Array, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := profile.size()
	if n > 24:
		return PackedVector2Array(profile)
	for i in n:
		var p: Vector2 = profile[i]
		var a: Vector2 = profile[(i + n - 1) % n]
		var b: Vector2 = profile[(i + 1) % n]
		var from := p.move_toward(a, minf(radius, p.distance_to(a) * 0.32))
		var to := p.move_toward(b, minf(radius, p.distance_to(b) * 0.32))
		for t in [0.0, 0.33, 0.67, 1.0]:
			out.append(from.lerp(p, t).lerp(p.lerp(to, t), t))
	return out


# Rounds the corners of an open line (Chaikin).
static func smooth(line: Array, rounds := 2) -> PackedVector2Array:
	var pts := PackedVector2Array(line)
	for r in rounds:
		var out := PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			out.append(pts[i].lerp(pts[i + 1], 0.25))
			out.append(pts[i].lerp(pts[i + 1], 0.75))
		out.append(pts[-1])
		pts = out
	return pts


static func _blend(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


# limbs: [from, to, radius_from, radius_to]. Returns one smooth skin around all
# of them (signed distance field, naive surface nets).
static func skin(limbs: Array, cell := 0.0034, k := 0.0055) -> ArrayMesh:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for l in limbs:
		var r := maxf(l[2], l[3]) + cell * 3.0
		lo = lo.min(l[0] - Vector3.ONE * r).min(l[1] - Vector3.ONE * r)
		hi = hi.max(l[0] + Vector3.ONE * r).max(l[1] + Vector3.ONE * r)
	var dist := func(p: Vector3) -> float:
		var d := 1.0
		for l in limbs:
			var ab: Vector3 = l[1] - l[0]
			var t := clampf((p - l[0]).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
			var e: float = p.distance_to(l[0] + ab * t) - lerpf(l[2], l[3], t)
			if e < d + k:
				d = _blend(d, e, k)
		return d
	var size := Vector3i(((hi - lo) / cell).ceil()) + Vector3i.ONE
	var nx := size.x
	var nxy := size.x * size.y
	var field := PackedFloat32Array()
	field.resize(nxy * size.z)
	for z in size.z:
		for y in size.y:
			for x in size.x:
				field[x + y * nx + z * nxy] = dist.call(lo + Vector3(x, y, z) * cell)
	var verts := PackedVector3Array()
	var index := {}
	for z in size.z - 1:
		for y in size.y - 1:
			for x in size.x - 1:
				var base := x + y * nx + z * nxy
				var inside := 0
				for c in 8:
					if field[base + (c & 1) + ((c >> 1) & 1) * nx + ((c >> 2) & 1) * nxy] < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var count := 0
				for c in 8:
					for bit in [1, 2, 4]:
						if c & bit:
							continue
						var e: int = c | bit
						var fa := field[base + (c & 1) + ((c >> 1) & 1) * nx + ((c >> 2) & 1) * nxy]
						var fb := field[base + (e & 1) + ((e >> 1) & 1) * nx + ((e >> 2) & 1) * nxy]
						if (fa < 0.0) == (fb < 0.0):
							continue
						var pa := Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1)
						var pb := Vector3(e & 1, (e >> 1) & 1, (e >> 2) & 1)
						sum += pa.lerp(pb, fa / (fa - fb))
						count += 1
				index[base] = verts.size()
				verts.append(lo + (Vector3(x, y, z) + sum / count) * cell)
	var normals := PackedVector3Array()
	var h := cell * 0.7
	for v in verts:
		normals.append(Vector3(
			dist.call(v + Vector3(h, 0, 0)) - dist.call(v - Vector3(h, 0, 0)),
			dist.call(v + Vector3(0, h, 0)) - dist.call(v - Vector3(0, h, 0)),
			dist.call(v + Vector3(0, 0, h)) - dist.call(v - Vector3(0, 0, h))).normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := [1, nx, nxy]
	for z in range(1, size.z - 1):
		for y in range(1, size.y - 1):
			for x in range(1, size.x - 1):
				var here := x + y * nx + z * nxy
				for axis in 3:
					if (field[here] < 0.0) == (field[here + steps[axis]] < 0.0):
						continue
					var u: int = steps[(axis + 1) % 3]
					var v: int = steps[(axis + 2) % 3]
					var q := [index[here], index[here - u], index[here - u - v], index[here - v]]
					for t in [[0, 1, 2], [0, 2, 3]]:
						_tri(st, [verts[q[t[0]]], verts[q[t[1]]], verts[q[t[2]]]], [normals[q[t[0]]], normals[q[t[1]]], normals[q[t[2]]]])
	st.index()
	return st.commit()
