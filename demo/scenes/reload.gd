# Empty pistol reload, first person, 30 fps.
# before: box model, parts slide at constant speed, the gun never moves.
# after:  beats from references/animation.md. Keys give the target pose, springs
#         follow it, impacts kick the springs.
extends Node3D

const Lib = preload("res://lib.gd")
const Shape = preload("res://shape.gd")
const Pistol = preload("res://pistol.gd")
const LENGTH := 2.8
const FPS := 30
const DROP := 0.5     # old magazine leaves the well
const SEAT := 1.3     # new magazine hits its stop
const RELEASE := 2.02 # slide goes forward
const REST_POS := Vector3(0.085, -0.085, -0.36)
const REST_ROT := Vector3(1.5, 5.0, 0.0)

var good := false
var gun: Node3D
var old_mag: Node3D
var new_mag: Node3D
var mag_hand: Node3D
var rack_hand: Node3D
var cam: Camera3D
var clock := 0.0
var pos := REST_POS
var rot := REST_ROT
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var shake := Vector3.ZERO
var shake_vel := Vector3.ZERO
var hand_pos := Vector3(-0.3, -0.45, -0.25)
var hand_vel := Vector3.ZERO
var drop_from := Transform3D.IDENTITY
var fired := {}


func build(after: bool) -> void:
	good = after
	cam = Lib.camera(self, Vector3.ZERO, Vector3.ZERO, 52)
	cam.near = 0.02
	if after:
		_stage()
		_model()
	else:
		_simple()
	set_time(0.0)


# ---------------------------------------------------------------- before
var slide: Node3D


func _simple() -> void:
	var env := Lib.environment(self)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.5
	Lib.sun(self, Vector3(-45, 20, 0), Color.WHITE, 0.9, false)
	Lib.box(self, Vector3(8, 4, 0.2), Vector3(0, 0, -4), Lib.flat(Color(0.6, 0.55, 0.5)))
	Lib.box(self, Vector3(8, 0.2, 8), Vector3(0, -1.6, -2), Lib.flat(Color(0.45, 0.45, 0.45)))
	var steel := Lib.flat(Color(0.5, 0.5, 0.52))
	var frame := Lib.flat(Color(0.2, 0.2, 0.22))
	var skin := Lib.flat(Color(0.85, 0.62, 0.48))
	var cloth := Lib.flat(Color(0.2, 0.35, 0.6))
	gun = Node3D.new()
	add_child(gun)
	gun.position = REST_POS
	gun.rotation_degrees = REST_ROT
	slide = Node3D.new()
	gun.add_child(slide)
	Lib.box(slide, Vector3(0.027, 0.026, 0.205), Vector3(0, 0.024, -0.04), steel)
	Lib.box(slide, Vector3(0.004, 0.006, 0.006), Vector3(0, 0.04, -0.135), frame)
	Lib.box(gun, Vector3(0.028, 0.02, 0.19), Vector3(0, 0.002, -0.03), frame)
	Lib.box(gun, Vector3(0.03, 0.11, 0.05), Vector3(0, -0.06, 0.042), frame, 0.0, Vector3(-10, 0, 0))
	Lib.box(gun, Vector3(0.05, 0.075, 0.07), Vector3(0.012, -0.055, 0.055), skin)
	Lib.box(gun, Vector3(0.07, 0.07, 0.25), Vector3(0.07, -0.11, 0.2), cloth, 0.0, Vector3(25, 25, 0))
	old_mag = Node3D.new()
	new_mag = Node3D.new()
	for m in [old_mag, new_mag]:
		gun.add_child(m)
		Lib.box(m, Vector3(0.02, 0.11, 0.032), Vector3(0, -0.055, 0.042), steel, 0.0, Vector3(-10, 0, 0))
	mag_hand = Node3D.new()
	new_mag.add_child(mag_hand)
	Lib.box(mag_hand, Vector3(0.06, 0.04, 0.07), Vector3(-0.01, -0.13, 0.05), skin)
	Lib.box(mag_hand, Vector3(0.06, 0.06, 0.22), Vector3(-0.07, -0.19, 0.13), cloth, 0.0, Vector3(35, -35, 0))


