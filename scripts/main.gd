extends Node3D
## M4 基地/機庫（M2 裝備 + M3 策略戰鬥 + M4 工坊背包製造拆解成長補給）：3D 機器人展示、七部位換色、16+1 裝備槽穿脫相容檢查、背包、3D 外觀同步、本機存檔。
## 狀態標示：LOCAL（本機實際執行）；多人/正式付費 PENDING，本機測試鑽石不混入正式帳號。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const InputAbstraction := preload("res://scripts/input/input_abstraction.gd")
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")
const EquipVisuals := preload("res://scripts/robot/equipment_visuals.gd")
const BattleUI := preload("res://scripts/battle/battle_ui.gd")
const WorkshopUI := preload("res://scripts/workshop/workshop_ui.gd")
const MockDungeonUI := preload("res://scripts/multiplayer/mock_dungeon_ui.gd")
const MechHangar := preload("res://scripts/mech/mech_hangar.gd")
const MechBattle := preload("res://scripts/mech/mech_battle.gd")
const MechMockUI := preload("res://scripts/multiplayer/mech_mock_ui.gd")
const Art := preload("res://scripts/visual/art_kit.gd")
const Portraits := preload("res://scripts/visual/portraits.gd")
const WorkshopScene := preload("res://scripts/visual/workshop_scene.gd")

var _data: Dictionary
var _input_layer := InputAbstraction.new()
var _builder := RobotBuilder.new()
var _robot: Node3D
var _camera: Camera3D
var _yaw := 0.6
var _pitch := 0.52
var _zoom := 7.5
var _selected := "torso"
var _name_edit: LineEdit
var _status: Label
var _part_label: Label
var _buttons: Array[Button] = []
var _selected_slot := "slot_weapon_r"
var _panel: ScrollContainer
var _totals_label: Label
var _slot_box: VBoxContainer
var _inv_box: VBoxContainer
var _equip_info: Label
var _ui_layer: CanvasLayer
var _mech_mode := false
var _holo_rings: Array[Node3D] = []
var _anim_time := 0.0
var _gantry_lights: Array[OmniLight3D] = []
var _workshop: Dictionary = {}

