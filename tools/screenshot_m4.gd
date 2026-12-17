extends SceneTree
## M4 工坊畫面截圖驗證（xvfb + opengl3）：godot --script tools/screenshot_m3.gd

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 10:
		await process_frame
	inst.open_workshop()
	for i in 20:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://docs/m4_screenshot.png")
	print("SCREENSHOT_SAVED ", img.get_size())
	quit(0)
