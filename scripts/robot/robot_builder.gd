extends RefCounted
## M9 Blender 高模 PBR GLB 機器人（assets/models/robot.glb），缺檔退回 M8 程序化。
## 七個實體核心部位各有獨立掛載點 Node3D（裝備掛載於此）；左右共用造型、掛載獨立。

const Art := preload("res://scripts/visual/art_kit.gd")
const ModelLoader := preload("res://scripts/visual/model_loader.gd")
const MODEL_PATHS := ["res://assets/models/robot.glb", "res://assets/models/robot_b.glb",
	"res://assets/models/robot_c.b64"]
const VARIANT_NAMES := ["A型", "B型重裝突擊", "C型 Tripo測試（免費非商用）"]

const PART_NAMES := {
	"head": "頭部", "torso": "軀幹", "arm_l": "左臂", "arm_r": "右臂",
	"leg_l": "左腿", "leg_r": "右腿", "backpack": "背包",
}
const DEFAULT_COLORS := {
	"head": Color(0.95, 0.96, 0.98), "torso": Color(0.85, 0.16, 0.18),
	"arm_l": Color(0.12, 0.38, 0.95), "arm_r": Color(0.12, 0.38, 0.95),
	"leg_l": Color(0.92, 0.93, 0.96), "leg_r": Color(0.92, 0.93, 0.96),
	"backpack": Color(0.12, 0.38, 0.95),
}
## M18 新B型重裝突擊專屬配色（石墨/燃橙/沙色），勿用A型白藍紅覆寫
const DEFAULT_COLORS_B := {
	"head": Color(0.23, 0.24, 0.28), "torso": Color(0.95, 0.45, 0.12),
	"arm_l": Color(0.27, 0.28, 0.33), "arm_r": Color(0.27, 0.28, 0.33),
	"leg_l": Color(0.83, 0.71, 0.50), "leg_r": Color(0.83, 0.71, 0.50),
	"backpack": Color(0.23, 0.24, 0.28),
}
const COLOR_CYCLE: Array[Color] = [
	Color(0.15, 0.45, 0.85), Color(0.85, 0.20, 0.25), Color(0.20, 0.75, 0.35),
	Color(0.90, 0.65, 0.10), Color(0.60, 0.30, 0.90), Color(0.85, 0.88, 0.92),
]

var mounts: Dictionary = {}
var _materials: Dictionary = {}
var _dark := Art.mat(Color(0.07, 0.08, 0.12), 0.65, 0.42)
var _joint := Art.mat(Color(0.32, 0.36, 0.44), 0.8, 0.28)
var _glow := Art.glow_mat(Color(0.25, 0.9, 1.0), 2.4)
var _accent := Art.glow_mat(Color(1.0, 0.62, 0.15), 1.6)

var using_glb := false
var _colors: Dictionary = {}

var variant := 0

func build(p_variant: int = 0) -> Node3D:
	variant = clampi(p_variant, 0, 2)
	mounts.clear()
	_materials.clear()
	var glb: Node3D = ModelLoader.load_b64_model(MODEL_PATHS[variant]) if MODEL_PATHS[variant].ends_with(".b64") else ModelLoader.load_model(MODEL_PATHS[variant])
	if glb != null:
		using_glb = true
		glb.name = "Robot"
		for pid in PART_NAMES:
			var mount := glb.find_child("Mount_" + pid, true, false) as Node3D
			mounts[pid] = mount
			for mi in mount.find_children("*", "MeshInstance3D", true, false):
				var mesh_instance := mi as MeshInstance3D
				for s in mesh_instance.mesh.get_surface_count():
					var mat := mesh_instance.get_surface_override_material(s) as StandardMaterial3D
					if mat != null and mat.resource_name == "armor_" + pid:
						var defaults: Dictionary = DEFAULT_COLORS_B if variant == 1 else DEFAULT_COLORS
						mat.albedo_color = _colors.get(pid, defaults[pid])
						_materials[pid] = mat
		return glb
	using_glb = false
	var root := Node3D.new()
	root.name = "Robot"
	_add_part(root, "leg_l", Vector3(-0.34, 0, 0), func(m: Node3D, mat: Material) -> void: _leg(m, mat, -1.0))
	_add_part(root, "leg_r", Vector3(0.34, 0, 0), func(m: Node3D, mat: Material) -> void: _leg(m, mat, 1.0))
	_add_part(root, "torso", Vector3(0, 1.55, 0), _torso)
	_add_part(root, "arm_l", Vector3(-0.88, 2.28, 0), func(m: Node3D, mat: Material) -> void: _arm(m, mat, -1.0))
	_add_part(root, "arm_r", Vector3(0.88, 2.28, 0), func(m: Node3D, mat: Material) -> void: _arm(m, mat, 1.0))
	_add_part(root, "head", Vector3(0, 2.78, 0), _head)
	_add_part(root, "backpack", Vector3(0, 1.98, -0.5), _backpack)
	return root

