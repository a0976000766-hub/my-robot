extends CanvasLayer
## M3 戰鬥 UI：關卡/隊伍選擇、回合行動（攻擊/技能/防禦）、目標選取、戰鬥日誌、勝負結算。
## LOCAL 單機（AI 隊友為本機 AI，不冒充多人連線）。

const Battle := preload("res://scripts/battle/battle_system.gd")
const BattleStage := preload("res://scripts/battle/battle_stage3d.gd")
const Portraits := preload("res://scripts/visual/portraits.gd")

var _data: Dictionary
var _on_persist: Callable
var _root: PanelContainer
var _box: VBoxContainer
var _state: Dictionary = {}
var _stage_index := 0
var _team_size := 3
var _selected_target := ""
var _log_label: Label
var _units_box: VBoxContainer
var _actions_box: HBoxContainer
var _title: Label
var _stage: Node3D
var _move_mode := false
var _cutin_panel: PanelContainer
var _cutin_label: Label
var _cutin_bars: Label
var _cutin_portrait: TextureRect

func setup(data: Dictionary, on_persist: Callable) -> void:
	_data = data
	_on_persist = on_persist
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.22)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_root = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.14, 0.84)
	style.border_color = Color(0.25, 0.6, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	_root.add_theme_stylebox_override("panel", style)
	_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.offset_left = -440
	_root.offset_right = 440
	_root.offset_top = -302
	_root.offset_bottom = -10
	add_child(_root)
	var scroll := ScrollContainer.new()
	_root.add_child(scroll)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(842, 0)
	_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_box)
	_title = _label(_box, "策略戰鬥（M10 格子地圖・戰鬥特寫・LOCAL）", 28)
	_build_cutin()
	_units_box = VBoxContainer.new()
	_units_box.add_theme_constant_override("separation", 4)
	_box.add_child(_units_box)
	_actions_box = HBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 8)
	_box.add_child(_actions_box)
	_log_label = _label(_box, "", 17)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_show_setup()

## SRW式特寫覆蓋層：上方雙方HP/EN條、底部立繪+對話框（原創台詞）。
func _build_cutin() -> void:
	_cutin_bars = Label.new()
	_cutin_bars.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_cutin_bars.add_theme_font_size_override("font_size", 24)
	_cutin_bars.add_theme_color_override("font_shadow_color", Color.BLACK)
	_cutin_bars.visible = false
	add_child(_cutin_bars)
	_cutin_panel = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.06, 0.1, 0.92)
	st.border_color = Color(0.3, 0.85, 0.75)
	st.set_border_width_all(2)
	st.set_content_margin_all(14)
	_cutin_panel.add_theme_stylebox_override("panel", st)
	_cutin_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_cutin_panel.offset_left = 30; _cutin_panel.offset_right = -30
	_cutin_panel.offset_top = -172; _cutin_panel.offset_bottom = -18
	_cutin_panel.visible = false
	add_child(_cutin_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_cutin_panel.add_child(row)
	_cutin_portrait = Portraits.make_rect("pilot", Vector2(124, 124))
	row.add_child(_cutin_portrait)
	_cutin_label = Label.new()
	_cutin_label.add_theme_font_size_override("font_size", 26)
	_cutin_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cutin_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cutin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_cutin_label)

func _show_cutin(ev: Dictionary) -> void:
	var actor := Battle.unit_by_id(_state, String(ev["actor_id"]))
	var target := Battle.unit_by_id(_state, String(ev["target_id"]))
	if actor.is_empty():
		return
	_cutin_bars.text = "%s HP %d/%d EN %d        %s HP %d/%d EN %d" % [
		actor["name"], int(actor["hp"]), int(actor["max_hp"]), int(actor["energy"]),
		target.get("name", ""), int(target.get("hp", 0)), int(target.get("max_hp", 1)), int(target.get("energy", 0))]
	_cutin_bars.visible = true
	var pid := Portraits.portrait_id_for_unit(actor)
	_cutin_portrait.texture = Portraits.texture(pid)
	_cutin_portrait.name = "Portrait_" + pid
	var dmg_text := "MISS" if bool(ev.get("miss", false)) else str(int(ev["damage"]))
	_cutin_label.text = "【%s】%s\n傷害 %s%s" % [actor["name"], String(ev.get("dialogue", "")),
		dmg_text, "（暴擊）" if bool(ev.get("crit", false)) else ""]
	_cutin_panel.visible = true
	get_tree().create_timer(1.8).timeout.connect(func() -> void:
		if is_instance_valid(_cutin_panel):
			_cutin_panel.visible = false
			_cutin_bars.visible = false)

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
	if is_instance_valid(_stage):
		_stage.queue_free()
		_stage = null
	_state = {}
	_title.text = "策略戰鬥（M10 格子地圖・LOCAL，AI 隊友非多人連線）"
	_clear(_units_box)
	_clear(_actions_box)
	Battle.ensure_battle_state(_data)
	var record: Dictionary = _data["battle_record"]
	_label(_units_box, "信用點 %d・戰績 %d 勝 %d 敗・隊伍最多 5 台" % [
		int(_data["credits_local"]), int(record["wins"]), int(record["losses"])], 19)
	_label(_units_box, "選擇關卡：", 20)
	for i in Battle.STAGES.size():
		var idx := i
		var stage: Dictionary = Battle.STAGES[i]
		var mark := "> " if idx == _stage_index else ""
		_button(_units_box, "%s關卡 %d：%s（敵人 %d・獎勵 %d 信用點）" % [
			mark, i + 1, stage["name"], (stage["enemies"] as Array).size(), int(stage["credits"])],
			func() -> void: _stage_index = idx; _show_setup())
	_label(_units_box, "隊伍規模（玩家機器人 + 本機 AI 隊友）：", 20)
	for size in [1, 3, 5]:
		var s: int = size
		var mark2 := "> " if s == _team_size else ""
		_button(_units_box, "%s%d 台出擊" % [mark2, s], func() -> void: _team_size = s; _show_setup())
	_button(_actions_box, "開始戰鬥", _start)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
	_log_label.text = "裝備數值會影響攻擊/防禦/速度/命中；史詩以上武器消耗彈藥，戰後以信用點補給。"