func _time_simple(t: float) -> void:
	old_mag.position.y = -0.4 * clampf((t - 0.5) / 0.6, 0.0, 1.0)
	old_mag.visible = t < 1.1
	new_mag.position.y = -0.4 * (1.0 - clampf((t - 1.1) / 0.7, 0.0, 1.0))
	new_mag.visible = t >= 1.1
	mag_hand.visible = t < 2.0
	slide.position.z = 0.04 * (1.0 - clampf((t - 2.0) / 0.4, 0.0, 1.0))


# ---------------------------------------------------------------- after
func _stage() -> void:
	var env := Lib.environment(self, "studio_small_08.hdr")
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.035)
	env.background_energy_multiplier = 0.55
	env.sky_rotation = Vector3(0, deg_to_rad(75.0), 0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.ssao_radius = 0.03
	env.ssao_intensity = 2.0
	env.ssil_radius = 0.2
	env.glow_intensity = 0.4
	Lib.box(self, Vector3(12, 7, 0.2), Vector3(0, 1.2, -5.4), Lib.pbr("red_brick_03", 0.6, Color(0.5, 0.46, 0.44)))
	Lib.box(self, Vector3(0.2, 7, 9), Vector3(3.4, 1.2, -3), Lib.pbr("painted_plaster_wall", 0.5, Color(0.3, 0.28, 0.26)))
	Lib.box(self, Vector3(9, 0.2, 9), Vector3(0, -1.65, -3), Lib.pbr("wood_floor_deck", 0.6, Color(0.5, 0.45, 0.4)))
	for p in [[-1.7, -1.2, -4.4, 0.75], [-0.95, -1.3, -4.6, 0.5], [2.3, -1.15, -4.2, 0.8], [2.2, -0.5, -4.25, 0.5]]:
		Lib.box(self, Vector3.ONE * p[3], Vector3(p[0], p[1], p[2]), Lib.pbr("wood_table_001", 1.4, Color(0.75, 0.6, 0.42)), 0.02, Vector3(0, p[0] * 23.0, 0))
	for p in [[Vector3(-1.5, 0.95, -4.9), Color(1.0, 0.6, 0.28), 4.0], [Vector3(1.7, 0.75, -4.9), Color(0.45, 0.65, 1.0), 2.5]]:
		var l := OmniLight3D.new()
		l.position = p[0]
		l.light_color = p[1]
		l.light_energy = p[2]
		l.omni_range = 5.0
		add_child(l)
		var bulb := Lib.flat(p[1])
		bulb.emission_enabled = true
		bulb.emission = p[1]
		bulb.emission_energy_multiplier = 7.0
		Lib.box(self, Vector3(0.5, 0.05, 0.05), p[0], bulb, 0.02)
	var key := SpotLight3D.new()
	key.position = Vector3(-0.5, 0.75, 0.15)
	add_child(key)
	key.look_at(Vector3(0.05, -0.06, -0.4))
	key.spot_angle = 30
	key.spot_range = 2.5
	key.light_energy = 4.0
	key.light_specular = 0.25
	key.light_color = Color(1.0, 0.94, 0.86)
	key.light_size = 0.04
	key.shadow_enabled = true
	key.shadow_bias = 0.01
	var rim := OmniLight3D.new()
	rim.position = Vector3(0.35, 0.12, -0.75)
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 0.7
	rim.omni_range = 1.3
	add_child(rim)
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 1.3
	lens.dof_blur_far_transition = 1.5
	lens.dof_blur_amount = 0.07
	cam.attributes = lens


func _hand(parent: Node3D, limbs: Array, arm: Array, pads: Array = []) -> void:
	# grey woven glove: clearly cloth, not skin
	var glove := Lib.pbr("fabric_pattern_07", 22.0, Color(0.1, 0.108, 0.118))
	glove.albedo_texture = null
	glove.uv1_world_triplanar = false
	glove.normal_scale = 0.9
	glove.rim_enabled = true
	glove.rim = 0.25
	glove.rim_tint = 0.6
	Lib.inst(parent, Shape.skin(limbs), glove)
	var cloth := Lib.pbr("fabric_pattern_07", 9.0, Color(0.13, 0.15, 0.1))
	cloth.albedo_texture = null
	cloth.uv1_world_triplanar = false
	cloth.normal_scale = 1.3
	Lib.inst(parent, Shape.skin(arm, 0.009, 0.02), cloth)
	# rubber knuckle pads and cuff strap
	var strap := Pistol.material(Color(0.02, 0.02, 0.022), 0.0, 0.6, "blast")
	for p in pads:
		var b := Lib.ball(parent, 0.0088, p[0], strap, 20)
		b.scale = p[1]
	var a: Vector3 = arm[0][0]
	var along: Vector3 = (arm[0][1] - a).normalized()
	var ring := TorusMesh.new()
	ring.inner_radius = arm[0][2] * 0.86
	ring.outer_radius = arm[0][2] * 1.12
	var mi := Lib.inst(parent, ring, strap)
	var x := along.cross(Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, along, x.cross(along)), a + along * 0.004)


