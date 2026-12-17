extends SceneTree
## M9 美術升級截圖驗證（xvfb + opengl3）：機庫、3D 策略戰鬥舞台、機甲戰鬥特效。

const Mech := preload("res://scripts/mech/mech_system.gd")
const Art := preload("res://scripts/visual/art_kit.gd")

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
	_shot("res://docs/m10_screenshot.png")
	# 3D 策略戰鬥：開戰鬥、開始、觸發一次攻擊演出
	inst.open_battle()
	for i in 10:
		await process_frame
	var battle_ui: Node = inst.get_child(inst.get_child_count() - 1)
	battle_ui._start()
	for i in 20:
		await process_frame
	var stage: Node = battle_ui._stage
	if stage and not battle_ui._state.is_empty():
		var actor_id := String(battle_ui._state["units"][0]["id"])
		var target_id := String(battle_ui._state["units"][3]["id"])
		stage.play_cutin(actor_id, target_id, 128, "attack")
	for i in 50:
		await process_frame
	_shot("res://docs/m10_battle_screenshot.png")
	battle_ui.queue_free()
	for i in 10:
		await process_frame
	# 機甲戰鬥特效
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
	inst.open_mech_battle()
	for i in 20:
		await process_frame
	var battle: Node = inst.get_child(inst.get_child_count() - 1)
	if battle.get("_boss") != null:
		Art.slash(battle, battle._boss.position + Vector3(0, 5, 0), Color(1.0, 0.62, 0.18), 5.2)
		Art.burst(battle, battle._boss.position + Vector3(0, 5, 0), Color(1.0, 0.75, 0.3), 40, 11.0, 0.9)
		Art.floater(battle, battle._boss.position + Vector3(0, 8.8, 0), "-256", Color(1.0, 0.88, 0.4))
	for i in 8:
		await process_frame
	_shot("res://docs/m10_mech_screenshot.png")
	quit(0)
