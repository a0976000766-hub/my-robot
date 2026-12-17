extends Node3D
## M6 巨型機甲第三人稱 3D 即時戰鬥：虛擬搖桿/鍵盤移動、近戰/射擊/技能/閃避、
## Boss 場景（要塞巨獸・泰坦：追擊/近戰/射擊/階段2震擊）、勝負結算。
## 數值判定在 mech_system（可測試），本場景負責移動、AI 節奏與演出。狀態 LOCAL 單機。

const MechSystem := preload("res://scripts/mech/mech_system.gd")
const MechBuilder := preload("res://scripts/mech/mech_builder.gd")
const Art := preload("res://scripts/visual/art_kit.gd")

const ARENA_RADIUS := 26.0
const MELEE_RANGE := 9.0
const SKILL_RANGE := 15.0

var _data: Dictionary
var _on_persist: Callable
var _on_exit: Callable
var _state: Dictionary = {}
var _player: Node3D
var _boss: Node3D
var _camera: Camera3D
var _cam_yaw := 0.0
var _joy_vector := Vector2.ZERO
var _joy_touch := -1
var _joy_center := Vector2(150, -170)
var _joy_knob: Panel
var _joy_base: Panel
var _buttons: Array[Button] = []
var _boss_hp_bar: ColorRect
var _player_hp_bar: ColorRect
var _energy_bar: ColorRect
var _hud_label: Label
var _log_label: Label
var _result_panel: PanelContainer
var _result_label: Label
var _projectiles: Array = []
var _melee_cd := 0.0
var _ranged_cd := 0.0
var _skill_cd := 0.0
var _dodge_time := 0.0
var _dodge_dir := Vector3.ZERO
var _boss_melee_cd := 1.2
var _boss_ranged_cd := 3.0
var _boss_slam_cd := 5.0
var _slam_telegraph := 0.0
var _slam_ring: MeshInstance3D
var _settled := false
var _time := 0.0
var _shake := 0.0

func setup(data: Dictionary, on_persist: Callable, on_exit: Callable) -> void:
	_data = data
	_on_persist = on_persist
	_on_exit = on_exit
	_state = MechSystem.create_battle(_data)
	_build_arena()
	_player = MechBuilder.build_player_mech()
	_player.position = Vector3(0, 0, 12)
	_player.rotation.y = PI # 面向 Boss（-Z）
	add_child(_player)
	_boss = MechBuilder.build_boss_mech()
	_boss.position = Vector3(4.5, 0, -9)
	_boss.rotation.y = 0.0 # 面向玩家（+Z）
	add_child(_boss)
	_build_hud()
	_update_camera(1.0)
	_refresh_hud()
	_log("要塞巨獸・泰坦出現！接近後近戰，或以磁軌炮射擊。")