func _model() -> void:
	var g := Pistol.new()
	gun = g
	add_child(gun)
	slide = g.slide
	old_mag = g.magazine()
	new_mag = g.magazine()
	add_child(old_mag)
	add_child(new_mag)

	# firing hand: palm behind the grip, three fingers around it, first finger
	# straight along the frame, thumb on the left side
	var f: Array = [
		[Vector3(0.012, -0.028, 0.068), Vector3(0.012, -0.085, 0.082), 0.0215, 0.023],
		[Vector3(0.022, -0.035, 0.05), Vector3(0.022, -0.085, 0.066), 0.0155, 0.0155],
		[Vector3(-0.008, -0.022, 0.078), Vector3(0.01, -0.04, 0.074), 0.015, 0.019],
		[Vector3(0.012, -0.085, 0.082), Vector3(0.028, -0.115, 0.118), 0.024, 0.026],
		[Vector3(0.024, -0.03, 0.045), Vector3(0.0225, -0.02, 0.008), 0.0108, 0.0098],
		[Vector3(0.0225, -0.02, 0.008), Vector3(0.0195, -0.007, -0.034), 0.0095, 0.0078],
		[Vector3(-0.012, -0.024, 0.074), Vector3(-0.0235, -0.012, 0.045), 0.0132, 0.0112],
		[Vector3(-0.0235, -0.012, 0.045), Vector3(-0.0235, -0.007, 0.01), 0.0108, 0.0088]]
	for i in 3:
		var y := -0.044 - i * 0.0195
		var z := 0.004 + i * 0.0068
		var r := 0.0106 - i * 0.0005
		f.append([Vector3(0.025, y, z + 0.044), Vector3(0.0245, y - 0.001, z + 0.008), r, r])
		f.append([Vector3(0.0245, y - 0.001, z + 0.008), Vector3(0.006, y - 0.002, z - 0.011), r, r * 0.95])
		f.append([Vector3(0.006, y - 0.002, z - 0.011), Vector3(-0.0215, y - 0.002, z + 0.004), r * 0.95, r * 0.86])
	_hand(gun, f, [[Vector3(0.03, -0.12, 0.124), Vector3(0.1, -0.21, 0.24), 0.031, 0.04], [Vector3(0.1, -0.21, 0.24), Vector3(0.2, -0.33, 0.42), 0.04, 0.05]])

	# support hand holding a magazine: base plate in the palm, first finger
	# along the front of the magazine
	mag_hand = Node3D.new()
	new_mag.add_child(mag_hand)
	_hand(mag_hand, [
		[Vector3(-0.02, -0.03, -0.014), Vector3(-0.022, -0.032, 0.03), 0.0165, 0.018],
		[Vector3(-0.004, -0.028, -0.01), Vector3(-0.004, -0.03, 0.026), 0.0135, 0.014],
		[Vector3(-0.022, -0.032, 0.03), Vector3(-0.045, -0.06, 0.062), 0.021, 0.0245],
		[Vector3(0.002, -0.026, -0.018), Vector3(0.004, -0.002, -0.036), 0.0104, 0.0098],
		[Vector3(0.004, -0.002, -0.036), Vector3(0.002, 0.044, -0.0335), 0.0095, 0.0078],
		[Vector3(0.004, -0.027, -0.002), Vector3(0.0225, -0.012, -0.012), 0.0104, 0.01],
		[Vector3(0.0225, -0.012, -0.012), Vector3(0.0195, 0.017, -0.014), 0.0097, 0.0082],
		[Vector3(0.004, -0.028, 0.012), Vector3(0.0235, -0.014, 0.007), 0.0102, 0.0096],
		[Vector3(0.0235, -0.014, 0.007), Vector3(0.02, 0.013, 0.004), 0.0094, 0.008],
		[Vector3(0.002, -0.03, 0.026), Vector3(0.0215, -0.018, 0.024), 0.0095, 0.0088],
		[Vector3(0.0215, -0.018, 0.024), Vector3(0.0195, 0.005, 0.02), 0.0086, 0.0074],
		[Vector3(-0.026, -0.03, 0.016), Vector3(-0.0285, -0.004, 0.006), 0.0142, 0.0118],
		[Vector3(-0.0285, -0.004, 0.006), Vector3(-0.0205, 0.03, -0.004), 0.0112, 0.0088]],
		[[Vector3(-0.049, -0.065, 0.067), Vector3(-0.12, -0.155, 0.13), 0.03, 0.038], [Vector3(-0.12, -0.155, 0.13), Vector3(-0.24, -0.33, 0.2), 0.038, 0.048]])

	# support hand over the slide for the rack
	rack_hand = Node3D.new()
	add_child(rack_hand)
	var o: Array = [
		[Vector3(-0.032, 0.026, -0.012), Vector3(-0.034, 0.022, 0.034), 0.0165, 0.018],
		[Vector3(-0.034, 0.022, 0.03), Vector3(-0.062, -0.002, 0.066), 0.021, 0.0245],
		[Vector3(-0.034, 0.016, 0.03), Vector3(-0.0265, 0.002, 0.004), 0.0135, 0.0112],
		[Vector3(-0.0265, 0.002, 0.004), Vector3(-0.0245, 0.004, -0.028), 0.0108, 0.0088]]
	for i in 4:
		var z := -0.02 + i * 0.0185
		var r: float = [0.0102, 0.0104, 0.01, 0.0092][i]
		o.append([Vector3(-0.028, 0.036, z), Vector3(-0.004, 0.0515, z - 0.002), r * 1.05, r])
		o.append([Vector3(-0.004, 0.0515, z - 0.002), Vector3(0.021, 0.042, z - 0.003), r, r * 0.93])
		o.append([Vector3(0.021, 0.042, z - 0.003), Vector3(0.0235, 0.02, z - 0.003), r * 0.92, r * 0.8])
	_hand(rack_hand, o, [[Vector3(-0.067, -0.007, 0.071), Vector3(-0.115, -0.1, 0.105), 0.03, 0.036], [Vector3(-0.115, -0.1, 0.105), Vector3(-0.2, -0.32, 0.13), 0.036, 0.044]], [[Vector3(-0.014, 0.056, -0.022), Vector3(1.1, 0.5, 0.9)], [Vector3(-0.014, 0.057, -0.003), Vector3(1.1, 0.5, 0.9)], [Vector3(-0.014, 0.0565, 0.015), Vector3(1.1, 0.5, 0.9)], [Vector3(-0.014, 0.055, 0.033), Vector3(1.1, 0.5, 0.9)]])


