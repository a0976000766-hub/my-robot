extends CanvasLayer
## M5 多人副本 UI（本地 MOCK）：房間人數/模擬真人/AI 補位選擇、Boss 部位目標、
## 斷線模擬與 AI 接管、重連、貢獻結算。畫面全程明示 MOCK 非正式連線。

const Mock := preload("res://scripts/multiplayer/mock_dungeon_system.gd")

var _data: Dictionary
var _on_persist: Callable
var _root: PanelContainer
var _box: VBoxContainer
var _state: Dictionary = {}
var _room_size := 4
var _human_count := 2
var _selected_target := "part:shield_gen"
var _log_label: Label
var _units_box: VBoxContainer
var _actions_box: HBoxContainer
var _title: Label
var _settled := false

func setup(data: Dictionary, on_persist: Callable) -> void:
	_data = data
	_on_persist = on_persist
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.01, 0.05, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_root = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.05, 0.14, 1.0)
	style.border_color = Color(0.95, 0.6, 0.25)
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
	_title = _label(_box, "多人副本（M5・MOCK）", 28)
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
	_title.text = "多人副本（M5・MOCK 本地模擬，非正式連線）"
	_clear(_units_box)
	_clear(_actions_box)
	Mock.ensure_state(_data)
	var record: Dictionary = _data["mock_dungeon_record"]
	_label(_units_box, "⚠ MOCK：隊友為本機模擬真人/AI 補位，無伺服器連線；正式多人待主機決策。", 19)
	_label(_units_box, "信用點 %d・MOCK 副本 %d 場 %d 勝・Boss：%s（部位/弱點/三階段）" % [
		int(_data["credits_local"]), int(record["runs"]), int(record["wins"]),
		Mock.BOSS_NAME], 19)
	_label(_units_box, "房間人數（2-7 人，每人 1 台機器人）：", 20)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_units_box.add_child(row)
	for size in range(Mock.MIN_ROOM, Mock.MAX_ROOM + 1):
		var s: int = size
		var mark := "> " if s == _room_size else ""
		_button(row, "%s%d 人" % [mark, s], func() -> void:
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
	_label(_units_box, "AI 補位：%d 台" % (_room_size - _human_count), 19)
	_button(_actions_box, "建立 MOCK 房間出擊", _start)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
	_log_label.text = "先破護盾發生器再打核心弱點（150%）；Boss 70% 召喚無人機、35% 狂暴全體攻擊。戰鬥中可模擬斷線，AI 會接管。"

func _start() -> void:
	_state = Mock.create_room(_data, _room_size, _human_count)
	if not _state.get("ok", false):
		_log_label.text = String(_state.get("message", "無法建立房間"))
		return
	_selected_target = "part:shield_gen"
	Mock.run_ai_turns(_state)
	_refresh()

func _seat_text(s: Dictionary) -> String:
	var kind_text: String = {"local": "你", "sim_human": "模擬真人", "ai_fill": "AI補位"}[String(s["kind"])]
	var text := "%s［%s］生命 %d/%d 能量 %d 貢獻 %d" % [
		s["name"], kind_text, int(s["hp"]), int(s["max_hp"]), int(s["energy"]),
		Mock.contribution_score(s)]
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
	_title.text = "【MOCK】第 %d 回合 — %s 階段 %d" % [
		int(_state["round"]), Mock.BOSS_NAME, int(boss["phase"])]
	_label(_units_box, "⚠ MOCK 本地模擬（非連線）・房間 %d 人（模擬真人 %d・AI 補位 %d）" % [
		int(_state["room_size"]), int(_state["human_count"]),
		int(_state["ai_fill_count"])], 18)
	_label(_units_box, "隊伍：", 20)
	for s in _state["seats"]:
		_label(_units_box, "  " + _seat_text(s), 18)
	_label(_units_box, "Boss 生命 %d/%d（點選部位目標）：" % [
		int(boss["hp"]), int(boss["max_hp"])], 20)
	for part_id in ["shield_gen", "weapon", "core"]:
		var p: Dictionary = boss["parts"][part_id]
		var tid: String = "part:" + String(part_id)
		var mark := "> " if tid == _selected_target else ""
		var text := "%s%s 部位生命 %d/%d%s" % [mark, p["name"], int(p["hp"]),
			int(p["max_hp"]), "（已破壞）" if bool(p["destroyed"]) else ""]
		_button(_units_box, text, func() -> void:
			_selected_target = tid
			_refresh(), bool(p["destroyed"]) and part_id != "core")
	for m in _state["minions"]:
		if m["alive"]:
			var mid: String = m["id"]
			var mark2 := "> " if mid == _selected_target else ""
			_button(_units_box, "%s%s 生命 %d/%d" % [mark2, m["name"],
				int(m["hp"]), int(m["max_hp"])], func() -> void:
				_selected_target = mid
				_refresh())
	var log_lines: Array = _state["log"]
	_log_label.text = "\n".join(log_lines.slice(maxi(0, log_lines.size() - 14)))
	if _state["finished"]:
		_show_settlement()
		return
	var dc_row := HBoxContainer.new()
	dc_row.add_theme_constant_override("separation", 8)
	_units_box.add_child(dc_row)
	var local_seat := Mock.seat_by_id(_state, "seat_0")
	if bool(local_seat["connected"]):
		_button(dc_row, "模擬自己斷線（AI接管）", func() -> void:
			Mock.simulate_disconnect(_state, "seat_0")
			Mock.run_ai_turns(_state)
			_refresh())
	else:
		_button(dc_row, "自己重連", func() -> void:
			Mock.reconnect(_state, "seat_0")
			Mock.run_ai_turns(_state)
			_refresh())
	for s in _state["seats"]:
		if String(s["kind"]) == "sim_human":
			var sid: String = s["seat_id"]
			if bool(s["connected"]):
				_button(dc_row, "模擬%s斷線" % s["name"], func() -> void:
					Mock.simulate_disconnect(_state, sid)
					Mock.run_ai_turns(_state)
					_refresh())
			else:
				_button(dc_row, "%s重連" % s["name"], func() -> void:
					Mock.reconnect(_state, sid)
					Mock.run_ai_turns(_state)
					_refresh())
			break
	var cur := Mock.current_seat(_state)
	if cur.is_empty() or not Mock.is_local_controlled(cur):
		_label(_actions_box, "等待行動…（AI/模擬隊友行動中）", 19)
		return
	_label(_actions_box, "你的行動：", 19)
	_button(_actions_box, "攻擊", func() -> void:
		_act({"type": "attack", "target_id": _selected_target}))
	_button(_actions_box, "集中射擊（能量30）", func() -> void:
		_act({"type": "power_shot", "target_id": _selected_target}),
		int(cur["energy"]) < 30)
	_button(_actions_box, "修復隊友（能量35）", func() -> void:
		var weakest: Dictionary = {}
		for s in Mock.alive_seats(_state):
			if weakest.is_empty() or int(s["hp"]) < int(weakest["hp"]):
				weakest = s
		_act({"type": "repair", "target_id": String(weakest["seat_id"])}),
		int(cur["energy"]) < 35)
	_button(_actions_box, "護盾（能量25）", func() -> void:
		_act({"type": "shield"}), int(cur["energy"]) < 25)
	_button(_actions_box, "防禦", func() -> void: _act({"type": "defend"}))

func _act(action: Dictionary) -> void:
	var result := Mock.player_action(_state, action)
	if not result["ok"]:
		_log_label.text = String(result["message"]) + "\n" + _log_label.text
		return
	Mock.advance_after_player(_state)
	_refresh()

func _show_settlement() -> void:
	_title.text = "【MOCK】副本結算 — " + ("勝利" if _state["result"] == "victory" else "敗北")
	if not _settled:
		_settled = true
		var result := Mock.settle(_data, _state)
		if result["ok"]:
			var lines: Array[String] = []
			lines.append("你的獎勵：信用點 +%d（現有 %d）・合金 +%d・電路板 +%d・核心碎片 +%d" % [
				int(result["credits"]), int(result["credits_left"]),
				int(result["materials"]["alloy"]), int(result["materials"]["circuit"]),
				int(result["materials"]["core_shard"])])
			if String(result["drop"]) != "":
				lines.append(String(result["drop"]))
			lines.append("貢獻表（AI 補位不計獎勵）：")
			for row in (result["contribution_table"] as Array):
				lines.append("  %s 貢獻 %d%s%s" % [row["name"], int(row["score"]),
					"" if bool(row["reward_eligible"]) else "（AI補位，不計獎勵）",
					"（接管 %d 回合）" % int(row["takeover_rounds"])
					if int(row["takeover_rounds"]) > 0 else ""])
			lines.append("MOCK 副本紀錄：%d 場 %d 勝（獎勵防重複：同一場只領一次）" % [
				int(result["runs"]), int(result["wins"])])
			_label(_units_box, "\n".join(lines), 19)
			if _on_persist.is_valid():
				_on_persist.call()
		else:
			_label(_units_box, String(result["message"]), 19)
	_button(_actions_box, "再開一場 MOCK", _show_setup)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