func _ready() -> void:
	_data = SaveSystem.load_data()
	_yaw = float(_data.get("camera_yaw", 0.72))
	_zoom = float(_data.get("camera_zoom", 11.0))
	_build_environment()
	_robot = _builder.build(int(_data.get("robot_variant", 0)))
	add_child(_robot)
	_apply_saved_colors()
	EquipVisuals.sync(_builder, _data)
	_build_ui()
	_update_camera()
	_builder.highlight(_selected)
	_set_status("機庫就緒（LOCAL）")

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.025, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.62, 0.85)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.09, 0.17)
	env.fog_density = 0.012
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-4.5, 4.5, -4)
	rim.light_color = Color(0.3, 0.7, 1.0)
	rim.light_energy = 1.6
	rim.omni_range = 14.0
	add_child(rim)
	var warm := OmniLight3D.new()
	warm.position = Vector3(5, 3.2, 3.5)
	warm.light_color = Color(1.0, 0.62, 0.3)
	warm.light_energy = 0.85
	warm.omni_range = 12.0
	add_child(warm)
	var dark := Art.mat(Color(0.09, 0.11, 0.18), 0.65, 0.42)
	var panel := Art.mat(Color(0.13, 0.17, 0.27), 0.6, 0.38)
	var glow := Art.glow_mat(Color(0.2, 0.75, 1.0), 1.9)
	var accent := Art.glow_mat(Color(1.0, 0.6, 0.16), 1.5)
	# 地面與發光格線
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(56, 56)
	floor_mi.mesh = plane
	floor_mi.position.y = -0.27
	floor_mi.material_override = Art.mat(Color(0.045, 0.06, 0.11), 0.35, 0.75)
	add_child(floor_mi)
	for i in range(-4, 5):
		Art.box(self, Vector3(30, 0.02, 0.07), Vector3(0, -0.25, float(i) * 3.2), glow)
		Art.box(self, Vector3(0.07, 0.02, 30), Vector3(float(i) * 3.2, -0.25, 0), glow)
	# 展示台：雙層台座 + 旋轉全息環
	Art.cyl(self, 2.35, 2.6, 0.28, Vector3(0, -0.14, 0), panel)
	Art.torus(self, 2.28, 2.48, Vector3(0, 0.02, 0), glow)
	Art.cyl(self, 1.75, 1.95, 0.16, Vector3(0, 0.06, 0), dark)
	for i in 3:
		var ring := Node3D.new()
		ring.name = "HoloRing"
		ring.position = Vector3(0, 0.5 + float(i) * 1.35, 0)
		add_child(ring)
		Art.torus(ring, 2.55 - float(i) * 0.18, 2.68 - float(i) * 0.18,
			Vector3.ZERO, glow if i != 1 else accent, Vector3(7 * (i - 1), 0, 5 * (1 - i)))
		for j in 6:
			var ang := TAU * float(j) / 6.0
			Art.box(ring, Vector3(0.3, 0.07, 0.07),
				Vector3(sin(ang) * 2.62, 0, cos(ang) * 2.62), accent, Vector3(0, rad_to_deg(ang), 0))
		_holo_rings.append(ring)
	# 後牆面板、立柱燈帶、維修吊架
	Art.box(self, Vector3(30, 13, 0.6), Vector3(0, 5.6, -10.5), dark)
	for i in range(-3, 4):
		Art.box(self, Vector3(3.4, 9.5, 0.25), Vector3(float(i) * 4.1, 4.8, -10.1), panel)
		Art.box(self, Vector3(0.14, 9.5, 0.14), Vector3(float(i) * 4.1 + 1.85, 4.8, -9.95), glow)
		Art.box(self, Vector3(2.6, 0.16, 0.14), Vector3(float(i) * 4.1, 8.6, -9.95), accent)
	for side in [-1.0, 1.0]:
		Art.box(self, Vector3(0.7, 10.5, 0.7), Vector3(side * 5.4, 5.0, -4.6), panel)
		Art.box(self, Vector3(0.16, 10.5, 0.16), Vector3(side * 5.0, 5.0, -4.25), glow)
		Art.box(self, Vector3(3.6, 0.45, 0.55), Vector3(side * 3.8, 8.4, -4.6), dark, Vector3(0, 0, side * 7))
		Art.cyl(self, 0.09, 0.09, 2.4, Vector3(side * 2.35, 7.15, -4.6), dark)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(side * 2.35, 5.9, -4.2)
		lamp.light_color = Color(0.55, 0.85, 1.0)
		lamp.light_energy = 1.1
		lamp.omni_range = 8.0
		add_child(lamp)
		_gantry_lights.append(lamp)
		Art.sphere(self, 0.2, Vector3(side * 2.35, 5.95, -4.6), glow, Vector3.ONE, "GantryLamp")
		# 側邊貨櫃與能量罐
		Art.box(self, Vector3(2.4, 1.5, 1.4), Vector3(side * 7.2, 0.5, -1.5), panel, Vector3(0, side * 14, 0))
		Art.box(self, Vector3(2.45, 0.16, 1.45), Vector3(side * 7.2, 1.3, -1.5), accent, Vector3(0, side * 14, 0))
		Art.cyl(self, 0.55, 0.62, 2.3, Vector3(side * 8.1, 0.9, -4.2), dark)
		Art.torus(self, 0.58, 0.7, Vector3(side * 8.1, 1.7, -4.2), glow)
	# 漂浮微塵
	var dust := CPUParticles3D.new()
	dust.name = "HangarDust"
	dust.amount = 70
	dust.lifetime = 6.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(8, 4, 6)
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 35.0
	dust.initial_velocity_min = 0.12
	dust.initial_velocity_max = 0.4
	dust.gravity = Vector3.ZERO
	dust.scale_amount_min = 0.025
	dust.scale_amount_max = 0.07
	var dust_mesh := SphereMesh.new()
	dust_mesh.radius = 0.5
	dust_mesh.height = 1.0
	dust_mesh.material = Art.glow_mat(Color(0.55, 0.85, 1.0), 1.4)
	dust.mesh = dust_mesh
	dust.position = Vector3(0, 2.6, -2)
	add_child(dust)
	# M12 工坊場景（等角機庫：黃色吊臂/全息柱/維修台/貨櫃/藍色燈帶）
	_workshop = WorkshopScene.build(self)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)