# keys: [time, value]; Hermite curve through the keys, flat at both ends.
func curve(t: float, keys: Array) -> Vector3:
	if t <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if t > keys[i][0]:
			continue
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		var span: float = b[0] - a[0]
		var ma := Vector3.ZERO
		var mb := Vector3.ZERO
		if i > 1:
			ma = (b[1] - keys[i - 2][1]) / (b[0] - keys[i - 2][0]) * span * 0.6
		if i < keys.size() - 1:
			mb = (keys[i + 1][1] - a[1]) / (keys[i + 1][0] - a[0]) * span * 0.6
		var u: float = (t - a[0]) / span
		return a[1] * (2 * u * u * u - 3 * u * u + 1) + ma * (u * u * u - 2 * u * u + u) + b[1] * (3 * u * u - 2 * u * u * u) + mb * (u * u * u - u * u)
	return keys[-1][1]


const MAG_POS := Vector3(0.05, 0.055, -0.42)   # gun raised into the work space
const MAG_ROT := Vector3(17, 22, -30)
const RACK_POS := Vector3(0.045, -0.03, -0.39)
const RACK_ROT := Vector3(6, 24, -9)


func _target_pos(t: float) -> Vector3:
	return curve(t, [[0.0, REST_POS], [0.14, REST_POS + Vector3(0.004, -0.012, 0.008)], [0.46, MAG_POS], [0.95, MAG_POS + Vector3(-0.002, 0.004, 0)], [1.22, MAG_POS + Vector3(0, -0.004, 0)], [1.42, MAG_POS], [1.72, RACK_POS], [2.06, RACK_POS], [2.42, REST_POS], [2.8, REST_POS]])


