# A 9 mm service pistol in the common open-slide layout, own design, no maker's
# marks. Profiles are in millimetres: x forward, y up. Muzzle points to -z.
extends Node3D

const Lib = preload("res://lib.gd")
const Shape = preload("res://shape.gd")
# Along the magazine well, bottom to top.
const WELL_AXIS := Vector3(0, 0.986, -0.166)
const MAG_SEAT := Vector3(0, -0.1135, 0.0515)

var slide := Node3D.new()
var hammer := Node3D.new()
var _steel: StandardMaterial3D
var _black: StandardMaterial3D
var _grip: StandardMaterial3D
static var _noise := {}


static func surface(kind: String) -> ImageTexture:
	if _noise.has(kind):
		return _noise[kind]
	var r := RandomNumberGenerator.new()
	r.seed = 6
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var bump := func(x: int, y: int) -> float:
		var u := float((x + y) % 16) / 16.0
		var v := float((x - y + 256) % 16) / 16.0
		return minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
	var rows: Array[float] = []
	for y in 256:
		rows.append(r.randf())
	for y in 256:
		for x in 256:
			match kind:
				"brushed":  # roughness: long scratches along the slide
					var g := 0.62 + 0.3 * rows[y] + r.randf_range(-0.05, 0.05)
					img.set_pixel(x, y, Color(g, g, g))
				"blast":    # roughness of a bead-blasted, slightly worn coating
					var g := 0.8 + r.randf_range(-0.14, 0.14)
					img.set_pixel(x, y, Color(g, g, g))
				"checker":  # normal map of diamond checkering
					var dx: float = bump.call((x + 1) % 256, y) - bump.call((x + 255) % 256, y)
					var dy: float = bump.call(x, (y + 1) % 256) - bump.call(x, (y + 255) % 256)
					var n := Vector3(-dx * 5.0, dy * 5.0, 1.0).normalized()
					img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	img.generate_mipmaps()
	_noise[kind] = ImageTexture.create_from_image(img)
	return _noise[kind]


static func material(color: Color, metal: float, rough: float, detail := "") -> StandardMaterial3D:
	var m := Lib.flat(color, rough, metal)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if detail == "checker":
		m.normal_enabled = true
		m.normal_texture = surface(detail)
		m.uv1_scale = Vector3.ONE * 2.6
	elif detail != "":
		m.roughness_texture = surface(detail)
		m.uv1_scale = Vector3.ONE * (1.6 if detail == "brushed" else 3.0)
	return m


func _add(parent: Node3D, profile: Array, width: float, m: Material, bevel := 0.8, shift := 0.0) -> void:
	Lib.inst(parent, Shape.extrude(profile, width, bevel, shift), m)


func _pin(parent: Node3D, at: Vector2, radius: float, width: float, m: Material) -> void:
	Lib.cyl(parent, radius * 0.001, radius * 0.001, width * 0.001, Vector3(0, at.y, -at.x) * 0.001, m, Vector3(0, 0, 90), 28)


