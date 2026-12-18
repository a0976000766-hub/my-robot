extends SceneTree
## M15 Tripo C型：b64解碼載入/七掛載/部位網格/面數/外型循環/字型（免費非商用測試）
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const ModelLoader := preload("res://scripts/visual/model_loader.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fail += 1
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var node := ModelLoader.load_b64_model("res://assets/models/robot_c.b64")
	check(node != null, "b64 decode load")
	check(ModelLoader.load_b64_model("res://assets/models/nope.b64") == null, "missing b64 null")
	if node: node.free()
	var b := RobotBuilder.new()
	var r: Node3D = b.build(2)
	root.add_child(r)
	check(b.using_glb, "C using_glb")
	check(b.mounts.size() == 7, "C mounts7")
	var tris := 0
	for pid in RobotBuilder.PART_NAMES:
		check(b.mounts.get(pid) != null, "C mount " + pid)
		var part: Node = r.find_child("Part_" + pid, true, false)
		check(part != null, "C part mesh " + pid)
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			tris += m.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
	check(tris > 5000 and tris < 40000, "C tris mobile %d" % tris)
	b.set_part_color("torso", Color(0.2, 0.8, 0.3))
	check(b.get_part_color("torso").is_equal_approx(Color(0.2, 0.8, 0.3)), "C color preserved")
	r.free()
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	for i in 3:
		inst._on_toggle_variant()
		await process_frame
	check(inst._builder.mounts.size() == 7, "cycle mounts")
	var font := load("res://assets/fonts/noto_sans_tc.tres") as Font
	var missing := ""
	for ch in "C型測試免費非商用":
		if not font.has_char(ch.unicode_at(0)): missing += ch
	check(missing == "", "font C label missing=" + missing)
	print("TEST_RESULT fail=", fail)
	quit(1 if fail else 0)
