extends SceneTree
## M5 headless 測試：MOCK 房間 2-7 人/AI 補位、Boss 部位/弱點/階段/召喚、
## 斷線 AI 接管與重連、貢獻結算、獎勵防重複、snapshot JSON、字型。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const Mock := preload("res://scripts/multiplayer/mock_dungeon_system.gd")

var _fail := 0

func _check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		_fail += 1
		printerr("FAIL ", name)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var data := SaveSystem.default_data()
	Mock.ensure_state(data)
	_check(int(data["mock_dungeon_record"]["runs"]) == 0, "record_default")

	# 1. 房間人數邊界 2-7、真人數邊界
	_check(not Mock.create_room(data, 1, 1)["ok"], "room_too_small_rejected")
	_check(not Mock.create_room(data, 8, 8)["ok"], "room_too_big_rejected")
	_check(not Mock.create_room(data, 4, 0)["ok"], "human_zero_rejected")
	_check(not Mock.create_room(data, 4, 5)["ok"], "human_over_room_rejected")
	var room2 := Mock.create_room(data, 2, 2, 11)
	_check(room2["ok"] and (room2["seats"] as Array).size() == 2, "room_2_ok")
	_check(int(room2["ai_fill_count"]) == 0, "room_2_no_ai_fill")
	var room7 := Mock.create_room(data, 7, 3, 12)
	_check(room7["ok"] and (room7["seats"] as Array).size() == 7, "room_7_ok")
	_check(int(room7["ai_fill_count"]) == 4, "room_7_ai_fill_4")
	_check(String(room7["mode"]) == "MOCK", "mode_mock_label")
	var kinds := {}
	for s in room7["seats"]:
		kinds[s["kind"]] = int(kinds.get(s["kind"], 0)) + 1
	_check(int(kinds.get("local", 0)) == 1 and int(kinds.get("sim_human", 0)) == 2
		and int(kinds.get("ai_fill", 0)) == 4, "seat_kinds_1_2_4")
	_check(int(room7["boss"]["max_hp"]) > int(room2["boss"]["max_hp"]),
		"boss_scales_with_room")

	# 2. Boss 部位：弱點核心護盾減半、破護盾發生器、破武器降攻、破核心重創
	var st := Mock.create_room(data, 4, 2, 21)
	var boss: Dictionary = st["boss"]
	_check((boss["parts"] as Dictionary).size() == 3, "boss_3_parts")
	_check(bool(boss["parts"]["core"]["weakness"]), "core_is_weakness")
	# 直接把部位打到瀕破再攻擊驗證破壞效果（邏輯路徑，非改結果）
	boss["parts"]["shield_gen"]["hp"] = 1
	var seat0 := Mock.seat_by_id(st, "seat_0")
	seat0["hit"] = 200 # 保證命中，測部位邏輯
	var r1 := Mock._strike_part(st, seat0, "shield_gen", 1.0)
	_check(r1["ok"] and bool(boss["parts"]["shield_gen"]["destroyed"]),
		"shield_gen_destroyed")
	_check(int(seat0["contribution"]["parts"]) == 1, "part_contribution_counted")
	var r_bad := Mock._strike_part(st, seat0, "shield_gen", 1.0)
	_check(not r_bad["ok"] and r_bad["code"] == "part_destroyed",
		"destroyed_part_rejected")
	var atk_before := Mock._boss_atk(st)
	boss["parts"]["weapon"]["hp"] = 1
	Mock._strike_part(st, seat0, "weapon", 1.0)
	_check(bool(boss["parts"]["weapon"]["destroyed"])
		and Mock._boss_atk(st) < atk_before, "weapon_destroyed_boss_atk_down")
	var hp_before_core := int(boss["hp"])
	boss["parts"]["core"]["hp"] = 1
	Mock._strike_part(st, seat0, "core", 1.0)
	_check(bool(boss["parts"]["core"]["destroyed"])
		and int(boss["hp"]) < hp_before_core - 50, "core_destroyed_extra_damage")

	# 3. 階段變化：70% 召喚、35% 狂暴
	var st2 := Mock.create_room(data, 3, 2, 31)
	st2["boss"]["hp"] = int(float(st2["boss"]["max_hp"]) * 0.65)
	Mock._update_phase(st2)
	_check(int(st2["boss"]["phase"]) == 2 and (st2["minions"] as Array).size() == 2,
		"phase2_summon_minions")
	st2["boss"]["hp"] = int(float(st2["boss"]["max_hp"]) * 0.30)
	Mock._update_phase(st2)
	_check(int(st2["boss"]["phase"]) == 3 and bool(st2["boss"]["enraged"]),
		"phase3_enrage")

	# 4. 斷線 AI 接管與重連
	var st3 := Mock.create_room(data, 4, 3, 41)
	var dc := Mock.simulate_disconnect(st3, "seat_1")
	_check(dc["ok"] and bool(Mock.seat_by_id(st3, "seat_1")["ai_takeover"]),
		"sim_human_disconnect_takeover")
	_check(not Mock.simulate_disconnect(st3, "seat_1")["ok"],
		"double_disconnect_rejected")
	_check(not Mock.simulate_disconnect(st3, "seat_3")["ok"],
		"ai_fill_disconnect_rejected")
	var rc := Mock.reconnect(st3, "seat_1")
	_check(rc["ok"] and bool(Mock.seat_by_id(st3, "seat_1")["connected"])
		and not bool(Mock.seat_by_id(st3, "seat_1")["ai_takeover"]),
		"reconnect_restores_control")
	_check(rc.has("snapshot") and String(rc["snapshot"]["mode"]) == "MOCK",
		"reconnect_snapshot_mock")
	# 本機斷線：AI 接管打完整場（不卡玩家回合）
	var st4 := Mock.create_room(data, 4, 2, 42)
	Mock.simulate_disconnect(st4, "seat_0")
	_check(not Mock.player_action(st4, {"type": "attack",
		"target_id": "part:core"})["ok"], "disconnected_player_cannot_act")
	Mock.run_ai_turns(st4)
	_check(bool(st4["finished"]), "takeover_plays_to_finish")
	_check(int(Mock.seat_by_id(st4, "seat_0")["takeover_rounds"]) > 0,
		"takeover_rounds_counted")

	# 5. 完整流程：玩家手動打完一場（AI 隊友自動推進）
	var st5 := Mock.create_room(data, 3, 2, 51)
	var guard := 0
	while not st5["finished"] and guard < 300:
		guard += 1
		Mock.run_ai_turns(st5)
		if st5["finished"]:
			break
		var cur := Mock.current_seat(st5)
		if cur.is_empty() or not Mock.is_local_controlled(cur):
			break
		var target := "part:core"
		if not bool(st5["boss"]["parts"]["shield_gen"]["destroyed"]):
			target = "part:shield_gen"
		elif not bool(st5["boss"]["parts"]["weapon"]["destroyed"]):
			target = "part:weapon"
		var act := Mock.player_action(st5, {"type": "attack", "target_id": target})
		if act["ok"]:
			Mock.advance_after_player(st5)
	_check(bool(st5["finished"]), "full_mock_battle_finishes")

	# 6. 結算：獎勵、材料、貢獻表 AI 不計、防重複
	var credits0 := int(data["credits_local"])
	var shard0 := int(data["materials"]["core_shard"])
	var settled := Mock.settle(data, st5)
	_check(settled["ok"], "settle_ok")
	_check(int(data["credits_local"]) == credits0 + int(settled["credits"]),
		"settle_credits_applied")
	if bool(settled["victory"]):
		_check(int(data["materials"]["core_shard"]) == shard0 + 2,
			"settle_core_shard_mech_material")
		_check(String(settled["drop"]) != "", "settle_special_drop")
	var ai_rows := 0
	for row in (settled["contribution_table"] as Array):
		if String(row["kind"]) == "ai_fill":
			ai_rows += 1
			_check(not bool(row["reward_eligible"]), "ai_fill_not_reward_eligible")
	_check(ai_rows == 1, "contribution_table_has_ai_row")
	var credits1 := int(data["credits_local"])
	var dup := Mock.settle(data, st5)
	_check(not dup["ok"] and dup["code"] == "duplicate_reward",
		"duplicate_reward_rejected")
	_check(int(data["credits_local"]) == credits1, "duplicate_no_double_reward")
	var unfinished := Mock.create_room(data, 2, 1, 61)
	_check(not Mock.settle(data, unfinished)["ok"], "settle_unfinished_rejected")

	# 7. snapshot JSON 安全（未來 Colyseus 共用格式）
	var snap := Mock.snapshot(st5)
	var json := JSON.stringify(snap)
	_check(json.length() > 100 and JSON.parse_string(json) is Dictionary,
		"snapshot_json_roundtrip")
	_check(String(snap["dungeon_run_id"]) == String(st5["dungeon_run_id"]),
		"snapshot_run_id")

	# 8. 主場景可開 MOCK 介面 + 字型 has_char
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 5:
		await process_frame
	scene.open_mock_dungeon()
	for i in 5:
		await process_frame
	_check(scene.get_child_count() > 3, "mock_ui_opens")
	var font: FontFile = load("res://assets/fonts/noto_sans_tc.tres")
	var missing: Array[String] = []
	var seen := {}
	for path in ["res://scripts/multiplayer/mock_dungeon_system.gd",
			"res://scripts/multiplayer/mock_dungeon_ui.gd", "res://scripts/main.gd"]:
		for ch in FileAccess.get_file_as_string(path):
			if ch.unicode_at(0) > 127 and not seen.has(ch):
				seen[ch] = true
				if not font.has_char(ch.unicode_at(0)):
					missing.append(ch)
	_check(missing.is_empty(), "font_has_char_m5 MISSING=%s" % str(missing))

	print("TEST_RESULT fail=%d" % _fail)
	quit(1 if _fail > 0 else 0)
