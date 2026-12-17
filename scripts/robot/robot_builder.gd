extends RefCounted
## 程序化機器人：七個實體核心部位，各有獨立掛載點 Node3D（M2 裝備掛載於此）。
## 左右共用造型函式，但 Slot/掛載點獨立。

const PART_NAMES := {
	"head": "頭部", "torso": "軀幹", "arm_l": "左臂", "arm_r": "右臂",
	"leg_l": "左腿", "leg_r": "右腿", "backpack": "背包",
}
const DEFAULT_COLORS := {
	"head": Color(0.85, 0.88, 0.92), "torso": Color(0.15, 0.45, 0.85),
	"arm_l": Color(0.20, 0.55, 0.90), "arm_r": Color(0.20, 0.55, 0.90),
	"leg_l": Color(0.25, 0.28, 0.35), "leg_r": Color(0.25, 0.28, 0.35),
	"backpack": Color(0.90, 0.45, 0.15),
}
const COLOR_CYCLE: Array[Color] = [
	Color(0.15, 0.45, 0.85), Color(0.85, 0.20, 0.25), Color(0.20, 0.75, 0.35),
	Color(0.90, 0.65, 0.10), Color(0.60, 0.30, 0.90), Color(0.85, 0.88, 0.92),
]

var mounts: Dictionary = {} # part_id -> Node3D
var _materials: Dictionary = {} # part_id -> StandardMaterial3D

func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Robot"
	_add_part(root, "leg_l", Vector3(-0.32, 0, 0), _leg())
	_add_part(root, "leg_r", Vector3(0.32, 0, 0), _leg())
	_add_part(root, "torso", Vector3(0, 1.55, 0), _torso())
	_add_part(root, "arm_l", Vector3(-0.85, 2.25, 0), _arm(-1.0))
	_add_part(root, "arm_r", Vector3(0.85, 2.25, 0), _arm(1.0))
	_add_part(root, "head", Vector3(0, 2.75, 0), _head())
	_add_part(root, "backpack", Vector3(0, 1.95, -0.48), _backpack())
	return root

func set_part_color(part_id: String, color: Color) -> void:
	if _materials.has(part_id):
		(_materials[part_id] as StandardMaterial3D).albedo_color = color

func get_part_color(part_id: String) -> Color:
	if _materials.has(part_id):
		return (_materials[part_id] as StandardMaterial3D).albedo_color
	return Color.WHITE

func highlight(part_id: String) -> void:
	for pid in _materials:
		var m := _materials[pid] as StandardMaterial3D
		m.emission_enabled = pid == part_id
		if m.emission_enabled:
			m.emission = Color(1.0, 0.85, 0.2)
			m.emission_energy_multiplier = 0.55

func _add_part(root: Node3D, part_id: String, pos: Vector3, meshes: Array) -> void:
	var mount := Node3D.new()
	mount.name = "Mount_" + part_id
	mount.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = DEFAULT_COLORS[part_id]
	mat.metallic = 0.55
	mat.roughness = 0.35
	_materials[part_id] = mat
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.09, 0.12)
	dark.metallic = 0.6
	dark.roughness = 0.4
	for spec in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = spec[0]
		mi.position = spec[1]
		mi.material_override = dark if spec[2] else mat
		mount.add_child(mi)
	root.add_child(mount)
	mounts[part_id] = mount

func _box(size: Vector3, pos: Vector3, dark := false) -> Array:
	var m := BoxMesh.new()
	m.size = size
	return [m, pos, dark]

func _cyl(r: float, h: float, pos: Vector3, dark := false) -> Array:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return [m, pos, dark]

func _sphere(r: float, pos: Vector3, dark := false) -> Array:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return [m, pos, dark]

func _head() -> Array:
	return [
		_box(Vector3(0.55, 0.5, 0.55), Vector3(0, 0.25, 0)),
		_box(Vector3(0.45, 0.14, 0.05), Vector3(0, 0.3, 0.29), true), # 面甲
		_box(Vector3(0.08, 0.35, 0.08), Vector3(0.22, 0.65, 0)), # 天線
		_sphere(0.07, Vector3(0.22, 0.86, 0)),
		_box(Vector3(0.12, 0.3, 0.3), Vector3(-0.34, 0.25, 0)),
		_box(Vector3(0.12, 0.3, 0.3), Vector3(0.34, 0.25, 0)),
	]

func _torso() -> Array:
	return [
		_box(Vector3(1.05, 0.95, 0.62), Vector3(0, 0.45, 0)),
		_box(Vector3(0.7, 0.35, 0.1), Vector3(0, 0.62, 0.34), true), # 胸甲
		_cyl(0.16, 0.08, Vector3(0, 0.62, 0.4)), # 核心
		_box(Vector3(0.8, 0.28, 0.55), Vector3(0, -0.12, 0), true), # 腰部
	]

func _arm(side: float) -> Array:
	return [
		_sphere(0.3, Vector3(side * 0.12, 0, 0)), # 肩甲
		_cyl(0.16, 0.7, Vector3(side * 0.18, -0.5, 0)),
		_box(Vector3(0.34, 0.75, 0.4), Vector3(side * 0.2, -1.15, 0)), # 前臂
		_box(Vector3(0.26, 0.3, 0.3), Vector3(side * 0.2, -1.68, 0), true), # 手掌
	]

func _leg() -> Array:
	return [
		_box(Vector3(0.4, 0.8, 0.48), Vector3(0, 1.05, 0)), # 大腿
		_cyl(0.2, 0.3, Vector3(0, 0.58, 0), true), # 膝關節
		_box(Vector3(0.44, 0.75, 0.55), Vector3(0, 0.32, 0)), # 小腿
		_box(Vector3(0.46, 0.16, 0.8), Vector3(0, 0.08, 0.12), true), # 腳掌
	]

func _backpack() -> Array:
	return [
		_box(Vector3(0.85, 1.0, 0.4), Vector3(0, 0, 0)),
		_cyl(0.17, 0.95, Vector3(-0.28, 0.1, -0.28)),
		_cyl(0.17, 0.95, Vector3(0.28, 0.1, -0.28)),
		_box(Vector3(0.5, 0.18, 0.12), Vector3(0, 0.62, -0.1), true),
	]
