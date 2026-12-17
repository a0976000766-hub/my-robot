extends SceneTree
## M2 headless 測試：17 槽定義、穿脫、相容檢查、綁定、背包暫存、3D 同步、存檔遷移、字型。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const EquipVisuals := preload("res://scripts/robot/equipment_visuals.gd")

var _fail := 0

func _check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		_fail += 1
		printerr("FAIL ", name)

func _find_inst(data: Dictionary, def_id: String, in_inventory := true) -> String:
	var pool: Array = data["inventory"] if in_inventory else (data["equipment_instances"] as Dictionary).keys()
	for inst_id in pool:
		if String(EquipSystem.instance_of(data, inst_id)["def_id"]) == def_id:
			return inst_id
	return ""

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	# 1. 槽定義：16+1、ID 唯一、核心映射合法、擴充 2 槽、肩掛需解鎖
	_check(Catalog.SLOTS.size() == 17, "slots_17_defs")
	var ids := {}
	var expansion := 0
	var cores_ok := true
	for s in Catalog.SLOTS:
		ids[s["id"]] = true
		if s["core"] == "expansion":
			expansion += 1
		elif not SaveSystem.PART_IDS.has(s["core"]):
			cores_ok = false
	_check(ids.size() == 17, "slot_ids_unique")
	_check(expansion == 2, "expansion_2_slots")
	_check(cores_ok, "slot_cores_valid")
	_check(bool(Catalog.slot_by_id("slot_shoulder_weapon").get("requires_unlock", false)), "shoulder_requires_unlock")
	_check(Catalog.RARITIES.size() == 6, "rarities_6")

	# 2. 起始狀態：預裝 4 件、背包有裝備、總量在上限內
	var data := SaveSystem.default_data()
	_check((data["equipped"] as Dictionary).size() == 4, "starter_equipped_4")
	_check((data["inventory"] as Array).size() > 10, "starter_inventory")
	var t := EquipSystem.totals(data)
	_check(t["weight"] <= t["max_weight"] and t["energy"] <= t["max_energy"], "starter_totals_within_limits")
	_check((data["slots"] as Array).size() == 17, "slots_array_17")

	# 3. 安裝成功：背包移至裝備欄；同槽換裝舊件回背包
	var helm := _find_inst(data, "helm_plate")
	var inv_before := (data["inventory"] as Array).size()
	var r := EquipSystem.equip(data, helm, "slot_head_armor")
	_check(r["ok"] and EquipSystem.equipped_instance(data, "slot_head_armor") == helm, "equip_ok")
	_check((data["inventory"] as Array).size() == inv_before - 1, "equip_removes_from_inventory")
	var eagle := _find_inst(data, "sensor_eagle")
	r = EquipSystem.equip(data, eagle, "slot_head_sensor")
	_check(r["ok"] and (data["inventory"] as Array).has(_find_inst(data, "sensor_basic")), "swap_old_back_to_inventory")

	# 4. 相容檢查各失敗路徑
	var rifle2 := _find_inst(data, "beam_rifle")
	_check(EquipSystem.check_equip(data, rifle2, "slot_head_sensor")["code"] == "type_mismatch", "compat_type_mismatch")
	var cannon := _find_inst(data, "cannon_huge")
	_check(EquipSystem.check_equip(data, cannon, "slot_weapon_l")["code"] == "size_too_big", "compat_size_too_big")
	var heavy := _find_inst(data, "chest_heavy")
	_check(EquipSystem.check_equip(data, heavy, "slot_torso_armor")["code"] == "frame_mismatch", "compat_frame_mismatch")
	var missile := _find_inst(data, "shoulder_missile")
	_check(EquipSystem.check_equip(data, missile, "slot_shoulder_weapon")["code"] == "shoulder_locked", "compat_shoulder_locked")
	_check(EquipSystem.check_equip(data, helm, "slot_head_armor")["code"] == "already_equipped", "compat_already_equipped")
	# 重量/能源上限：暫時壓低骨架上限驗證（直接改定義表，測後還原）
	var saved_limits: Dictionary = Catalog.FRAME_LIMITS["standard"].duplicate()
	Catalog.FRAME_LIMITS["standard"]["max_weight"] = 1.0
	_check(EquipSystem.check_equip(data, rifle2, "slot_weapon_l")["code"] == "overweight", "compat_overweight")
	Catalog.FRAME_LIMITS["standard"]["max_weight"] = saved_limits["max_weight"]
	Catalog.FRAME_LIMITS["standard"]["max_energy"] = -100.0
	_check(EquipSystem.check_equip(data, rifle2, "slot_weapon_l")["code"] == "over_energy", "compat_over_energy")
	Catalog.FRAME_LIMITS["standard"]["max_energy"] = saved_limits["max_energy"]

	# 5. 史詩綁定 + 彈藥分離；綁定後換 Robot 不可裝；解綁扣鑽石
	r = EquipSystem.equip(data, rifle2, "slot_weapon_l")
	_check(r["ok"], "equip_epic_ok")
	var beam_inst := EquipSystem.instance_of(data, rifle2)
	_check(String(beam_inst["bound_robot_id"]) == String(data["robot_id"]), "epic_binds_on_equip")
	_check(int(beam_inst["ammo"]) == 30 and int(beam_inst["durability"]) == 100, "ammo_separate_from_body")
	EquipSystem.unequip(data, "slot_weapon_l")
	var robot_id: String = data["robot_id"]
	data["robot_id"] = "robot_other"
	_check(EquipSystem.check_equip(data, rifle2, "slot_weapon_l")["code"] == "bound_other_robot", "compat_bound_other_robot")
	data["robot_id"] = robot_id
	var diamonds_before := int(data["diamonds_local_test"])
	r = EquipSystem.unbind(data, rifle2)
	_check(r["ok"] and String(beam_inst["bound_robot_id"]) == "", "unbind_ok")
	_check(int(data["diamonds_local_test"]) == diamonds_before - EquipSystem.UNBIND_COST, "unbind_costs_diamonds")

	# 6. 肩掛解鎖（扣鑽石、不可重複）+ 付費裝備綁定不可解綁
	r = EquipSystem.unlock_shoulder(data)
	_check(r["ok"] and bool(data["shoulder_unlocked"]), "unlock_shoulder_ok")
	_check(EquipSystem.unlock_shoulder(data)["code"] == "already_unlocked", "unlock_shoulder_once")
	var paid := _find_inst(data, "shoulder_railgun_paid")
	r = EquipSystem.equip(data, paid, "slot_shoulder_weapon")
	_check(r["ok"], "equip_paid_shoulder_ok")
	_check(String(EquipSystem.instance_of(data, paid)["bound_robot_id"]) == robot_id, "paid_binds_robot")
	_check(EquipSystem.unbind(data, paid)["code"] == "paid_cannot_unbind", "paid_cannot_unbind")

	# 7. 拆下回背包；背包滿載獎勵暫存不遺失、整理後領取
	r = EquipSystem.unequip(data, "slot_shoulder_weapon")
	_check(r["ok"] and (data["inventory"] as Array).has(paid), "unequip_back_to_inventory")
	_check(EquipSystem.unequip(data, "slot_shoulder_weapon")["code"] == "slot_empty", "unequip_empty_slot")
	while (data["inventory"] as Array).size() < EquipSystem.INVENTORY_CAPACITY:
		EquipSystem.grant_instance(data, "arm_plate")
	r = EquipSystem.grant_instance(data, "leg_plate")
	_check(r["code"] == "pending" and (data["pending_rewards"] as Array).size() == 1, "grant_pending_when_full")
	(data["inventory"] as Array).pop_back()
	r = EquipSystem.claim_pending(data)
	_check(int(r["moved"]) == 1 and (data["pending_rewards"] as Array).is_empty(), "claim_pending_ok")

	# 8. 擴充邏輯層裝備可裝、無 3D 模型；3D 同步生成/移除
	var fresh := SaveSystem.default_data()
	var builder := RobotBuilder.new()
	var robot := builder.build()
	var visual_count := EquipVisuals.sync(builder, fresh)
	_check(visual_count == 4, "visuals_starter_4")
	var chip := _find_inst(fresh, "chip_overclock")
	_check(EquipSystem.equip(fresh, chip, "slot_expansion_chip")["ok"], "equip_expansion_chip_ok")
	_check(EquipVisuals.sync(builder, fresh) == 4, "visuals_expansion_no_model")
	var shield := _find_inst(fresh, "shield_basic")
	EquipSystem.equip(fresh, shield, "slot_shield_l")
	_check(EquipVisuals.sync(builder, fresh) == 5, "visuals_sync_add_shield")
	_check((builder.mounts["arm_l"] as Node3D).get_node_or_null("Equip_slot_shield_l") != null, "visuals_shield_on_arm_mount")
	EquipSystem.unequip(fresh, "slot_shield_l")
	_check(EquipVisuals.sync(builder, fresh) == 4, "visuals_sync_remove_on_unequip")
	robot.free()

	# 9. 存檔 roundtrip（v2）+ v1 遷移
	_check(SaveSystem.save_data(fresh, "user://test_save_m2.json") == OK, "save_v2_write")
	var loaded := SaveSystem.load_data("user://test_save_m2.json")
	_check(int(loaded["save_version"]) == 2, "save_version_2")
	_check(EquipSystem.equipped_instance(loaded, "slot_expansion_chip") == chip, "save_equipped_roundtrip")
	_check((loaded["inventory"] as Array).size() == (fresh["inventory"] as Array).size(), "save_inventory_roundtrip")
	var v1 := {"save_version": 1, "robot_name": "舊存檔機", "robot_id": "robot_local_001",
		"part_colors": {}, "slots": [], "camera_yaw": 0.6, "camera_zoom": 7.5}
	var f := FileAccess.open("user://test_save_v1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(v1))
	f.close()
	var migrated := SaveSystem.load_data("user://test_save_v1.json")
	_check(String(migrated["robot_name"]) == "舊存檔機", "v1_migration_keeps_name")
	_check((migrated["equipped"] as Dictionary).size() == 4, "v1_migration_seeds_equipment")
	_check(int(migrated["save_version"]) == 2, "v1_migration_version_2")

	# 10. 主場景載入含機器人與裝備節點
	var scene: PackedScene = load("res://scenes/main.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_check(inst.get_node_or_null("Robot") != null, "main_has_robot")
	var found_equip := false
	for mount in inst.get_node("Robot").get_children():
		for child in mount.get_children():
			if String(child.name).begins_with("Equip_"):
				found_equip = true
	_check(found_equip, "main_has_equipment_visuals")
	inst.free()

	# 11. 字型四步之三：全部字元 has_char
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
