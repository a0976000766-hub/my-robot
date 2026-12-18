extends SceneTree
## M15 截圖：C型 Tripo 機庫正面/背面（xvfb + opengl3）
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 30:
		await process_frame
	inst._builder.variant = 1
	inst._on_toggle_variant()
	for i in 25:
		await process_frame
	inst._yaw = 0.3
	inst._pitch = 0.22
	inst._zoom = 9.4
	inst._update_camera()
	for i in 25:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/m15_screenshot.png")
	inst._yaw = 0.3 + PI
	inst._update_camera()
	for i in 25:
		await process_frame
	root.get_texture().get_image().save_png("res://docs/m15_back_screenshot.png")
	print("SCREENSHOT_SAVED")
	quit(0)
