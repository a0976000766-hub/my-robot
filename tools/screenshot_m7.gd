extends SceneTree
## M7 機甲副本 MOCK 畫面截圖驗證（xvfb + opengl3）：記憶體內啟動機甲後開 M7 選單，不寫存檔。

const Mech := preload("res://scripts/mech/mech_system.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 10:
		await process_frame
	var data: Dictionary = inst._data
	Mech.ensure_state(data)
	if Mech.state_of(data) != "ACTIVE":
		data["credits_local"] = 5000
		data["materials"] = {"alloy": 300, "circuit": 200, "core_shard": 30}
		if Mech.state_of(data) == "LOCKED":
			Mech.unlock_manufacturing(data)
		while Mech.state_of(data) == "ASSEMBLING":
			Mech.advance_assembly(data)
		if Mech.state_of(data) == "ASSEMBLED":
			Mech.activate(data)
	inst.open_mech_mock()
	for i in 30:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png("res://docs/m7_screenshot.png")
	print("SCREENSHOT_SAVED ", img.get_size())
	quit(0)