func set_part_color(part_id: String, color: Color) -> void:
	_colors[part_id] = color
	if _materials.has(part_id):
		(_materials[part_id] as StandardMaterial3D).albedo_color = color

func get_part_color(part_id: String) -> Color:
	if _materials.has(part_id):
		return (_materials[part_id] as StandardMaterial3D).albedo_color
	return _colors.get(part_id, DEFAULT_COLORS.get(part_id, Color.WHITE))

func highlight(part_id: String) -> void:
	for pid in _materials:
		var m := _materials[pid] as StandardMaterial3D
		m.emission_enabled = pid == part_id
		if m.emission_enabled:
			m.emission = Color(1.0, 0.85, 0.2)
			m.emission_energy_multiplier = 0.22

func _add_part(root: Node3D, part_id: String, pos: Vector3, builder: Callable) -> void:
	var mount := Node3D.new()
	mount.name = "Mount_" + part_id
	mount.position = pos
	var mat := Art.mat(DEFAULT_COLORS[part_id], 0.58, 0.32)
	_materials[part_id] = mat
	root.add_child(mount)
	mounts[part_id] = mount
	builder.call(mount, mat)

func _head(m: Node3D, mat: Material) -> void:
	Art.box(m, Vector3(0.52, 0.48, 0.54), Vector3(0, 0.26, 0), mat)
	Art.box(m, Vector3(0.58, 0.16, 0.58), Vector3(0, 0.52, 0), _dark) # 頭盔頂
	Art.prism(m, Vector3(0.5, 0.2, 0.5), Vector3(0, 0.62, 0.02), mat, Vector3(0, 0, 0))
	# 發光面甲與雙眼
	Art.box(m, Vector3(0.44, 0.2, 0.05), Vector3(0, 0.3, 0.29), _dark)
	Art.box(m, Vector3(0.13, 0.055, 0.03), Vector3(-0.12, 0.32, 0.32), _glow, Vector3.ZERO, "EyeGlow")
	Art.box(m, Vector3(0.13, 0.055, 0.03), Vector3(0.12, 0.32, 0.32), _glow, Vector3.ZERO, "EyeGlowR")
	Art.box(m, Vector3(0.2, 0.06, 0.04), Vector3(0, 0.13, 0.3), _joint) # 口部格柵座
	Art.vents(m, Vector3(0, 0.13, 0.33), 0.16, 2, _dark)
	# V 字天線鰭
	Art.box(m, Vector3(0.05, 0.42, 0.14), Vector3(-0.2, 0.78, 0.08), _accent, Vector3(0, 0, 24))
	Art.box(m, Vector3(0.05, 0.42, 0.14), Vector3(0.2, 0.78, 0.08), _accent, Vector3(0, 0, -24))
	Art.cyl(m, 0.018, 0.018, 0.5, Vector3(0.3, 0.82, -0.1), _joint)
	Art.sphere(m, 0.05, Vector3(0.3, 1.08, -0.1), _accent, Vector3.ONE, "AntennaLight")
	for side in [-1.0, 1.0]: # 耳部感測艙
		Art.cyl(m, 0.14, 0.14, 0.12, Vector3(side * 0.32, 0.28, 0), _joint, Vector3(0, 0, 90))
		Art.cyl(m, 0.07, 0.07, 0.05, Vector3(side * 0.4, 0.28, 0), _glow, Vector3(0, 0, 90))

func _torso(m: Node3D, mat: Material) -> void:
	Art.box(m, Vector3(0.62, 0.3, 0.5), Vector3(0, 0.78, 0), _dark) # 頸座
	Art.box(m, Vector3(1.08, 0.92, 0.64), Vector3(0, 0.42, 0), mat)
	Art.armor_plate(m, Vector3(0.46, 0.52, 0.12), Vector3(-0.28, 0.58, 0.36), mat, _glow, _dark, Vector3(-6, 8, 0))
	Art.armor_plate(m, Vector3(0.46, 0.52, 0.12), Vector3(0.28, 0.58, 0.36), mat, _glow, _dark, Vector3(-6, -8, 0))
	# 中央核心：外環 + 發光芯（命名供脈動）
	Art.torus(m, 0.17, 0.24, Vector3(0, 0.58, 0.42), _joint, Vector3(90, 0, 0), "CoreRing")
	Art.sphere(m, 0.15, Vector3(0, 0.58, 0.44), _glow, Vector3(1, 1, 0.55), "CoreGlow")
	Art.vents(m, Vector3(-0.34, 0.12, 0.34), 0.3, 3, _dark)
	Art.vents(m, Vector3(0.34, 0.12, 0.34), 0.3, 3, _dark)
	Art.box(m, Vector3(0.84, 0.3, 0.58), Vector3(0, -0.14, 0), _dark) # 腰部
	Art.box(m, Vector3(0.5, 0.1, 0.06), Vector3(0, -0.1, 0.31), _accent) # 腰帶飾條
	for side in [-1.0, 1.0]: # 裙甲
		Art.armor_plate(m, Vector3(0.42, 0.55, 0.1), Vector3(side * 0.42, -0.42, 0.22),
			mat, _accent, _dark, Vector3(14, side * -10, side * 6))
		Art.armor_plate(m, Vector3(0.4, 0.5, 0.1), Vector3(side * 0.58, -0.4, -0.12),
			mat, _accent, _dark, Vector3(8, side * -55, side * 8))

