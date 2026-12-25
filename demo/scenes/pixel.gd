# 2D platformer view drawn at 320x180 and scaled by 5 with a nearest filter.
# Original character, enemy and level.
extends Node3D


class Canvas:
	extends Node2D
	var good := false
	var rng := RandomNumberGenerator.new()
	const PLATFORMS := [Rect2i(0, 144, 120, 36), Rect2i(152, 144, 168, 36), Rect2i(58, 108, 56, 10), Rect2i(178, 92, 72, 10)]
	const COINS := [Vector2i(72, 96), Vector2i(86, 96), Vector2i(100, 96), Vector2i(196, 78), Vector2i(214, 74), Vector2i(232, 78)]
	const HERO := Vector2i(78, 143)
	const FOE := Vector2i(232, 143)

	func px(x: int, y: int, w: int, h: int, c: Color) -> void:
		draw_rect(Rect2(x, y, w, h), c)

	func art(origin: Vector2i, rows: Array, colours: Dictionary) -> void:
		for y in rows.size():
			for x in rows[y].length():
				var c: String = rows[y][x]
				if colours.has(c):
					px(origin.x + x, origin.y + y, 1, 1, colours[c])

	func _draw() -> void:
		rng.seed = 12
		if good:
			_good()
		else:
			_flat()

	func _flat() -> void:
		px(0, 0, 320, 180, Color(0.4, 0.7, 1.0))
		for p in PLATFORMS:
			px(p.position.x, p.position.y, p.size.x, p.size.y, Color(0.55, 0.3, 0.1))
			px(p.position.x, p.position.y, p.size.x, 3, Color(0.1, 0.8, 0.1))
		for x in [30, 190, 280]:
			px(x - 2, 124, 5, 20, Color(0.5, 0.25, 0.05))
			draw_circle(Vector2(x, 118), 11, Color(0.0, 0.6, 0.0))
		draw_circle(Vector2(280, 30), 14, Color(1, 1, 0))
		for c in COINS:
			draw_circle(Vector2(c), 4, Color(1, 0.9, 0))
		px(HERO.x - 5, HERO.y - 15, 10, 15, Color(1, 0, 0))
		px(HERO.x - 4, HERO.y - 22, 8, 7, Color(1, 0.8, 0.6))
		px(FOE.x - 7, FOE.y - 12, 14, 12, Color(0.5, 0, 0.5))
		px(FOE.x - 4, FOE.y - 9, 2, 2, Color.WHITE)
		px(FOE.x + 2, FOE.y - 9, 2, 2, Color.WHITE)

	func _ridge(base: int, amp: int, step: float, col: Color, trees: bool) -> void:
		for x in 320:
			var y := int(base + sin(x * step) * amp + sin(x * step * 2.7 + 1.3) * amp * 0.45)
			px(x, y, 1, 180 - y, col)
			if trees and x % 7 == 0:
				var tall := rng.randi_range(8, 20)
				for i in tall:
					var w := 1 + (i % 4) + i / 5
					px(x - w / 2, y - tall + i, w, 1, col)

	func _good() -> void:
		# sky: dusk gradient in bands with dithered borders
		var sky := [Color8(38, 30, 74), Color8(66, 42, 98), Color8(112, 58, 112), Color8(176, 82, 110), Color8(228, 124, 98), Color8(248, 180, 112)]
		for i in sky.size():
			px(0, i * 22, 320, 22 if i < 5 else 70, sky[i])
			if i > 0:
				for x in range(0, 320, 2):
					px(x + (i % 2), i * 22 - 1, 1, 1, sky[i])
					px(x, i * 22 - 2, 1, 1, sky[i]) if x % 4 == 0 else null
		for i in 45:
			px(rng.randi_range(0, 319), rng.randi_range(0, 50), 1, 1, Color(1, 0.95, 0.85, rng.randf_range(0.25, 0.9)))
		for r in [[30, 0.08], [22, 0.14], [15, 1.0]]:
			draw_circle(Vector2(262, 54), r[0], Color(1.0, 0.89, 0.66, r[1]))
		# far to near: less contrast and more sky colour with distance
		_ridge(108, 14, 0.028, Color8(146, 84, 122), false)
		_ridge(124, 9, 0.041, Color8(98, 62, 108), true)
		_ridge(146, 7, 0.06, Color8(56, 44, 82), true)
		px(0, 160, 320, 20, Color8(24, 22, 46))
		for p in PLATFORMS:
			_platform(p)
		for x in [22, 184, 296]:
			_lamp(Vector2i(x, 143))
		for c in COINS:
			draw_circle(Vector2(c), 7, Color(1.0, 0.8, 0.3, 0.14))
			art(c - Vector2i(4, 4), ["..ooo...", ".oyyyo..", "oywyyyo.", "oywyydo.", "oyyyydo.", ".oyddo..", "..ooo..."], {"o": Color8(92, 42, 30), "y": Color8(255, 196, 64), "w": Color8(255, 246, 200), "d": Color8(204, 122, 40)})
		_hero()
		_foe()
		# tufts, flowers and fireflies
		for p in PLATFORMS.slice(0, 2):
			for i in p.size.x / 6:
				var x: int = p.position.x + rng.randi_range(2, p.size.x - 3)
				var h := rng.randi_range(2, 5)
				px(x, p.position.y - h, 1, h, Color8(92, 148, 92))
				px(x + 1, p.position.y - h + 2, 1, h - 2, Color8(60, 108, 82))
				if rng.randf() < 0.25:
					px(x, p.position.y - h - 1, 1, 1, Color8(240, 150, 170))
		for i in 18:
			var f := Vector2(rng.randi_range(5, 315), rng.randi_range(70, 140))
			draw_circle(f, 3, Color(0.8, 1.0, 0.5, 0.1))
			px(int(f.x), int(f.y), 1, 1, Color8(222, 255, 150))
		# foreground silhouettes frame the view
		for x in range(0, 320, 3):
			var h := rng.randi_range(2, 11) + (14 if x < 24 or x > 296 else 0)
			px(x, 180 - h, 2, h, Color8(14, 12, 28))

	func _platform(p: Rect2i) -> void:
		var x := p.position.x
		var y := p.position.y
		px(x, y, p.size.x, p.size.y, Color8(74, 46, 62))
		for ty in range(y + 4, y + p.size.y - 2, 6):
			var tx := x + rng.randi_range(1, 6)
			while tx < x + p.size.x - 5:
				var w := rng.randi_range(3, 7)
				px(tx, ty, w, 3, Color8(98, 62, 72))
				px(tx, ty, w, 1, Color8(128, 82, 82))
				px(tx, ty + 3, w, 1, Color8(52, 32, 52))
				tx += w + rng.randi_range(3, 9)
		px(x, y, p.size.x, 4, Color8(58, 112, 86))
		px(x, y, p.size.x, 1, Color8(150, 200, 108))
		for i in range(x, x + p.size.x, 2):
			px(i, y + 4, 1, rng.randi_range(0, 3), Color8(58, 112, 86))
		px(x, y, 1, p.size.y, Color8(40, 26, 46))
		px(x + p.size.x - 1, y, 1, p.size.y, Color8(40, 26, 46))
		px(x, y + p.size.y - 1, p.size.x, 1, Color8(40, 26, 46))

	func _lamp(at: Vector2i) -> void:
		for r in [[24, 0.05], [15, 0.08], [8, 0.14]]:
			draw_circle(Vector2(at.x, at.y - 24), r[0], Color(1.0, 0.72, 0.36, r[1]))
		px(at.x - 1, at.y - 20, 2, 20, Color8(30, 24, 44))
		px(at.x - 3, at.y - 27, 7, 8, Color8(30, 24, 44))
		px(at.x - 2, at.y - 26, 5, 6, Color8(255, 196, 96))
		px(at.x - 1, at.y - 25, 2, 3, Color8(255, 244, 196))
		px(at.x - 4, at.y - 29, 9, 2, Color8(46, 36, 60))

	func _hero() -> void:
		px(HERO.x - 8, HERO.y - 1, 16, 2, Color(0, 0, 0, 0.35))
		art(HERO + Vector2i(-11, -22), [
			"..........ooooo.......",
			".........ohhhhho......",
			"........ohhhhhhho.....",
			"........ohhsssseo.....",
			"........ohssssseo.....",
			".........osssssso.....",
			"....oooo..ossso.......",
			"..oorrrroorrrrro......",
			".orrrrrrrrrrRRRo......",
			"orrdooorrtttTTTTo.....",
			"oddo...otttttTTTso....",
			".oo....ottttttTosso...",
			".......obbbybbbo.oo...",
			".......ottttttTo......",
			"......opppppPPPo......",
			"......opppo.oPPPo.....",
			".....opppo...oPPPo....",
			".....oppo.....oPPo....",
			"....okko.......okko...",
			"....okkko......okkko..",
			"....ooooo......ooooo.."], {"o": Color8(28, 18, 38), "h": Color8(244, 182, 72), "s": Color8(246, 192, 152), "e": Color8(40, 30, 60), "r": Color8(226, 74, 82), "R": Color8(166, 44, 76), "d": Color8(122, 30, 66), "t": Color8(74, 160, 164), "T": Color8(44, 108, 132), "b": Color8(96, 62, 48), "y": Color8(255, 210, 90), "p": Color8(86, 76, 128), "P": Color8(58, 50, 94), "k": Color8(132, 82, 58)})

	func _foe() -> void:
		px(FOE.x - 9, FOE.y - 1, 18, 2, Color(0, 0, 0, 0.35))
		art(FOE + Vector2i(-9, -14), [
			"...o..........o...",
			"..ogo........ogo..",
			"..oggooooooooggo..",
			"...oggggggggggo...",
			"..oggggggggggggo..",
			".ogwwgggggggwwggo.",
			".ogwkggggggggkwgo.",
			"oggggggggggggggggo",
			"ogggwwwwwwwwwwgggo",
			"oGGGGkwkwkwkwGGGGo",
			"oGGGGGGGGGGGGGGGGo",
			".oGGGGGGGGGGGGGGo.",
			"..oGGo.oooo.oGGo..",
			"..ooo........ooo.."], {"o": Color8(20, 14, 34), "g": Color8(128, 214, 120), "G": Color8(62, 136, 108), "w": Color8(255, 250, 220), "k": Color8(36, 20, 44)})


func build(after: bool) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(320, 180)
	view.disable_3d = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(view)
	var canvas := Canvas.new()
	canvas.good = after
	view.add_child(canvas)
	var screen := Sprite2D.new()
	screen.texture = view.get_texture()
	screen.centered = false
	screen.scale = Vector2(5, 5)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(screen)