func _start() -> void:
	var allies: Array = [Battle.make_player_unit(_data)]
	for i in _team_size - 1:
		allies.append(Battle.make_ally_unit(i))
	_state = Battle.start_battle(allies, Battle.make_enemy_units(_stage_index), _stage_index)
	if not _state.get("ok", false):
		_log_label.text = String(_state.get("message", "無法開始"))
		return
	Battle.run_ai_turns(_state)
	_stage = BattleStage.new()
	get_parent().add_child(_stage)
	_stage.setup(_state)
	var hangar_robot := get_parent().get_node_or_null("Robot")
	if hangar_robot:
		hangar_robot.visible = false
	var main_ui = get_parent().get("_ui_layer")
	if main_ui is CanvasLayer:
		(main_ui as CanvasLayer).visible = false
	for ring in get_parent().get("_holo_rings"):
		(ring as Node3D).visible = false
	_refresh_battle()

func _unit_text(u: Dictionary) -> String:
	var text := "%s (%d,%d)%s 生命 %d/%d 能量 %d" % [u["name"], (u["pos"] as Vector2i).x, (u["pos"] as Vector2i).y,
		Battle.TERRAIN[Battle.terrain_at(u["pos"])]["name"], int(u["hp"]), int(u["max_hp"]), int(u["energy"])]
	if int(u["shield"]) > 0:
		text += " 護盾 %d" % int(u["shield"])
	if not u["alive"]:
		text += "（擊破）"
	for entry in (u["weapon_ammo"] as Array):
		text += " %s彈藥 %d/%d" % [entry["name"], int(entry["ammo"]), int(entry["ammo_max"])]
	return text

func _refresh_battle() -> void:
	if is_instance_valid(_stage):
		_stage.sync_state(_state)
	_clear(_units_box)
	_clear(_actions_box)
	if _state.is_empty():
		return
	_title.text = "第 %d 回合 — %s" % [int(_state["round"]), Battle.STAGES[_stage_index]["name"]]
	_label(_units_box, "我方：", 20)
	for u in Battle.alive_units(_state, "ally") + _dead_units("ally"):
		_label(_units_box, "  " + _unit_text(u), 18)
	_label(_units_box, "敵方（點選目標）：", 20)
	var foes := Battle.alive_units(_state, "enemy")
	if _selected_target == "" or Battle.unit_by_id(_state, _selected_target).is_empty() \
			or not Battle.unit_by_id(_state, _selected_target)["alive"]:
		_selected_target = String(foes[0]["id"]) if not foes.is_empty() else ""
	for u in foes + _dead_units("enemy"):
		var uid: String = u["id"]
		var mark := "> " if uid == _selected_target else ""
		_button(_units_box, mark + _unit_text(u), func() -> void: _selected_target = uid; _refresh_battle(),
			not u["alive"])
	var log_lines: Array = _state["log"]
	_log_label.text = "\n".join(log_lines.slice(maxi(0, log_lines.size() - 14)))
	if _state["finished"]:
		_show_settlement()
		return
	var cur := Battle.current_unit(_state)
	if cur.is_empty() or bool(cur["ai"]):
		_label(_actions_box, "等待行動…", 19)
		return
	_label(_actions_box, "%s 行動（移動力 %d・射程 %d-%d）：" % [cur["name"], int(cur["move_pts"]), Battle.ATTACK_RANGE.x, Battle.ATTACK_RANGE.y], 19)
	_button(_actions_box, "移動" if not _move_mode else "取消移動", func() -> void:
		_move_mode = not _move_mode
		if is_instance_valid(_stage):
			if _move_mode:
				_stage.show_highlights(Battle.reachable_cells(_state, cur), Color(0.3, 0.7, 1.0))
			else:
				_stage.clear_highlights()
		_refresh_battle(), bool(cur["moved"]))
	if _move_mode:
		for cell in Battle.reachable_cells(_state, cur):
			var c: Vector2i = cell
			_button(_units_box, "移動到 (%d,%d) %s" % [c.x, c.y, Battle.TERRAIN[Battle.terrain_at(c)]["name"]],
				func() -> void:
					var r := Battle.player_action(_state, {"type": "move", "cell": c})
					_move_mode = false
					if is_instance_valid(_stage):
						_stage.clear_highlights()
					if not r["ok"]:
						_log_label.text = String(r["message"])
					_refresh_battle())
	_button(_actions_box, "攻擊", func() -> void: _act({"type": "attack", "target_id": _selected_target}))
	for skill_id in (cur["skills"] as Array):
		var sid: String = skill_id
		var s: Dictionary = Battle.SKILLS[sid]
		var cd := int((cur["cooldowns"] as Dictionary).get(sid, 0))
		var text := "%s（能量 %d）" % [s["name"], int(s["cost"])]
		if cd > 0:
			text += " 冷卻 %d" % cd
		_button(_actions_box, text, func() -> void: _act_skill(sid, cur),
			int(cur["energy"]) < int(s["cost"]) or cd > 0)
	_button(_actions_box, "防禦", func() -> void: _act({"type": "defend"}))

