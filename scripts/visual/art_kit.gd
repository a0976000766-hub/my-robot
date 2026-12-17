extends RefCounted
## M8 美術工具庫：共用材質、分層裝甲零件、發光件與戰鬥特效（LOCAL 程序化美術）。
## Compatibility 渲染器無 Bloom，以 emission + 燈光 + CPUParticles 營造發光感；手機效能優先。

static func mat(color: Color, metallic := 0.55, roughness := 0.34) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m

static func glow_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := mat(color, 0.15, 0.2)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func glass_mat(color: Color) -> StandardMaterial3D:
	var m := mat(Color(color.r, color.g, color.b, 0.55), 0.1, 0.12)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.9
	return m

static func add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material,
		rot_deg := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = material
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot_deg := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return add_mesh(parent, mesh, pos, material, rot_deg, node_name)

static func cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, pos: Vector3,
		material: Material, rot_deg := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = h
	mesh.radial_segments = 20
	return add_mesh(parent, mesh, pos, material, rot_deg, node_name)

static func sphere(parent: Node3D, r: float, pos: Vector3, material: Material,
		scale_v := Vector3.ONE, node_name := "") -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 20
	mesh.rings = 12
	var mi := add_mesh(parent, mesh, pos, material, Vector3.ZERO, node_name)
	mi.scale = scale_v
	return mi

static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3,
		material: Material, rot_deg := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 36
	mesh.ring_segments = 10
	return add_mesh(parent, mesh, pos, material, rot_deg, node_name)

static func prism(parent: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot_deg := Vector3.ZERO, node_name := "") -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	mesh.left_to_right = 0.5
	return add_mesh(parent, mesh, pos, material, rot_deg, node_name)

