extends SceneTree
## M12 工坊場景測試：等角機庫元件、動畫、主場景掛載、字型
const WorkshopScene := preload("res://scripts/visual/workshop_scene.gd")
const Art := preload("res://scripts/visual/art_kit.gd")
var fail := 0
func check(cond: bool, name: String) -> void:
    print(("PASS " if cond else "FAIL ") + name)
    if not cond: fail += 1
func _init() -> void:
    _run.call_deferred()
func _run() -> void:
    var holder := Node3D.new()
    root.add_child(holder)
    var ws: Dictionary = WorkshopScene.build(holder)
    check(ws.has("hook") and ws.has("arm") and ws.has("holo_figure"), "build dict")
    var scene_root: Node = ws["root"]
    for n in ["WorkshopSlab", "YellowCrane", "CraneHook", "CraneLoad", "RoboticArm", "WeldPoint", "RepairShield", "HoloColumn", "HoloTube", "HoloFigure", "MaintenanceBench", "BenchHoloScreen", "Crate", "Forklift", "SafetyRailings", "WallScreen", "EnergyTank"]:
        check(scene_root.find_child(n, true, false) != null, "node " + n)
    var meshes := Art.count_meshes(scene_root)
    check(meshes >= 120 and meshes <= 420, "mesh count %d" % meshes)
    # 主場景掛載 + 動畫推進
    var inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
    root.add_child(inst)
    await process_frame
    await process_frame
    check(inst.find_child("WorkshopScene", true, false) != null, "main workshop scene")
    check(inst.find_child("YellowCrane", true, false) != null, "main crane")
    var holo := inst.find_child("HoloFigure", true, false) as Node3D
    var rot0 := holo.rotation.y
    for i in 20:
        await process_frame
    check(absf(holo.rotation.y - rot0) > 0.01, "holo rotates")
    var hook := inst.find_child("CraneHook", true, false) as Node3D
    check(hook != null and is_finite(hook.rotation.z), "hook sway finite")
    var font = load("res://assets/fonts/noto_sans_tc.tres")
    var missing := []
    for ch in "工坊等角場景吊臂全息維修貨櫃燈帶堆高機欄杆":
        if not font.has_char(ch.unicode_at(0)): missing.append(ch)
    check(missing.is_empty(), "font has_char %s" % str(missing))
    print("TEST_RESULT fail=", fail)
    quit(fail)
