extends SceneTree
## M4 headless 測試：背包管理/擴充、製造、拆解/批次、升級/詞條重鑄鎖定、補給站、Transaction 防重複、字型。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const Battle := preload("res://scripts/battle/battle_system.gd")
const Workshop := preload("res://scripts/workshop/workshop_system.gd")

var _fail := 0

func _check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		_fail += 1
		printerr("FAIL ", name)

func _find_inst(data: Dictionary, def_id: String) -> String:
	for inst_id in (data["inventory"] as Array):
		if String(EquipSystem.instance_of(data, inst_id)["def_id"]) == def_id:
			return inst_id
	return ""

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var data := SaveSystem.default_data()
	Workshop.ensure_state(data)
	_check(int(data["materials"]["alloy"]) == 50 and int(data["credits_local"]) == 500, "starter_resources")
	_check(int(data["inventory_capacity"]) == 30, "capacity_default_30")

	# 1. 背包查詢：排序/篩選
	var by_rarity := Workshop.query_inventory(data, {"sort": "rarity"})
	_check(by_rarity.size() == (data["inventory"] as Array).size(), "query_all")
	var epic_plus := Workshop.query_inventory(data, {"min_rarity": "epic"})
	_check(not epic_plus.is_empty() and epic_plus.size() < by_rarity.size(), "query_filter_rarity")
	var weapons := Workshop.query_inventory(data, {"type": "arm_weapon"})
	_check(weapons.size() >= 2, "query_filter_type")
	var by_name := Workshop.query_inventory(data, {"sort": "name"})
	_check(by_name.size() == by_rarity.size(), "query_sort_name")

	# 2. 製造：扣材料/信用點、產出帶詞條、Transaction 防重複
	var credits0 := int(data["credits_local"])
	var alloy0 := int(data["materials"]["alloy"])
	var crafted := Workshop.craft(data, "craft_booster", "tx_test_craft_1", 7)
	_check(crafted["ok"], "craft_ok")
	_check(int(data["credits_local"]) == credits0 - 120, "craft_credits_deducted")
	_check(int(data["materials"]["alloy"]) == alloy0 - 10, "craft_materials_deducted")
	_check(int(crafted["affixes"]) == 1, "craft_uncommon_1_affix")
	var dup := Workshop.craft(data, "craft_booster", "tx_test_craft_1", 7)
	_check(dup["code"] == "duplicate_transaction", "craft_duplicate_tx_rejected")
	_check(int(data["credits_local"]) == credits0 - 120, "duplicate_no_double_charge")
	_check(not Workshop.craft(data, "no_such_recipe")["ok"], "craft_bad_recipe")
	data["credits_local"] = 0
	_check(Workshop.craft(data, "craft_arm_plate")["code"] == "not_enough_credits", "craft_insufficient")
	data["credits_local"] = 5000

	# 3. 拆解：回收、鎖定/付費/已裝備保護、防重複
	var plate := _find_inst(data, "arm_plate")
	Workshop.toggle_lock(data, plate)
	_check(Workshop.dismantle(data, plate)["code"] == "locked", "dismantle_locked_blocked")
	Workshop.toggle_lock(data, plate)
	var credits1 := int(data["credits_local"])
	var dis := Workshop.dismantle(data, plate, "tx_test_dis_1")
	_check(dis["ok"] and int(data["credits_local"]) > credits1, "dismantle_yields_credits")
	_check(EquipSystem.instance_of(data, plate).is_empty(), "dismantle_removes_instance")
	_check(Workshop.dismantle(data, plate, "tx_test_dis_1")["code"] == "duplicate_transaction",
		"dismantle_duplicate_tx")
	var paid := _find_inst(data, "shoulder_railgun_paid")
	_check(Workshop.dismantle(data, paid)["code"] == "paid_cannot_dismantle", "paid_not_dismantled")
	var equipped_id := EquipSystem.equipped_instance(data, "slot_weapon_r")
	_check(Workshop.dismantle(data, equipped_id)["code"] == "equipped", "equipped_not_dismantled")

	# 4. 批次拆解：只拆稀有以下未鎖定，史詩以上/付費保留
	var inv_before := (data["inventory"] as Array).size()
	var batch := Workshop.dismantle_batch(data, "rare", "tx_test_batch_1")
	_check(batch["ok"] and int(batch["count"]) > 0, "batch_dismantle_count")
	_check((data["inventory"] as Array).size() == inv_before - int(batch["count"]), "batch_removes")
	_check(_find_inst(data, "beam_rifle") != "", "batch_keeps_epic")
	_check(_find_inst(data, "shoulder_railgun_paid") != "", "batch_keeps_paid")
	_check(Workshop.dismantle_batch(data, "rare", "tx_test_batch_1")["code"] == "duplicate_transaction",
		"batch_duplicate_tx")

	# 5. 升級：等級+1、有效數值上升、戰鬥攻擊上升、上限
	var beam := _find_inst(data, "beam_rifle")
	EquipSystem.equip(data, beam, "slot_weapon_l")
	var atk_before := int(Battle.make_player_unit(data)["atk"])
	var eff_before := float(Workshop.effective_stats(data, beam)["攻擊"])
	var up := Workshop.upgrade(data, beam, "tx_test_up_1")
	_check(up["ok"] and int(up["level"]) == 11, "upgrade_level_plus1")
	_check(float(Workshop.effective_stats(data, beam)["攻擊"]) > eff_before, "upgrade_raises_stats")
	_check(int(Battle.make_player_unit(data)["atk"]) > atk_before, "upgrade_raises_battle_atk")
	_check(Workshop.upgrade(data, beam, "tx_test_up_1")["code"] == "duplicate_transaction",
		"upgrade_duplicate_tx")
	for i in 9:
		Workshop.upgrade(data, beam)
	_check(Workshop.upgrade(data, beam)["code"] == "level_max", "upgrade_level_cap")

	# 6. 詞條：史詩 3 詞條、重鑄保留鎖定、普通無詞條
	data["materials"]["circuit"] = 100 # 升級已耗電路板，補足供重鑄測試
	var beam_inst := EquipSystem.instance_of(data, beam)
	_check((beam_inst.get("affixes", []) as Array).is_empty(), "starter_no_affixes_yet")
	var rr := Workshop.reroll_affixes(data, beam, "tx_test_rr_1", 99)
	_check(rr["ok"] and (rr["affixes"] as Array).size() == 3, "epic_3_affixes")
	Workshop.toggle_affix_lock(data, beam, 0)
	var locked_affix: Dictionary = (EquipSystem.instance_of(data, beam)["affixes"] as Array)[0].duplicate()
	var rr2 := Workshop.reroll_affixes(data, beam, "", 123)
	_check(rr2["ok"], "reroll_ok")
	var after: Dictionary = (EquipSystem.instance_of(data, beam)["affixes"] as Array)[0]
	_check(String(after["stat"]) == String(locked_affix["stat"])
		and int(after["value"]) == int(locked_affix["value"]), "reroll_keeps_locked_affix")
	_check(Workshop.reroll_affixes(data, beam, "tx_test_rr_1", 99)["code"] == "duplicate_transaction",
		"reroll_duplicate_tx")
	var rifle := EquipSystem.equipped_instance(data, "slot_weapon_r")
	_check(Workshop.reroll_affixes(data, rifle)["code"] == "no_affixes", "common_no_affixes")

	# 7. 補給站：彈藥/維修/買材料、不足部分補充永不為負
	beam_inst["ammo"] = 5
	beam_inst["durability"] = 60
	var status := Workshop.supply_status(data)
	_check(int(status["ammo_missing"]) >= 25 and int(status["repair_missing"]) >= 40, "supply_status")
	var res := Workshop.resupply_ammo(data, "tx_test_supply_1")
	_check(res["ok"] and int(beam_inst["ammo"]) == int(beam_inst["ammo_max"]), "resupply_fills_ammo")
	_check(Workshop.resupply_ammo(data, "tx_test_supply_1")["code"] == "duplicate_transaction",
		"resupply_duplicate_tx")
	var rep := Workshop.repair_all(data)
	_check(rep["ok"] and int(beam_inst["durability"]) == 100, "repair_full")
	beam_inst["ammo"] = 0
	data["credits_local"] = 5 # 只夠 2 發
	var partial := Workshop.resupply_ammo(data)
	_check(int(partial["filled"]) == 2 and int(data["credits_local"]) >= 0, "supply_partial_never_negative")
	data["credits_local"] = 5000
	var buy := Workshop.buy_material(data, "core_shard", 2, "tx_test_buy_1")
	_check(buy["ok"] and int(buy["cost"]) == 120, "buy_material")
	_check(Workshop.buy_material(data, "core_shard", 2, "tx_test_buy_1")["code"] == "duplicate_transaction",
		"buy_duplicate_tx")

	# 8. 背包擴充：容量+10、上限、擴充後可放更多
	var exp := Workshop.expand_capacity(data, "tx_test_exp_1")
	_check(exp["ok"] and int(data["inventory_capacity"]) == 40, "expand_capacity_40")
	_check(Workshop.expand_capacity(data, "tx_test_exp_1")["code"] == "duplicate_transaction",
		"expand_duplicate_tx")
	Workshop.expand_capacity(data)
	Workshop.expand_capacity(data)
	_check(int(data["inventory_capacity"]) == 60, "capacity_60")
	_check(Workshop.expand_capacity(data)["code"] == "capacity_max", "capacity_cap")

	# 9. 交易紀錄與存檔 roundtrip（材料/交易/等級/詞條/容量保留）
	_check((data["transactions"] as Array).size() >= 8, "transaction_log_recorded")
	_check(SaveSystem.save_data(data, "user://test_save_m4.json") == OK, "save_m4_write")
	var loaded := SaveSystem.load_data("user://test_save_m4.json")
	Workshop.ensure_state(loaded)
	_check(int(loaded["materials"]["core_shard"]) == int(data["materials"]["core_shard"]), "save_materials")
	_check((loaded["transactions"] as Array).size() == (data["transactions"] as Array).size(), "save_transactions")
	_check(Workshop.inst_level(loaded, beam) == 20, "save_level")
	_check((EquipSystem.instance_of(loaded, beam)["affixes"] as Array).size() == 3, "save_affixes")
	_check(int(loaded["inventory_capacity"]) == 60, "save_capacity")
	# 舊存檔（無 M4 欄位）遷移
	var old := {"save_version": 2, "robot_name": "舊機", "robot_id": "robot_local_001",
		"player_id": "player_local_001"}
	Workshop.ensure_state(old)
	_check(int(old["materials"]["alloy"]) == 50 and (old["transactions"] as Array).is_empty(),
		"old_save_migration")

	# 10. 主場景含工坊入口
	var scene: PackedScene = load("res://scenes/main.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_check(inst.has_method("open_workshop"), "main_has_workshop_entry")
	inst.open_workshop()
	await process_frame
	await process_frame
	var found_ui := false
	for child in inst.get_children():
		if child is CanvasLayer and child.get_child_count() > 0:
			found_ui = true
	_check(found_ui, "workshop_ui_opens")
	inst.free()

	# 11. 字型四步之三
	var font: FontFile = load("res://assets/fonts/noto_sans_tc.tres")
	_check(font != null, "font_loads")
	if font:
		var chars := {}
		for path in _collect_text_files("res://scripts") + _collect_text_files("res://scenes") + ["res://project.godot"]:
			for ch in FileAccess.get_file_as_string(path):
				chars[ch] = true
		var missing: Array[String] = []
		for ch in chars:
			if ch in ["\n", "\r", "\t"]:
				continue
			if not font.has_char(ch.unicode_at(0)):
				missing.append(ch)
		print("FONT_CHARS=", chars.size(), " MISSING=", missing)
		_check(missing.is_empty(), "font_has_char_all")

	print("TEST_RESULT fail=", _fail)
	quit(1 if _fail > 0 else 0)

func _collect_text_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := dir_path + "/" + name
		if dir.current_is_dir():
			out.append_array(_collect_text_files(full))
		elif name.ends_with(".gd") or name.ends_with(".tscn"):
			out.append(full)
		name = dir.get_next()
	return out