func _build_arena() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.04, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.85)
	env.ambient_light_energy = 0.7
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	floor_mi.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.09, 0.10, 0.16)
	fmat.roughness = 0.85
	floor_mi.material_override = fmat
	add_child(floor_mi)
	# 競技場邊界光環
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = ARENA_RADIUS - 0.25
	torus.outer_radius = ARENA_RADIUS + 0.25
	ring.mesh = torus
	ring.position.y = 0.15
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.2, 0.7, 1.0)
	rmat.emission_enabled = true
	rmat.emission = Color(0.15, 0.6, 1.0)
	rmat.emission_energy_multiplier = 1.6
	ring.material_override = rmat
	add_child(ring)
	# 要塞場景柱體與殘骸
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.18, 0.20, 0.30)
	pillar_mat.metallic = 0.55
	pillar_mat.roughness = 0.45
	for i in 8:
		var ang := TAU * float(i) / 8.0 + 0.4
		var pillar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.2, 13.0 + float(i % 3) * 2.5, 2.2)
		pillar.mesh = bm
		pillar.position = Vector3(sin(ang) * 31.0, bm.size.y * 0.5 - 0.5, cos(ang) * 31.0)
		pillar.material_override = pillar_mat
		add_child(pillar)
	# 震擊預警圈（平時隱藏）
	_slam_ring = MeshInstance3D.new()
	var slam_torus := TorusMesh.new()
	slam_torus.inner_radius = 8.6
	slam_torus.outer_radius = 9.4
	_slam_ring.mesh = slam_torus
	_slam_ring.position.y = 0.2
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.3, 0.1)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.25, 0.05)
	smat.emission_energy_multiplier = 2.2
	_slam_ring.material_override = smat
	_slam_ring.visible = false
	add_child(_slam_ring)
	# M8 競技場地面格線與後牆燈帶
	var grid_mat := Art.glow_mat(Color(0.18, 0.6, 0.95), 1.2)
	for i in range(-4, 5):
		Art.box(self, Vector3(52, 0.03, 0.09), Vector3(0, 0.02, float(i) * 6.0), grid_mat)
		Art.box(self, Vector3(0.09, 0.03, 52), Vector3(float(i) * 6.0, 0.02, 0), grid_mat)
	Art.box(self, Vector3(64, 20, 0.8), Vector3(0, 9, -36), pillar_mat)
	for i in range(-4, 5):
		Art.box(self, Vector3(0.22, 18, 0.22), Vector3(float(i) * 7.0, 9, -35.4), grid_mat)
	Art.box(self, Vector3(56, 0.3, 0.25), Vector3(0, 15.5, -35.4), Art.glow_mat(Color(1.0, 0.45, 0.18), 1.6))
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	_camera.current = true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# Boss 血條（頂部）
	var boss_title := _hud_text(layer, "要塞巨獸・泰坦", 24, Vector2(-200, 14), true)
	boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_title.custom_minimum_size = Vector2(400, 34)
	_bar_bg(layer, Vector2(-320, 52), Vector2(640, 22), true)
	_boss_hp_bar = _bar_fg(layer, Vector2(-318, 54), Vector2(636, 18), Color(0.95, 0.25, 0.2), true)
	_hud_label = _hud_text(layer, "", 19, Vector2(24, 14), false)
	_log_label = _hud_text(layer, "", 18, Vector2(-360, 84), true)
	_log_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log_label.custom_minimum_size = Vector2(720, 30)
	# 玩家血條/能量條（左下，搖桿上方）
	_bar_bg(layer, Vector2(36, -292), Vector2(320, 20), false, true)
	_player_hp_bar = _bar_fg(layer, Vector2(38, -290), Vector2(316, 16), Color(0.25, 0.9, 0.45), false, true)
	_bar_bg(layer, Vector2(36, -264), Vector2(320, 16), false, true)
	_energy_bar = _bar_fg(layer, Vector2(38, -262), Vector2(316, 12), Color(0.25, 0.75, 1.0), false, true)
	# 虛擬搖桿（左下，mouse_filter IGNORE 由 _input 接收觸控，避免 Control 吃掉觸控）
	_joy_base = Panel.new()
	var base_style := StyleBoxFlat.new()
	base_style.bg_color = Color(1, 1, 1, 0.14)
	base_style.set_corner_radius_all(85)
	_joy_base.add_theme_stylebox_override("panel", base_style)
	_joy_base.size = Vector2(170, 170)
	_joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.position = Vector2(65, -255)
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_joy_base)
	_joy_knob = Panel.new()
	var knob_style := StyleBoxFlat.new()
	knob_style.bg_color = Color(0.5, 0.85, 1.0, 0.55)
	knob_style.set_corner_radius_all(36)
	_joy_knob.add_theme_stylebox_override("panel", knob_style)
	_joy_knob.size = Vector2(72, 72)
	_joy_knob.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_knob.position = Vector2(114, -206)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_joy_knob)
	# 戰鬥按鈕（右下大按鈕）
	_action_button(layer, "近戰", Vector2(-300, -190), func() -> void: _player_attack("melee"))
	_action_button(layer, "射擊", Vector2(-170, -190), func() -> void: _player_attack("ranged"))
	_action_button(layer, "技能", Vector2(-300, -110), func() -> void: _player_attack("skill"))
	_action_button(layer, "閃避", Vector2(-170, -110), _player_dodge)
	_action_button(layer, "撤退", Vector2(-150, 14), func() -> void: _on_exit.call(), true)
	var hint := _hud_text(layer, "WASD/搖桿移動・J近戰・K射擊・L技能・空白鍵閃避", 16, Vector2(24, 122), false)
	hint.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	# 結算面板
	_result_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.16, 0.97)
	style.border_color = Color(0.4, 0.85, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(22)
	_result_panel.add_theme_stylebox_override("panel", style)
	_result_panel.set_anchors_preset(Control.PRESET_CENTER)
	_result_panel.offset_left = -300
	_result_panel.offset_right = 300
	_result_panel.offset_top = -170
	_result_panel.offset_bottom = 170
	_result_panel.visible = false
	layer.add_child(_result_panel)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 14)
	_result_panel.add_child(rbox)
	_result_label = Label.new()
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.add_theme_font_size_override("font_size", 24)
	rbox.add_child(_result_label)
	var back := Button.new()
	back.text = "返回專用機庫"
	back.custom_minimum_size = Vector2(300, 56)
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(func() -> void: _on_exit.call())
	rbox.add_child(back)
	_buttons.append(back)

