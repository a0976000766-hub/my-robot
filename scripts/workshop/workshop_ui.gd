extends CanvasLayer
## M4 工坊 UI：背包管理（排序/篩選/鎖定/擴充/批次拆解）、製造、拆解、升級/詞條重鑄、補給站、交易紀錄。
## LOCAL 本機；正式交易由伺服器管理 PENDING。

const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const Workshop := preload("res://scripts/workshop/workshop_system.gd")

var _data: Dictionary
var _on_persist: Callable
var _box: VBoxContainer
var _title: Label
var _status: Label
var _selected_inst := ""
var _sort_by := "rarity"
var _filter_rarity := "common"

func setup(data: Dictionary, on_persist: Callable) -> void:
	_data = data
	_on_persist = on_persist
	Workshop.ensure_state(_data)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.05, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var root := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.14, 1.0)
	style.border_color = Color(0.95, 0.6, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	root.add_theme_stylebox_override("panel", style)
	root.set_anchors_preset(Control.PRESET_CENTER)
	root.offset_left = -470
	root.offset_right = 470
	root.offset_top = -330
	root.offset_bottom = 330
	add_child(root)
	var scroll := ScrollContainer.new()
	root.add_child(scroll)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(912, 0)
	_box.add_theme_constant_override("separation", 7)
	scroll.add_child(_box)
	_refresh()

func _label(text: String, size: int = 18) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	_box.add_child(l)
	return l

func _button(text: String, cb: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 18)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = disabled
	b.pressed.connect(cb)
	_box.add_child(b)
	return b

func _inst_text(inst_id: String) -> String:
	var inst := EquipSystem.instance_of(_data, inst_id)
	if inst.is_empty():
		return inst_id
	var def := Catalog.def_by_id(String(inst["def_id"]))
	var rarity: Dictionary = Catalog.RARITIES[String(def["rarity"])]
	var text := "%s（%s Lv%d）" % [def["name"], rarity["name"], Workshop.inst_level(_data, inst_id)]
	if bool(inst.get("locked", false)):
		text += " 鎖定"
	if bool(inst.get("paid", false)):
		text += " 付費"
	if int(inst.get("ammo_max", 0)) > 0:
		text += " 彈藥%d/%d" % [int(inst["ammo"]), int(inst["ammo_max"])]
	var affixes: Array = inst.get("affixes", [])
	if not affixes.is_empty():
		var parts: Array[String] = []
		for a in affixes:
			parts.append("%s+%d%s" % [a["stat"], int(a["value"]), "（鎖）" if bool(a.get("locked", false)) else ""])
		text += " 詞條：" + "、".join(parts)
	return text

func _materials_text(materials: Dictionary) -> String:
	var parts: Array[String] = []
	for m in materials:
		parts.append("%s %d" % [Workshop.MATERIALS[m]["name"], int(materials[m])])
	return "、".join(parts) if not parts.is_empty() else "無"

func _act(result: Dictionary) -> void:
	if _on_persist.is_valid():
		_on_persist.call()
	_refresh()
	_status.text = String(result.get("message", ""))

func _refresh() -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	Workshop.ensure_state(_data)
	_title = _label("工坊（M4・LOCAL）背包製造拆解成長補給", 28)
	var mats: Dictionary = _data["materials"]
	_label("信用點 %d・合金 %d・電路板 %d・核心碎片 %d・背包 %d/%d・暫存獎勵 %d" % [
		int(_data["credits_local"]), int(mats["alloy"]), int(mats["circuit"]),
		int(mats["core_shard"]), (_data["inventory"] as Array).size(),
		int(_data["inventory_capacity"]), (_data["pending_rewards"] as Array).size()], 19)
	_status = _label("", 18)

	_label("— 背包管理（點選裝備後操作）—", 21)
	var sort_names := {"rarity": "稀有度", "level": "等級", "name": "名稱"}
	for key in sort_names:
		var k: String = key
		_button("%s依%s排序" % ["> " if _sort_by == k else "", sort_names[k]],
			func() -> void: _sort_by = k; _refresh())
	for rarity in Catalog.RARITY_ORDER:
		var r: String = rarity
		_button("%s只看%s以上" % ["> " if _filter_rarity == r else "",
			Catalog.RARITIES[r]["name"]],
			func() -> void: _filter_rarity = r; _refresh())
	var ids := Workshop.query_inventory(_data,
		{"sort": _sort_by, "min_rarity": _filter_rarity})
	if ids.is_empty():
		_label("（此篩選下背包為空）")
	for inst_id in ids:
		var id: String = inst_id
		_button(("> " if id == _selected_inst else "") + _inst_text(id),
			func() -> void: _selected_inst = id; _refresh())
	if _selected_inst != "" and not EquipSystem.instance_of(_data, _selected_inst).is_empty():
		var sel := _selected_inst
		_label("選取：" + _inst_text(sel), 19)
		_button("鎖定/解除鎖定（防誤拆解）", func() -> void: _act(Workshop.toggle_lock(_data, sel)))
		var up := Workshop.upgrade_cost(_data, sel)
		_button("升級（信用點 %d、%s）" % [int(up["credits"]), _materials_text(up["materials"])],
			func() -> void: _act(Workshop.upgrade(_data, sel)))
		_button("詞條重鑄（鎖定詞條保留）",
			func() -> void: _act(Workshop.reroll_affixes(_data, sel)))
		var affixes: Array = EquipSystem.instance_of(_data, sel).get("affixes", [])
		for i in affixes.size():
			var idx := i
			_button("詞條 %d：%s+%d %s（點切換鎖定）" % [i + 1, affixes[i]["stat"],
				int(affixes[i]["value"]), "已鎖" if bool(affixes[i].get("locked", false)) else "未鎖"],
				func() -> void: _act(Workshop.toggle_affix_lock(_data, sel, idx)))
		var y := Workshop.dismantle_yield(_data, sel)
		_button("拆解回收（信用點 %d、%s）" % [int(y["credits"]), _materials_text(y["materials"])],
			func() -> void:
				var r := Workshop.dismantle(_data, sel)
				if r["ok"]:
					_selected_inst = ""
				_act(r))
	_button("批次拆解稀有以下未鎖定裝備",
		func() -> void: _act(Workshop.dismantle_batch(_data, "rare")))
	_button("擴充背包 +%d（信用點 %d，上限 %d）" % [
		Workshop.CAPACITY_STEP, Workshop.CAPACITY_COST, Workshop.CAPACITY_MAX],
		func() -> void: _act(Workshop.expand_capacity(_data)))
	_button("領取暫存獎勵", func() -> void: _act(EquipSystem.claim_pending(_data)))

	_label("— 製造配方（產出帶隨機詞條）—", 21)
	for recipe in Workshop.RECIPES:
		var rid: String = recipe["id"]
		var def := Catalog.def_by_id(String(recipe["def_id"]))
		_button("製造 %s（%s Lv%d）信用點 %d、%s" % [def["name"],
			Catalog.RARITIES[String(def["rarity"])]["name"], int(def["level"]),
			int(recipe["credits"]), _materials_text(recipe["materials"])],
			func() -> void: _act(Workshop.craft(_data, rid)))

	_label("— 補給站 —", 21)
	var supply := Workshop.supply_status(_data)
	_label("彈藥缺 %d 發（補滿 %d 信用點）・耐久缺 %d 點（修滿 %d 信用點）" % [
		int(supply["ammo_missing"]), int(supply["ammo_cost"]),
		int(supply["repair_missing"]), int(supply["repair_cost"])])
	_button("補給全部彈藥（不足部分補充）",
		func() -> void: _act(Workshop.resupply_ammo(_data)))
	_button("維修全部耐久", func() -> void: _act(Workshop.repair_all(_data)))
	for m in Workshop.MATERIALS:
		var mid: String = m
		_button("購買 %s x10（信用點 %d）" % [Workshop.MATERIALS[mid]["name"],
			int(Workshop.MATERIALS[mid]["buy_price"]) * 10],
			func() -> void: _act(Workshop.buy_material(_data, mid, 10)))

	_label("— 最近交易（Transaction 防重複）—", 21)
	var txs: Array = _data["transactions"]
	if txs.is_empty():
		_label("（尚無交易）")
	for tx in txs.slice(maxi(0, txs.size() - 8)):
		_label("%s・%s・%s" % [tx["id"], tx["type"], tx["detail"]], 16)
	_button("返回機庫", func() -> void: queue_free())
