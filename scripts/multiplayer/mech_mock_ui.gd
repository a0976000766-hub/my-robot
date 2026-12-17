extends CanvasLayer
## M7 機甲多人副本 + 排行榜 UI（本地 MOCK）：房間台數/模擬真人/AI 補位選擇、
## Boss 部位目標、斷線模擬與 AI 接管、貢獻結算上榜、三榜排行榜檢視。
## 畫面全程明示 MOCK 非正式連線；正式多人/排行榜待伺服器決策。

const MechMock := preload("res://scripts/multiplayer/mech_mock_dungeon_system.gd")
const Mech := preload("res://scripts/mech/mech_system.gd")
const Leaderboard := preload("res://scripts/leaderboard/leaderboard_system.gd")

var _data: Dictionary
var _on_persist: Callable
var _root: PanelContainer
var _box: VBoxContainer
var _state: Dictionary = {}
var _room_size := 3
var _human_count := 2
var _selected_target := "part:shield_gen"
var _board_cat := "mech_dungeon"
var _log_label: Label
var _units_box: VBoxContainer
var _actions_box: HBoxContainer
var _title: Label
var _settled := false

func setup(data: Dictionary, on_persist: Callable) -> void:
	_data = data
	_on_persist = on_persist
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.02, 0.02, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_root = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.06, 0.08, 1.0)
	style.border_color = Color(0.95, 0.45, 0.3)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	_root.add_theme_stylebox_override("panel", style)
	_root.set_anchors_preset(Control.PRESET_CENTER)
	_root.offset_left = -460
	_root.offset_right = 460
	_root.offset_top = -330
	_root.offset_bottom = 330
	add_child(_root)
	var scroll := ScrollContainer.new()
	_root.add_child(scroll)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(892, 0)
	_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_box)
	_title = _label(_box, "機甲多人副本（M7・MOCK）", 28)
	_units_box = VBoxContainer.new()
	_units_box.add_theme_constant_override("separation", 4)
	_box.add_child(_units_box)
	_actions_box = HBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 8)
	_box.add_child(_actions_box)
	_log_label = _label(_box, "", 17)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_show_setup()

func _label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l

func _button(parent: Control, text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 19)
	b.disabled = disabled
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func _show_setup() -> void:
	_state = {}
	_settled = false
	_title.text = "機甲多人副本（M7・MOCK 本地模擬，非正式連線）"
	_clear(_units_box)
	_clear(_actions_box)
	MechMock.ensure_state(_data)
	var record: Dictionary = _data["mech_mock_record"]
	var active := Mech.state_of(_data) == Mech.STATE_ACTIVE
	_label(_units_box, "⚠ MOCK：隊友機甲為本機模擬真人/AI 補位，無伺服器連線；正式多人待主機決策。", 19)
	if active:
		var stats := Mech.mech_stats(_data)
		_label(_units_box, "你的機甲：%s（生命 %d・攻擊 %d・防禦 %d）・MOCK 機甲副本 %d 場 %d 勝" % [
			_data["mech"]["name"], int(stats["hp"]), int(stats["atk"]),
			int(stats["def"]), int(record["runs"]), int(record["wins"])], 19)
	else:
		_label(_units_box, "巨型機甲尚未啟動：先至「巨型機甲」機庫完成製造與啟動，才能進入機甲副本。", 19)
	_label(_units_box, "Boss：%s（部位/弱點/三階段，獎勵進階模組材料）" % MechMock.BOSS_NAME, 19)
	_label(_units_box, "房間台數（2-4 台機甲）：", 20)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_units_box.add_child(row)
	for size in range(MechMock.MIN_ROOM, MechMock.MAX_ROOM + 1):
		var s: int = size
		var mark := "> " if s == _room_size else ""
		_button(row, "%s%d 台" % [mark, s], func() -> void:
			_room_size = s
			_human_count = mini(_human_count, s)
			_show_setup())
	_label(_units_box, "模擬真人數（含你，其餘 AI 補位不計獎勵）：", 20)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	_units_box.add_child(row2)
	for count in range(1, _room_size + 1):
		var c: int = count
		var mark2 := "> " if c == _human_count else ""
		_button(row2, "%s%d 真人" % [mark2, c], func() -> void:
			_human_count = c
			_show_setup())
	_label(_units_box, "AI 補位機甲：%d 台" % (_room_size - _human_count), 19)
	_button(_actions_box, "建立 MOCK 機甲房間出擊", _start, not active)
	_button(_actions_box, "排行榜（MOCK）", _show_leaderboard)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
	_log_label.text = "先破能量護盾核心再打主核心弱點（150%）；Boss 70% 召喚重型護衛機、35% 狂暴全體炮擊。結算貢獻分上機甲副本排行榜。"

