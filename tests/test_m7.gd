extends SceneTree
## M7 headless 測試：機甲多人副本 MOCK（前置啟動/房間邊界/Boss部位階段/斷線接管/
## 結算防重複/上榜）、排行榜（三榜種子/提交最佳分/異常拒絕/名次/賽季結算）、
## UI 開啟、存檔 roundtrip、字型 has_char。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const Mech := preload("res://scripts/mech/mech_system.gd")
const MechMock := preload("res://scripts/multiplayer/mech_mock_dungeon_system.gd")
const Leaderboard := preload("res://scripts/leaderboard/leaderboard_system.gd")

var _fail := 0

func _check(cond: bool, name: String) -> void:
	if cond:
		print("PASS ", name)
	else:
		_fail += 1
		printerr("FAIL ", name)

func _active_data() -> Dictionary:
	var data := SaveSystem.default_data()
	Mech.ensure_state(data)
	data["credits_local"] = 5000
	data["materials"] = {"alloy": 300, "circuit": 200, "core_shard": 30}
	Mech.unlock_manufacturing(data)
	for i in Mech.ASSEMBLY_STAGES.size():
		Mech.advance_assembly(data)
	Mech.activate(data)
	return data

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	# 1. 前置：機甲未啟動不得進機甲副本
	var locked := SaveSystem.default_data()
	var denied := MechMock.create_room(locked, 3, 2)
	_check(not denied["ok"] and denied["code"] == "mech_not_active",
		"mech_not_active_rejected")

	# 2. 房間邊界與座位種類
	var data := _active_data()
	_check(not MechMock.create_room(data, 1, 1)["ok"], "room_too_small_rejected")
	_check(not MechMock.create_room(data, 5, 2)["ok"], "room_too_big_rejected")
	_check(not MechMock.create_room(data, 3, 0)["ok"], "human_zero_rejected")
	_check(not MechMock.create_room(data, 3, 4)["ok"], "human_over_room_rejected")
	var state := MechMock.create_room(data, 4, 2, 4242)
	_check(state["ok"] and int(state["ai_fill_count"]) == 2, "room_created_ai_fill")
	_check(String(state["seats"][0]["kind"]) == "local"
		and String(state["seats"][1]["kind"]) == "sim_human"
		and String(state["seats"][2]["kind"]) == "ai_fill", "seat_kinds")
	_check(int(state["seats"][0]["hp"]) == int(Mech.mech_stats(data)["hp"]),
		"local_seat_uses_mech_stats")
	_check(String(state["seats"][0]["mech_id"]) == String(data["mech"]["mech_id"]),
		"local_seat_mech_id")
	var boss_hp_2 := int(MechMock.create_room(data, 2, 1, 1)["boss"]["max_hp"])
	_check(int(state["boss"]["max_hp"]) > boss_hp_2, "boss_scales_with_room")

	# 3. Boss 部位：護盾核心存在時主核心減半、破壞後解除；炮塔破壞降攻
	var s2 := MechMock.create_room(data, 2, 1, 777)
	var seat0: Dictionary = s2["seats"][0]
	seat0["hit"] = 100
	seat0["crit"] = 0
	var core_hit := MechMock._strike_part(s2, seat0, "core", 1.0)
	var shielded_dmg := int(core_hit["damage"])
	s2["boss"]["parts"]["shield_gen"]["hp"] = 1
	MechMock._strike_part(s2, seat0, "shield_gen", 1.0)
	_check(bool(s2["boss"]["parts"]["shield_gen"]["destroyed"]), "shield_gen_destroyed")
	var core_hit2 := MechMock._strike_part(s2, seat0, "core", 1.0)
	_check(int(core_hit2["damage"]) > shielded_dmg, "core_damage_up_after_shield_break")
	_check(not MechMock._strike_part(s2, seat0, "shield_gen", 1.0)["ok"],
		"destroyed_part_rejected")
	var atk_before := MechMock._boss_atk(s2)
	s2["boss"]["parts"]["cannon"]["hp"] = 1
	MechMock._strike_part(s2, seat0, "cannon", 1.0)
	_check(MechMock._boss_atk(s2) < atk_before, "cannon_destroyed_lowers_boss_atk")

	# 4. 階段：70% 召喚、35% 狂暴
	var s3 := MechMock.create_room(data, 2, 1, 888)
	s3["boss"]["hp"] = int(float(s3["boss"]["max_hp"]) * 0.69)
	MechMock._update_phase(s3)
	_check(int(s3["boss"]["phase"]) == 2 and (s3["minions"] as Array).size() == 2,
		"phase2_summon")
	s3["boss"]["hp"] = int(float(s3["boss"]["max_hp"]) * 0.34)
	MechMock._update_phase(s3)
	_check(int(s3["boss"]["phase"]) == 3 and bool(s3["boss"]["enraged"]), "phase3_enrage")

	# 5. 斷線接管/重連/AI 補位不可斷線
	var s4 := MechMock.create_room(data, 3, 2, 999)
	_check(MechMock.simulate_disconnect(s4, "seat_1")["ok"], "sim_human_disconnect")
	_check(bool(MechMock.seat_by_id(s4, "seat_1")["ai_takeover"]), "ai_takeover_on")
	_check(not MechMock.simulate_disconnect(s4, "seat_1")["ok"], "double_disconnect_rejected")
	var rec := MechMock.reconnect(s4, "seat_1")
	_check(rec["ok"] and rec.has("snapshot"), "reconnect_with_snapshot")
	_check(not MechMock.simulate_disconnect(s4, "seat_2")["ok"],
		"ai_fill_no_disconnect")
	_check(not MechMock.reconnect(s4, "seat_1")["ok"], "reconnect_when_connected_rejected")

	# 6. 本機斷線 AI 接管打完整場 + 結算防重複 + 上榜
	var data2 := _active_data()
	var s5 := MechMock.create_room(data2, 4, 2, 31337)
	MechMock.simulate_disconnect(s5, "seat_0")
	MechMock.run_ai_turns(s5)
	_check(bool(s5["finished"]), "takeover_full_run_finished")
	_check(int(MechMock.seat_by_id(s5, "seat_0")["takeover_rounds"]) > 0,
		"takeover_rounds_counted")
	var credits0 := int(data2["credits_local"])
	var settled := MechMock.settle(data2, s5)
	_check(settled["ok"], "settle_ok")
	_check(int(data2["credits_local"]) > credits0, "settle_credits_granted")
	_check(int(settled["runs"]) == 1, "record_run_counted")
	var board: Dictionary = settled["leaderboard"]
	_check(bool(board["ok"]) and int(board["rank"]) >= 1, "leaderboard_submitted_rank")
	_check(Leaderboard.local_rank(data2, "mech_dungeon")["rank"] >= 1,
		"local_on_mech_board")
	var dup := MechMock.settle(data2, s5)
	_check(not dup["ok"] and dup["code"] == "duplicate_reward", "settle_duplicate_rejected")
	var credits1 := int(data2["credits_local"])
	MechMock.settle(data2, s5)
	_check(int(data2["credits_local"]) == credits1, "no_double_reward")
	var unfinished := MechMock.create_room(data2, 2, 1, 5)
	_check(not MechMock.settle(data2, unfinished)["ok"], "settle_unfinished_rejected")
	# 貢獻表 AI 不計獎勵
	var ai_eligible := true
	for row in settled["contribution_table"]:
		if String(row["kind"]) == "ai_fill" and bool(row["reward_eligible"]):
			ai_eligible = false
	_check(ai_eligible, "ai_fill_not_reward_eligible")
	# snapshot JSON roundtrip
	var snap := MechMock.snapshot(s5)
	var parsed: Variant = JSON.parse_string(JSON.stringify(snap))
	_check(parsed is Dictionary and String(parsed["mode"]) == "MOCK", "snapshot_json")

	# 7. 排行榜：種子三榜、排序、提交最佳分、異常拒絕、賽季結算
	var data3 := _active_data()
	Leaderboard.ensure_state(data3)
	for cat in Leaderboard.CATEGORIES:
		var entries := Leaderboard.top(data3, cat, 10)
		_check(entries.size() == 8, "board_seeded_" + cat)
		var sorted_ok := true
		for i in range(1, entries.size()):
			if int(entries[i]["score"]) > int(entries[i - 1]["score"]):
				sorted_ok = false
		_check(sorted_ok, "board_sorted_" + cat)
	_check(Leaderboard.local_rank(data3, "mech_dungeon")["rank"] == 0,
		"local_not_on_board_initially")
	var sub1 := Leaderboard.submit_score(data3, "mech_dungeon", 3900, true)
	_check(sub1["ok"] and int(sub1["rank"]) == 2, "submit_rank2")
	var sub2 := Leaderboard.submit_score(data3, "mech_dungeon", 1000, false)
	_check(int(sub2["best_score"]) == 3900 and not bool(sub2["is_best"]),
		"best_score_kept")
	_check(int(Leaderboard.local_rank(data3, "mech_dungeon")["runs"]) == 2,
		"runs_accumulated")
	_check(not Leaderboard.submit_score(data3, "mech_dungeon", -5, true)["ok"],
		"negative_score_rejected")
	_check(not Leaderboard.submit_score(data3, "mech_dungeon", 999999, true)["ok"],
		"over_cap_score_rejected")
	_check(not Leaderboard.submit_score(data3, "nope", 100, true)["ok"],
		"bad_category_rejected")
	var season := Leaderboard.settle_season(data3, "2027-01 賽季（MOCK）")
	_check(season["ok"] and int(season["summary"]["mech_dungeon"]["rank"]) == 2,
		"season_summary")
	_check(Leaderboard.local_rank(data3, "mech_dungeon")["rank"] == 0,
		"season_reset_clears_local")
	_check(Leaderboard.top(data3, "mech_dungeon", 10).size() == 8, "season_reseeded")

	# 8. 存檔 roundtrip（排行榜 + 機甲副本紀錄保留）
	var path := "user://test_m7_save.json"
	SaveSystem.save_data(data2, path)
	var loaded := SaveSystem.load_data(path)
	MechMock.ensure_state(loaded)
	_check(int(loaded["mech_mock_record"]["runs"]) == 1, "save_roundtrip_record")
	_check(Leaderboard.local_rank(loaded, "mech_dungeon")["rank"] >= 1,
		"save_roundtrip_leaderboard")
	DirAccess.remove_absolute(path)

	# 9. 主場景可開 M7 UI + 字型 has_char
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 5:
		await process_frame
	scene.open_mech_mock()
	for i in 5:
		await process_frame
	_check(scene.get_child_count() > 3, "mech_mock_ui_opens")
	var font: FontFile = load("res://assets/fonts/noto_sans_tc.tres")
	var missing: Array[String] = []
	var seen := {}
	for p in ["res://scripts/multiplayer/mech_mock_dungeon_system.gd",
			"res://scripts/multiplayer/mech_mock_ui.gd",
			"res://scripts/leaderboard/leaderboard_system.gd",
			"res://scripts/main.gd"]:
		for ch in FileAccess.get_file_as_string(p):
			if ch.unicode_at(0) > 127 and not seen.has(ch):
				seen[ch] = true
				if not font.has_char(ch.unicode_at(0)):
					missing.append(ch)
	_check(missing.is_empty(), "font_has_char_m7 MISSING=%s" % str(missing))

	print("TEST_RESULT fail=%d" % _fail)
	quit(1 if _fail > 0 else 0)