func _target_rot(t: float) -> Vector3:
	return curve(t, [[0.0, REST_ROT], [0.14, REST_ROT + Vector3(-3, 0, 4)], [0.46, MAG_ROT], [0.95, MAG_ROT + Vector3(1, 1, -2)], [1.22, MAG_ROT + Vector3(-2, 0, 1)], [1.42, MAG_ROT], [1.72, RACK_ROT], [2.06, RACK_ROT], [2.42, REST_ROT], [2.8, REST_ROT]])


# One-time kicks: event name, time, then what it does to the springs.
func _event(name: String, at: float) -> bool:
	if clock < at or fired.has(name):
		return false
	fired[name] = true
	return true


func _step(dt: float) -> void:
	clock += dt
	if _event("press", DROP - 0.03):
		spin += Vector3(0, 0, -60)
	if _event("drop", DROP):
		drop_from = gun.global_transform * Transform3D(Basis(), Pistol.MAG_SEAT)
	if _event("seat", SEAT):
		vel += Vector3(0.02, 0.62, 0.02)
		spin += Vector3(230, 0, 60)
		shake_vel += Vector3(26, 0, 8)
	if _event("pull", RELEASE - 0.2):
		vel += Vector3(0, 0, 0.22)
		spin += Vector3(-70, 0, 0)
	if _event("forward", RELEASE + 0.035):
		vel += Vector3(0, 0.05, -0.5)
		spin += Vector3(-190, 30, 0)
		shake_vel += Vector3(-22, 6, 0)
	vel += ((_target_pos(clock) - pos) * 1500.0 - vel * 44.0) * dt
	pos += vel * dt
	spin += ((_target_rot(clock) - rot) * 1100.0 - spin * 34.0) * dt
	rot += spin * dt
	shake_vel += (-shake * 420.0 - shake_vel * 22.0) * dt
	shake += shake_vel * dt
	# breathing never stops
	var idle := Vector3(sin(clock * 2.1) * 0.0008, sin(clock * 3.3) * 0.0014, 0)
	gun.position = pos + idle
	gun.rotation_degrees = rot