func _arm(m: Node3D, mat: Material, side: float) -> void:
	Art.sphere(m, 0.3, Vector3(side * 0.1, 0, 0), _joint) # 肩關節
	Art.armor_plate(m, Vector3(0.52, 0.55, 0.62), Vector3(side * 0.22, 0.14, 0),
		mat, _glow, _dark, Vector3(0, 0, side * -8)) # 肩甲
	Art.box(m, Vector3(0.56, 0.1, 0.66), Vector3(side * 0.24, 0.46, 0), _dark, Vector3(0, 0, side * -8))
	Art.cyl(m, 0.17, 0.14, 0.62, Vector3(side * 0.2, -0.48, 0), _joint) # 上臂
	Art.sphere(m, 0.19, Vector3(side * 0.2, -0.82, 0), _dark) # 肘關節
	Art.armor_plate(m, Vector3(0.42, 0.78, 0.5), Vector3(side * 0.22, -1.22, 0.02),
		mat, _accent, _dark) # 前臂裝甲
	Art.box(m, Vector3(0.08, 0.5, 0.3), Vector3(side * 0.48, -1.2, 0), _dark, Vector3(0, 0, side * 5)) # 前臂鰭
	Art.box(m, Vector3(0.28, 0.32, 0.32), Vector3(side * 0.22, -1.78, 0), _dark) # 手掌
	for i in 3: # 手指
		Art.box(m, Vector3(0.07, 0.22, 0.07),
			Vector3(side * 0.22 + (float(i) - 1.0) * 0.1, -2.02, 0.06), _joint, Vector3(18, 0, 0))

func _leg(m: Node3D, mat: Material, side: float) -> void:
	Art.armor_plate(m, Vector3(0.46, 0.82, 0.54), Vector3(0, 1.06, 0.02), mat, _glow, _dark) # 大腿
	Art.cyl(m, 0.21, 0.21, 0.34, Vector3(0, 0.58, 0), _joint, Vector3(0, 0, 90)) # 膝軸
	Art.prism(m, Vector3(0.34, 0.34, 0.16), Vector3(0, 0.6, 0.3), _accent) # 膝甲尖
	Art.armor_plate(m, Vector3(0.5, 0.78, 0.6), Vector3(0, 0.3, 0.02), mat, _accent, _dark) # 小腿
	Art.vents(m, Vector3(side * 0.27, 0.42, 0), 0.34, 3, _dark, Vector3(0, 90, 0))
	Art.thruster(m, Vector3(0, 0.34, -0.42), 0.85, _dark, _glow) # 小腿推進器
	Art.box(m, Vector3(0.48, 0.17, 0.86), Vector3(0, 0.09, 0.14), _dark) # 腳掌
	Art.prism(m, Vector3(0.44, 0.16, 0.34), Vector3(0, 0.1, 0.62), mat, Vector3(90, 0, 0)) # 腳尖
	Art.box(m, Vector3(0.5, 0.06, 0.1), Vector3(0, 0.2, 0.42), _glow)

func _backpack(m: Node3D, mat: Material) -> void:
	Art.box(m, Vector3(0.88, 1.02, 0.42), Vector3(0, 0, 0), mat)
	Art.armor_plate(m, Vector3(0.7, 0.8, 0.1), Vector3(0, 0.05, -0.26), mat, _accent, _dark)
	Art.vents(m, Vector3(0, 0.32, -0.34), 0.5, 3, _dark)
	for side in [-1.0, 1.0]:
		Art.cyl(m, 0.19, 0.22, 1.05, Vector3(side * 0.34, 0.12, -0.3), _joint) # 燃料罐
		Art.torus(m, 0.2, 0.25, Vector3(side * 0.34, 0.42, -0.3), _accent)
		Art.thruster(m, Vector3(side * 0.34, -0.52, -0.3), 1.25, _dark, _glow) # 主推進器
		# 背包翼
		Art.box(m, Vector3(0.95, 0.07, 0.42), Vector3(side * 0.82, 0.52, -0.18),
			mat, Vector3(0, side * -18, side * 22))
		Art.box(m, Vector3(0.9, 0.04, 0.1), Vector3(side * 0.84, 0.56, -0.36),
			_glow, Vector3(0, side * -18, side * 22))
	Art.box(m, Vector3(0.54, 0.2, 0.14), Vector3(0, 0.66, -0.08), _dark) # 上部模組座
	Art.sphere(m, 0.09, Vector3(0, 0.66, -0.18), _glow, Vector3.ONE, "BackpackLight")
