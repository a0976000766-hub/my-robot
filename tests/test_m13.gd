extends SceneTree
## M13 正式3D美術：A/B外型七掛載/命名節點/武器GLB/16+1槽保留/外型切換/字型
const RobotBuilder := preload("res://scripts/robot/robot_builder.gd")
const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const ModelLoader := preload("res://scripts/visual/model_loader.gd")
const Art := preload("res://scripts/visual/art_kit.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
	print(("PASS " if cond else "FAIL ") + name)
	if not cond: fail += 1
func _init() -> void:
	_run.call_deferred()
func _run() -> void:
	for v in 2:
		var b := RobotBuilder.new()
		var r: Node3D = b.build(v)
		root.add_child(r)
		check(b.using_glb, "variant %d glb" % v)
		check(b.mounts.size() == 7, "variant %d mounts7" % v)
		for pid in RobotBuilder.PART_NAMES:
			check(b.mounts.has(pid) and b.mounts[pid] != null, "v%d mount %s" % [v, pid])
		for n in ["EyeGlow", "CoreGlow", "BackpackLight"]:
			check(r.find_child(n, true, false) != null, "v%d node %s" % [v, n])
		var meshes := Art.count_meshes(r)
		check(meshes >= 20, "v%d meshes %d" % [v, meshes])
		b.set_part_color("torso", Color(0.2, 0.8, 0.3))
		check(b.get_part_color("torso").is_equal_approx(Color(0.2, 0.8, 0.3)), "v%d recolor" % v)
		b.highlight("head")
		r.free()
	for wp in ["res://assets/models/weapon_a.glb", "res://assets/models/weapon_b.glb"]:
		var w := ModelLoader.load_model(wp)
		check(w != null, "weapon " + wp)
		if w:
			check(w.find_child("MuzzleGlow", true, false) != null, "muzzle " + wp)
			w.free()
	check(Catalog.SLOTS.size() == 17, "slots 16+1 = %d" % Catalog.SLOTS.size())
	# 主場景外型切換不遺失裝備同步
	var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	var v0: int = inst._builder.variant
	inst._on_toggle_variant()
	await process_frame
	check(inst._builder.variant == 1 - v0, "toggle variant")
	check(inst._builder.mounts.size() == 7, "toggle mounts")
	var equip := 0
	for core in inst._builder.mounts:
		for c in inst._builder.mounts[core].get_children():
			if String(c.name).begins_with("Equip_"): equip += 1
	check(equip > 0, "equip sync after toggle %d" % equip)
	var font = load("res://assets/fonts/noto_sans_tc.tres")
	var missing := []
	for ch in "外型切換正式美術":
		if not font.has_char(ch.unicode_at(0)): missing.append(ch)
	check(missing.is_empty(), "font has_char %s" % str(missing))
	print("TEST_RESULT fail=", fail)
	quit(fail)