## M8 待機演出：機器人呼吸浮動、核心脈動、全息環旋轉、吊架燈呼吸。
func _process(delta: float) -> void:
	_anim_time += delta
	if is_instance_valid(_robot):
		_robot.position.y = 0.14 + sin(_anim_time * 1.7) * 0.045
		_robot.rotation.y = sin(_anim_time * 0.35) * 0.1
		var core := _robot.find_child("CoreGlow", true, false) as MeshInstance3D
		if core:
			var pulse := 1.0 + sin(_anim_time * 3.2) * 0.14
			core.scale = Vector3(pulse, pulse, 0.55)
		var antenna := _robot.find_child("AntennaLight", true, false) as MeshInstance3D
		if antenna:
			antenna.visible = fmod(_anim_time, 1.6) < 1.15
	for i in _holo_rings.size():
		_holo_rings[i].rotation.y += delta * (0.35 if i % 2 == 0 else -0.25)
	for i in _gantry_lights.size():
		_gantry_lights[i].light_energy = 1.0 + sin(_anim_time * 2.0 + float(i) * PI) * 0.25
	# M12 工坊動畫：吊箱搖晃、全息人形旋轉、機械臂擺動焊接閃爍
	if not _workshop.is_empty():
		var hook := _workshop["hook"] as Node3D
		if is_instance_valid(hook):
			hook.rotation.z = sin(_anim_time * 0.8) * 0.05
			hook.rotation.x = cos(_anim_time * 0.63) * 0.035
		var holo := _workshop["holo_figure"] as Node3D
		if is_instance_valid(holo):
			holo.rotation.y += delta * 0.9
		var arm := _workshop["arm"] as Node3D
		if is_instance_valid(arm):
			arm.rotation.y = sin(_anim_time * 0.55) * 0.22
			var weld := arm.find_child("WeldLight", false, false) as OmniLight3D
			if weld:
				weld.light_energy = 1.1 + (0.9 if fmod(_anim_time * 7.0, 1.0) < 0.45 else 0.0)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	_ui_layer = layer
	add_child(layer)
	var title := _label(layer, "我的機器人 My Robot — 基地機庫工坊（M15 Tripo C型測試）", 30, Vector2(24, 16))
	title.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	_label(layer, "拖曳旋轉・滾輪/雙指縮放・方向鍵也可操作", 18, Vector2(24, 58))
	# 機器人名稱 + 存檔
	_name_edit = LineEdit.new()
	_name_edit.text = String(_data.get("robot_name", "初號機"))
	_name_edit.position = Vector2(24, 96)
	_name_edit.custom_minimum_size = Vector2(220, 44)
	_name_edit.add_theme_font_size_override("font_size", 22)
	layer.add_child(_name_edit)
	_button(layer, "儲存", Vector2(256, 96), _on_save)
	_button(layer, "重設視角", Vector2(24, 152), _on_reset_view)
	_button(layer, "外型切換", Vector2(24, 656), _on_toggle_variant)
	_button(layer, "開始戰鬥", Vector2(176, 152), open_battle)
	_button(layer, "工坊", Vector2(328, 152), open_workshop)
	_button(layer, "多人副本MOCK", Vector2(480, 152), open_mock_dungeon)
	_button(layer, "巨型機甲", Vector2(632, 152), open_mech_hangar)
	_button(layer, "機甲副本M7", Vector2(784, 152), open_mech_mock)
	# 七部位選取
	_part_label = _label(layer, "", 22, Vector2(24, 216))
	var y := 252.0
	for pid in SaveSystem.PART_IDS:
		var part_id: String = pid
		_button(layer, RobotBuilder.PART_NAMES[part_id], Vector2(24, y), func() -> void: _select_part(part_id))
		y += 52.0
	_button(layer, "換色", Vector2(24, y + 8), _on_cycle_color)
	_status = _label(layer, "", 18, Vector2(24, -40))
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.position = Vector2(24, -44)
	_refresh_part_label()
	_build_equip_panel(layer)