func _hud_text(parent: Node, text: String, size: int, pos: Vector2,
		top_center: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	if top_center:
		l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.position = pos
	parent.add_child(l)
	return l

func _bar_bg(parent: Node, pos: Vector2, size: Vector2, top_center: bool,
		bottom_left := false) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.size = size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if top_center:
		bg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	elif bottom_left:
		bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bg.position = pos
	parent.add_child(bg)

func _bar_fg(parent: Node, pos: Vector2, size: Vector2, color: Color,
		top_center: bool, bottom_left := false) -> ColorRect:
	var fg := ColorRect.new()
	fg.color = color
	fg.size = size
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if top_center:
		fg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	elif bottom_left:
		fg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fg.position = pos
	parent.add_child(fg)
	return fg

func _action_button(parent: Node, text: String, pos: Vector2, cb: Callable,
		top_right := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(118, 68) if not top_right else Vector2(118, 48)
	b.size = b.custom_minimum_size
	b.add_theme_font_size_override("font_size", 22)
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT if top_right else Control.PRESET_BOTTOM_RIGHT)
	b.position = pos
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons.append(b)
	return b

# ---- 輸入：虛擬搖桿（觸控/滑鼠）+ 鍵盤 ----

func _input(event: InputEvent) -> void:
	if _state.is_empty() or bool(_state.get("finished", false)):
		return
	var vp := get_viewport().get_visible_rect().size
	var center := Vector2(150, vp.y - 170)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _joy_touch == -1 and st.position.distance_to(center) < 190.0:
			_joy_touch = st.index
			_set_joy(st.position - center)
		elif not st.pressed and st.index == _joy_touch:
			_joy_touch = -1
			_set_joy(Vector2.ZERO)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch:
			_set_joy(sd.position - center)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.position.distance_to(center) < 190.0 \
					and not _over_button(mb.position):
				_joy_touch = 999
				_set_joy(mb.position - center)
			elif not mb.pressed and _joy_touch == 999:
				_joy_touch = -1
				_set_joy(Vector2.ZERO)
	elif event is InputEventMouseMotion and _joy_touch == 999:
		_set_joy((event as InputEventMouseMotion).position - center)
	elif event is InputEventKey and (event as InputEventKey).pressed \
			and not (event as InputEventKey).echo:
		match (event as InputEventKey).keycode:
			KEY_J:
				_player_attack("melee")
			KEY_K:
				_player_attack("ranged")
			KEY_L:
				_player_attack("skill")
			KEY_SPACE, KEY_SHIFT:
				_player_dodge()

func _over_button(pos: Vector2) -> bool:
	for b in _buttons:
		if is_instance_valid(b) and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false

## 搖桿向量：死區 12px、半徑 70px 歸一化（供測試）。
static func joy_vector_from_offset(offset: Vector2) -> Vector2:
	if offset.length() < 12.0:
		return Vector2.ZERO
	return offset.limit_length(70.0) / 70.0

func _set_joy(offset: Vector2) -> void:
	_joy_vector = joy_vector_from_offset(offset)
	var knob_offset := _joy_vector * 49.0
	_joy_knob.position = Vector2(114, -206) + knob_offset

func _keyboard_vector() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	return v.limit_length(1.0)

# ---- 主循環 ----

func _process(delta: float) -> void:
	if _state.is_empty() or not bool(_state.get("ok", false)):
		return
	_time += delta
	_shake = maxf(0.0, _shake - delta * 1.8)
	for mech_node in [_player, _boss]:
		if is_instance_valid(mech_node):
			var core := mech_node.find_child("CoreGlow", true, false) as MeshInstance3D
			if core == null:
				core = mech_node.find_child("WeakCore", true, false) as MeshInstance3D
			if core:
				var pulse := 1.0 + sin(_time * 4.0) * 0.13
				core.scale = Vector3(pulse, pulse, 0.55)
	_melee_cd = maxf(0.0, _melee_cd - delta)
	_ranged_cd = maxf(0.0, _ranged_cd - delta)
	_skill_cd = maxf(0.0, _skill_cd - delta)
	if bool(_state["finished"]):
		_update_camera(delta)
		return
	MechSystem.regen_energy(_state, 7.0 * delta)
	_move_player(delta)
	_boss_ai(delta)
	_update_projectiles(delta)
	_update_camera(delta)
	_refresh_hud()

func _move_player(delta: float) -> void:
	var speed := float(_state["player"]["speed"])
	if _dodge_time > 0.0:
		_dodge_time -= delta
		_player.position += _dodge_dir * speed * 2.6 * delta
	else:
		var input_v := _joy_vector
		var kb := _keyboard_vector()
		if kb.length() > 0.05:
			input_v = kb
		if input_v.length() > 0.05:
			var forward := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
			var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
			var dir := (right * input_v.x - forward * input_v.y).normalized()
			_player.position += dir * speed * input_v.length() * delta
			_face(_player, _player.position + dir, delta * 10.0)
	_clamp_arena(_player)
	# 待機呼吸浮動
	_player.position.y = sin(_time * 2.2) * 0.06

func _boss_ai(delta: float) -> void:
	var to_player := _player.position - _boss.position
	to_player.y = 0
	var dist := to_player.length()
	var phase := int(_state["boss"]["phase"])
	var boss_speed := float(_state["boss"]["speed"]) * (1.35 if phase >= 2 else 1.0)
	if dist > 7.5:
		_boss.position += to_player.normalized() * boss_speed * delta
		_clamp_arena(_boss)
	_face(_boss, _player.position, delta * 3.0)
	_boss.position.y = sin(_time * 1.6) * 0.05
	_boss_melee_cd -= delta
	_boss_ranged_cd -= delta
	if dist <= 8.5 and _boss_melee_cd <= 0.0:
		_boss_melee_cd = 1.7 if phase >= 2 else 2.1
		var r := MechSystem.boss_strike(_state, "melee", _dodge_time > 0.0)
		Art.slash(self, _player.position + Vector3(0, 4.2, 0), Color(1.0, 0.3, 0.12), 4.6)
		Art.burst(self, _player.position + Vector3(0, 4.2, 0), Color(1.0, 0.5, 0.2), 30, 9.0, 0.6)
		Art.floater(self, _player.position + Vector3(0, 7.6, 0), "-" + str(int(r["damage"])), Color(1.0, 0.6, 0.4))
		_shake = 0.4
		_log("泰坦巨爪揮擊，造成 %d 傷害%s" % [int(r["damage"]),
			"（閃避減傷）" if _dodge_time > 0.0 else ""])
		_check_finish()
	elif dist > 11.0 and _boss_ranged_cd <= 0.0:
		_boss_ranged_cd = 2.8 if phase >= 2 else 3.6
		_spawn_projectile(_boss.position + Vector3(2.2, 6.8, 0), _player, true)
		_log("泰坦肩炮射擊！")
	if phase >= 2:
		_boss_slam_cd -= delta
		if _slam_telegraph > 0.0:
			_slam_telegraph -= delta
			_slam_ring.position.x = _boss.position.x
			_slam_ring.position.z = _boss.position.z
			if _slam_telegraph <= 0.0:
				_slam_ring.visible = false
				Art.shockwave(self, _boss.position + Vector3(0, 0.3, 0), Color(1.0, 0.45, 0.15), 10.5, 0.6)
				Art.burst(self, _boss.position + Vector3(0, 1.0, 0), Color(0.9, 0.6, 0.35), 44, 11.0, 0.8, 0.2)
				Art.flash(self, _boss.position + Vector3(0, 2.0, 0), Color(1.0, 0.5, 0.2), 2.2)
				_shake = 0.65
				if dist <= 9.5:
					var r2 := MechSystem.boss_strike(_state, "slam", _dodge_time > 0.0)
					Art.floater(self, _player.position + Vector3(0, 7.6, 0), "-" + str(int(r2["damage"])), Color(1.0, 0.6, 0.4))
					_log("泰坦震擊命中，造成 %d 傷害" % int(r2["damage"]))
					_check_finish()
				else:
					_log("震擊落空，成功拉開距離")
		elif _boss_slam_cd <= 0.0 and dist <= 12.0:
			_boss_slam_cd = 6.0
			_slam_telegraph = 0.9
			_slam_ring.visible = true
			_log("泰坦蓄力震擊，快閃避或拉開！")

func _player_attack(kind: String) -> void:
	if _state.is_empty() or bool(_state.get("finished", true)):
		return
	var dist := _player.position.distance_to(_boss.position)
	match kind:
		"melee":
			if _melee_cd > 0.0:
				return
			if dist > MELEE_RANGE:
				_log("距離太遠，接近泰坦再近戰")
				return
			_melee_cd = 0.55
			_face(_player, _boss.position, 1.0)
			_apply_player_strike("melee", "熱能軍刀斬擊")
		"ranged":
			if _ranged_cd > 0.0:
				return
			_ranged_cd = 0.8
			_face(_player, _boss.position, 1.0)
			_spawn_projectile(_player.position + Vector3(1.65, 5.75, 0), _boss, false)
			_log("磁軌炮射擊")
		"skill":
			if _skill_cd > 0.0:
				return
			if dist > SKILL_RANGE:
				_log("技能距離不足，接近泰坦")
				return
			_skill_cd = 4.0
			_face(_player, _boss.position, 1.0)
			_apply_player_strike("skill", "聚變超載斬")

func _apply_player_strike(kind: String, label: String) -> void:
	var r := MechSystem.player_strike(_state, kind)
	if not bool(r["ok"]):
		_log(String(r["message"]))
		if kind == "skill":
			_skill_cd = 0.0
		return
	var hit_pos := _boss.position + Vector3(0, 5.0, 0)
	if kind == "melee":
		Art.slash(self, hit_pos, Color(1.0, 0.62, 0.18), 4.8)
	elif kind == "skill":
		Art.slash(self, hit_pos, Color(0.35, 0.9, 1.0), 6.4, Vector3(40, 20, 30))
		Art.slash(self, hit_pos, Color(1.0, 0.7, 0.25), 5.4, Vector3(80, -15, -60))
		Art.shockwave(self, _boss.position + Vector3(0, 0.3, 0), Color(0.35, 0.85, 1.0), 8.0, 0.55)
	Art.burst(self, hit_pos, Color(1.0, 0.75, 0.3), 36 if kind == "skill" else 26, 10.0, 0.65)
	Art.flash(self, hit_pos, Color(1.0, 0.8, 0.4), 1.5 if kind == "skill" else 1.0)
	Art.floater(self, _boss.position + Vector3(0, 8.6, 0), "-" + str(int(r["damage"])), Color(1.0, 0.88, 0.4))
	_shake = 0.55 if kind == "skill" else 0.3
	if bool(r["phase_changed"]):
		Art.burst(self, hit_pos, Color(1.0, 0.25, 0.1), 60, 13.0, 0.9, 0.22)
		Art.shockwave(self, _boss.position + Vector3(0, 0.3, 0), Color(1.0, 0.3, 0.12), 12.0, 0.7)
		_shake = 0.8
	_log("%s造成 %d 傷害%s" % [label, int(r["damage"]),
		"・泰坦進入階段 2 狂暴！" if bool(r["phase_changed"]) else ""])
	_check_finish()
	_refresh_hud()

func _player_dodge() -> void:
	if _state.is_empty() or bool(_state.get("finished", true)) or _dodge_time > 0.0:
		return
	var r := MechSystem.try_dodge(_state)
	if not bool(r["ok"]):
		_log(String(r["message"]))
		return
	var input_v := _joy_vector
	var kb := _keyboard_vector()
	if kb.length() > 0.05:
		input_v = kb
	var forward := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
	var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
	_dodge_dir = (right * input_v.x - forward * input_v.y)
	if _dodge_dir.length() < 0.1:
		_dodge_dir = -forward # 無方向輸入時向後閃
	_dodge_dir = _dodge_dir.normalized()
	_dodge_time = 0.42
	Art.burst(self, _player.position + Vector3(0, 2.6, 0), Color(0.35, 0.9, 1.0), 24, 6.5, 0.5)
	Art.shockwave(self, _player.position + Vector3(0, 0.25, 0), Color(0.35, 0.85, 1.0), 3.6, 0.4)
	_log("閃避！")

func _spawn_projectile(from: Vector3, target: Node3D, from_boss: bool) -> void:
	var node := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	node.mesh = sphere
	var mat := StandardMaterial3D.new()
	var color := Color(1.0, 0.35, 0.1) if from_boss else Color(0.3, 0.85, 1.0)
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	node.material_override = mat
	node.position = from
	add_child(node)
	Art.flash(self, from, color, 0.85)
	Art.burst(self, from, color, 14, 5.0, 0.35, 0.11)
	var aim := target.position + Vector3(0, 3.6, 0)
	var vel := (aim - from).normalized() * (26.0 if from_boss else 34.0)
	_projectiles.append({"node": node, "vel": vel, "from_boss": from_boss, "life": 2.5, "prev": from})

func _update_projectiles(delta: float) -> void:
	var remain: Array = []
	for p in _projectiles:
		var node: MeshInstance3D = p["node"]
		p["prev"] = node.position
		node.position += (p["vel"] as Vector3) * delta
		Art.tracer(self, p["prev"], node.position,
			Color(1.0, 0.4, 0.15) if bool(p["from_boss"]) else Color(0.35, 0.9, 1.0), 0.11, 0.14)
		p["life"] = float(p["life"]) - delta
		var target := _player if bool(p["from_boss"]) else _boss
		var hit := node.position.distance_to(target.position + Vector3(0, 3.6, 0)) < 2.4
		if hit:
			if bool(p["from_boss"]):
				var r := MechSystem.boss_strike(_state, "ranged", _dodge_time > 0.0)
				Art.burst(self, node.position, Color(1.0, 0.55, 0.2), 28, 9.0, 0.6)
				Art.flash(self, node.position, Color(1.0, 0.6, 0.25), 1.2)
				Art.floater(self, _player.position + Vector3(0, 7.6, 0), "-" + str(int(r["damage"])), Color(1.0, 0.6, 0.4))
				_shake = 0.35
				_log("肩炮命中，造成 %d 傷害" % int(r["damage"]))
			else:
				_apply_player_strike("ranged", "磁軌炮")
			node.queue_free()
			_check_finish()
		elif float(p["life"]) <= 0.0 or node.position.y < 0.0:
			node.queue_free()
		else:
			remain.append(p)
	_projectiles = remain

func _check_finish() -> void:
	if not bool(_state.get("finished", false)) or _settled:
		return
	_settled = true
	var settled := MechSystem.settle_battle(_data, _state)
	_on_persist.call()
	_result_label.text = ("勝利！要塞巨獸・泰坦已被擊破。\n" if bool(_state["victory"])
		else "敗北，機甲嚴重受損撤回機庫。\n") + String(settled.get("message", ""))
	var loser := _boss if bool(_state["victory"]) else _player
	for i in 3:
		Art.burst(self, loser.position + Vector3(randf_range(-1.6, 1.6), 3.0 + float(i) * 1.6, randf_range(-1.0, 1.0)),
			Color(1.0, 0.6, 0.22), 46, 12.0, 0.95, 0.24)
	Art.shockwave(self, loser.position + Vector3(0, 0.3, 0), Color(1.0, 0.65, 0.3), 13.0, 0.8)
	_shake = 0.85
	_result_panel.visible = true
	_log("戰鬥結束")
	_refresh_hud()

func _refresh_hud() -> void:
	if _state.is_empty() or not bool(_state.get("ok", false)):
		return
	var boss: Dictionary = _state["boss"]
	var player: Dictionary = _state["player"]
	_boss_hp_bar.size.x = 636.0 * float(boss["hp"]) / float(boss["max_hp"])
	_player_hp_bar.size.x = 316.0 * float(player["hp"]) / float(player["max_hp"])
	_energy_bar.size.x = 316.0 * float(player["energy"]) / float(player["max_energy"])
	_hud_label.text = "%s\n生命 %d/%d・能量 %d/%d\n泰坦階段 %d" % [
		String(_data["mech"]["name"]), int(player["hp"]), int(player["max_hp"]),
		int(player["energy"]), int(player["max_energy"]), int(boss["phase"])]

func _log(text: String) -> void:
	if _log_label:
		_log_label.text = text

func _face(node: Node3D, target: Vector3, weight: float) -> void:
	var dir := target - node.position
	dir.y = 0
	if dir.length() < 0.05:
		return
	var target_yaw := atan2(dir.x, dir.z)
	node.rotation.y = lerp_angle(node.rotation.y, target_yaw, clampf(weight, 0.0, 1.0))

func _clamp_arena(node: Node3D) -> void:
	var flat := Vector2(node.position.x, node.position.z)
	if flat.length() > ARENA_RADIUS:
		flat = flat.normalized() * ARENA_RADIUS
		node.position.x = flat.x
		node.position.z = flat.y

func _update_camera(delta: float) -> void:
	# 第三人稱：相機跟隨玩家後方，朝向緩慢對齊玩家面向
	var desired_yaw := _player.rotation.y + PI
	_cam_yaw = lerp_angle(_cam_yaw, desired_yaw, clampf(delta * 2.2, 0.0, 1.0))
	var back := Vector3(sin(_cam_yaw), 0, cos(_cam_yaw))
	var cam_pos := _player.position + back * 15.5 + Vector3(0, 8.5, 0)
	if _shake > 0.01:
		cam_pos += Vector3(randf_range(-1, 1), randf_range(-0.7, 0.7), randf_range(-1, 1)) * _shake * 0.55
	_camera.position = cam_pos
	_camera.look_at(_player.position + Vector3(0, 3.8, 0)
		- back * 4.0, Vector3.UP)
