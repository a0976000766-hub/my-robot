extends RefCounted
## M12 工坊場景（照使用者圖片：等角機庫模型屋）：黃色吊臂/機械臂、全息投影柱、
## 維修台、貨櫃、堆高機、黃色欄杆、藍色燈帶、牆面螢幕、能量罐。
## 全部程序化幾何、原創造型（不使用圖片素材），手機效能優先。
const Art := preload("res://scripts/visual/art_kit.gd")

static func build(parent: Node3D) -> Dictionary:
    var root := Node3D.new()
    root.name = "WorkshopScene"
    parent.add_child(root)
    var steel := Art.mat(Color(0.32, 0.38, 0.5), 0.55, 0.42)
    var dark := Art.mat(Color(0.1, 0.13, 0.22), 0.6, 0.45)
    var panel := Art.mat(Color(0.16, 0.21, 0.34), 0.55, 0.4)
    var yellow := Art.mat(Color(0.98, 0.72, 0.08), 0.35, 0.38)
    var yellow_dark := Art.mat(Color(0.72, 0.5, 0.05), 0.4, 0.45)
    var blue := Art.glow_mat(Color(0.15, 0.7, 1.0), 2.2)
    var cyan := Art.glow_mat(Color(0.35, 0.95, 1.0), 2.4)
    var orange := Art.glow_mat(Color(1.0, 0.55, 0.12), 1.8)
    var glass := Art.glass_mat(Color(0.25, 0.8, 1.0))
    var red := Art.mat(Color(0.75, 0.16, 0.14), 0.4, 0.45)
    _slab(root, steel, dark, blue, yellow)
    var hook := _crane(root, yellow, yellow_dark, dark, blue, orange)
    var arm := _robotic_arm(root, yellow, dark, cyan)
    var holo := _holo_column(root, steel, dark, glass, cyan, blue)
    _bench(root, panel, dark, glass, cyan, orange, yellow)
    _crates(root, panel, dark, blue, orange, red)
    _forklift(root, yellow, dark, blue)
    _railings(root, yellow)
    _screens(root, dark, glass, cyan, blue)
    _tanks(root, steel, glass, cyan)
    _floor_lights(root, blue, yellow)
    return {"root": root, "hook": hook, "arm": arm, "holo_figure": holo}

## 等角模型屋底座：厚板 + 藍色邊燈 + 黃黑警戒角。
static func _slab(root: Node3D, steel: Material, dark: Material, blue: Material, yellow: Material) -> void:
    Art.box(root, Vector3(19, 0.55, 13.5), Vector3(0, -0.56, -0.6), steel, Vector3.ZERO, "WorkshopSlab")
    Art.box(root, Vector3(18.4, 0.12, 12.9), Vector3(0, -0.3, -0.6), dark)
    for s in [-1.0, 1.0]:
        Art.box(root, Vector3(19, 0.1, 0.12), Vector3(0, -0.42, -0.6 + s * 6.78), blue)
        Art.box(root, Vector3(0.12, 0.1, 13.5), Vector3(s * 9.53, -0.42, -0.6), blue)
    for x in [-8.6, 8.6]:
        for z in [-6.4, 5.2]:
            Art.box(root, Vector3(1.1, 0.14, 0.3), Vector3(x, -0.22, z), yellow, Vector3(0, 45, 0))

## 黃色天車吊臂：雙柱 + 橫樑 + 滑車 + 吊索吊箱（hook 供搖晃動畫）。
static func _crane(root: Node3D, yellow: Material, yellow_dark: Material, dark: Material, blue: Material, orange: Material) -> Node3D:
    var crane := Node3D.new()
    crane.name = "YellowCrane"
    root.add_child(crane)
    for s in [-1.0, 1.0]:
        Art.box(crane, Vector3(0.55, 7.6, 0.55), Vector3(s * 6.4, 3.55, -3.6), yellow)
        Art.box(crane, Vector3(1.1, 0.5, 1.1), Vector3(s * 6.4, -0.05, -3.6), dark)
        Art.box(crane, Vector3(0.16, 7.0, 0.16), Vector3(s * 6.05, 3.55, -3.25), blue)
    Art.box(crane, Vector3(13.6, 0.65, 0.7), Vector3(0, 7.55, -3.6), yellow)
    Art.box(crane, Vector3(13.6, 0.18, 0.78), Vector3(0, 7.12, -3.6), yellow_dark)
    for i in range(-5, 6):
        Art.box(crane, Vector3(0.34, 0.5, 0.76), Vector3(float(i) * 1.15, 7.55, -3.6), dark, Vector3(0, 0, 28))
    Art.box(crane, Vector3(1.3, 0.85, 1.0), Vector3(-2.6, 7.0, -3.6), dark, Vector3.ZERO, "CraneTrolley")
    Art.sphere(crane, 0.16, Vector3(-2.6, 6.5, -3.6), orange, Vector3.ONE, "CraneBeacon")
    var hook := Node3D.new()
    hook.name = "CraneHook"
    hook.position = Vector3(-2.6, 6.55, -3.6)
    crane.add_child(hook)
    Art.cyl(hook, 0.035, 0.035, 2.6, Vector3(0, -1.3, 0), dark)
    Art.box(hook, Vector3(0.5, 0.4, 0.5), Vector3(0, -2.75, 0), yellow_dark)
    Art.box(hook, Vector3(1.5, 1.0, 1.1), Vector3(0, -3.5, 0), dark, Vector3.ZERO, "CraneLoad")
    Art.box(hook, Vector3(1.54, 0.16, 1.14), Vector3(0, -3.15, 0), blue)
    return hook