func _init() -> void:
	_steel = material(Color(0.74, 0.72, 0.69), 1.0, 0.42, "brushed")
	_black = material(Color(0.03, 0.029, 0.028), 0.35, 0.55, "blast")
	_grip = material(Color(0.012, 0.012, 0.012), 0.0, 0.7, "checker")
	var dark := material(Color(0.03, 0.03, 0.032), 0.7, 0.42, "blast")
	var bore := Lib.flat(Color(0.004, 0.004, 0.004))
	add_child(slide)
	add_child(hammer)

	# --- slide: open top, thick front block, rear block with the breech
	_add(slide, [Vector2(-62, 11), Vector2(141, 11), Vector2(143, 13), Vector2(143, 29), Vector2(139, 34), Vector2(119, 35), Vector2(112, 31), Vector2(106, 24.5), Vector2(24, 24.5), Vector2(17, 30), Vector2(10, 37), Vector2(-46, 37.5), Vector2(-56, 35), Vector2(-62, 29)], 27.0, _steel, 2.2)
	_add(slide, [Vector2(-40, 36), Vector2(8, 36), Vector2(6, 39), Vector2(-38, 39)], 12.0, _steel, 1.2)
	for i in 13:  # grip grooves, rear and front
		for s in [-1.0, 1.0]:
			var x := -27.0 + i * 3.1
			_add(slide, [Vector2(x, 13), Vector2(x + 1.3, 13), Vector2(x + 4.3, 24), Vector2(x + 3.0, 24)], 0.7, dark, 0.1, s * 13.3)
			if i < 10:
				var f := 72.0 + i * 3.1
				_add(slide, [Vector2(f, 13), Vector2(f + 1.3, 13), Vector2(f + 4.0, 23), Vector2(f + 2.7, 23)], 0.7, dark, 0.1, s * 13.3)
	# sights with white dots
	_add(slide, [Vector2(126, 34), Vector2(138, 33), Vector2(136, 36), Vector2(128, 40)], 3.2, dark, 0.4)
	for s in [-1.0, 1.0]:
		_add(slide, [Vector2(-54, 35), Vector2(-40, 36), Vector2(-42, 42.5), Vector2(-52, 43)], 6.5, dark, 0.6, s * 5.2)
		Lib.ball(slide, 0.0011, Vector3(s * 0.0052, 0.0405, 0.0522), Lib.flat(Color(0.95, 0.95, 0.9)), 10)
	_add(slide, [Vector2(-54, 34), Vector2(-40, 35), Vector2(-40, 38), Vector2(-54, 38)], 16.0, dark, 0.6)
	# safety lever and extractor
	_pin(slide, Vector2(-41, 28), 6.5, 31.0, dark)
	for s in [-1.0, 1.0]:
		_add(slide, [Vector2(-46, 24), Vector2(-38, 23), Vector2(-24, 28), Vector2(-22, 32), Vector2(-27, 34), Vector2(-40, 34)], 3.0, dark, 0.9, s * 15.4)
	_add(slide, [Vector2(-8, 28), Vector2(12, 28), Vector2(12, 31), Vector2(-8, 31.5)], 1.0, dark, 0.2, 13.4)

	# --- barrel, locking block, recoil rod
	Lib.cyl(self, 0.0076, 0.0076, 0.158, Vector3(0, 0.0275, -0.069), material(Color(0.42, 0.41, 0.4), 1.0, 0.38, "brushed"), Vector3(90, 0, 0), 40)
	Lib.cyl(self, 0.0082, 0.0082, 0.004, Vector3(0, 0.0275, -0.1465), _steel, Vector3(90, 0, 0), 40)
	Lib.cyl(self, 0.0047, 0.0047, 0.0012, Vector3(0, 0.0275, -0.1487), bore, Vector3(90, 0, 0), 32)
	Lib.cyl(self, 0.0052, 0.0052, 0.03, Vector3(0, 0.0065, -0.126), _steel, Vector3(90, 0, 0), 28)
	Lib.cyl(self, 0.0026, 0.0026, 0.001, Vector3(0, 0.0065, -0.1412), dark, Vector3(90, 0, 0), 20)

	# --- frame with beavertail and grip
	_add(self, [Vector2(-84, 14), Vector2(-60, 11.5), Vector2(124, 11.5), Vector2(126, 9), Vector2(125, 1), Vector2(118, -3), Vector2(66, -7), Vector2(54, -12), Vector2(48, -13), Vector2(10, -13), Vector2(1, -17), Vector2(-3, -24), Vector2(-5, -36), Vector2(-9, -52), Vector2(-15, -72), Vector2(-23, -94), Vector2(-29, -112), Vector2(-33, -116), Vector2(-70, -109), Vector2(-73, -105), Vector2(-70, -92), Vector2(-65, -72), Vector2(-59, -50), Vector2(-55, -30), Vector2(-55, -16), Vector2(-59, -6), Vector2(-68, 2), Vector2(-80, 7), Vector2(-88, 11)], 28.0, _black, 2.4)
	# trigger guard as one bent bar
	var guard := Geometry2D.offset_polyline(Shape.smooth([Vector2(47, -8), Vector2(54, -16), Vector2(55, -30), Vector2(51, -39), Vector2(43, -44), Vector2(30, -46), Vector2(14, -46), Vector2(3, -43), Vector2(-7, -37)]), 2.4, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)
	_add(self, Array(guard[0]), 13.0, _black, 0.9)
	_add(self, [Vector2(15, -10), Vector2(27, -10), Vector2(25.5, -18), Vector2(22.5, -25), Vector2(22.5, -31), Vector2(26, -37), Vector2(23.5, -39.5), Vector2(18.5, -34), Vector2(16, -26), Vector2(16, -18)], 8.0, dark, 1.4)
	# grip panels with screws; the round plate is left blank on purpose
	for s in [-1.0, 1.0]:
		_add(self, [Vector2(-52, -10), Vector2(-46, -5), Vector2(-14, -8), Vector2(-10, -16), Vector2(-12, -34), Vector2(-18, -58), Vector2(-27, -84), Vector2(-34, -104), Vector2(-66, -98), Vector2(-62, -76), Vector2(-55, -50), Vector2(-51, -28)], 5.0, _black, 1.2, s * 14.5)
		_add(self, [Vector2(-49, -13), Vector2(-44, -9), Vector2(-17, -11.5), Vector2(-14, -18), Vector2(-16, -34), Vector2(-22, -58), Vector2(-31, -84), Vector2(-37, -100), Vector2(-63, -95), Vector2(-59, -76), Vector2(-52, -50), Vector2(-48, -28)], 5.6, _grip, 0.8, s * 14.8)
	for p in [Vector2(-38, -17), Vector2(-49, -90)]:
		_pin(self, p, 4.2, 36.4, _black)
		_pin(self, p, 1.6, 36.8, bore)
	_pin(self, Vector2(-37, -50), 8.4, 36.2, _black)
	_pin(self, Vector2(-37, -50), 6.9, 36.6, dark)
	# controls: slide stop, take-down lever, magazine button, pins
	_add(self, [Vector2(-22, 2), Vector2(-18, 8.5), Vector2(-4, 9.5), Vector2(34, 7), Vector2(35, 2), Vector2(4, 2), Vector2(-4, 0), Vector2(-18, -1)], 2.6, dark, 0.8, -15.0)
	_pin(self, Vector2(56, 5), 5.2, 31.0, dark)
	_add(self, [Vector2(52, 1), Vector2(60, 1), Vector2(61, -7), Vector2(56, -9), Vector2(52, -7)], 2.4, dark, 0.8, -15.2)
	_pin(self, Vector2(-7, -28), 4.6, 33.0, dark)
	_pin(self, Vector2(-7, -28), 2.6, 34.4, _black)
	for p in [Vector2(20, -4), Vector2(-44, 3)]:
		_pin(self, p, 2.2, 29.0, dark)

	# --- hammer
	hammer.position = Vector3(0, 0.012, 0.062)
	_add(hammer, [Vector2(4, -4), Vector2(4, 8), Vector2(-3, 17), Vector2(-9, 26), Vector2(-17, 28), Vector2(-20, 23), Vector2(-14, 19), Vector2(-10, 10), Vector2(-7, -4)], 7.5, dark, 1.2)


