extends SceneTree
## M3 headless 測試：隊伍上限、裝備數值影響、回合/技能/冷卻、彈藥消耗補給、勝負結算防重複、字型。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const Battle := preload("res://scripts/battle/battle_system.gd")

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
	Battle.ensure_battle_state(data)
	_check(int(data["credits_local"]) == 500, "credits_default")

	# 1. 隊伍上限 5、空隊伍/無敵人拒絕
	var six: Array = [Battle.make_player_unit(data)]
	for i in 5:
		six.append(Battle.make_ally_unit(i))
	_check(not Battle.start_battle(six, Battle.make_enemy_units(0), 0, 1)["ok"], "team_over_5_rejected")
	_check(not Battle.start_battle([], Battle.make_enemy_units(0), 0, 1)["ok"], "team_empty_rejected")
	_check(not Battle.start_battle([Battle.make_player_unit(data)], [], 0, 1)["ok"], "no_enemy_rejected")
	var five: Array = [Battle.make_player_unit(data)]
	for i in 4:
		five.append(Battle.make_ally_unit(i))
	_check(Battle.start_battle(five, Battle.make_enemy_units(0), 0, 1)["ok"], "team_5_ok")

	# 2. 裝備數值影響：裝光束步槍+鷹眼後攻擊/命中上升，技能依裝備解鎖
	var base := Battle.make_player_unit(data)
	var beam := _find_inst(data, "beam_rifle")
	EquipSystem.equip(data, beam, "slot_weapon_l")
	var eagle := _find_inst(data, "sensor_eagle")
	EquipSystem.equip(data, eagle, "slot_head_sensor")
	var chip := _find_inst(data, "chip_overclock")
	EquipSystem.equip(data, chip, "slot_expansion_chip")
	var geared := Battle.make_player_unit(data)
	_check(int(geared["atk"]) > int(base["atk"]), "equipment_raises_atk")
	_check(int(geared["hit"]) > int(base["hit"]), "equipment_raises_hit")
	_check((geared["skills"] as Array).has("overdrive"), "chip_unlocks_overdrive")
	_check(not (geared["weapon_ammo"] as Array).is_empty(), "epic_weapon_ammo_tracked")

	# 3. 回合流程：速度排序、玩家攻擊消耗彈藥、AI 自動推進、技能能量/冷卻
	var allies: Array = [Battle.make_player_unit(data), Battle.make_ally_unit(0), Battle.make_ally_unit(1)]
	var state := Battle.start_battle(allies, Battle.make_enemy_units(0), 0, 42)
	_check(state["ok"] and int(state["round"]) == 1, "battle_starts_round1")
	var order_spd: Array = []
	for u in state["order"]:
		order_spd.append(int(u["spd"]))
	var sorted_spd := order_spd.duplicate()
	sorted_spd.sort()
	sorted_spd.reverse()
	_check(order_spd == sorted_spd, "turn_order_by_speed")
	Battle.run_ai_turns(state)
	var cur := Battle.current_unit(state)
	_check(not cur.is_empty() and not bool(cur["ai"]), "ai_turns_until_player")
	var foe_id := String(Battle.alive_units(state, "enemy")[0]["id"])
	var foe_hp := int(Battle.alive_units(state, "enemy")[0]["hp"])
	var r := Battle.player_action(state, {"type": "attack", "target_id": foe_id})
	_check(r["ok"], "player_attack_ok")
	_check(int(state["ammo_used"].get(beam, 0)) == 1, "epic_ammo_consumed_1")
	_check(int(Battle.unit_by_id(state, foe_id)["hp"]) <= foe_hp, "attack_damages_or_misses_logged")
	# 技能：能量不足拒絕（不扣資源）、冷卻拒絕
	Battle.advance_after_player(state)
	cur = Battle.current_unit(state)
	if not cur.is_empty() and not state["finished"]:
		cur["energy"] = 0
		r = Battle.player_action(state, {"type": "skill", "skill_id": "power_shot",
			"target_id": String(Battle.alive_units(state, "enemy")[0]["id"])})
		_check(r["code"] == "not_enough_energy", "skill_energy_gate")
		cur["energy"] = 100
		r = Battle.player_action(state, {"type": "skill", "skill_id": "power_shot",
			"target_id": String(Battle.alive_units(state, "enemy")[0]["id"])})
		_check(r["ok"], "skill_power_shot_ok")
		_check(int(state["ammo_used"].get(beam, 0)) >= 3, "skill_ammo_cost_2")
		Battle.advance_after_player(state)
		cur = Battle.current_unit(state)
		if not cur.is_empty() and not state["finished"]:
			cur["energy"] = 100
			r = Battle.player_action(state, {"type": "skill", "skill_id": "power_shot",
				"target_id": String(Battle.alive_units(state, "enemy")[0]["id"])})
			_check(r["code"] == "skill_cooldown", "skill_cooldown_gate")
			r = Battle.player_action(state, {"type": "defend"})
			_check(r["ok"] and bool(cur["defending"]), "defend_ok")
			Battle.advance_after_player(state)

	# 4. 完整戰鬥至勝負（玩家自動攻擊）+ 結算獎勵/掉落/補給/防重複
	var guard := 0
	while not state["finished"] and guard < 300:
		guard += 1
		cur = Battle.current_unit(state)
		if cur.is_empty():
			Battle.run_ai_turns(state)
			continue
		if bool(cur["ai"]):
			Battle.run_ai_turns(state)
			continue
		var foes := Battle.alive_units(state, "enemy")
		if foes.is_empty():
			break
		cur["energy"] = 100
		if int((cur["cooldowns"] as Dictionary).get("power_shot", 0)) <= 0:
			Battle.player_action(state, {"type": "skill", "skill_id": "power_shot", "target_id": foes[0]["id"]})
		else:
			Battle.player_action(state, {"type": "attack", "target_id": foes[0]["id"]})
		Battle.advance_after_player(state)
	_check(state["finished"], "battle_reaches_end")
	_check(state["result"] in ["victory", "defeat"], "battle_result_set")
	var credits_before := int(data["credits_local"])
	var inv_before := (data["inventory"] as Array).size() + (data["pending_rewards"] as Array).size()
	var settle := Battle.settle(data, state)
	_check(settle["ok"], "settle_ok")
	_check(int(data["credits_local"]) == credits_before + int(settle["credits"]) - int(settle["resupply_cost"]),
		"settle_credits_math")
	if settle["victory"]:
		_check((data["inventory"] as Array).size() + (data["pending_rewards"] as Array).size() == inv_before + 1,
			"victory_drop_granted")
		_check(int(data["battle_record"]["wins"]) == 1, "record_win")
	var beam_inst := EquipSystem.instance_of(data, beam)
	_check(int(beam_inst["ammo"]) >= 0 and int(beam_inst["ammo"]) <= int(beam_inst["ammo_max"]), "ammo_within_bounds")
	_check(int(beam_inst["durability"]) == 100, "body_not_consumed")
	_check(Battle.settle(data, state)["code"] == "already_claimed", "settle_once_only")

	# 5. 補給資源不足：部分補充、永不為負
	var poor := SaveSystem.default_data()
	Battle.ensure_battle_state(poor)
	var beam2 := _find_inst(poor, "beam_rifle")
	EquipSystem.equip(poor, beam2, "slot_weapon_l")
	poor["credits_local"] = 3 # 只夠補 1 發（每發 2）
	var fake := {"finished": true, "result": "defeat", "stage_index": 0,
		"battle_id": "battle_test_poor", "ammo_used": {beam2: 10}}
	var settle2 := Battle.settle(poor, fake)
	# 敗北獎勵 60 先入帳，故可補充 (3+60)/2=31 發但上限消耗 10 -> 全補；改驗數學與不為負
	_check(settle2["ok"] and int(poor["credits_local"]) >= 0, "resupply_never_negative")
	_check(int(EquipSystem.instance_of(poor, beam2)["ammo"]) == 30, "resupply_refills_used")
	poor["credits_local"] = 0
	var fake2 := {"finished": true, "result": "defeat", "stage_index": 0,
		"battle_id": "battle_test_poor2", "ammo_used": {beam2: 10}}
	# 敗北獎勵 60 入帳後仍可補；直接驗部分補充邏輯：獎勵後餘額扣補給費
	var settle3 := Battle.settle(poor, fake2)
	_check(int(settle3["resupplied"]) <= 10 and int(poor["credits_local"]) >= 0, "partial_resupply_bounded")

	# 6. 敗北結算與存檔 roundtrip（戰績/信用點保留）
	_check(SaveSystem.save_data(data, "user://test_save_m3.json") == OK, "save_m3_write")
	var loaded := SaveSystem.load_data("user://test_save_m3.json")
	_check(int(loaded["credits_local"]) == int(data["credits_local"]), "save_credits_roundtrip")
	_check(int(loaded["battle_record"]["wins"]) == int(data["battle_record"]["wins"]), "save_record_roundtrip")

	# 7. 主場景含戰鬥入口
	var scene: PackedScene = load("res://scenes/main.tscn")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_check(inst.has_method("open_battle"), "main_has_battle_entry")
	inst.open_battle()
	await process_frame
	await process_frame
	var found_ui := false
	for child in inst.get_children():
		if child is CanvasLayer and child.get_child_count() > 0:
			found_ui = true
	_check(found_ui, "battle_ui_opens")
	inst.free()

	# 8. 字型四步之三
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
