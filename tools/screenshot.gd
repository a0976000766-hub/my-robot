extends SceneTree
## 渲染截圖驗證（xvfb + opengl3）：godot --script tools/screenshot.gd

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 30:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png("/tmp/myrobot_m2.png")
	print("SCREENSHOT_SAVED ", img.get_size())
	quit(0)
