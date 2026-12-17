extends SceneTree
## M9 Blender 高模 PBR GLB 測試：GLB 存在與載入、七掛載點位置、命名節點、
## PBR 貼圖（albedo/normal/roughness/metallic）、換色/高亮、多實例材質獨立、
## 機甲/Boss 節點、缺檔退回、字型 has_char。

const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const MechBuilder := preload("res://scripts/mech/mech_builder.gd")
const ModelLoader := preload("res://scripts/visual/model_loader.gd")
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

func _pbr_material(node: Node3D) -> StandardMaterial3D:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		for s in mesh_instance.mesh.get_surface_count():
			var mat := mesh_instance.get_surface_override_material(s) as StandardMaterial3D
			if mat != null and mat.albedo_texture != null:
				return mat
	return null

func _run() -> void:
	# 1. GLB 檔案與載入（CI 生成；本機已生成）
	for path in ["res://assets/models/robot.glb", "res://assets/models/mech.glb",
			"res://assets/models/boss.glb"]:
		_check(ModelLoader.has_model(path), "glb_exists_" + path.get_file())
	_check(ModelLoader.load_model("res://assets/models/not_exist.glb") == null,
		"glb_missing_fallback_null")

	# 2. 機器人 GLB：掛載點、位置、命名節點
	var builder := RobotBuilder.new()
	var robot := builder.build()
	root.add_child(robot)
	_check(builder.using_glb, "robot_using_glb")
	_check(builder.mounts.size() == 7, "robot_seven_mounts")
	for pid in RobotBuilder.PART_NAMES:
		_check(builder.mounts.get(pid) != null, "mount_" + pid)
	var head_mount := builder.mounts["head"] as Node3D
	_check(head_mount.global_position.is_equal_approx(Vector3(0, 2.78, 0)),
		"mount_head_pos_%s" % head_mount.global_position)
	var backpack_mount := builder.mounts["backpack"] as Node3D
	_check(backpack_mount.global_position.is_equal_approx(Vector3(0, 1.98, -0.5)),
		"mount_backpack_pos")
	for node_name in ["EyeGlow", "CoreGlow", "CoreRing", "AntennaLight",
			"BackpackLight", "ThrusterFlame"]:
		_check(robot.find_child(node_name, true, false) != null, "robot_node_" + node_name)
	var eye := robot.find_child("EyeGlow", true, false) as Node3D
	_check(eye.global_position.z > 0.2, "robot_facing_front_z_%.2f" % eye.global_position.z)
	_check(Art.count_meshes(robot) >= 40, "robot_meshes_%d" % Art.count_meshes(robot))

	# 3. PBR 貼圖
	var pbr := _pbr_material(robot)
	_check(pbr != null, "robot_pbr_material")
	if pbr != null:
		_check(pbr.normal_texture != null, "pbr_normal_map")
		_check(pbr.roughness_texture != null, "pbr_roughness_map")
		_check(pbr.metallic_texture != null, "pbr_metallic_map")

	# 4. 換色 / 高亮 / 多實例獨立
	builder.set_part_color("torso", Color.RED)
	_check(builder.get_part_color("torso").is_equal_approx(Color.RED), "robot_recolor")
	builder.highlight("head")
	_check((builder._materials["head"] as StandardMaterial3D).emission_enabled,
		"robot_highlight")
	var builder2 := RobotBuilder.new()
	var robot2 := builder2.build()
	root.add_child(robot2)
	_check(not builder2.get_part_color("torso").is_equal_approx(Color.RED),
		"robot_instance_material_independent")

	# 5. 機甲與 Boss GLB
	var mech := MechBuilder.build_player_mech()
	root.add_child(mech)
	_check(mech.name == "GiantMech", "mech_name")
	for node_name in ["CoreGlow", "HeatBlade", "RailgunMuzzle", "EyeGlow", "ThrusterFlame"]:
		_check(mech.find_child(node_name, true, false) != null, "mech_node_" + node_name)
	_check(_pbr_material(mech) != null, "mech_pbr_material")
	var boss := MechBuilder.build_boss_mech()
	root.add_child(boss)
	_check(boss.name == "BossMech", "boss_name")
	for node_name in ["WeakCore", "BossMuzzle", "EyeGlow"]:
		_check(boss.find_child(node_name, true, false) != null, "boss_node_" + node_name)
	_check(_pbr_material(boss) != null, "boss_pbr_material")

	# 6. 主場景載入
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	for i in 8:
		await process_frame
	_check(inst.get_node_or_null("Robot") != null, "main_robot_glb")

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
	for entry in dir.get_files():
		if entry.ends_with(".gd") or entry.ends_with(".tscn"):
			var text := FileAccess.get_file_as_string(dir_path + "/" + entry)
			for i in text.length():
				chars[text[i]] = true
	for sub in dir.get_directories():
		_collect_chars(dir_path + "/" + sub, chars)