func _show_leaderboard() -> void:
	_title.text = "排行榜（MOCK 本地榜・%s）" % Leaderboard.SEASON
	_clear(_units_box)
	_clear(_actions_box)
	_label(_units_box, "⚠ MOCK：名單為模擬玩家，正式排行榜由伺服器判定分數防作弊。", 19)
	var row:= HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_units_box.add_child(row)
	for cat in Leaderboard.CATEGORIES:
		var c: String = cat
		var mark:= "> " if c == _board_cat else ""
		_button(row, mark + String(Leaderboard.CATEGORIES[c]["name"]), func() -> void:
			_board_cat = c
			_show_leaderboard())
	var rank_info:= Leaderboard.local_rank(_data, _board_cat)
	if int(rank_info["rank"]) > 0:
		_label(_units_box, "你的最佳分 %d・第 %d 名（共 %d 人）・%d 場 %d 勝" % [
			int(rank_info["score"]), int(rank_info["rank"]), int(rank_info["total"]),
			int(rank_info["runs"]), int(rank_info["wins"])], 20)
	else:
		_label(_units_box, "你尚未上榜（完成機甲副本 MOCK 後上榜）", 20)
	for e in Leaderboard.top(_data, _board_cat, 10):
		var line:= "第 %d 名　%s（%s）　分數 %d　%d 勝/%d 場%s" % [
			int(e["rank"]), e["name"], e["mech_name"], int(e["score"]),
			int(e["wins"]), int(e["runs"]),
			"　★你" if bool(e["is_local"]) else "（模擬）"]
		_label(_units_box, line, 19)
	_button(_actions_box, "返回副本選單", _show_setup)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
	_log_label.text = "賽季結算與正式榜單待伺服器上線；本機榜僅供流程驗證。"

func _start() -> void:
	_state = MechMock.create_room(_data, _room_size, _human_count)
	if not _state.get("ok", false):
		_log_label.text = String(_state.get("message", "無法建立房間"))
		return
	_selected_target = "part:shield_gen"
	MechMock.run_ai_turns(_state)
	_refresh()

func _seat_text(s: Dictionary) -> String:
	var kind_text: String = {"local": "你", "sim_human": "模擬真人", "ai_fill": "AI補位"}[String(s["kind"])]
	var text:= "%s［%s］生命 %d/%d 能量 %d 貢獻 %d" % [
		s["name"], kind_text, int(s["hp"]), int(s["max_hp"]), int(s["energy"]),
		MechMock.contribution_score(s)]
	if int(s["shield"]) > 0:
		text += " 護盾 %d" % int(s["shield"])
	if not bool(s["connected"]):
		text += "（斷線・AI接管中）"
	if not s["alive"]:
		text += "（擊破）"
	return text