func _slide_back(t: float) -> float:
	if t < RELEASE - 0.2:
		return 0.038
	if t < RELEASE:
		return lerpf(0.038, 0.046, smoothstep(RELEASE - 0.2, RELEASE - 0.08, t))
	return 0.046 * (1.0 - pow(clampf((t - RELEASE) / 0.05, 0.0, 1.0), 2.0))


func set_time(t: float) -> void:
	if not good:
		_time_simple(t)
		return
	while clock < t - 0.0005:
		_step(minf(1.0 / 480.0, t - clock))
	if t == 0.0:
		gun.position = REST_POS
		gun.rotation_degrees = REST_ROT
	cam.rotation_degrees = shake * 0.35
	var back := _slide_back(t)
	slide.position.z = back
	var well := gun.global_transform * Transform3D(Basis(), Pistol.MAG_SEAT)

	# old magazine: guided by the well first, then free fall with a slow tumble
	var dt := t - DROP
	if dt <= 0.0:
		old_mag.global_transform = well
	else:
		var guided := minf(dt, 0.11)
		var s := 0.5 * 9.8 * guided * guided * 1.6
		if dt <= 0.11:
			old_mag.global_transform = well * Transform3D(Basis(), -Pistol.WELL_AXIS * s)
			drop_from = old_mag.global_transform
		else:
			var free := dt - 0.11
			var v := drop_from.basis * -Pistol.WELL_AXIS * 1.7
			old_mag.global_transform = Transform3D(drop_from.basis * Basis(Vector3.RIGHT, -free * 4.5), drop_from.origin + v * free + Vector3.DOWN * 4.9 * free * free)
	old_mag.visible = dt < 0.6

	# new magazine: rises from below, finds the well, then one hard push
	var off := curve(t, [[0.62, Vector3(-0.17, -0.3, 0.06)], [0.98, Vector3(-0.012, -0.118, 0.012)], [1.1, Vector3(-0.001, -0.103, 0.0)]])
	var along := 0.103
	var lean := Vector3(-14, 10, 22) * (1.0 - smoothstep(0.75, 1.08, t))
	if t > 1.1:
		off = Vector3.ZERO
		along = lerpf(0.103, 0.086, smoothstep(1.1, 1.2, t)) if t < 1.2 else 0.086 * (1.0 - pow(clampf((t - 1.2) / (SEAT - 1.2), 0.0, 1.0), 2.2))
		new_mag.global_transform = well * Transform3D(Basis(), -Pistol.WELL_AXIS * along)
	else:
		var foot := Vector3(off.x, 0, 0) - Pistol.WELL_AXIS * -off.y + Vector3(0, 0, off.z)
		new_mag.global_transform = well * Transform3D(Basis.from_euler(lean * PI / 180.0), foot)
	new_mag.visible = t > 0.62

	# support hand: stays a moment on the base plate, drops away, returns on top
	var leave := smoothstep(1.4, 1.62, t)
	mag_hand.position = Vector3(-0.02, -0.16, 0.05) * leave
	mag_hand.rotation_degrees = Vector3(0, 0, 25) * leave
	mag_hand.visible = t > 0.62 and t < 1.56
	var grab := Vector3(0, 0, 0.034 + back)
	var rel := curve(t, [[1.5, grab + Vector3(-0.12, -0.14, 0.05)], [1.7, grab + Vector3(-0.045, 0.012, 0.01)], [1.8, grab], [RELEASE, grab]])
	var free_t := t - RELEASE
	if free_t > 0.0:
		rel = Vector3(0, 0, 0.034 + 0.046) + Vector3(-0.35 * free_t, 0.25 * free_t - 2.6 * free_t * free_t, 0.62 * free_t)
	rack_hand.global_transform = gun.global_transform * Transform3D(Basis.from_euler(Vector3(0, 0, 0.35 * smoothstep(0.0, 0.3, free_t))), rel)
	rack_hand.visible = t >= 1.56 and t < 2.6
