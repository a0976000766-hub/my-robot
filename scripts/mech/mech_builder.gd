extends RefCounted
## M6 程序化巨型機甲 / Boss 建模（低模骨架驗證，正式美術後續替換）。
## 玩家機甲：藍白裝甲、肩載磁軌炮、熱能軍刀、發光核心；Boss：紅黑重型、雙肩炮、巨爪。

static func build_player_mech() -> Node3D:
	var root := Node3D.new()
	root.name = "GiantMech"
	var armor := _mat(Color(0.16, 0.42, 0.85), 0.6, 0.3)
	var white := _mat(Color(0.88, 0.90, 0.94), 0.5, 0.35)
	var dark := _mat(Color(0.08, 0.09, 0.13), 0.65, 0.4)
	var glow := _mat(Color(0.2, 0.85, 1.0), 0.2, 0.2)
	glow.emission_enabled = true
	glow.emission = Color(0.2, 0.8, 1.0)
	glow.emission_energy_multiplier = 2.2
	var blade := _mat(Color(1.0, 0.55, 0.15), 0.3, 0.25)
	blade.emission_enabled = true
	blade.emission = Color(1.0, 0.45, 0.1)
	blade.emission_energy_multiplier = 1.8
	# 腿（高約 6.4 單位，巨型比例）
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.85, 1.7, 1.0), Vector3(side * 0.75, 2.15, 0), armor)
		_cyl(root, 0.42, 0.6, Vector3(side * 0.75, 1.15, 0), dark)
		_box(root, Vector3(0.95, 1.5, 1.15), Vector3(side * 0.75, 0.55, 0), white)
		_box(root, Vector3(1.0, 0.32, 1.7), Vector3(side * 0.75, 0.16, 0.25), dark)
	# 軀幹與核心
	_box(root, Vector3(2.5, 2.0, 1.35), Vector3(0, 4.15, 0), armor)
	_box(root, Vector3(1.7, 0.8, 0.22), Vector3(0, 4.55, 0.72), white)
	_cyl(root, 0.38, 0.2, Vector3(0, 4.55, 0.85), glow).rotation_degrees.x = 90
	_box(root, Vector3(1.8, 0.6, 1.1), Vector3(0, 2.95, 0), dark)
	# 背包推進器
	_box(root, Vector3(1.9, 1.45, 0.7), Vector3(0, 4.25, -1.0), dark)
	for side in [-1.0, 1.0]:
		_cyl(root, 0.34, 1.35, Vector3(side * 0.6, 4.35, -1.45), armor)
		_cyl(root, 0.26, 0.3, Vector3(side * 0.6, 3.65, -1.45), glow)
	# 頭部
	_box(root, Vector3(0.85, 0.75, 0.85), Vector3(0, 5.65, 0), white)
	_box(root, Vector3(0.68, 0.2, 0.08), Vector3(0, 5.72, 0.45), glow)
	_box(root, Vector3(0.1, 0.9, 0.1), Vector3(-0.5, 6.25, 0), armor) # 天線鰭
	_box(root, Vector3(0.1, 0.9, 0.1), Vector3(0.5, 6.25, 0), armor)
	# 左臂 + 熱能軍刀
	_sphere(root, 0.72, Vector3(-1.65, 4.95, 0), armor)
	_cyl(root, 0.38, 1.5, Vector3(-1.85, 3.9, 0), dark)
	_box(root, Vector3(0.8, 1.6, 0.9), Vector3(-1.9, 2.55, 0), armor)
	_box(root, Vector3(0.16, 2.6, 0.5), Vector3(-1.9, 0.9, 0.35), blade)
	# 右臂 + 肩載磁軌炮
	_sphere(root, 0.72, Vector3(1.65, 4.95, 0), armor)
	_cyl(root, 0.38, 1.5, Vector3(1.85, 3.9, 0), dark)
	_box(root, Vector3(0.8, 1.6, 0.9), Vector3(1.9, 2.55, 0), armor)
	_box(root, Vector3(0.55, 0.55, 2.6), Vector3(1.65, 5.75, 0.7), dark) # 磁軌炮管
	_box(root, Vector3(0.7, 0.7, 0.9), Vector3(1.65, 5.75, -0.5), white)
	_cyl(root, 0.16, 0.5, Vector3(1.65, 5.75, 2.1), glow).rotation_degrees.x = 90
	return root

static func build_boss_mech() -> Node3D:
	var root := Node3D.new()
	root.name = "BossMech"
	var armor := _mat(Color(0.55, 0.10, 0.14), 0.55, 0.4)
	var dark := _mat(Color(0.10, 0.08, 0.10), 0.65, 0.45)
	var glow := _mat(Color(1.0, 0.25, 0.1), 0.2, 0.2)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.2, 0.05)
	glow.emission_energy_multiplier = 2.4
	for side in [-1.0, 1.0]:
		_box(root, Vector3(1.15, 2.0, 1.3), Vector3(side * 0.95, 2.5, 0), armor)
		_box(root, Vector3(1.25, 1.8, 1.45), Vector3(side * 0.95, 0.75, 0), dark)
		_box(root, Vector3(1.35, 0.4, 2.1), Vector3(side * 0.95, 0.2, 0.3), dark)
	_box(root, Vector3(3.4, 2.5, 1.8), Vector3(0, 4.9, 0), armor)
	_box(root, Vector3(2.2, 1.0, 0.25), Vector3(0, 5.3, 0.95), dark)
	_cyl(root, 0.55, 0.25, Vector3(0, 5.3, 1.1), glow).rotation_degrees.x = 90 # 弱點核心
	_box(root, Vector3(2.4, 0.7, 1.4), Vector3(0, 3.4, 0), dark)
	_box(root, Vector3(1.0, 0.85, 1.0), Vector3(0, 6.7, 0), dark)
	_box(root, Vector3(0.8, 0.22, 0.08), Vector3(0, 6.8, 0.52), glow)
	for side in [-1.0, 1.0]:
		_sphere(root, 0.95, Vector3(side * 2.2, 5.8, 0), armor)
		_cyl(root, 0.5, 1.9, Vector3(side * 2.45, 4.4, 0), dark)
		_box(root, Vector3(1.05, 2.0, 1.15), Vector3(side * 2.5, 2.7, 0), armor)
		for claw in [-0.3, 0.0, 0.3]: # 巨爪
			_box(root, Vector3(0.16, 1.3, 0.3), Vector3(side * 2.5 + claw, 1.1, 0.2), glow)
		_box(root, Vector3(0.65, 0.65, 3.0), Vector3(side * 2.2, 6.8, 0.8), dark) # 雙肩炮
		_cyl(root, 0.2, 0.6, Vector3(side * 2.2, 6.8, 2.45), glow).rotation_degrees.x = 90
	return root

static func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
