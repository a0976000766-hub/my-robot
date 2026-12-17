extends SceneTree
## M13 截圖：機庫近景正面 A型 / B型（xvfb + opengl3）
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 30:
		await process_frame
	inst._yaw = 0.35
	inst._pitch = 0.22
	inst._zoom = 9.4
	inst._update_camera()
	for i in 25:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/m13_screenshot.png")
	inst._on_toggle_variant()
	inst._yaw = -0.35
	inst._update_camera()
	for i in 25:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/m13_b_screenshot.png")
	print("SCREENSHOT_SAVED")
	quit(0)