## 黃色焊接機械臂（右側）：底座 + 兩段臂 + 焊接光點，arm 供擺動。
static func _robotic_arm(root: Node3D, yellow: Material, dark: Material, cyan: Material) -> Node3D:
    Art.cyl(root, 1.15, 1.35, 0.4, Vector3(6.6, -0.05, 1.8), dark)
    Art.cyl(root, 0.95, 0.95, 0.16, Vector3(6.6, 0.22, 1.8), cyan)
    var arm := Node3D.new()
    arm.name = "RoboticArm"
    arm.position = Vector3(6.6, 0.3, 1.8)
    root.add_child(arm)
    Art.cyl(arm, 0.42, 0.55, 1.1, Vector3(0, 0.55, 0), yellow)
    Art.sphere(arm, 0.42, Vector3(0, 1.15, 0), dark)
    Art.box(arm, Vector3(0.42, 2.2, 0.42), Vector3(-0.55, 2.0, 0), yellow, Vector3(0, 0, 32))
    Art.sphere(arm, 0.34, Vector3(-1.15, 2.85, 0), dark)
    Art.box(arm, Vector3(0.32, 1.9, 0.32), Vector3(-1.75, 2.15, 0), yellow, Vector3(0, 0, -38))
    Art.cyl(arm, 0.06, 0.16, 0.55, Vector3(-2.3, 1.35, 0), dark, Vector3(0, 0, 20))
    Art.sphere(arm, 0.14, Vector3(-2.42, 1.08, 0), cyan, Vector3.ONE, "WeldPoint")
    var weld := OmniLight3D.new()
    weld.name = "WeldLight"
    weld.position = Vector3(-2.42, 1.1, 0.3)
    weld.light_color = Color(0.5, 0.85, 1.0)
    weld.light_energy = 1.4
    weld.omni_range = 5.0
    arm.add_child(weld)
    # 待焊盾牌件（紅色，呼應圖片右側維修件）
    Art.box(root, Vector3(1.5, 0.18, 2.1), Vector3(4.1, 0.55, 1.8), Art.mat(Color(0.8, 0.18, 0.16), 0.4, 0.4), Vector3(0, 18, 0), "RepairShield")
    Art.box(root, Vector3(0.16, 0.2, 1.7), Vector3(4.1, 0.68, 1.8), yellow, Vector3(0, 18, 0))
    Art.box(root, Vector3(1.2, 0.55, 1.2), Vector3(4.1, 0.05, 1.8), dark)
    return arm

## 全息投影柱（左側）：玻璃筒 + 上下環 + 筒內發光線框人形（旋轉）。
static func _holo_column(root: Node3D, steel: Material, dark: Material, glass: Material, cyan: Material, blue: Material) -> Node3D:
    var col := Node3D.new()
    col.name = "HoloColumn"
    col.position = Vector3(-6.7, 0, 0.6)
    root.add_child(col)
    Art.cyl(col, 1.25, 1.45, 0.55, Vector3(0, 0.0, 0), steel)
    Art.cyl(col, 1.05, 1.05, 0.18, Vector3(0, 0.35, 0), blue)
    var tube := Art.cyl(col, 0.95, 0.95, 3.1, Vector3(0, 2.0, 0), glass, Vector3.ZERO, "HoloTube")
    tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    Art.cyl(col, 1.15, 1.0, 0.45, Vector3(0, 3.75, 0), steel)
    Art.torus(col, 0.98, 1.12, Vector3(0, 3.5, 0), cyan)
    var fig := Node3D.new()
    fig.name = "HoloFigure"
    fig.position = Vector3(0, 0.55, 0)
    col.add_child(fig)
    Art.sphere(fig, 0.24, Vector3(0, 2.45, 0), cyan)
    Art.box(fig, Vector3(0.62, 0.95, 0.3), Vector3(0, 1.75, 0), cyan)
    Art.box(fig, Vector3(0.85, 0.22, 0.34), Vector3(0, 2.15, 0), cyan)
    for s in [-1.0, 1.0]:
        Art.box(fig, Vector3(0.2, 1.05, 0.24), Vector3(s * 0.55, 1.6, 0), cyan, Vector3(0, 0, s * 8))
        Art.box(fig, Vector3(0.26, 1.25, 0.3), Vector3(s * 0.24, 0.62, 0), cyan)
    Art.torus(fig, 0.7, 0.8, Vector3(0, 0.08, 0), blue)
    return fig

