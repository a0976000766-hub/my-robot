extends Node3D
## M6 巨型機甲專用機庫：3D 機甲展示、製造流程（LOCKED→ASSEMBLING→ASSEMBLED→ACTIVE）、
## 專用模組製造/安裝、戰績、進入第三人稱即時戰鬥。狀態 LOCAL。

const MechSystem := preload("res://scripts/mech/mech_system.gd")
const MechBuilder := preload("res://scripts/mech/mech_builder.gd")
const Workshop := preload("res://scripts/workshop/workshop_system.gd")
const Art := preload("res://scripts/visual/art_kit.gd")

var _data: Dictionary
var _on_persist: Callable
var _on_enter_battle: Callable
var _on_close: Callable
var _mech_node: Node3D
var _camera: Camera3D
var _yaw := 0.5
var _box: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _dragging := false

func setup(data: Dictionary, on_persist: Callable, on_enter_battle: Callable,
		on_close: Callable) -> void:
	_data = data
	_on_persist = on_persist
	_on_enter_battle = on_enter_battle
	_on_close = on_close
	MechSystem.ensure_state(_data)
	_build_environment()
	_mech_node = MechBuilder.build_player_mech()
	_mech_node.position = Vector3(-1.6, 0, 0)
	add_child(_mech_node)
	_build_ui()
	_refresh()
	_update_camera()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.9)
	env.ambient_light_energy = 0.75
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.15
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-6, 7, -5)
	rim.light_color = Color(0.3, 0.7, 1.0)
	rim.light_energy = 2.0
	add_child(rim)
	# 專用機庫：大型展示台 + 背景支架柱
	var platform := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.2
	cyl.bottom_radius = 4.5
	cyl.height = 0.35
	platform.mesh = cyl
	platform.position = Vector3(-1.6, -0.18, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.12, 0.17, 0.26)
	pmat.metallic = 0.7
	pmat.roughness = 0.3
	pmat.emission_enabled = true
	pmat.emission = Color(0.1, 0.5, 0.95)
	pmat.emission_energy_multiplier = 0.4
	platform.material_override = pmat
	add_child(platform)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mi.mesh = plane
	floor_mi.position.y = -0.36
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.05, 0.07, 0.13)
	fmat.roughness = 0.9
	floor_mi.material_override = fmat
	add_child(floor_mi)
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.16, 0.22, 0.34)
	pillar_mat.metallic = 0.6
	pillar_mat.roughness = 0.4
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var pillar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 11, 0.5)
		pillar.mesh = bm
		pillar.position = Vector3(-1.6 + sin(ang) * 7.5, 5.1, cos(ang) * 7.5)
		pillar.material_override = pillar_mat
		add_child(pillar)
	# M8：全息環、地面格線、後牆與吊架燈
	var glow := Art.glow_mat(Color(0.2, 0.75, 1.0), 1.9)
	var accent := Art.glow_mat(Color(1.0, 0.6, 0.16), 1.5)
	Art.torus(self, 4.15, 4.42, Vector3(-1.6, 0.05, 0), glow)
	for i in 3:
		Art.torus(self, 4.7 - float(i) * 0.3, 4.84 - float(i) * 0.3,
			Vector3(-1.6, 1.2 + float(i) * 2.6, 0), glow if i != 1 else accent,
			Vector3(6 * (i - 1), 0, 4 * (1 - i)), "HoloRing")
	for i in range(-4, 5):
		Art.box(self, Vector3(40, 0.03, 0.09), Vector3(0, -0.34, float(i) * 4.0), glow)
		Art.box(self, Vector3(0.09, 0.03, 40), Vector3(float(i) * 4.0, -0.34, 0), glow)
	Art.box(self, Vector3(38, 17, 0.7), Vector3(0, 7.5, -14), pillar_mat)
	for i in range(-4, 5):
		Art.box(self, Vector3(0.18, 15, 0.18), Vector3(float(i) * 4.4, 7.5, -13.55), glow)
	Art.box(self, Vector3(34, 0.28, 0.22), Vector3(0, 13.8, -13.55), accent)
	for side in [-1.0, 1.0]:
		Art.box(self, Vector3(0.65, 13, 0.65), Vector3(-1.6 + side * 6.4, 6.2, -5.2), pillar_mat)
		Art.box(self, Vector3(4.4, 0.5, 0.6), Vector3(-1.6 + side * 4.4, 11.4, -5.2), pillar_mat, Vector3(0, 0, side * 6))
		Art.sphere(self, 0.26, Vector3(-1.6 + side * 2.6, 10.4, -5.2), glow, Vector3.ONE, "GantryLamp")
	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	_camera.current = true

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "巨型機甲專用機庫（M8 美術升級・LOCAL）"
	title.position = Vector2(24, 16)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	layer.add_child(title)
	var hint := Label.new()
	hint.text = "拖曳旋轉檢視機甲・橫向畫面體驗最佳"
	hint.position = Vector2(24, 58)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 17)
	layer.add_child(hint)
	_status = Label.new()
	_status.position = Vector2(24, -48)
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_theme_font_size_override("font_size", 19)
	layer.add_child(_status)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.16, 0.96)
	style.border_color = Color(0.3, 0.7, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	panel.offset_left = -452
	panel.offset_right = -16
	panel.offset_top = -330
	panel.offset_bottom = 330
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(408, 0)
	_box.add_theme_constant_override("separation", 7)
	scroll.add_child(_box)

func _refresh() -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var mech: Dictionary = _data["mech"]
	var state := String(mech["state"])
	_label("狀態：%s（%s）" % [MechSystem.STATE_NAMES[state], state], 22)
	_label("Mech ID：%s" % (String(mech["mech_id"]) if String(mech["mech_id"]) != "" else "尚未建立"), 17)
	_label("信用點 %d・合金 %d・電路板 %d・核心碎片 %d" % [
		int(_data["credits_local"]), int(_data["materials"]["alloy"]),
		int(_data["materials"]["circuit"]), int(_data["materials"]["core_shard"])], 17)
	var record: Dictionary = mech["record"]
	_label("戰績：%d 戰 %d 勝 %d 敗" % [int(record["battles"]),
		int(record["wins"]), int(record["losses"])], 17)
	# 改名
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	_box.add_child(name_row)
	_name_edit = LineEdit.new()
	_name_edit.text = String(mech["name"])
	_name_edit.custom_minimum_size = Vector2(240, 42)
	_name_edit.add_theme_font_size_override("font_size", 19)
	name_row.add_child(_name_edit)
	_button_in(name_row, "改名", _on_rename, 110)
	# 製造流程
	_label("— 製造流程 —", 20)
	match state:
		MechSystem.STATE_LOCKED:
			_label("解鎖製造取得基本藍圖（信用點 %d）。\n材料來自一般機器人副本與工坊。" % int(MechSystem.UNLOCK_COST["credits"]), 16)
			_button("解鎖製造（取得藍圖）", func() -> void:
				_apply(MechSystem.unlock_manufacturing(_data)))
		MechSystem.STATE_ASSEMBLING:
			var stage := int(mech["assembly_stage"])
			_label("組裝進度 %d/%d%s" % [stage, MechSystem.ASSEMBLY_STAGES.size(),
				"（第一步扣除材料：信用點 %d、合金 %d、電路板 %d、核心碎片 %d）" % [
					int(MechSystem.ASSEMBLY_COST["credits"]),
					int(MechSystem.ASSEMBLY_COST["materials"]["alloy"]),
					int(MechSystem.ASSEMBLY_COST["materials"]["circuit"]),
					int(MechSystem.ASSEMBLY_COST["materials"]["core_shard"])] if stage == 0 else ""], 16)
			var next_stage := MechSystem.ASSEMBLY_STAGES[mini(stage, MechSystem.ASSEMBLY_STAGES.size() - 1)]
			_button("推進組裝：%s" % next_stage, func() -> void:
				_apply(MechSystem.advance_assembly(_data)))
		MechSystem.STATE_ASSEMBLED:
			_label("組裝完成，啟動後可進入機甲戰鬥。", 16)
			_button("啟動巨型機甲", func() -> void:
				_apply(MechSystem.activate(_data)))
		MechSystem.STATE_ACTIVE:
			_button("出擊！機甲戰鬥（第三人稱即時）", func() -> void:
				_on_enter_battle.call())
	# 模組
	if state in [MechSystem.STATE_ASSEMBLED, MechSystem.STATE_ACTIVE]:
		var stats := MechSystem.mech_stats(_data)
		_label("— 專用模組 —\n生命 %d・能量 %d・攻擊 %d・防禦 %d・速度 %.1f" % [
			int(stats["hp"]), int(stats["energy"]), int(stats["atk"]),
			int(stats["def"]), float(stats["speed"])], 18)
		for slot in MechSystem.MODULE_SLOTS:
			var equipped := String((mech["modules"] as Dictionary).get(slot, ""))
			_label("%s：%s" % [MechSystem.MODULE_SLOTS[slot],
				String(MechSystem.MODULES[equipped]["name"]) if equipped != "" else "空"], 17)
			for mid in MechSystem.MODULES:
				var def: Dictionary = MechSystem.MODULES[mid]
				if String(def["slot"]) != slot or mid == equipped:
					continue
				var module_id: String = mid
				if (mech["owned_modules"] as Array).has(mid):
					_button("　換裝：%s" % def["name"], func() -> void:
						_apply(MechSystem.equip_module(_data, module_id)))
				else:
					_button("　製造：%s（%s）" % [def["name"], _cost_text(def["cost"])],
						func() -> void: _apply(MechSystem.craft_module(_data, module_id)))
	_button("返回基地機庫", func() -> void: _on_close.call())

func _cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	if int(cost.get("credits", 0)) > 0:
		parts.append("信用點 %d" % int(cost["credits"]))
	for m in (cost.get("materials", {}) as Dictionary):
		parts.append("%s %d" % [Workshop.MATERIALS[m]["name"], int(cost["materials"][m])])
	return "、".join(parts) if not parts.is_empty() else "免費"

func _apply(result: Dictionary) -> void:
	_status.text = String(result.get("message", ""))
	if bool(result.get("ok", false)):
		_on_persist.call()
	_refresh()

func _on_rename() -> void:
	_apply(MechSystem.rename_mech(_data, _name_edit.text))

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	_box.add_child(l)
	return l

func _button(text: String, cb: Callable) -> Button:
	return _button_in(_box, text, cb, 400)

func _button_in(parent: Control, text: String, cb: Callable, width: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _input(event: InputEvent) -> void:
	# 左半畫面拖曳旋轉（右側面板操作不誤觸）
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_dragging = mb.pressed and mb.position.x < get_viewport().get_visible_rect().size.x * 0.55
	elif event is InputEventMouseMotion and _dragging:
		_yaw -= (event as InputEventMouseMotion).relative.x * 0.008
		_update_camera()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_dragging = st.pressed and st.position.x < get_viewport().get_visible_rect().size.x * 0.55
	elif event is InputEventScreenDrag and _dragging:
		_yaw -= (event as InputEventScreenDrag).relative.x * 0.008
		_update_camera()

func _update_camera() -> void:
	var target := Vector3(-1.6, 3.4, 0)
	var offset := Vector3(sin(_yaw), 0.32, cos(_yaw)) * 13.5
	_camera.position = target + offset
	_camera.look_at(target, Vector3.UP)
