extends Node3D
## M8 策略戰鬥 3D 演出舞台：我方/敵方機器人列陣、血條、行動高亮環、
## 攻擊突進、光束、命中爆發、傷害數字、擊破倒地。純演出，不改戰鬥數值（LOCAL）。

const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const MechBuilder := preload("res://scripts/mech/mech_builder.gd")
const Art := preload("res://scripts/visual/art_kit.gd")
const Battle := preload("res://scripts/battle/battle_system.gd")
const CELL := 1.7
static func cell_world(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) - 5.5) * CELL, 0, (float(cell.y) - 4.0) * CELL)

var _units: Dictionary = {} # id -> {node, home, bar, ring, side}
var _camera: Camera3D
var _time := 0.0
var _highlights: Array = []
var _cutin := false

func setup(state: Dictionary) -> void:
	_build_arena()
	var allies: Array = []
	var enemies: Array = []
	for u in state["units"]:
		if u["side"] == "ally":
			allies.append(u)
		else:
			enemies.append(u)
	for i in allies.size():
		_spawn(allies[i], cell_world(allies[i]["pos"]), PI * 0.5)
	for i in enemies.size():
		_spawn(enemies[i], cell_world(enemies[i]["pos"]), -PI * 0.5)
	sync_state(state)

func _build_arena() -> void:
	var dark := Art.mat(Color(0.08, 0.1, 0.17), 0.6, 0.45)
	var panel := Art.mat(Color(0.14, 0.18, 0.29), 0.55, 0.4)
	var glow := Art.glow_mat(Color(0.2, 0.75, 1.0), 1.8)
	var accent := Art.glow_mat(Color(1.0, 0.45, 0.18), 1.6)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(21, 16)
	floor_mi.mesh = plane
	floor_mi.position.y = -0.06
	floor_mi.material_override = Art.mat(Color(0.05, 0.07, 0.13), 0.35, 0.8)
	add_child(floor_mi)
	_build_grid()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.72, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.85, 1.0)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -30, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	var rim := OmniLight3D.new()
	rim.position = Vector3(0, 7, -7)
	rim.light_color = Color(0.4, 0.7, 1.0)
	rim.light_energy = 1.4
	rim.omni_range = 26.0
	add_child(rim)
	_camera = Camera3D.new()
	_camera.fov = 48.0
	_camera.position = Vector3(0, 14.5, 14.5)
	add_child(_camera)
	_camera.look_at(Vector3(0, 0.5, -0.5), Vector3.UP)
	_camera.current = true

## SRW式格子地圖：平原/森林/山地/水域地形格（原創佈局）。
func _build_grid() -> void:
	var colors := {"plain": Color(0.35, 0.62, 0.28), "forest": Color(0.16, 0.42, 0.2),
		"mountain": Color(0.5, 0.48, 0.45), "water": Color(0.15, 0.45, 0.85)}
	for x in Battle.GRID_W:
		for y in Battle.GRID_H:
			var cell := Vector2i(x, y)
			var t := Battle.terrain_at(cell)
			var tile := Art.box(self, Vector3(CELL - 0.06, 0.12, CELL - 0.06),
				cell_world(cell) + Vector3(0, -0.02, 0), Art.mat(colors[t], 0.05, 0.9))
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if t == "forest":
				for k in 3:
					var cone := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.02; cm.bottom_radius = 0.32; cm.height = 1.1
					cone.mesh = cm
					cone.material_override = Art.mat(Color(0.1, 0.35, 0.16), 0.0, 0.9)
					cone.position = cell_world(cell) + Vector3(-0.4 + 0.4 * k, 0.6, 0.35 - 0.3 * k)
					add_child(cone)
			elif t == "mountain":
				var peak := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.05; pm.bottom_radius = 0.75; pm.height = 1.5
				peak.mesh = pm
				peak.material_override = Art.mat(Color(0.62, 0.6, 0.58), 0.1, 0.85)
				peak.position = cell_world(cell) + Vector3(0, 0.75, 0)
				add_child(peak)

## 移動/射程高亮格。
func show_highlights(cells: Array, color: Color) -> void:
	clear_highlights()
	for cell in cells:
		var m := Art.glow_mat(color, 1.2)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.45
		var hl := Art.box(self, Vector3(CELL - 0.1, 0.06, CELL - 0.1),
			cell_world(cell) + Vector3(0, 0.08, 0), m)
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_highlights.append(hl)

func clear_highlights() -> void:
	for hl in _highlights:
		if is_instance_valid(hl):
			hl.queue_free()
	_highlights.clear()