## 中央維修台：桌面工具 + 漂浮全息螢幕 + 椅子。
static func _bench(root: Node3D, panel: Material, dark: Material, glass: Material, cyan: Material, orange: Material, yellow: Material) -> void:
    var bench := Node3D.new()
    bench.name = "MaintenanceBench"
    bench.position = Vector3(-1.8, 0, 4.3)
    bench.rotation_degrees.y = -12
    root.add_child(bench)
    Art.box(bench, Vector3(4.2, 0.22, 1.7), Vector3(0, 0.95, 0), panel)
    Art.box(bench, Vector3(4.2, 0.14, 0.14), Vector3(0, 0.8, 0.85), cyan)
    for x in [-1.9, 1.9]:
        Art.box(bench, Vector3(0.5, 0.95, 1.4), Vector3(x, 0.45, 0), dark)
    for i in 5:
        var m: Material = [orange, yellow, cyan, panel, dark][i]
        Art.box(bench, Vector3(0.5, 0.28, 0.4), Vector3(-1.6 + float(i) * 0.8, 1.2, 0.35), m, Vector3(0, float(i) * 17, 0))
    Art.cyl(bench, 0.16, 0.16, 0.5, Vector3(1.5, 1.3, -0.4), cyan)
    var screen := Art.box(bench, Vector3(2.2, 1.4, 0.06), Vector3(-0.4, 2.15, -0.55), glass, Vector3(-14, 0, 0), "BenchHoloScreen")
    screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    Art.box(bench, Vector3(0.5, 0.85, 0.08), Vector3(-0.4, 2.1, -0.48), cyan, Vector3(-14, 0, 0))
    Art.sphere(bench, 0.2, Vector3(-0.4, 2.75, -0.62), cyan)
    Art.cyl(bench, 0.34, 0.34, 0.14, Vector3(0.6, 0.62, 1.25), dark)
    Art.cyl(bench, 0.07, 0.07, 0.6, Vector3(0.6, 0.3, 1.25), dark)

## 貨櫃與零件箱堆疊（藍/紅/灰，發光邊條）。
static func _crates(root: Node3D, panel: Material, dark: Material, blue: Material, orange: Material, red: Material) -> void:
    var spots := [
        [Vector3(7.6, 0.35, -5.6), 0.0], [Vector3(7.6, 1.35, -5.6), 8.0],
        [Vector3(5.9, 0.35, -5.9), -6.0], [Vector3(-8.0, 0.35, 4.6), 14.0],
        [Vector3(-8.0, 1.3, 4.6), 4.0], [Vector3(8.2, 0.35, 4.9), -10.0],
        [Vector3(3.4, 0.3, 5.6), 20.0]]
    var mats: Array = [panel, red, dark, panel, orange, dark, panel]
    for i in spots.size():
        var pos: Vector3 = spots[i][0]
        var rot := float(spots[i][1])
        var crate := Art.box(root, Vector3(1.6, 0.95, 1.2), pos, mats[i], Vector3(0, rot, 0), "Crate" if i == 0 else "")
        Art.box(root, Vector3(1.64, 0.12, 1.24), pos + Vector3(0, 0.42, 0), blue if i % 2 == 0 else orange, Vector3(0, rot, 0))
        crate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## 黃色堆高機（左前）。
static func _forklift(root: Node3D, yellow: Material, dark: Material, blue: Material) -> void:
    var fk := Node3D.new()
    fk.name = "Forklift"
    fk.position = Vector3(-5.6, 0, 4.9)
    fk.rotation_degrees.y = 38
    root.add_child(fk)
    Art.box(fk, Vector3(1.05, 0.75, 1.9), Vector3(0, 0.62, 0), yellow)
    Art.box(fk, Vector3(0.95, 0.16, 1.0), Vector3(0, 1.75, -0.25), yellow)
    for x in [-0.42, 0.42]:
        for z in [-0.7, 0.25]:
            Art.box(fk, Vector3(0.1, 0.85, 0.1), Vector3(x, 1.3, z), dark)
        Art.cyl(fk, 0.34, 0.34, 0.22, Vector3(x * 1.25, 0.34, 0.62), dark, Vector3(0, 0, 90))
        Art.cyl(fk, 0.26, 0.26, 0.2, Vector3(x * 1.25, 0.26, -0.68), dark, Vector3(0, 0, 90))
        Art.box(fk, Vector3(0.1, 2.1, 0.12), Vector3(x, 1.15, 1.05), dark)
        Art.box(fk, Vector3(0.16, 0.07, 1.0), Vector3(x, 0.1, 1.55), dark)
    Art.box(fk, Vector3(0.9, 0.14, 0.1), Vector3(0, 2.05, 1.05), yellow)
    Art.sphere(fk, 0.11, Vector3(0, 1.95, -0.25), blue, Vector3.ONE, "ForkliftBeacon")

