extends RefCounted
## M9 Blender 高模 PBR GLB 巨型機甲 / Boss（assets/models/mech.glb、boss.glb），
## 缺檔退回 M8 程序化建模。命名節點 CoreGlow/HeatBlade/RailgunMuzzle/WeakCore 保留。

const Art := preload("res://scripts/visual/art_kit.gd")
const ModelLoader := preload("res://scripts/visual/model_loader.gd")

static func build_player_mech() -> Node3D:
	var glb := ModelLoader.load_model("res://assets/models/mech.glb")
	if glb != null:
		glb.name = "GiantMech"
		return glb
	var root := Node3D.new()
	root.name = "GiantMech"
	var armor := Art.mat(Color(0.16, 0.42, 0.85), 0.6, 0.3)
	var white := Art.mat(Color(0.88, 0.90, 0.94), 0.5, 0.35)
	var dark := Art.mat(Color(0.08, 0.09, 0.13), 0.65, 0.4)
	var joint := Art.mat(Color(0.34, 0.38, 0.46), 0.8, 0.28)
	var glow := Art.glow_mat(Color(0.2, 0.85, 1.0), 2.3)
	var blade := Art.glow_mat(Color(1.0, 0.55, 0.15), 2.0)
	# 腿：大腿裝甲、膝尖、小腿推進器、腳尖
	for side in [-1.0, 1.0]:
		Art.armor_plate(root, Vector3(0.95, 1.75, 1.1), Vector3(side * 0.78, 2.2, 0.05),
			armor, glow, dark)
		Art.cyl(root, 0.44, 0.44, 0.7, Vector3(side * 0.78, 1.18, 0), joint, Vector3(0, 0, 90))
		Art.prism(root, Vector3(0.7, 0.7, 0.35), Vector3(side * 0.78, 1.25, 0.62), white, Vector3(90, 0, 0))
		Art.armor_plate(root, Vector3(1.0, 1.55, 1.2), Vector3(side * 0.78, 0.58, 0.05),
			white, glow, dark)
		Art.thruster(root, Vector3(side * 0.78, 0.85, -0.85), 1.7, dark, glow)
		Art.box(root, Vector3(1.05, 0.34, 1.8), Vector3(side * 0.78, 0.17, 0.28), dark)
		Art.prism(root, Vector3(0.95, 0.3, 0.6), Vector3(side * 0.78, 0.2, 1.25), armor, Vector3(90, 0, 0))
	# 軀幹：分層胸甲、核心環、散熱、裙甲
	Art.box(root, Vector3(2.5, 2.0, 1.35), Vector3(0, 4.15, 0), armor)
	Art.armor_plate(root, Vector3(1.05, 1.25, 0.28), Vector3(-0.62, 4.5, 0.72),
		white, glow, dark, Vector3(-5, 10, 0))
	Art.armor_plate(root, Vector3(1.05, 1.25, 0.28), Vector3(0.62, 4.5, 0.72),
		white, glow, dark, Vector3(-5, -10, 0))
	Art.torus(root, 0.4, 0.56, Vector3(0, 4.55, 0.9), joint, Vector3(90, 0, 0), "CoreRing")
	Art.sphere(root, 0.36, Vector3(0, 4.55, 0.95), glow, Vector3(1, 1, 0.55), "CoreGlow")
	Art.vents(root, Vector3(-0.75, 3.55, 0.72), 0.7, 4, dark)
	Art.vents(root, Vector3(0.75, 3.55, 0.72), 0.7, 4, dark)
	Art.box(root, Vector3(1.85, 0.62, 1.15), Vector3(0, 2.95, 0), dark)
	for side in [-1.0, 1.0]:
		Art.armor_plate(root, Vector3(0.95, 1.15, 0.22), Vector3(side * 0.95, 2.55, 0.45),
			armor, glow, dark, Vector3(14, side * -12, side * 6))
	# 背包：翼、燃料罐、主推進器
	Art.box(root, Vector3(1.95, 1.5, 0.72), Vector3(0, 4.3, -1.02), dark)
	Art.vents(root, Vector3(0, 4.75, -1.42), 1.2, 4, joint)
	for side in [-1.0, 1.0]:
		Art.cyl(root, 0.36, 0.42, 1.5, Vector3(side * 0.62, 4.4, -1.5), armor)
		Art.torus(root, 0.4, 0.5, Vector3(side * 0.62, 4.95, -1.5), glow)
		Art.thruster(root, Vector3(side * 0.62, 3.55, -1.5), 2.1, dark, glow)
		Art.box(root, Vector3(2.3, 0.14, 0.95), Vector3(side * 1.85, 5.25, -1.25),
			white, Vector3(0, side * -16, side * 18)) # 翼
		Art.box(root, Vector3(2.2, 0.07, 0.22), Vector3(side * 1.88, 5.32, -1.62),
			glow, Vector3(0, side * -16, side * 18))
	# 頭部：面甲、雙眼、V 鰭
	Art.box(root, Vector3(0.88, 0.78, 0.88), Vector3(0, 5.68, 0), white)
	Art.box(root, Vector3(0.94, 0.24, 0.94), Vector3(0, 6.1, 0), armor)
	Art.box(root, Vector3(0.7, 0.26, 0.08), Vector3(0, 5.74, 0.46), dark)
	Art.box(root, Vector3(0.2, 0.07, 0.04), Vector3(-0.18, 5.78, 0.51), glow, Vector3.ZERO, "EyeGlow")
	Art.box(root, Vector3(0.2, 0.07, 0.04), Vector3(0.18, 5.78, 0.51), glow, Vector3.ZERO, "EyeGlowR")
	Art.box(root, Vector3(0.09, 0.95, 0.3), Vector3(-0.42, 6.55, 0.1), blade, Vector3(0, 0, 22))
	Art.box(root, Vector3(0.09, 0.95, 0.3), Vector3(0.42, 6.55, 0.1), blade, Vector3(0, 0, -22))
	# 左臂 + 盾板 + 熱能軍刀
	Art.sphere(root, 0.74, Vector3(-1.68, 4.98, 0), joint)
	Art.armor_plate(root, Vector3(1.05, 1.1, 1.25), Vector3(-1.85, 5.25, 0), armor, glow, dark, Vector3(0, 0, 8))
	Art.cyl(root, 0.4, 0.34, 1.5, Vector3(-1.9, 3.92, 0), dark)
	Art.armor_plate(root, Vector3(0.85, 1.65, 0.95), Vector3(-1.95, 2.55, 0.02), armor, blade, dark)
	Art.armor_plate(root, Vector3(0.22, 2.1, 1.35), Vector3(-2.55, 2.7, 0.15), white, glow, dark, Vector3(0, 12, 4)) # 盾板
	Art.box(root, Vector3(0.2, 0.55, 0.42), Vector3(-1.95, 1.55, 0.3), dark) # 刀柄
	Art.box(root, Vector3(0.13, 2.7, 0.52), Vector3(-1.95, 0.05, 0.42), blade, Vector3(6, 0, 0), "HeatBlade")
	Art.box(root, Vector3(0.05, 2.7, 0.1), Vector3(-1.95, 0.05, 0.7), glow, Vector3(6, 0, 0))
	# 右臂 + 肩載磁軌炮（線圈環）
	Art.sphere(root, 0.74, Vector3(1.68, 4.98, 0), joint)
	Art.armor_plate(root, Vector3(1.05, 1.1, 1.25), Vector3(1.85, 5.25, 0), armor, glow, dark, Vector3(0, 0, -8))
	Art.cyl(root, 0.4, 0.34, 1.5, Vector3(1.9, 3.92, 0), dark)
	Art.armor_plate(root, Vector3(0.85, 1.65, 0.95), Vector3(1.95, 2.55, 0.02), armor, glow, dark)
	Art.box(root, Vector3(0.72, 0.72, 1.0), Vector3(1.68, 5.95, -0.55), white)
	Art.box(root, Vector3(0.34, 0.34, 2.9), Vector3(1.68, 5.95, 0.85), dark)
	for i in 4:
		Art.torus(root, 0.3, 0.44, Vector3(1.68, 5.95, 0.15 + float(i) * 0.62), glow, Vector3(90, 0, 0))
	Art.cyl(root, 0.13, 0.2, 0.55, Vector3(1.68, 5.95, 2.45), glow, Vector3(90, 0, 0), "RailgunMuzzle")
	return root