func highlight_count() -> int:
	return _highlights.size()

## SRW式戰鬥特寫：鏡頭切近攻擊者側面、突進斬擊、大傷害數字，結束回地圖視角。
func play_cutin(actor_id: String, target_id: String, damage: int, kind := "attack") -> void:
	var actor: Dictionary = _units.get(actor_id, {})
	var target: Dictionary = _units.get(target_id, {})
	if actor.is_empty() or target.is_empty() or _cutin:
		play_attack(actor_id, target_id, damage, kind)
		return
	_cutin = true
	var a_node := actor["node"] as Node3D
	var t_node := target["node"] as Node3D
	var mid := (a_node.position + t_node.position) * 0.5
	var cam_home := _camera.position
	var tw := create_tween()
	tw.tween_property(_camera, "position", mid + Vector3(0, 2.2, 7.5), 0.35)
	tw.tween_callback(func() -> void:
		_camera.look_at(mid + Vector3(0, 1.8, 0), Vector3.UP)
		play_attack(actor_id, target_id, damage, kind))
	tw.tween_interval(1.15)
	tw.tween_property(_camera, "position", cam_home, 0.4)
	tw.tween_callback(func() -> void:
		_camera.look_at(Vector3(0, 0.5, -0.5), Vector3.UP)
		_cutin = false)

func _spawn(unit: Dictionary, pos: Vector3, yaw: float) -> void:
	var holder := Node3D.new()
	holder.name = "StageUnit_" + String(unit["id"])
	holder.position = pos
	holder.rotation.y = yaw
	add_child(holder)
	var is_enemy := String(unit["side"]) == "enemy"
	var is_commander := String(unit["name"]).contains("指揮")
	if is_commander:
		var boss := MechBuilder.build_boss_mech()
		boss.scale = Vector3.ONE * 0.4
		holder.add_child(boss)
	else:
		var builder := RobotBuilder.new()
		var robot := builder.build()
		robot.scale = Vector3.ONE * (0.78 if is_enemy else 0.72)
		holder.add_child(robot)
		if is_enemy:
			builder.set_part_color("torso", Color(0.72, 0.16, 0.18))
			builder.set_part_color("arm_l", Color(0.55, 0.14, 0.16))
			builder.set_part_color("arm_r", Color(0.55, 0.14, 0.16))
			builder.set_part_color("backpack", Color(0.3, 0.1, 0.12))
		elif String(unit["name"]).contains("狙擊"):
			builder.set_part_color("torso", Color(0.2, 0.7, 0.45))
		elif String(unit["name"]).contains("重裝"):
			builder.set_part_color("torso", Color(0.85, 0.62, 0.14))
	# 腳下陣營環（行動時亮起放大）
	var ring := Art.torus(holder, 1.05, 1.22, Vector3(0, 0.06, 0),
		Art.glow_mat(Color(1.0, 0.35, 0.2) if is_enemy else Color(0.25, 0.85, 1.0), 1.5),
		Vector3.ZERO, "TurnRing")
	ring.visible = false
	# 名牌 + 血條
	var label := Label3D.new()
	label.text = String(unit["name"])
	label.font_size = 64
	label.pixel_size = 0.008
	label.modulate = Color(1, 0.75, 0.7) if is_enemy else Color(0.75, 0.95, 1)
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 4.35, 0)
	holder.add_child(label)
	var bar_bg := Art.box(holder, Vector3(1.7, 0.16, 0.05), Vector3(0, 3.95, 0),
		Art.mat(Color(0.02, 0.02, 0.04), 0.2, 0.6), Vector3.ZERO, "HpBarBg")
	bar_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bar := Art.box(holder, Vector3(1.62, 0.11, 0.06), Vector3(0, 3.95, 0.02),
		Art.glow_mat(Color(1.0, 0.3, 0.22) if is_enemy else Color(0.3, 0.95, 0.45), 1.4),
		Vector3.ZERO, "HpBar")
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_units[String(unit["id"])] = {
		"node": holder, "home": pos, "bar": bar, "ring": ring,
		"side": String(unit["side"]), "dead_pose": false,
	}

func unit_count() -> int:
	return _units.size()

func has_unit(unit_id: String) -> bool:
	return _units.has(unit_id)