func _refresh() -> void:
	_clear(_units_box)
	_clear(_actions_box)
	if _state.is_empty():
		return
	var boss: Dictionary = _state["boss"]
	_title.text = "第 %d 回合 — %s 階段 %d" % [
		int(_state["round"]), MechMock.BOSS_NAME, int(boss["phase"])]
	_label(_units_box, "⚠ MOCK 本地模擬（非連線）・房間 %d 台（模擬真人 %d・AI 補位 %d）" % [
		int(_state["room_size"]), int(_state["human_count"]),
		int(_state["ai_fill_count"])], 18)
	_label(_units_box, "機甲隊伍：", 20)
	for s in _state["seats"]:
		_label(_units_box, " " + _seat_text(s), 18)
	_label(_units_box, "Boss 生命 %d/%d（點選部位目標）：" % [
		int(boss["hp"]), int(boss["max_hp"])], 20)
	for part_id in ["shield_gen", "cannon", "core"]:
		var p: Dictionary = boss["parts"][part_id]
		var tid: String = "part:" + String(part_id)
		var mark:= "> " if tid == _selected_target else ""
		var text:= "%s%s 部位生命 %d/%d%s" % [mark, p["name"], int(p["hp"]),
			int(p["max_hp"]), "（已破壞）" if bool(p["destroyed"]) else ""]
		_button(_units_box, text, func() -> void:
			_selected_target = tid
			_refresh(), bool(p["destroyed"]) and part_id!= "core")
	for m in _state["minions"]:
		if m["alive"]:
			var mid: String = m["id"]
			var mark2:= "> " if mid == _selected_target else ""
			_button(_units_box, "%s%s 生命 %d/%d" % [mark2, m["name"],
				int(m["hp"]), int(m["max_hp"])], func() -> void:
				_selected_target = mid
				_refresh())
	var log_lines: Array = _state["log"]
	_log_label.text = "\n".join(log_lines.slice(maxi(0, log_lines.size() - 14)))
	if _state["finished"]:
		_show_settlement()
		return
	var dc_row:= HBoxContainer.new()
	dc_row.add_theme_constant_override("separation", 8)
	_units_box.add_child(dc_row)
	var local_seat:= MechMock.seat_by_id(_state, "seat_0")
	if bool(local_seat["connected"]):
		_button(dc_row, "模擬自己斷線（AI接管）", func() -> void:
			MechMock.simulate_disconnect(_state, "seat_0")
			MechMock.run_ai_turns(_state)
			_refresh())
	else:
		_button(dc_row, "自己重連", func() -> void:
			MechMock.reconnect(_state, "seat_0")
			MechMock.run_ai_turns(_state)
			_refresh())
	var cur:= MechMock.current_seat(_state)
	if cur.is_empty() or not MechMock.is_local_controlled(cur):
		_label(_actions_box, "等待行動…（AI/模擬隊友行動中）", 19)
		return
	_label(_actions_box, "你的行動：", 19)
	_button(_actions_box, "攻擊", func() -> void:
		_act({"type": "attack", "target_id": _selected_target}))
	_button(_actions_box, "聚變炮擊（能量35）", func() -> void:
		_act({"type": "power_shot", "target_id": _selected_target}),
		int(cur["energy"]) < 35)
	_button(_actions_box, "維修隊友（能量40）", func() -> void:
		var weakest: Dictionary = {}
		for s in MechMock.alive_seats(_state):
			if weakest.is_empty() or int(s["hp"]) < int(weakest["hp"]):
				weakest = s
		_act({"type": "repair", "target_id": String(weakest["seat_id"])}),
		int(cur["energy"]) < 40)
	_button(_actions_box, "護盾（能量30）", func() -> void:
		_act({"type": "shield"}), int(cur["energy"]) < 30)
	_button(_actions_box, "防禦", func() -> void: _act({"type": "defend"}))

func _act(action: Dictionary) -> void:
	var result:= MechMock.player_action(_state, action)
	if not result["ok"]:
		_log_label.text = String(result["message"]) + "\n" + _log_label.text
		return
	MechMock.advance_after_player(_state)
	_refresh()

func _show_settlement() -> void:
	_title.text = "機甲副本結算 — " + ("勝利" if _state["result"] == "victory" else "敗北")
	if not _settled:
		_settled = true
		var result:= MechMock.settle(_data, _state)
		if result["ok"]:
			var lines: Array[String] = []
			lines.append("你的獎勵：信用點 +%d（現有 %d）・合金 +%d・電路板 +%d・核心碎片 +%d（進階模組材料）" % [
				int(result["credits"]), int(result["credits_left"]),
				int(result["materials"]["alloy"]), int(result["materials"]["circuit"]),
				int(result["materials"]["core_shard"])])
			lines.append("貢獻表（AI 補位不計獎勵）：")
			for row in (result["contribution_table"] as Array):
				lines.append(" %s 貢獻 %d%s%s" % [row["name"], int(row["score"]),
					"" if bool(row["reward_eligible"]) else "（AI補位，不計獎勵）",
					"（接管 %d 回合）" % int(row["takeover_rounds"])
					if int(row["takeover_rounds"]) > 0 else ""])
			var board: Dictionary = result["leaderboard"]
			if board.get("ok", false):
				lines.append(String(board["message"]))
			lines.append("MOCK 機甲副本紀錄：%d 場 %d 勝（獎勵防重複：同一場只領一次）" % [
				int(result["runs"]), int(result["wins"])])
			_label(_units_box, "\n".join(lines), 19)
			if _on_persist.is_valid():
				_on_persist.call()
		else:
			_label(_units_box, String(result["message"]), 19)
	_button(_actions_box, "再開一場 MOCK", _show_setup)
	_button(_actions_box, "排行榜（MOCK）", _show_leaderboard)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
