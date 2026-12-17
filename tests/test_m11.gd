extends SceneTree
## M11 立繪測試：四張解碼、單位對應、機庫/戰鬥 UI 掛載、字型
const Portraits := preload("res://scripts/visual/portraits.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fail += 1
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	for pid in ["hero", "pilot", "ally", "enemy"]:
		var tex := Portraits.texture(pid)
		check(tex != null and tex.get_width() == 512 and tex.get_height() == 512, "portrait " + pid)
	check(Portraits.texture("nope") == null, "unknown portrait null")
	check(Portraits.portrait_id_for_unit({"id": "ally_player", "side": "ally"}) == "pilot", "player->pilot")
	check(Portraits.portrait_id_for_unit({"id": "ally_0", "side": "ally"}) == "ally", "ally->ally")
	check(Portraits.portrait_id_for_unit({"id": "enemy_0", "side": "enemy"}) == "enemy", "enemy->enemy")
	var rect := Portraits.make_rect("hero", Vector2(124, 124))
	check(rect.texture != null and rect.custom_minimum_size == Vector2(124, 124), "make_rect")
	# 主場景機庫立繪掛載
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	check(inst.find_child("Portrait_hero", true, false) != null, "hangar hero portrait")
	check(inst.find_child("Portrait_pilot", true, false) != null, "hangar pilot portrait")
	# 戰鬥特寫立繪切換
	inst.open_battle()
	var bui: Node = inst.get_child(inst.get_child_count() - 1)
	bui._start()
	check(not bui._state.is_empty(), "battle start")
	bui._show_cutin({"actor_id": "ally_player", "target_id": "enemy_0", "damage": 99, "dialogue": "目標鎖定，全力出擊！"})
	check(bui._cutin_panel.visible and bui._cutin_portrait.texture == Portraits.texture("pilot"), "cutin pilot portrait")
	bui._show_cutin({"actor_id": "enemy_0", "target_id": "ally_player", "damage": 50, "dialogue": "哼，不自量力。"})
	check(bui._cutin_portrait.texture == Portraits.texture("enemy"), "cutin enemy portrait")
	var font = load("res://assets/fonts/noto_sans_tc.tres")
	var missing := []
	for ch in "主角機駕駛員友軍敵指揮立繪追加":
		if not font.has_char(ch.unicode_at(0)): missing.append(ch)
	check(missing.is_empty(), "font has_char %s" % str(missing))
	print("TEST_RESULT fail=", fail)
	quit(fail)