static func build_boss_mech() -> Node3D:
	var glb := ModelLoader.load_model("res://assets/models/boss.glb")
	if glb != null:
		glb.name = "BossMech"
		return glb
	var root := Node3D.new()
	root.name = "BossMech"
	var armor := Art.mat(Color(0.55, 0.10, 0.14), 0.55, 0.4)
	var dark := Art.mat(Color(0.10, 0.08, 0.10), 0.65, 0.45)
	var joint := Art.mat(Color(0.3, 0.26, 0.3), 0.8, 0.3)
	var glow := Art.glow_mat(Color(1.0, 0.25, 0.1), 2.5)
	for side in [-1.0, 1.0]:
		Art.armor_plate(root, Vector3(1.25, 2.0, 1.4), Vector3(side * 0.98, 2.55, 0.05),
			armor, glow, dark)
		Art.cyl(root, 0.52, 0.52, 0.8, Vector3(side * 0.98, 1.45, 0), joint, Vector3(0, 0, 90))
		Art.prism(root, Vector3(0.85, 0.85, 0.4), Vector3(side * 0.98, 1.55, 0.75), glow)
		Art.armor_plate(root, Vector3(1.35, 1.8, 1.55), Vector3(side * 0.98, 0.78, 0.05),
			dark, glow, armor)
		Art.thruster(root, Vector3(side * 0.98, 1.0, -1.0), 1.9, dark, glow)
		Art.box(root, Vector3(1.4, 0.42, 2.2), Vector3(side * 0.98, 0.21, 0.32), dark)
		for claw_i in 3: # 腳爪
			Art.prism(root, Vector3(0.3, 0.28, 0.8),
				Vector3(side * 0.98 + (float(claw_i) - 1.0) * 0.42, 0.18, 1.55), joint, Vector3(90, 0, 0))
	# 軀幹與弱點核心
	Art.box(root, Vector3(3.4, 2.5, 1.85), Vector3(0, 4.95, 0), armor)
	Art.armor_plate(root, Vector3(1.35, 1.5, 0.3), Vector3(-0.85, 5.35, 0.95),
		armor, glow, dark, Vector3(-4, 12, 0))
	Art.armor_plate(root, Vector3(1.35, 1.5, 0.3), Vector3(0.85, 5.35, 0.95),
		armor, glow, dark, Vector3(-4, -12, 0))
	Art.torus(root, 0.58, 0.78, Vector3(0, 5.35, 1.12), joint, Vector3(90, 0, 0), "CoreRing")
	Art.sphere(root, 0.52, Vector3(0, 5.35, 1.18), glow, Vector3(1, 1, 0.55), "WeakCore")
	Art.vents(root, Vector3(-1.0, 4.15, 0.95), 0.9, 4, dark)
	Art.vents(root, Vector3(1.0, 4.15, 0.95), 0.9, 4, dark)
	Art.box(root, Vector3(2.45, 0.72, 1.45), Vector3(0, 3.42, 0), dark)
	for side in [-1.0, 1.0]: # 背部散熱鰭
		Art.box(root, Vector3(0.18, 2.2, 0.9), Vector3(side * 0.9, 5.9, -1.15),
			dark, Vector3(-14, 0, side * 12))
		Art.box(root, Vector3(0.08, 2.0, 0.2), Vector3(side * 1.02, 5.95, -1.5),
			glow, Vector3(-14, 0, side * 12))
	# 頭部：角盔 + 紅眼
	Art.box(root, Vector3(1.05, 0.9, 1.05), Vector3(0, 6.78, 0), dark)
	Art.box(root, Vector3(0.85, 0.24, 0.08), Vector3(0, 6.88, 0.54), glow, Vector3.ZERO, "EyeGlow")
	for side in [-1.0, 1.0]:
		Art.cyl(root, 0.02, 0.17, 1.35, Vector3(side * 0.72, 7.35, -0.1),
			joint, Vector3(-18, 0, side * -38)) # 角
		Art.box(root, Vector3(0.5, 0.6, 0.7), Vector3(side * 0.68, 6.55, 0), armor, Vector3(0, 0, side * 10))
	# 雙臂巨爪 + 雙肩炮
	for side in [-1.0, 1.0]:
		Art.sphere(root, 0.98, Vector3(side * 2.25, 5.85, 0), joint)
		Art.armor_plate(root, Vector3(1.35, 1.35, 1.5), Vector3(side * 2.45, 6.15, 0),
			armor, glow, dark, Vector3(0, 0, side * -8))
		Art.cyl(root, 0.52, 0.44, 1.9, Vector3(side * 2.52, 4.45, 0), dark)
		Art.armor_plate(root, Vector3(1.12, 2.05, 1.22), Vector3(side * 2.58, 2.72, 0.02),
			armor, glow, dark)
		for claw in [-0.36, 0.0, 0.36]:
			Art.cyl(root, 0.015, 0.13, 1.55, Vector3(side * 2.58 + claw, 1.05, 0.3),
				glow, Vector3(14, 0, claw * 28.0)) # 巨爪
		Art.box(root, Vector3(0.78, 0.78, 1.1), Vector3(side * 2.25, 7.05, -0.6), dark)
		Art.cyl(root, 0.24, 0.3, 3.0, Vector3(side * 2.25, 7.05, 0.95), joint, Vector3(90, 0, 0))
		for i in 3:
			Art.torus(root, 0.34, 0.47, Vector3(side * 2.25, 7.05, 0.35 + float(i) * 0.85), glow, Vector3(90, 0, 0))
		Art.cyl(root, 0.16, 0.24, 0.6, Vector3(side * 2.25, 7.05, 2.65), glow, Vector3(90, 0, 0), "BossMuzzle")
	return root
