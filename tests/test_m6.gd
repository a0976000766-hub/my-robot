extends SceneTree
## M6 headless 測試：製造狀態機 LOCKED→ASSEMBLING→ASSEMBLED→ACTIVE、成本與防重複、
## 每帳號 1 台、專用模組、戰鬥數值/階段/閃避/結算防重複、搖桿向量、場景開啟、字型。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const Mech := preload("res://scripts/mech/mech_system.gd")
const MechBattle := preload("res://scripts/mech/mech_battle.gd")

var _fail := 0

func _check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		_fail += 1
		printerr("FAIL ", name)

func _rich_data() -> Dictionary:
	var data := SaveSystem.default_data()
	Mech.ensure_state(data)
	data["credits_local"] = 5000
	data["materials"] = {"alloy": 300, "circuit": 200, "core_shard": 30}
	return data

func _active_data() -> Dictionary:
	var data := _rich_data()
	Mech.unlock_manufacturing(data)
	for i in Mech.ASSEMBLY_STAGES.size():
		Mech.advance_assembly(data)
	Mech.activate(data)
	return data

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	# 1. 初始 LOCKED 與非法跳階拒絕
	var data := _rich_data()
	_check(Mech.state_of(data) == "LOCKED", "initial_locked")
	_check(not Mech.advance_assembly(data)["ok"], "assemble_before_unlock_rejected")
	_check(not Mech.activate(data)["ok"], "activate_before_assembled_rejected")
	_check(not Mech.create_battle(data)["ok"], "battle_before_active_rejected")
	_check(not Mech.craft_module(data, "core_fusion_x")["ok"],
		"craft_module_before_ready_rejected")

	# 2. 解鎖製造：扣款、藍圖、不可重複、tx 防重複
	var credits0 := int(data["credits_local"])
	var unlock := Mech.unlock_manufacturing(data, "tx_mech_unlock_1")
	_check(unlock["ok"] and Mech.state_of(data) == "ASSEMBLING", "unlock_to_assembling")
	_check(bool(data["mech"]["blueprint"]), "blueprint_obtained")
	_check(int(data["credits_local"]) == credits0 - 150, "unlock_cost_paid")
	_check(not Mech.unlock_manufacturing(data)["ok"], "double_unlock_rejected")
	_check(not Mech.unlock_manufacturing(data, "tx_mech_unlock_1")["ok"],
		"unlock_tx_not_repeated")

	# 3. 組裝四階段：第一步扣材料、完成建 Mech ID + 基礎模組
	var alloy0 := int(data["materials"]["alloy"])
	var step1 := Mech.advance_assembly(data)
	_check(step1["ok"] and int(data["mech"]["assembly_stage"]) == 1, "assembly_stage_1")
	_check(int(data["materials"]["alloy"]) == alloy0 - 40, "assembly_materials_paid_once")
	var alloy1 := int(data["materials"]["alloy"])
	Mech.advance_assembly(data)
	_check(int(data["materials"]["alloy"]) == alloy1, "assembly_no_double_material_cost")
	_check(not Mech.activate(data)["ok"], "activate_mid_assembly_rejected")
	Mech.advance_assembly(data)
	var done := Mech.advance_assembly(data)
	_check(done["ok"] and Mech.state_of(data) == "ASSEMBLED", "assembled_state")
	_check(String(data["mech"]["mech_id"]) != "", "mech_id_created")
	_check((data["mech"]["owned_modules"] as Array).size() == 6, "starter_modules_owned")
	_check((data["mech"]["modules"] as Dictionary).size() == 6, "starter_modules_equipped")
	_check(not Mech.advance_assembly(data)["ok"], "second_mech_rejected_one_per_account")

	# 4. 啟動與改名（ID 不變）
	var mech_id := String(data["mech"]["mech_id"])
	_check(Mech.activate(data)["ok"] and Mech.state_of(data) == "ACTIVE", "activate_ok")
	_check(not Mech.activate(data)["ok"], "double_activate_rejected")
	_check(Mech.rename_mech(data, "泰坦殺手")["ok"]
		and String(data["mech"]["mech_id"]) == mech_id, "rename_keeps_mech_id")
	_check(not Mech.rename_mech(data, "  ")["ok"], "empty_name_rejected")

	# 5. 材料不足路徑（新存檔資源不足不得組裝）
	var poor := SaveSystem.default_data()
	Mech.ensure_state(poor)
	poor["credits_local"] = 500
	poor["materials"] = {"alloy": 10, "circuit": 5, "core_shard": 0}
	Mech.unlock_manufacturing(poor)
	var poor_try := Mech.advance_assembly(poor)
	_check(not poor_try["ok"] and poor_try["code"] == "not_enough_materials",
		"assembly_insufficient_materials")
	_check(int(poor["mech"]["assembly_stage"]) == 0, "failed_assembly_no_progress")

	# 6. 專用模組：製造/換裝/數值提升/不可重複/未擁有不可裝
	var stats0 := Mech.mech_stats(data)
	_check(int(stats0["hp"]) == 1000 and int(stats0["atk"]) == 105, "starter_stats")
	_check(not Mech.equip_module(data, "blade_plasma")["ok"], "equip_unowned_rejected")
	_check(Mech.craft_module(data, "blade_plasma", "tx_mech_mod_1")["ok"], "craft_module_ok")
	_check(not Mech.craft_module(data, "blade_plasma")["ok"], "craft_owned_rejected")
	var dup_tx := Mech.craft_module(data, "cannon_rail_x", "tx_mech_mod_1")
	_check(not dup_tx["ok"] and dup_tx["code"] == "duplicate_transaction",
		"module_tx_duplicate_rejected")
	_check(Mech.equip_module(data, "blade_plasma")["ok"], "equip_module_ok")
	_check(int(Mech.mech_stats(data)["atk"]) == 145, "module_stats_applied")
	_check(Mech.equip_module(data, "blade_std")["ok"]
		and int(Mech.mech_stats(data)["atk"]) == 105, "module_swap_back")

	# 7. 戰鬥數值：近戰/射擊/技能耗能、Boss 階段 2、閃避減傷、震擊階段鎖
	var battle := Mech.create_battle(data, 777)
	_check(battle["ok"] and int(battle["boss"]["phase"]) == 1, "battle_created")
	var melee := Mech.player_strike(battle, "melee")
	_check(melee["ok"] and int(melee["damage"]) == 105 - 18, "melee_damage_math")
	var ranged := Mech.player_strike(battle, "ranged")
	_check(int(ranged["damage"]) < int(melee["damage"]), "ranged_weaker_than_melee")
	var energy0 := int(battle["player"]["energy"])
	var skill := Mech.player_strike(battle, "skill")
	_check(skill["ok"] and int(battle["player"]["energy"]) == energy0 - 40,
		"skill_energy_cost")
	_check(int(skill["damage"]) > int(melee["damage"]) * 2, "skill_heavy_damage")
	battle["player"]["energy"] = 10
	_check(not Mech.player_strike(battle, "skill")["ok"], "skill_no_energy_rejected")
	_check(not Mech.boss_strike(battle, "slam")["ok"], "slam_phase1_locked")
	var hp0 := int(battle["player"]["hp"])
	var boss_hit := Mech.boss_strike(battle, "melee", false)
	_check(int(battle["player"]["hp"]) == hp0 - int(boss_hit["damage"]), "boss_melee_damage")
	var dodged := Mech.boss_strike(battle, "melee", true)
	_check(int(dodged["damage"]) < int(boss_hit["damage"]), "dodge_reduces_damage")
	battle["player"]["energy"] = 100
	_check(Mech.try_dodge(battle)["ok"]
		and int(battle["player"]["energy"]) == 85, "dodge_energy_cost")
	# 打到 50% 以下觸發階段 2
	battle["boss"]["hp"] = int(float(battle["boss"]["max_hp"]) * 0.51)
	var phase_hit := Mech.player_strike(battle, "skill")
	_check(bool(phase_hit["phase_changed"]) and int(battle["boss"]["phase"]) == 2,
		"boss_phase2_at_half")
	_check(Mech.boss_strike(battle, "slam")["ok"], "slam_phase2_unlocked")

	# 8. 完整戰鬥至勝利 + 結算防重複 + 戰績
	var data2 := _active_data()
	var battle2 := Mech.create_battle(data2, 888)
	var guard := 0
	while not bool(battle2["finished"]) and guard < 200:
		guard += 1
		battle2["player"]["energy"] = int(battle2["player"]["max_energy"])
		Mech.player_strike(battle2, "skill")
	_check(bool(battle2["finished"]) and bool(battle2["victory"]), "full_battle_victory")
	var credits_before := int(data2["credits_local"])
	var shard_before := int(data2["materials"]["core_shard"])
	var settled := Mech.settle_battle(data2, battle2)
	_check(settled["ok"] and int(data2["credits_local"]) == credits_before + 600,
		"settle_victory_credits")
	_check(int(data2["materials"]["core_shard"]) == shard_before + 3,
		"settle_core_shard_reward")
	_check(int(data2["mech"]["record"]["wins"]) == 1, "record_win_counted")
	var dup := Mech.settle_battle(data2, battle2)
	_check(not dup["ok"] and dup["code"] == "duplicate_reward", "settle_duplicate_rejected")
	_check(int(data2["credits_local"]) == credits_before + 600, "no_double_reward")
	var unfinished := Mech.create_battle(data2, 999)
	_check(not Mech.settle_battle(data2, unfinished)["ok"], "settle_unfinished_rejected")
	# 敗北結算
	var battle3 := Mech.create_battle(data2, 111)
	battle3["player"]["hp"] = 1
	Mech.boss_strike(battle3, "melee", false)
	_check(bool(battle3["finished"]) and not bool(battle3["victory"]), "defeat_path")
	_check(Mech.settle_battle(data2, battle3)["ok"]
		and int(data2["mech"]["record"]["losses"]) == 1, "defeat_settled")

	# 9. 虛擬搖桿向量（死區/歸一化）
	_check(MechBattle.joy_vector_from_offset(Vector2(5, 0)) == Vector2.ZERO, "joy_deadzone")
	_check(MechBattle.joy_vector_from_offset(Vector2(70, 0)) == Vector2(1, 0), "joy_full_right")
	_check(MechBattle.joy_vector_from_offset(Vector2(0, -140)) == Vector2(0, -1),
		"joy_clamped_up")

	# 10. 存檔 roundtrip（機甲狀態保留）+ 舊存檔遷移
	var path := "user://test_m6_save.json"
	SaveSystem.save_data(data2, path)
	var loaded := SaveSystem.load_data(path)
	Mech.ensure_state(loaded)
	_check(Mech.state_of(loaded) == "ACTIVE"
		and String(loaded["mech"]["mech_id"]) != "", "save_roundtrip_mech")
	DirAccess.remove_absolute(path)

	# 11. 主場景可開專用機庫與戰鬥 + 字型 has_char
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 5:
		await process_frame
	scene.open_mech_hangar()
	for i in 5:
		await process_frame
	_check(scene.get_child_count() > 3, "mech_hangar_opens")
	scene.open_mech_battle()
	for i in 10:
		await process_frame
	_check(scene.get_child_count() > 3, "mech_battle_opens")
	var font: FontFile = load("res://assets/fonts/noto_sans_tc.tres")
	var missing: Array[String] = []
	var seen := {}
	for p in ["res://scripts/mech/mech_system.gd", "res://scripts/mech/mech_hangar.gd",
			"res://scripts/mech/mech_battle.gd", "res://scripts/mech/mech_builder.gd",
			"res://scripts/main.gd"]:
		for ch in FileAccess.get_file_as_string(p):
			if ch.unicode_at(0) > 127 and not seen.has(ch):
				seen[ch] = true
				if not font.has_char(ch.unicode_at(0)):
					missing.append(ch)
	_check(missing.is_empty(), "font_has_char_m6 MISSING=%s" % str(missing))

	print("TEST_RESULT fail=%d" % _fail)
	quit(1 if _fail > 0 else 0)