## 裝甲板：主板 + 斜切下緣 + 發光飾條 + 板面刻線，取代單一方塊。
static func armor_plate(parent: Node3D, size: Vector3, pos: Vector3, body: Material,
		trim: Material, dark: Material, rot_deg := Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	parent.add_child(root)
	box(root, size, Vector3.ZERO, body)
	box(root, Vector3(size.x * 0.92, size.y * 0.22, size.z * 1.04),
		Vector3(0, -size.y * 0.46, 0), dark, Vector3(18, 0, 0))
	box(root, Vector3(size.x * 0.96, size.y * 0.07, size.z * 1.08),
		Vector3(0, size.y * 0.34, 0), trim)
	box(root, Vector3(size.x * 0.05, size.y * 0.7, size.z * 1.06),
		Vector3(-size.x * 0.28, 0, 0), dark)
	box(root, Vector3(size.x * 0.05, size.y * 0.7, size.z * 1.06),
		Vector3(size.x * 0.28, 0, 0), dark)
	return root

## 散熱格柵：一排斜置薄片。
static func vents(parent: Node3D, pos: Vector3, width: float, count: int,
		material: Material, rot_deg := Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees = rot_deg
	parent.add_child(root)
	for i in count:
		var y := (float(i) - float(count - 1) * 0.5) * 0.11
		box(root, Vector3(width, 0.045, 0.05), Vector3(0, y, 0), material, Vector3(28, 0, 0))
	return root

## 推進噴口：錐形噴嘴 + 發光火焰芯（可命名供脈動動畫）。
static func thruster(parent: Node3D, pos: Vector3, scale_f: float, body: Material,
		flame: Material, node_name := "ThrusterFlame") -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	cyl(root, 0.16 * scale_f, 0.26 * scale_f, 0.34 * scale_f, Vector3.ZERO, body)
	var f := cyl(root, 0.02, 0.17 * scale_f, 0.62 * scale_f,
		Vector3(0, -0.46 * scale_f, 0), flame, Vector3.ZERO, node_name)
	f.scale = Vector3(1, 1, 1)
	return root

static func count_meshes(node: Node) -> int:
	var n := 1 if node is MeshInstance3D else 0
	for c in node.get_children():
		n += count_meshes(c)
	return n

# ---- 特效（皆自動釋放） ----

## 粒子爆發：命中火花/爆炸/修復光點。
static func burst(parent: Node, pos: Vector3, color: Color, amount := 26,
		speed := 7.0, lifetime := 0.55, size := 0.14) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "FxBurst"
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.5
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 6
	mesh.material = glow_mat(color, 2.6)
	p.mesh = mesh
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	var tree := parent.get_tree()
	if tree:
		tree.create_timer(lifetime + 0.25).timeout.connect(p.queue_free)
	return p

## 擴散衝擊環。
static func shockwave(parent: Node, pos: Vector3, color: Color, max_radius := 5.0,
		duration := 0.45) -> MeshInstance3D:
	var ring := torus(parent as Node3D, 0.86, 1.0, pos, glass_mat(color),
		Vector3.ZERO, "FxShockwave")
	ring.scale = Vector3(0.4, 0.25, 0.4)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(max_radius, 0.25, max_radius), duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "transparency", 1.0, duration)
	tw.chain().tween_callback(ring.queue_free)
	return ring

## 光束/曳光：兩點間發光細柱，短暫顯示。
static func tracer(parent: Node, from: Vector3, to: Vector3, color: Color,
		radius := 0.07, duration := 0.16) -> MeshInstance3D:
	var mid := (from + to) * 0.5
	var length := from.distance_to(to)
	var beam := cyl(parent as Node3D, radius, radius, length, mid,
		glow_mat(color, 3.0), Vector3.ZERO, "FxTracer")
	var dir := (to - from).normalized()
	beam.look_at_from_position(mid, to, Vector3.FORWARD if absf(dir.y) > 0.9 else Vector3.UP)
	beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var tw := beam.create_tween()
	tw.tween_property(beam, "transparency", 1.0, duration)
	tw.tween_callback(beam.queue_free)
	return beam

## 斬擊弧光：扁平圓環段快速旋轉淡出。
static func slash(parent: Node, pos: Vector3, color: Color, radius := 3.2,
		rot_deg := Vector3(65, 0, -30)) -> MeshInstance3D:
	var arc := torus(parent as Node3D, radius * 0.82, radius, pos,
		glass_mat(color), rot_deg, "FxSlash")
	arc.scale = Vector3(1, 1, 0.35)
	var tw := arc.create_tween()
	tw.set_parallel(true)
	tw.tween_property(arc, "rotation_degrees:z", rot_deg.z - 95.0, 0.28) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(arc, "transparency", 1.0, 0.3)
	tw.chain().tween_callback(arc.queue_free)
	return arc

## 浮動傷害/治療數字。
static func floater(parent: Node, pos: Vector3, text: String, color: Color) -> Label3D:
	var l := Label3D.new()
	l.name = "FxFloater"
	l.text = text
	l.font_size = 96
	l.pixel_size = 0.012
	l.modulate = color
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos
	parent.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", pos.y + 1.6, 0.85).set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.85).set_delay(0.15)
	tw.chain().tween_callback(l.queue_free)
	return l

## 命中閃光球 + 點光源（短暫）。
static func flash(parent: Node, pos: Vector3, color: Color, radius := 1.1) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "FxFlash"
	light.position = pos
	light.light_color = color
	light.light_energy = 3.2
	light.omni_range = radius * 6.0
	parent.add_child(light)
	var ball := sphere(parent as Node3D, radius, pos, glass_mat(color), Vector3.ONE, "FxFlashBall")
	var tw := light.create_tween()
	tw.set_parallel(true)
	tw.tween_property(light, "light_energy", 0.0, 0.28)
	if ball:
		tw.tween_property(ball, "scale", Vector3.ONE * 1.7, 0.28)
		tw.tween_property(ball, "transparency", 1.0, 0.28)
	tw.chain().tween_callback(func() -> void:
		light.queue_free()
		if is_instance_valid(ball):
			ball.queue_free())
	return light
