extends SceneTree
## M18 新B型重裝突擊：GLB載入/七掛載/專屬配色不被覆寫/面數/字型
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fail += 1
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	var b := RobotBuilder.new()
	var r: Node3D = b.build(1)
	root.add_child(r)
	check(b.using_glb, "B using_glb")
	check(b.mounts.size() == 7, "B mounts7")
	var tris := 0
	for pid in RobotBuilder.PART_NAMES:
		var mount: Node = b.mounts.get(pid)
		check(mount != null, "B mount " + pid)
		if mount:
			check(mount.find_children("*", "MeshInstance3D", true, false).size() > 0,
				"B mount has mesh " + pid)
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var idx = m.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			if idx: tris += idx.size() / 3
	check(tris > 5000 and tris < 40000, "B tris mobile %d" % tris)
	# B專屬配色：軀幹燃橙、腿沙色，不得被A型白藍紅覆寫
	check(b.get_part_color("torso").is_equal_approx(Color(0.95, 0.45, 0.12)),
		"B torso orange " + str(b.get_part_color("torso")))
	check(b.get_part_color("leg_l").is_equal_approx(Color(0.83, 0.71, 0.50)),
		"B leg sand " + str(b.get_part_color("leg_l")))
	check(RobotBuilder.VARIANT_NAMES[1] == "B型重裝突擊", "B name")
	r.free()
	var font := load("res://assets/fonts/noto_sans_tc.tres") as Font
	var missing := ""
	for ch in "B型重裝突擊":
		if not font.has_char(ch.unicode_at(0)): missing += ch
	check(missing == "", "font B label missing=" + missing)
	print("TEST_RESULT fail=", fail)
	quit(1 if fail else 0)