func _label(parent: Node, text: String, size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, pos: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.custom_minimum_size = Vector2(140, 44)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons.append(b)
	return b

func _input(event: InputEvent) -> void:
	if _mech_mode:
		return
	# 按鈕/輸入框上按下時不啟動拖曳旋轉
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var p := (event as InputEventMouseButton).position
		if _name_edit.get_global_rect().has_point(p):
			return
		for b in _buttons:
			if is_instance_valid(b) and b.get_global_rect().has_point(p):
				return
		if _panel and _panel.visible and _panel.get_global_rect().has_point(p):
			return
	for cmd in _input_layer.handle_event(event):
		if cmd["type"] == "rotate":
			var d: Vector2 = cmd["delta"]
			_yaw -= d.x * 0.008
			_pitch = clampf(_pitch + d.y * 0.005, 0.05, 1.2)
			_update_camera()
		elif cmd["type"] == "zoom":
			_zoom = clampf(_zoom * float(cmd["factor"]), 3.5, 14.0)
			_update_camera()

func _update_camera() -> void:
	var target := Vector3(0, 1.7, 0)
	var offset := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _zoom
	_camera.position = target + offset
	_camera.look_at(target, Vector3.UP)

func _select_part(part_id: String) -> void:
	_selected = part_id
	_builder.highlight(part_id)
	_refresh_part_label()

func _refresh_part_label() -> void:
	_part_label.text = "選取部位：" + String(RobotBuilder.PART_NAMES[_selected])

func _on_cycle_color() -> void:
	var cur := _builder.get_part_color(_selected)
	var idx := 0
	for i in RobotBuilder.COLOR_CYCLE.size():
		if RobotBuilder.COLOR_CYCLE[i].is_equal_approx(cur):
			idx = i + 1
			break
	var next: Color = RobotBuilder.COLOR_CYCLE[idx % RobotBuilder.COLOR_CYCLE.size()]
	_builder.set_part_color(_selected, next)
	_set_status(String(RobotBuilder.PART_NAMES[_selected]) + "已換色，按儲存保留")

func _apply_saved_colors() -> void:
	var colors: Dictionary = _data.get("part_colors", {})
	for pid in colors:
		var hex := String(colors[pid])
		if hex != "":
			_builder.set_part_color(pid, Color.html(hex))

func _on_save() -> void:
	_data["robot_name"] = _name_edit.text
	_data["camera_yaw"] = _yaw
	_data["camera_zoom"] = _zoom
	_data["robot_variant"] = _builder.variant
	var colors := {}
	for pid in SaveSystem.PART_IDS:
		colors[pid] = "#" + _builder.get_part_color(pid).to_html(false)
	_data["part_colors"] = colors
	var err := SaveSystem.save_data(_data)
	if err == OK:
		_set_status("已儲存（存檔版本 v%d）" % SaveSystem.SAVE_VERSION)
	else:
		_set_status("儲存失敗，錯誤碼 %d" % err)

func _on_reset_view() -> void:
	# M13 機庫展示：機器人為視覺焦點的近景角度（拖曳/縮放/方向鍵不變）
	_yaw = 0.45
	_pitch = 0.3
	_zoom = 9.6
	_update_camera()

func _on_toggle_variant() -> void:
	var colors := {}
	for pid in SaveSystem.PART_IDS:
		colors[pid] = _builder.get_part_color(pid)
	var next := (_builder.variant + 1) % 3
	remove_child(_robot)
	_robot.free()
	_robot = _builder.build(next)
	add_child(_robot)
	for pid in colors:
		_builder.set_part_color(pid, colors[pid])
	EquipVisuals.sync(_builder, _data)
	_builder.highlight(_selected)
	_data["robot_variant"] = next
	_set_status("已切換外型" + RobotBuilder.VARIANT_NAMES[next] + "，按儲存保留")

func _set_status(text: String) -> void:
	if _status:
		_status.text = text

# ---- M2 裝備面板（右側）：17 槽 + 背包，穿脫經相容檢查，成功後 3D 同步並自動存檔 ----

func _build_equip_panel(layer: CanvasLayer) -> void:
	var toggle := _button(layer, "裝備/背包", Vector2(-580, 16), func() -> void: _panel.visible = not _panel.visible)
	toggle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toggle.position = Vector2(-580, 16)
	_panel = ScrollContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_panel.offset_left = -392
	_panel.offset_right = -16
	_panel.offset_top = -300
	_panel.offset_bottom = 330
	layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(368, 0)
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	# M11 機庫立繪：主角機 + 駕駛員
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	box.add_child(prow)
	for pid in ["hero", "pilot"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		prow.add_child(col)
		col.add_child(Portraits.make_rect(pid, Vector2(158, 158)))
		_panel_label(col, Portraits.NAMES[pid], 16)
	_totals_label = _panel_label(box, "", 18)
	_panel_label(box, "裝備槽（16 基礎 + 肩掛）", 20)
	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 4)
	box.add_child(_slot_box)
	_equip_info = _panel_label(box, "", 17)
	_equip_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_button(box, "拆下選取槽裝備", _on_unequip)
	_panel_button(box, "解鎖肩掛槽（本機測試鑽石 50）", _on_unlock_shoulder)
	_panel_label(box, "背包（點裝備安裝）", 20)
	_inv_box = VBoxContainer.new()
	_inv_box.add_theme_constant_override("separation", 4)
	box.add_child(_inv_box)
	_panel_button(box, "領取暫存獎勵", _on_claim_pending)
	_refresh_equip_panel()

func _panel_label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l

func _panel_button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 42)
	b.add_theme_font_size_override("font_size", 17)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons.append(b)
	return b

