extends RefCounted
## M9 Blender 高模 PBR GLB 載入器：assets/models/*.glb 存在時載入，
## 不存在（例如 CI 尚未生成）回傳 null，由 builder 退回 M8 程序化模型。
## GLB 由 tools/blender/build_models.py 生成，PBR 貼圖內嵌。
## 載入後複製材質（多實例換色互不干擾），並依材質名套用基底色
## （albedo 貼圖為灰階面板細節，顏色由 albedo_color 乘上）。

const MATERIAL_COLORS := {
	"dark_frame": Color(0.10, 0.11, 0.15),
	"joint_metal": Color(0.42, 0.46, 0.54),
	"armor_white": Color(0.88, 0.90, 0.94),
	"armor_blue": Color(0.16, 0.42, 0.85),
	"armor_red": Color(0.55, 0.10, 0.14),
}

static func has_model(path: String) -> bool:
	return ResourceLoader.exists(path)

static func load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	if node == null:
		return null
	# glTF 匯入多一層包裝節點，解包至模型根（掛載點與程序化版同層）
	if node.get_child_count() == 1 and node.get_child(0) is Node3D:
		var inner := node.get_child(0) as Node3D
		node.remove_child(inner)
		node.free()
		node = inner
	_unique_materials(node)
	return node

static func _unique_materials(node: Node3D) -> void:
	var seen: Dictionary = {}
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		for s in mesh_instance.mesh.get_surface_count():
			var mat := mesh_instance.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			if not seen.has(mat):
				var dup := mat.duplicate() as StandardMaterial3D
				if MATERIAL_COLORS.has(dup.resource_name):
					dup.albedo_color = MATERIAL_COLORS[dup.resource_name]
				seen[mat] = dup
			mesh_instance.set_surface_override_material(s, seen[mat])
