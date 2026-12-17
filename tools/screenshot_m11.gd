extends SceneTree
## M11 立繪截圖（xvfb + opengl3）：機庫立繪面板、戰鬥對話框立繪。
func _init() -> void:
	_run.call_deferred()
func _shot(path: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("SCREENSHOT_SAVED ", path, " ", img.get_size())
func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 45:
		await process_frame
	_shot("res://docs/m11_screenshot.png")
	inst.open_battle()
	for i in 10:
		await process_frame
	var bui: Node = inst.get_child(inst.get_child_count() - 1)
	bui._start()
	for i in 20:
		await process_frame
	bui._show_cutin({"actor_id": "ally_player", "target_id": "enemy_0", "damage": 128, "dialogue": "目標鎖定，全力出擊！"})
	for i in 10:
		await process_frame
	_shot("res://docs/m11_battle_screenshot.png")
	quit(0)
