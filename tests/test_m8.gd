extends SceneTree
## M8 美術升級測試：機器人/機甲/Boss 細節量、發光節點、裝備細節、3D 戰鬥舞台、
## 特效建立、主場景機庫全息環、字型 has_char。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const MechBuilder := preload("res://scripts/mech/mech_builder.gd")
const EquipVisuals := preload("res://scripts/robot/equipment_visuals.gd")
const Battle := preload("res://scripts/battle/battle_system.gd")
const BattleStage := preload("res://scripts/battle/battle_stage3d.gd")
const Art := preload("res://scripts/visual/art_kit.gd")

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
	# 1. 機器人細節：七掛載、mesh 量、發光節點
	var builder := RobotBuilder.new()
	var robot := builder.build()
	root.add_child(robot)
	_check(builder.mounts.size() == 7, "robot_seven_mounts")
	_check(Art.count_meshes(robot) >= 90, "robot_detail_meshes_%d" % Art.count_meshes(robot))
	for node_name in ["EyeGlow", "CoreGlow", "CoreRing", "AntennaLight", "ThrusterFlame"]:
		_check(robot.find_child(node_name, true, false) != null, "robot_node_" + node_name)
	builder.set_part_color("torso", Color.RED)
	_check(builder.get_part_color("torso").is_equal_approx(Color.RED), "robot_recolor_kept")
	builder.highlight("head")
	_check((builder._materials["head"] as StandardMaterial3D).emission_enabled, "robot_highlight_kept")

	# 2. 裝備細節同步
	var data := SaveSystem.default_data()
	var equip_count := EquipVisuals.sync(builder, data)
	_check(equip_count > 0, "equip_sync_count")
	var equip_meshes := 0
	for core in builder.mounts:
		for child in (builder.mounts[core] as Node3D).get_children():
			if String(child.name).begins_with("Equip_"):
				equip_meshes += Art.count_meshes(child)
	_check(equip_meshes >= equip_count * 4, "equip_detail_meshes_%d" % equip_meshes)

	# 3. 機甲與 Boss 細節
	var mech := MechBuilder.build_player_mech()
	root.add_child(mech)
	_check(Art.count_meshes(mech) >= 85, "mech_detail_meshes_%d" % Art.count_meshes(mech))
	for node_name in ["CoreGlow", "HeatBlade", "RailgunMuzzle", "EyeGlow"]:
		_check(mech.find_child(node_name, true, false) != null, "mech_node_" + node_name)
	var boss := MechBuilder.build_boss_mech()
	root.add_child(boss)
	_check(Art.count_meshes(boss) >= 80, "boss_detail_meshes_%d" % Art.count_meshes(boss))
	_check(boss.find_child("WeakCore", true, false) != null, "boss_weak_core")
	_check(boss.find_child("BossMuzzle", true, false) != null, "boss_muzzle")

	# 4. 3D 戰鬥舞台：單位列陣、血條同步、攻擊演出不報錯
	var allies: Array = [Battle.make_player_unit(data), Battle.make_ally_unit(0), Battle.make_ally_unit(1)]
	var state := Battle.start_battle(allies, Battle.make_enemy_units(2), 2)
	_check(bool(state.get("ok", false)), "battle_state_ok")
	var stage := BattleStage.new()
	root.add_child(stage)
	stage.setup(state)
	_check(stage.unit_count() == 6, "stage_units_%d" % stage.unit_count())
	var actor_id := String(state["units"][0]["id"])
	var target_id := String(state["units"][3]["id"])
	_check(stage.has_unit(actor_id) and stage.has_unit(target_id), "stage_has_units")
	stage.play_attack(actor_id, target_id, 123, "attack")
	stage.play_attack(actor_id, actor_id, 50, "heal")
	# 擊破同步倒地
	state["units"][3]["hp"] = 0
	state["units"][3]["alive"] = false
	stage.sync_state(state)
	_check(bool(stage._units[target_id]["dead_pose"]), "stage_dead_pose")
	await create_timer(0.9).timeout
	_check(is_instance_valid(stage), "stage_survives_fx")

	# 5. 特效工廠
	var fx_parent := Node3D.new()
	root.add_child(fx_parent)
	var burst := Art.burst(fx_parent, Vector3.ZERO, Color.CYAN, 12, 5.0, 0.3)
	_check(burst is CPUParticles3D and burst.emitting, "fx_burst")
	_check(Art.shockwave(fx_parent, Vector3.ZERO, Color.ORANGE, 3.0, 0.3) != null, "fx_shockwave")
	_check(Art.tracer(fx_parent, Vector3.ZERO, Vector3(3, 1, 0), Color.CYAN) != null, "fx_tracer")
	_check(Art.slash(fx_parent, Vector3.ZERO, Color.ORANGE, 2.0) != null, "fx_slash")
	_check(Art.floater(fx_parent, Vector3(0, 2, 0), "-99", Color.YELLOW) != null, "fx_floater")
	_check(Art.flash(fx_parent, Vector3.ZERO, Color.WHITE, 0.8) != null, "fx_flash")
	await create_timer(1.1).timeout
	_check(fx_parent.get_child_count() == 0, "fx_auto_freed_%d" % fx_parent.get_child_count())

	# 6. 主場景機庫：全息環、微塵、機器人
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 8:
		await process_frame
	_check(inst.get_node_or_null("Robot") != null, "main_robot")
	_check(inst.find_child("HoloRing", true, false) != null, "main_holo_ring")
	_check(inst.find_child("HangarDust", true, false) != null, "main_dust")
	_check(inst.find_child("GantryLamp", true, false) != null, "main_gantry_lamp")

	# 7. 字型 has_char 全掃描
	var font := load("res://assets/fonts/noto_sans_tc.tres") as FontFile
	_check(font != null, "font_loads")
	var chars := {}
	for dir_path in ["res://scripts", "res://scenes"]:
		_collect_chars(dir_path, chars)
	var proj := FileAccess.get_file_as_string("res://project.godot")
	for i in proj.length():
		chars[proj[i]] = true
	var missing: Array[String] = []
	for ch in chars:
		if ch != "\n" and ch != "\r" and ch != "\t" and not font.has_char(ch.unicode_at(0)):
			missing.append(ch)
	print("FONT_CHARS=", chars.size(), " MISSING=", missing)
	_check(missing.is_empty(), "font_has_char_all")

	print("TEST_RESULT fail=", _fail)
	quit(1 if _fail > 0 else 0)

func _collect_chars(dir_path: String, chars: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var path := dir_path + "/" + entry
		if dir.current_is_dir():
			_collect_chars(path, chars)
		elif entry.ends_with(".gd") or entry.ends_with(".tscn"):
			var text := FileAccess.get_file_as_string(path)
			for i in text.length():
				chars[text[i]] = true
		entry = dir.get_next()
	dir.list_dir_end()