## 依戰鬥狀態同步血條、擊破倒地、目前行動者高亮。
func sync_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	var current_id := ""
	var order: Array = state.get("order", [])
	var turn := int(state.get("turn_index", 0))
	if turn >= 0 and turn < order.size() and not bool(state.get("finished", false)):
		current_id = String((order[turn] as Dictionary).get("id", ""))
	for u in state["units"]:
		var entry: Dictionary = _units.get(String(u["id"]), {})
		if entry.is_empty():
			continue
		var ratio := clampf(float(u["hp"]) / maxf(1.0, float(u["max_hp"])), 0.0, 1.0)
		var bar := entry["bar"] as MeshInstance3D
		bar.scale.x = maxf(0.001, ratio)
		bar.position.x = -0.81 * (1.0 - ratio)
		(entry["ring"] as MeshInstance3D).visible = String(u["id"]) == current_id and bool(u["alive"])
		if bool(u["alive"]):
			var dest := cell_world(u["pos"])
			var node2 := entry["node"] as Node3D
			if node2.position.distance_to(dest) > 0.05 and not node2.get_meta("lunging", false):
				entry["home"] = dest
				_units[String(u["id"])] = entry
				node2.create_tween().tween_property(node2, "position", dest, 0.45)
		if not bool(u["alive"]) and not bool(entry["dead_pose"]):
			entry["dead_pose"] = true
			_units[String(u["id"])] = entry
			var node := entry["node"] as Node3D
			var tw := node.create_tween()
			tw.set_parallel(true)
			tw.tween_property(node, "rotation_degrees:x", -82.0, 0.7) \
				.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw.tween_property(node, "position:y", 0.35, 0.7)
			Art.burst(self, node.position + Vector3(0, 1.6, 0), Color(1.0, 0.55, 0.2), 34, 8.0, 0.7)
			Art.shockwave(self, node.position + Vector3(0, 0.25, 0), Color(1.0, 0.6, 0.25), 3.4)

func _process(delta: float) -> void:
	_time += delta
	for id in _units:
		var entry: Dictionary = _units[id]
		if bool(entry["dead_pose"]):
			continue
		var node := entry["node"] as Node3D
		if node.get_meta("lunging", false):
			continue
		node.position.y = sin(_time * 2.0 + float(id.hash() % 7)) * 0.05
		var ring := entry["ring"] as MeshInstance3D
		if ring.visible:
			var s := 1.0 + sin(_time * 5.0) * 0.12
			ring.scale = Vector3(s, 1, s)

## 攻擊演出：突進 + 光束 + 命中爆發 + 傷害數字 + 目標震動。
func play_attack(actor_id: String, target_id: String, damage: int, kind := "attack") -> void:
	var actor: Dictionary = _units.get(actor_id, {})
	var target: Dictionary = _units.get(target_id, {})
	if actor.is_empty() or target.is_empty():
		return
	var a_node := actor["node"] as Node3D
	var t_node := target["node"] as Node3D
	var color := Color(1.0, 0.5, 0.2) if String(actor["side"]) == "enemy" else Color(0.3, 0.9, 1.0)
	if kind == "heal":
		color = Color(0.35, 1.0, 0.55)
	elif kind == "shield":
		color = Color(0.45, 0.8, 1.0)
	a_node.set_meta("lunging", true)
	var home: Vector3 = actor["home"]
	var lunge := home.lerp(t_node.position, 0.42) + Vector3(0, 0.35, 0)
	var tw := a_node.create_tween()
	tw.tween_property(a_node, "position", lunge, 0.22).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		Art.tracer(self, a_node.position + Vector3(0, 2.5, 0),
			t_node.position + Vector3(0, 2.1, 0), color, 0.09, 0.22)
		Art.slash(self, t_node.position + Vector3(0, 2.1, 0), color, 2.0)
		Art.burst(self, t_node.position + Vector3(0, 2.1, 0), color, 30, 8.5, 0.6)
		Art.flash(self, t_node.position + Vector3(0, 2.1, 0), color, 0.9)
		if damage != 0:
			Art.floater(self, t_node.position + Vector3(0, 4.7, 0),
				("+" + str(damage)) if kind == "heal" else ("-" + str(damage)),
				Color(0.45, 1.0, 0.6) if kind == "heal" else Color(1.0, 0.85, 0.35))
		var shake := t_node.create_tween()
		var base: Vector3 = target["home"]
		shake.tween_property(t_node, "position", base + Vector3(0.22, 0.08, 0), 0.06)
		shake.tween_property(t_node, "position", base - Vector3(0.16, 0, 0), 0.06)
		shake.tween_property(t_node, "position", base, 0.08))
	tw.tween_interval(0.12)
	tw.tween_property(a_node, "position", home, 0.3).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void: a_node.set_meta("lunging", false))