func _clear_box(box: VBoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

func _refresh_equip_panel() -> void:
	if _slot_box == null:
		return
	var t := EquipSystem.totals(_data)
	_totals_label.text = "重量 %.0f/%.0f・能源 %.0f/%.0f・測試鑽石 %d" % [
		t["weight"], t["max_weight"], maxf(0.0, t["energy"]), t["max_energy"], int(_data["diamonds_local_test"])]
	_clear_box(_slot_box)
	for slot in Catalog.SLOTS:
		var slot_id: String = slot["id"]
		var inst_id := EquipSystem.equipped_instance(_data, slot_id)
		var text := String(slot["name"]) + "："
		if bool(slot.get("requires_unlock", false)) and not bool(_data["shoulder_unlocked"]):
			text += "未解鎖"
		elif inst_id == "":
			text += "空"
		else:
			text += _inst_text(inst_id)
		if slot_id == _selected_slot:
			text = "> " + text
		_panel_button(_slot_box, text, func() -> void: _select_slot(slot_id))
	_clear_box(_inv_box)
	_panel_label(_inv_box, "背包 %d/%d・暫存獎勵 %d" % [
		(_data["inventory"] as Array).size(), int(_data.get("inventory_capacity", EquipSystem.INVENTORY_CAPACITY)),
		(_data["pending_rewards"] as Array).size()], 16)
	for inst_id in (_data["inventory"] as Array):
		var id: String = inst_id
		_panel_button(_inv_box, _inst_text(id), func() -> void: _on_equip_from_inventory(id))
	_refresh_equip_info()

func _inst_text(inst_id: String) -> String:
	var inst := EquipSystem.instance_of(_data, inst_id)
	if inst.is_empty():
		return inst_id
	var def := Catalog.def_by_id(String(inst["def_id"]))
	var rarity: Dictionary = Catalog.RARITIES[String(def["rarity"])]
	var text := "%s（%s Lv%d）" % [def["name"], rarity["name"], int(def["level"])]
	if int(inst.get("ammo_max", 0)) > 0:
		text += " 彈藥%d/%d" % [int(inst["ammo"]), int(inst["ammo_max"])]
	if String(inst.get("bound_robot_id", "")) != "":
		text += " 已綁定"
	if bool(inst.get("paid", false)):
		text += " 付費"
	return text

func _refresh_equip_info() -> void:
	var slot := Catalog.slot_by_id(_selected_slot)
	var inst_id := EquipSystem.equipped_instance(_data, _selected_slot)
	var core_name := "擴充邏輯層" if String(slot["core"]) == "expansion" \
		else String(RobotBuilder.PART_NAMES[String(slot["core"])])
	var text := "選取槽：%s（掛載：%s）\n" % [slot["name"], core_name]
	if inst_id == "":
		text += "目前為空，從背包點同類型裝備安裝。"
	else:
		var def := Catalog.def_by_id(String(EquipSystem.instance_of(_data, inst_id)["def_id"]))
		text += "已裝：" + _inst_text(inst_id)
		text += "\n重量 %.0f・能源 %.0f・尺寸 %d" % [float(def["weight"]), float(def["energy"]), int(def["size"])]
	_equip_info.text = text

func _select_slot(slot_id: String) -> void:
	_selected_slot = slot_id
	var core := String(Catalog.slot_by_id(slot_id)["core"])
	if RobotBuilder.PART_NAMES.has(core):
		_select_part(core)
	_refresh_equip_panel()

func _on_equip_from_inventory(inst_id: String) -> void:
	var def := Catalog.def_by_id(String(EquipSystem.instance_of(_data, inst_id)["def_id"]))
	# 優先選取槽（類型相符），否則找第一個通過相容檢查的同類型槽；全不過顯示第一個錯誤原因。
	var candidates: Array[String] = []
	if String(Catalog.slot_by_id(_selected_slot)["type"]) == String(def["type"]):
		candidates.append(_selected_slot)
	for slot in Catalog.SLOTS:
		if String(slot["type"]) == String(def["type"]) and not candidates.has(slot["id"]):
			candidates.append(slot["id"])
	var first_error := {}
	for slot_id in candidates:
		var result := EquipSystem.equip(_data, inst_id, slot_id)
		if result["ok"]:
			_selected_slot = slot_id
			_after_equip_change("已安裝：" + _inst_text(inst_id))
			return
		if first_error.is_empty():
			first_error = result
	_set_status("無法安裝：" + String(first_error.get("message", "無相容裝備槽")))

func _on_unequip() -> void:
	var result := EquipSystem.unequip(_data, _selected_slot)
	if result["ok"]:
		_after_equip_change("已拆下回背包")
	else:
		_set_status(String(result["message"]))

func _on_unlock_shoulder() -> void:
	var result := EquipSystem.unlock_shoulder(_data)
	if result["ok"]:
		_after_equip_change("肩掛武器槽已解鎖（本機測試）")
	else:
		_set_status(String(result["message"]))

func _on_claim_pending() -> void:
	var result := EquipSystem.claim_pending(_data)
	_after_equip_change(String(result["message"]))

func _after_equip_change(message: String) -> void:
	EquipVisuals.sync(_builder, _data)
	_refresh_equip_panel()
	_persist()
	_set_status(message)

func _persist() -> void:
	_data["robot_name"] = _name_edit.text
	_data["camera_yaw"] = _yaw
	_data["camera_zoom"] = _zoom
	_data["robot_variant"] = _builder.variant
	var colors := {}
	for pid in SaveSystem.PART_IDS:
		colors[pid] = "#" + _builder.get_part_color(pid).to_html(false)
	_data["part_colors"] = colors
	SaveSystem.save_data(_data)

## M3：開啟策略戰鬥介面（LOCAL 單機）。
func open_battle() -> void:
	var ui := BattleUI.new()
	add_child(ui)
	ui.setup(_data, func() -> void:
		EquipVisuals.sync(_builder, _data)
		_refresh_equip_panel()
		_persist())


## M4：開啟工坊（背包/製造/拆解/成長/補給，LOCAL 單機）。
func open_workshop() -> void:
	var ui := WorkshopUI.new()
	add_child(ui)
	ui.setup(_data, func() -> void:
		EquipVisuals.sync(_builder, _data)
		_refresh_equip_panel()
		_persist())


## M5：開啟多人副本本地 MOCK（非正式連線，畫面明示 MOCK）。
func open_mock_dungeon() -> void:
	var ui := MockDungeonUI.new()
	add_child(ui)
	ui.setup(_data, func() -> void:
		EquipVisuals.sync(_builder, _data)
		_refresh_equip_panel()
		_persist())


## M6：開啟巨型機甲專用機庫（製造流程/模組/出擊，LOCAL 單機）。
func open_mech_hangar() -> void:
	_mech_mode = true
	_ui_layer.visible = false
	var hangar := MechHangar.new()
	add_child(hangar)
	hangar.setup(_data, _persist, func() -> void:
		hangar.queue_free()
		open_mech_battle(), func() -> void:
		hangar.queue_free()
		_mech_mode = false
		_ui_layer.visible = true
		_camera.current = true
		_refresh_equip_panel())


## M7：開啟機甲多人副本本地 MOCK + 排行榜（非正式連線，畫面明示 MOCK）。
func open_mech_mock() -> void:
	var ui := MechMockUI.new()
	add_child(ui)
	ui.setup(_data, func() -> void:
		EquipVisuals.sync(_builder, _data)
		_refresh_equip_panel()
		_persist())


## M6：第三人稱即時機甲戰鬥；結束/撤退回專用機庫。
func open_mech_battle() -> void:
	_mech_mode = true
	_ui_layer.visible = false
	var battle := MechBattle.new()
	add_child(battle)
	battle.setup(_data, _persist, func() -> void:
		battle.queue_free()
		open_mech_hangar())