# Origin at the base plate; the body points along WELL_AXIS.
func magazine() -> Node3D:
	var m := Node3D.new()
	var tilt := Vector2(0.166, 0.986)
	var side := Vector2(0.986, -0.166)
	var p := func(along: float, across: float) -> Vector2:
		return tilt * along + side * across
	_add(m, [p.call(0, -17), p.call(0, 17), p.call(112, 15), p.call(118, 10), p.call(112, -17)], 20.0, material(Color(0.1, 0.1, 0.105), 0.8, 0.36, "brushed"), 2.0)
	_add(m, [p.call(-11, -20), p.call(-10, 21), p.call(-2, 23), p.call(2, 20), p.call(2, -20), p.call(-3, -22)], 26.0, _black, 1.8)
	for i in 5:
		_pin(m, p.call(30 + i * 15, -8), 1.7, 20.3, Lib.flat(Color(0.004, 0.004, 0.004)))
	var brass := material(Color(0.86, 0.6, 0.25), 1.0, 0.24)
	var copper := material(Color(0.72, 0.38, 0.22), 1.0, 0.28)
	var c: Vector2 = p.call(118, -3)
	Lib.cyl(m, 0.0049, 0.0049, 0.019, Vector3(0, c.y * 0.001, -c.x * 0.001 + 0.004), brass, Vector3(90, 0, 0), 24)
	var tip := Lib.ball(m, 0.0045, Vector3(0, c.y * 0.001, -c.x * 0.001 - 0.0055), copper, 20)
	tip.scale = Vector3(1, 1, 1.9)
	return m