## 黃色安全欄杆（底座前緣與左側，留中央通道）。
static func _railings(root: Node3D, yellow: Material) -> void:
    var rail := Node3D.new()
    rail.name = "SafetyRailings"
    root.add_child(rail)
    for seg in [[-9.0, -3.4], [3.4, 9.0]]:
        var x0 := float(seg[0])
        var x1 := float(seg[1])
        Art.cyl(rail, 0.05, 0.05, x1 - x0, Vector3((x0 + x1) * 0.5, 0.75, 5.95), yellow, Vector3(0, 0, 90))
        Art.cyl(rail, 0.04, 0.04, x1 - x0, Vector3((x0 + x1) * 0.5, 0.38, 5.95), yellow, Vector3(0, 0, 90))
        var n := int((x1 - x0) / 1.4)
        for i in n + 1:
            Art.cyl(rail, 0.05, 0.05, 0.95, Vector3(x0 + float(i) * 1.4, 0.28, 5.95), yellow)
    for i in 5:
        Art.cyl(rail, 0.05, 0.05, 0.95, Vector3(-9.0, 0.28, 5.95 - float(i) * 1.6), yellow)
    Art.cyl(rail, 0.05, 0.05, 6.4, Vector3(-9.0, 0.75, 2.75), yellow, Vector3(90, 0, 0))

## 後牆藍色螢幕（機器人藍圖剪影）+ 側牆燈帶。
static func _screens(root: Node3D, dark: Material, glass: Material, cyan: Material, blue: Material) -> void:
    for sx in [-5.6, 5.6]:
        Art.box(root, Vector3(3.0, 2.3, 0.16), Vector3(sx, 4.6, -6.55), dark)
        var scr := Art.box(root, Vector3(2.7, 2.0, 0.08), Vector3(sx, 4.6, -6.44), glass, Vector3.ZERO, "WallScreen")
        scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        Art.sphere(root, 0.22, Vector3(sx, 5.25, -6.36), cyan)
        Art.box(root, Vector3(0.62, 0.9, 0.06), Vector3(sx, 4.6, -6.36), cyan)
        for s in [-1.0, 1.0]:
            Art.box(root, Vector3(0.2, 1.0, 0.06), Vector3(sx + s * 0.52, 4.5, -6.36), cyan)
            Art.box(root, Vector3(0.26, 1.0, 0.06), Vector3(sx + s * 0.22, 3.75, -6.36), cyan)
    for s in [-1.0, 1.0]:
        Art.box(root, Vector3(0.14, 0.14, 9.0), Vector3(s * 8.9, 3.4, -2.2), blue)
        Art.box(root, Vector3(0.14, 0.14, 9.0), Vector3(s * 8.9, 1.6, -2.2), blue)

## 能量罐（右前玻璃筒藍芯）與地面藍色導引燈帶。
static func _tanks(root: Node3D, steel: Material, glass: Material, cyan: Material) -> void:
    for i in 3:
        var pos := Vector3(7.3 + float(i) * 0.85, 0, 5.3 - float(i) * 0.4)
        Art.cyl(root, 0.34, 0.4, 0.3, pos + Vector3(0, 0.0, 0), steel)
        var tank := Art.cyl(root, 0.3, 0.3, 1.25, pos + Vector3(0, 0.8, 0), glass, Vector3.ZERO, "EnergyTank" if i == 0 else "")
        tank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        Art.cyl(root, 0.16, 0.16, 0.95, pos + Vector3(0, 0.72, 0), cyan)

static func _floor_lights(root: Node3D, blue: Material, yellow: Material) -> void:
    for s in [-1.0, 1.0]:
        Art.box(root, Vector3(0.16, 0.05, 11.5), Vector3(s * 3.1, -0.2, -0.4), blue)
        Art.box(root, Vector3(7.5, 0.05, 0.16), Vector3(s * 5.2, -0.2, 3.1), yellow)
    for i in range(-3, 4):
        Art.box(root, Vector3(0.5, 0.05, 0.16), Vector3(float(i) * 1.1, -0.2, 5.5), yellow, Vector3(0, 35, 0))
