extends SceneTree
## M1 headless 測試：存讀檔、七部位掛載、輸入抽象、字型 has_char 全字元檢查。

const SaveSystem := preload("res://scripts/data/save_system.gd")
const InputAbstraction := preload("res://scripts/input/input_abstraction.gd")
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")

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
	# 1. 存讀檔 roundtrip + 版本欄 + 17 槽
	var data := SaveSystem.default_data()
	data["robot_name"] = "測試機"
	(data["part_colors"] as Dictionary)["head"] = "#ff0000"
	_check(SaveSystem.save_data(data, "user://test_save.json") == OK, "save_write")
	var loaded := SaveSystem.load_data("user://test_save.json")
	_check(String(loaded["robot_name"]) == "測試機", "save_name_roundtrip")
	_check(int(loaded["save_version"]) == SaveSystem.SAVE_VERSION, "save_version")
	_check((loaded["slots"] as Array).size() == 17, "slots_17")
	_check(String((loaded["part_colors"] as Dictionary)["head"]) == "#ff0000", "save_color_roundtrip")
	_check(int(loaded["hangar_capacity"]) == 1, "hangar_capacity_1")

	# 2. 七部位掛載點
	var builder := RobotBuilder.new()
	var robot := builder.build()
	_check(builder.mounts.size() == 7, "robot_7_mounts")
	for pid in SaveSystem.PART_IDS:
		_check(builder.mounts.has(pid), "mount_" + pid)
		_check((builder.mounts[pid] as Node3D).get_child_count() > 0, "meshes_" + pid)
	builder.set_part_color("torso", Color.RED)
	_check(builder.get_part_color("torso").is_equal_approx(Color.RED), "part_color_set")
	robot.free()

	# 3. 輸入抽象：滑鼠拖曳/滾輪/鍵盤/觸控
	var ia := InputAbstraction.new()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	ia.handle_event(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(30, 0)
	var cmds := ia.handle_event(motion)
	_check(cmds.size() == 1 and cmds[0]["type"] == "rotate", "input_mouse_drag_rotate")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	cmds = ia.handle_event(wheel)
	_check(cmds.size() == 1 and cmds[0]["type"] == "zoom", "input_wheel_zoom")
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	cmds = ia.handle_event(key)
	_check(cmds.size() == 1 and cmds[0]["type"] == "rotate", "input_key_rotate")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = Vector2(100, 100)
	ia.handle_event(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.relative = Vector2(20, 0)
	drag.position = Vector2(120, 100)
	cmds = ia.handle_event(drag)
	_check(cmds.size() == 1 and cmds[0]["type"] == "rotate", "input_touch_drag_rotate")

	# 4. 主場景可載入、機器人存在
	var scene: PackedScene = load("res://scenes/main.tscn")
	_check(scene != null, "main_scene_loads")
	var inst := scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_check(inst.get_node_or_null("Robot") != null, "main_has_robot")
	inst.free()

	# 5. 字型四步之三：掃描 scripts/scenes/project.godot 全部字元 has_char
	var font: FontFile = load("res://assets/fonts/noto_sans_tc.tres")
	_check(font != null, "font_loads")
	if font:
		var chars := {}
		for path in _collect_text_files("res://scripts") + _collect_text_files("res://scenes") + ["res://project.godot"]:
			for ch in FileAccess.get_file_as_string(path):
				chars[ch] = true
		var missing: Array[String] = []
		for ch in chars:
			if ch in ["\n", "\r", "\t"]:
				continue
			if not font.has_char(ch.unicode_at(0)):
				missing.append(ch)
		print("FONT_CHARS=", chars.size(), " MISSING=", missing)
		_check(missing.is_empty(), "font_has_char_all")

	print("TEST_RESULT fail=", _fail)
	quit(1 if _fail > 0 else 0)

func _collect_text_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := dir_path + "/" + name
		if dir.current_is_dir():
			out.append_array(_collect_text_files(full))
		elif name.ends_with(".gd") or name.ends_with(".tscn"):
			out.append(full)
		name = dir.get_next()
	return out