func _dead_units(side: String) -> Array:
	var out: Array = []
	for u in _state["units"]:
		if u["side"] == side and not u["alive"]:
			out.append(u)
	return out

func _act_skill(skill_id: String, cur: Dictionary) -> void:
	var target := _selected_target
	var kind := String(Battle.SKILLS[skill_id]["target"])
	if kind == "self":
		target = String(cur["id"])
	elif kind == "ally":
		var weakest: Dictionary = {}
		for u in Battle.alive_units(_state, "ally"):
			if weakest.is_empty() or int(u["hp"]) < int(weakest["hp"]):
				weakest = u
		target = String(weakest["id"])
	elif kind == "all_enemies":
		target = ""
	_act({"type": "skill", "skill_id": skill_id, "target_id": target})

func _act(action: Dictionary) -> void:
	var actor := Battle.current_unit(_state)
	var hp_before := {}
	for u in _state["units"]:
		hp_before[String(u["id"])] = int(u["hp"])
	var result := Battle.player_action(_state, action)
	if not result["ok"]:
		_log_label.text = String(result["message"]) + "\n" + _log_label.text
		return
	var ev_count := (_state["events"] as Array).size()
	Battle.advance_after_player(_state)
	if is_instance_valid(_stage) and not actor.is_empty():
		var target_id := String(action.get("target_id", ""))
		if target_id == "":
			target_id = _selected_target
		var kind := "attack"
		if String(action.get("type", "")) == "skill":
			var target_kind := String(Battle.SKILLS[String(action["skill_id"])]["target"])
			if target_kind == "ally":
				kind = "heal"
			elif target_kind == "self":
				kind = "shield"
		var after := Battle.unit_by_id(_state, target_id)
		var diff := 0
		if not after.is_empty() and hp_before.has(target_id):
			diff = absi(int(hp_before[target_id]) - int(after["hp"]))
		_stage.play_cutin(String(actor["id"]), target_id, diff, kind)
		var evs: Array = _state["events"]
		if evs.size() > ev_count:
			_show_cutin(evs[ev_count])
	_refresh_battle()

func _exit_tree() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	var parent := get_parent()
	if parent:
		var hangar_robot := parent.get_node_or_null("Robot")
		if hangar_robot:
			hangar_robot.visible = true
		var main_ui = parent.get("_ui_layer")
		if main_ui is CanvasLayer:
			(main_ui as CanvasLayer).visible = true
		for ring in parent.get("_holo_rings"):
			(ring as Node3D).visible = true
		var cam = parent.get("_camera")
		if cam is Camera3D:
			(cam as Camera3D).current = true

func _show_settlement() -> void:
	var result := Battle.settle(_data, _state)
	_title.text = "戰鬥結算 — " + ("勝利" if _state["result"] == "victory" else "敗北")
	if result["ok"]:
		var lines: Array[String] = []
		lines.append("獎勵信用點 +%d（現有 %d）" % [int(result["credits"]), int(result["credits_left"])])
		if String(result["drop"]) != "":
			lines.append(String(result["drop"]))
		for line in (result["resupply_lines"] as Array):
			lines.append("補給：" + String(line))
		lines.append("補給費用 %d 信用點・戰績 %d 勝 %d 敗" % [
			int(result["resupply_cost"]), int(result["wins"]), int(result["losses"])])
		_label(_units_box, "\n".join(lines), 19)
		if _on_persist.is_valid():
			_on_persist.call()
	else:
		_label(_units_box, String(result["message"]), 19)
	_button(_actions_box, "再戰一場", _show_setup)
	_button(_actions_box, "返回機庫", func() -> void: queue_free())
