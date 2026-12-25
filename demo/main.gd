# godot --path demo -- --scene=forest --variant=after --quality=high
#   --variant  before | after
#   --quality  low | mid | high | extreme
#   --upscale  native | bilinear | fsr1 | fsr2   with --scale=0.67
#   --optimise 1   cull, split and shorten what cannot be seen
# Animation frames: -- --scene=reload --variant=after --frames=C:/path/dir
extends Node3D

const Q = preload("res://quality.gd")


func _ready() -> void:
	var args := {"scene": "forest", "variant": "after", "frames": "", "quality": "high", "upscale": "native", "scale": "1.0", "optimise": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	Q.level = maxi(Q.LEVELS.find(args["quality"]), 0)
	Q.upscale = args["upscale"]
	Q.scale = float(args["scale"])
	Q.optimise = args["optimise"] == "1"
	var scene = load("res://scenes/%s.gd" % args["scene"]).new()
	add_child(scene)
	scene.build(args["variant"] == "after")
	if args["variant"] == "after":
		var worlds := find_children("*", "WorldEnvironment", true, false)
		if worlds.size() > 0:
			Q.apply(get_viewport(), worlds[0].environment, find_children("*", "DirectionalLight3D", true, false))
	if args["frames"] != "":
		_record(scene, args["frames"])


func _record(scene: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for i in 30:
		await get_tree().process_frame
	for f in int(scene.LENGTH * scene.FPS):
		scene.set_time(f / float(scene.FPS))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("%03d.png" % f))
	get_tree().quit()
