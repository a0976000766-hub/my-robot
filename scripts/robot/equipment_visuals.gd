extends RefCounted
## M2 裝備 3D 外觀同步：依已裝備資料在七核心掛載點程序化生成裝備模型。
## 擴充邏輯層裝備（shape=none）無實體模型；稀有度以發光邊條呈現，史詩以上更明顯。

const Catalog := preload("res://scripts/data/equipment_catalog.gd")
const EquipSystem := preload("res://scripts/data/equipment_system.gd")

const NODE_PREFIX := "Equip_"

## 全量同步：移除舊裝備節點，依 equipped 重建。回傳實際生成的 3D 裝備數。
static func sync(builder: RefCounted, data: Dictionary) -> int:
	for core in builder.mounts:
		var mount: Node3D = builder.mounts[core]
		for child in mount.get_children():
			if String(child.name).begins_with(NODE_PREFIX):
				mount.remove_child(child)
				child.free()
	var count := 0
	for slot in Catalog.SLOTS:
		var inst_id := EquipSystem.equipped_instance(data, slot["id"])
		if inst_id == "":
			continue
		var inst := EquipSystem.instance_of(data, inst_id)
		if inst.is_empty():
			continue
		var def := Catalog.def_by_id(String(inst["def_id"]))
		if String(def.get("shape", "none")) == "none":
			continue # 擴充邏輯層：無實體模型
		var core := String(slot["core"])
		if not builder.mounts.has(core):
			continue
		var node := _build_visual(slot, def)
		node.name = NODE_PREFIX + String(slot["id"])
		node.position = slot["offset"]
		(builder.mounts[core] as Node3D).add_child(node)
		count += 1
	return count

static func _build_visual(slot: Dictionary, def: Dictionary) -> Node3D:
	var root := Node3D.new()
	var body := StandardMaterial3D.new()
	body.albedo_color = Color.html(String(def.get("color", "#888888")))
	body.metallic = 0.6
	body.roughness = 0.3
	var rarity: Dictionary = Catalog.RARITIES[String(def.get("rarity", "common"))]
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color.html(String(rarity["color"]))
	trim.emission_enabled = true
	trim.emission = trim.albedo_color
	trim.emission_energy_multiplier = 1.2 if Catalog.is_epic_plus(String(def["rarity"])) else 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.09, 0.12)
	dark.metallic = 0.6
	dark.roughness = 0.4
	match String(def["shape"]):
		"sensor":
			_add(root, _box(Vector3(0.34, 0.16, 0.3)), Vector3.ZERO, body)
			_add(root, _box(Vector3(0.36, 0.05, 0.05)), Vector3(0, 0, 0.16), trim)
			_add(root, _cyl(0.02, 0.4), Vector3(0.14, 0.28, 0), dark)
			_add(root, _sphere(0.05), Vector3(0.14, 0.5, 0), trim)
		"plate":
			_add(root, _box(Vector3(0.5, 0.55, 0.1)), Vector3.ZERO, body)
			_add(root, _box(Vector3(0.52, 0.07, 0.12)), Vector3(0, 0.24, 0), trim)
		"plate_big":
			_add(root, _box(Vector3(0.85, 0.8, 0.14)), Vector3.ZERO, body)
			_add(root, _box(Vector3(0.87, 0.09, 0.16)), Vector3(0, 0.36, 0), trim)
			_add(root, _box(Vector3(0.2, 0.2, 0.06)), Vector3(0, 0, 0.1), dark)
		"core":
			var c := _add(root, _cyl(0.2, 0.12), Vector3.ZERO, trim)
			c.rotation_degrees.x = 90
			var ring := _add(root, _cyl(0.27, 0.07), Vector3(0, 0, -0.03), body)
			ring.rotation_degrees.x = 90
		"rifle":
			_add(root, _box(Vector3(0.14, 0.2, 0.85)), Vector3(0, 0, 0.2), body)
			var barrel := _add(root, _cyl(0.04, 0.55), Vector3(0, 0.04, 0.85), dark)
			barrel.rotation_degrees.x = 90
			_add(root, _box(Vector3(0.05, 0.06, 0.5)), Vector3(0, 0.14, 0.25), trim)
			_add(root, _box(Vector3(0.1, 0.3, 0.16)), Vector3(0, -0.22, 0.1), dark)
		"cannon":
			_add(root, _box(Vector3(0.34, 0.34, 0.7)), Vector3(0, 0, 0.1), body)
			var barrel2 := _add(root, _cyl(0.11, 0.9), Vector3(0, 0.05, 0.8), dark)
			barrel2.rotation_degrees.x = 90
			_add(root, _box(Vector3(0.36, 0.08, 0.4)), Vector3(0, 0.2, 0.1), trim)
		"shield":
			_add(root, _box(Vector3(0.12, 1.15, 0.85)), Vector3.ZERO, body)
			_add(root, _box(Vector3(0.05, 1.17, 0.1)), Vector3(-0.05, 0, 0), trim)
			_add(root, _box(Vector3(0.05, 0.12, 0.87)), Vector3(-0.05, 0.5, 0), trim)
		"booster":
			_add(root, _cyl(0.16, 0.55), Vector3.ZERO, body)
			var nozzle := _add(root, _cone(0.2, 0.3), Vector3(0, -0.42, 0), dark)
			nozzle.rotation_degrees.x = 180
			_add(root, _sphere(0.09), Vector3(0, -0.62, 0), trim)
		"module":
			_add(root, _box(Vector3(0.6, 0.28, 0.35)), Vector3.ZERO, body)
			_add(root, _box(Vector3(0.62, 0.06, 0.06)), Vector3(0, 0.1, -0.18), trim)
			_add(root, _cyl(0.02, 0.5), Vector3(-0.24, 0.35, 0), dark)
		"missile_pod":
			_add(root, _box(Vector3(0.45, 0.45, 0.75)), Vector3.ZERO, body)
			for dx in [-0.12, 0.12]:
				for dy in [-0.12, 0.12]:
					var tube := _add(root, _cyl(0.075, 0.1), Vector3(dx, dy, 0.4), dark)
					tube.rotation_degrees.x = 90
					_add(root, _sphere(0.055), Vector3(dx, dy, 0.46), trim)
		_:
			_add(root, _box(Vector3(0.3, 0.3, 0.3)), Vector3.ZERO, body)
	return root

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return m

static func _cone(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.02
	m.bottom_radius = r
	m.height = h
	return m

static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m
