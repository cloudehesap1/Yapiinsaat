class_name WorldBuilder
extends RefCounted
## Ortam: Orta Çağ kırsalı. Çimenlik araziler, toprak yollar, ağaçlar, ahşap çitler,
## birkaç küçük kulübe, tepedeki kale. Üretim ve inşaat alanları aynı yerde kalır;
## harita büyümez (çit, oynanış alanının sınırıdır).

var root: Node3D
var ground_mat: ShaderMaterial
var rng := RandomNumberGenerator.new()
var _grass_done := false

## Oynanış alanı (main.gd BOUNDS ile aynı) — çit bunun hemen dışında
const AREA := Rect2(-15.5, -19.0, 30.0, 31.5)

## Toprak yollar (çimenin arasından geçen) — [ax, az, bx, bz]
const PATHS := [
	Vector4(-11.5, 2.4, 5.5, 2.4),     # kuyu → tekne → kalıplar → kurutma
	Vector4(0.5, 9.0, 1.5, 3.4),       # giriş → üretim alanı
	Vector4(2.6, 0.0, 0.6, -8.5),      # kurutma/depo → ev
	Vector4(0.0, -15.0, 0.0, -19.5),   # ev → kuzey kapısı
	Vector4(0.0, -21.0, -14.0, -60.0), # kapıdan kaleye giden yol
	Vector4(-14.0, -60.0, -36.0, -86.0),
	Vector4(-7.2, 3.8, -7.2, 6.2),     # tekne → toprak yığını
	Vector4(-10.4, 0.4, -8.6, 1.6),    # saman → tekne
]


func build(parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "Environment"
	parent.add_child(root)
	rng.seed = 1453
	_sky_and_light()
	_ground()
	_hills()
	_pond(Vector3(-30, 0, 16))
	_trees()
	_rocks()
	_village()
	_fence()
	_production_props()
	_castle(Vector3(-40, 0, -100))


func _sky_and_light() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.4, 0.54, 0.7)
	sm.sky_horizon_color = Color(0.8, 0.8, 0.76)
	sm.ground_bottom_color = Color(0.2, 0.22, 0.16)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.54)
	sm.sun_angle_max = 25.0
	sm.sky_curve = 0.13
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.ambient_light_sky_contribution = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.76, 0.72)
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.08
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-40, -38, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.28
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 55.0
	sun.directional_shadow_split_1 = 0.25
	sun.directional_shadow_blend_splits = true
	root.add_child(sun)


func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	mi.mesh = pm
	ground_mat = Vis.ground_material()
	mi.material_override = ground_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	sb.add_child(cs)
	root.add_child(sb)
	var arr := PackedColorArray()
	for i in range(16):
		if i < PATHS.size():
			var v: Vector4 = PATHS[i]
			arr.append(Color(v.x, v.y, v.z, v.w))
		else:
			arr.append(Color(0, 0, 0, 0))
	ground_mat.set_shader_parameter("paths", arr)
	ground_mat.set_shader_parameter("path_count", PATHS.size())


## Toprak çalışma alanları — x, z, yarıçap, güç
func set_zones(zones: Array) -> void:
	var arr := PackedColorArray()
	for i in range(24):
		if i < zones.size():
			var z: Vector4 = zones[i]
			arr.append(Color(z.x, z.y, z.z, z.w))
		else:
			arr.append(Color(0, 0, 1, 0))
	ground_mat.set_shader_parameter("zones", arr)
	ground_mat.set_shader_parameter("zone_count", mini(zones.size(), 24))
	if not _grass_done:
		_grass_done = true
		_grass(zones)
		_flowers(zones)


func _is_dirt(p: Vector2, zones: Array) -> bool:
	for z in zones:
		var v: Vector4 = z
		if Vector2(p.x - v.x, p.y - v.y).length() < v.z * 0.95:
			return true
	for s in PATHS:
		var v2: Vector4 = s
		var a := Vector2(v2.x, v2.y)
		var b := Vector2(v2.z, v2.w)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if p.distance_to(a + ab * t) < 1.5:
			return true
	return false


## Çimen öbekleri (tek MultiMesh, gölgesiz): toprak alanlara ve yollara girmez
func _grass(zones: Array) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(0.55, 0.32)
	qm.center_offset = Vector3(0, 0.16, 0)
	var st := SurfaceTool.new()
	st.create_from(qm, 0)
	var base := st.commit()
	# üç çapraz düzlem
	var mesh := ArrayMesh.new()
	for k in range(3):
		var arrs := base.surface_get_arrays(0)
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var rot := Basis(Vector3.UP, float(k) * PI / 3.0)
		for i in range(verts.size()):
			verts[i] = rot * verts[i]
		arrs[Mesh.ARRAY_VERTEX] = verts
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var pts: Array = []
	var tries := 0
	while pts.size() < 3600 and tries < 20000:
		tries += 1
		var p := Vector2(rng.randf_range(-36.0, 36.0), rng.randf_range(-44.0, 28.0))
		if _is_dirt(p, zones):
			continue
		pts.append(p)
	mm.instance_count = pts.size()
	for i in range(pts.size()):
		var p2: Vector2 = pts[i]
		var s := rng.randf_range(0.7, 1.35)
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(p2.x, 0, p2.y))
		mm.set_instance_transform(i, t)
		var g := rng.randf_range(0.8, 1.1)
		var dry := rng.randf() < 0.22
		mm.set_instance_color(i, Color(g * (rng.randf_range(1.12, 1.3) if dry else rng.randf_range(0.95, 1.05)), g * (1.02 if dry else 1.0), g * (0.72 if dry else 0.9)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Vis.grass_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _hills() -> void:
	for i in range(20):
		var a := float(i) / 20.0 * TAU + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(90.0, 150.0)
		var p := Vector3(cos(a) * d, -rng.randf_range(3.0, 6.0), sin(a) * d)
		var r := rng.randf_range(20.0, 36.0)
		var mi := Vis.sphere(root, r, p, ground_mat, Vector3(1.6, rng.randf_range(0.22, 0.38), 1.0), 18)
		mi.rotation.y = a
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _pond(c: Vector3) -> void:
	var w := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.0
	cm.bottom_radius = 6.0
	cm.height = 0.04
	cm.radial_segments = 32
	w.mesh = cm
	w.material_override = Vis.water_material("pond")
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.position = c + Vector3(0, 0.03, 0)
	w.scale = Vector3(1.0, 1.0, 0.65)
	root.add_child(w)
	var reed := Vis.mat(Color(0.36, 0.45, 0.2), 0.9)
	for i in range(36):
		var a := rng.randf() * TAU
		var r := rng.randf_range(5.4, 6.4)
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r * 0.65)
		Vis.cyl(root, 0.01, 0.02, rng.randf_range(0.5, 1.2), p + Vector3(0, 0.4, 0), reed, Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), 4)


# ------------------------------------------------------------------ ağaçlar
## Tüm ağaçlar 4 MultiMesh ile çizilir (gövde, iki yaprak tonu, iğne yapraklı): az çizim çağrısı
func _trees() -> void:
	var spots: Array = []
	# alanın çevresinde, çitin dışında öbekler
	var clusters := [Vector2(-22, -8), Vector2(-24, 4), Vector2(21, 2), Vector2(23, -12), Vector2(-20, -30),
		Vector2(18, -30), Vector2(-9, 20), Vector2(12, 19), Vector2(-28, 22), Vector2(30, 14), Vector2(-34, -16), Vector2(34, -26)]
	for c in clusters:
		var cc: Vector2 = c
		for k in range(rng.randi_range(3, 5)):
			spots.append(cc + Vector2(rng.randf_range(-4.5, 4.5), rng.randf_range(-4.5, 4.5)))
	# uzak ağaç sıraları (tepelerin önünde)
	for i in range(60):
		var a := rng.randf() * TAU
		var d := rng.randf_range(48.0, 85.0)
		spots.append(Vector2(cos(a) * d, sin(a) * d - 10.0))
	var trunk_t: Array[Transform3D] = []
	var leaf_a: Array[Transform3D] = []
	var leaf_b: Array[Transform3D] = []
	var pine: Array[Transform3D] = []
	for sp in spots:
		var p: Vector2 = sp
		if AREA.grow(2.5).has_point(p):
			continue
		var h := rng.randf_range(4.0, 7.5)
		var conifer := rng.randf() < 0.3
		var base := Vector3(p.x, 0, p.y)
		trunk_t.append(Transform3D(Basis().scaled(Vector3(1.0, h * 0.55, 1.0) * rng.randf_range(0.8, 1.2)), base + Vector3(0, h * 0.27, 0)))
		if conifer:
			for k in range(3):
				var s := (1.0 - k * 0.27) * h * 0.32
				pine.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 1.5, s)), base + Vector3(0, h * (0.35 + k * 0.2), 0)))
		else:
			var n := rng.randi_range(4, 6)
			for k in range(n):
				var off := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.4, 0.8), rng.randf_range(-0.9, 0.9)) * h * 0.22
				var s2 := h * rng.randf_range(0.2, 0.3)
				var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * 0.85, s2)), base + Vector3(0, h * 0.72, 0) + off)
				if k % 2 == 0:
					leaf_a.append(t)
				else:
					leaf_b.append(t)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.2
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 7
	trunk_mesh.rings = 1
	var leaf_mesh := SphereMesh.new()
	leaf_mesh.radius = 1.0
	leaf_mesh.height = 2.0
	leaf_mesh.radial_segments = 9
	leaf_mesh.rings = 5
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 9
	cone.rings = 1
	_mm(trunk_mesh, trunk_t, Vis.mat(Color(0.36, 0.27, 0.19), 0.95))
	_mm(leaf_mesh, leaf_a, Vis.mat(Color(0.25, 0.4, 0.16), 0.85))
	_mm(leaf_mesh, leaf_b, Vis.mat(Color(0.32, 0.47, 0.2), 0.85))
	_mm(cone, pine, Vis.mat(Color(0.17, 0.3, 0.16), 0.85))


func _mm(mesh: Mesh, list: Array[Transform3D], m: Material, shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


func _rocks() -> void:
	var m := Vis.mat(Color(0.52, 0.5, 0.46), 0.95)
	for i in range(30):
		var a := rng.randf() * TAU
		var d := rng.randf_range(22.0, 70.0)
		var p := Vector3(cos(a) * d, 0, sin(a) * d - 15.0)
		if AREA.grow(3.0).has_point(Vector2(p.x, p.z)):
			continue
		var r := rng.randf_range(0.3, 1.0)
		var mi := Vis.sphere(root, r, p, m, Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.4, 0.8), rng.randf_range(0.8, 1.3)), 7)
		mi.rotation.y = rng.randf() * TAU


# ------------------------------------------------------------------ kulübeler
## Küçük ahşap çatkılı, sıvalı kulübe ve saman çatı
func hut(at: Vector3, w: float, d: float, h: float, rot: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	root.add_child(n)
	var plaster := Vis.mat(Color(0.84, 0.78, 0.66), 0.95)
	var beam := Vis.wood_material(false)
	var thatch := Vis.straw_material()
	Vis.box(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0), plaster)
	# ahşap çatkı (köşe ve kuşak kirişleri)
	for x in [-w * 0.5, w * 0.5]:
		for z in [-d * 0.5, d * 0.5]:
			Vis.box(n, Vector3(0.16, h, 0.16), Vector3(x, h * 0.5, z), beam)
	Vis.box(n, Vector3(w + 0.1, 0.14, 0.12), Vector3(0, h * 0.55, d * 0.5 + 0.02), beam)
	Vis.box(n, Vector3(w + 0.1, 0.14, 0.12), Vector3(0, h - 0.07, d * 0.5 + 0.02), beam)
	Vis.box(n, Vector3(0.12, h * 0.5, 0.06), Vector3(w * 0.25, h * 0.75, d * 0.5 + 0.03), beam, Vector3(0, 0, 0.6))
	# kapı ve pencere
	Vis.box(n, Vector3(0.85, 1.7, 0.08), Vector3(-w * 0.2, 0.85, d * 0.5 + 0.03), beam)
	Vis.box(n, Vector3(0.5, 0.4, 0.08), Vector3(w * 0.28, h * 0.4, d * 0.5 + 0.03), Vis.mat(Color(0.12, 0.09, 0.07), 1.0))
	# saman çatı
	var rh := h * 0.55
	var slope := atan2(rh, d * 0.5 + 0.3)
	var rl := sqrt(rh * rh + pow(d * 0.5 + 0.35, 2.0))
	for sgn in [-1.0, 1.0]:
		Vis.box(n, Vector3(w + 0.7, 0.22, rl + 0.1), Vector3(0, h + rh * 0.5, sgn * (d * 0.25 + 0.15)), thatch, Vector3(sgn * slope, 0, 0))
	Vis.box(n, Vector3(w + 0.75, 0.18, 0.3), Vector3(0, h + rh, 0), thatch)
	# kalkan duvarlar
	for x2 in [-w * 0.5, w * 0.5]:
		Vis.box(n, Vector3(0.1, rh * 0.85, d * 0.55), Vector3(x2, h + rh * 0.38, 0), plaster)
	var sb := Vis.static_box(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0))
	sb.collision_layer = 1


func _village() -> void:
	hut(Vector3(-23, 0, 9), 4.2, 3.4, 2.5, 1.2)
	hut(Vector3(21, 0, -5), 3.8, 3.2, 2.4, -1.6)
	hut(Vector3(-21, 0, -27), 4.4, 3.6, 2.6, 0.6)
	# kulübe yanlarında odun yığını ve fıçılar
	_barrel(Vector3(-20.8, 0, 10.4))
	_barrel(Vector3(-21.4, 0, 11.0))
	_woodpile(Vector3(19.0, 0, -2.6), 0.3)


func _barrel(at: Vector3) -> void:
	var wood := Vis.wood_material(true)
	var band := Vis.mat(Color(0.25, 0.24, 0.23), 0.45, 0.6)
	Vis.cyl(root, 0.3, 0.27, 0.82, at + Vector3(0, 0.41, 0), wood, Vector3.ZERO, 12)
	for y in [0.15, 0.67]:
		Vis.cyl(root, 0.31, 0.31, 0.05, at + Vector3(0, y, 0), band, Vector3.ZERO, 12)


func _woodpile(at: Vector3, rot: float) -> void:
	var wood := Vis.wood_material(false)
	for i in range(9):
		var row := i / 3
		var x := (i % 3 - 1) * 0.24 + (0.12 if row % 2 == 1 else 0.0)
		var p := at + Basis(Vector3.UP, rot) * Vector3(x, 0.12 + row * 0.2, 0)
		Vis.cyl(root, 0.1, 0.1, 1.3, p, wood, Vector3(PI * 0.5, rot, 0), 7)


# ------------------------------------------------------------------ çit
## Oynanış alanını çeviren ahşap çit (sınırı da gösterir); kuzeyde kaleye bakan kapı
func _fence() -> void:
	var r := AREA.grow(0.55)
	var posts: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	var corners := [Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]
	for i in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var lenf := a.distance_to(b)
		var n := int(ceil(lenf / 2.4))
		for k in range(n):
			var p0 := a.lerp(b, float(k) / float(n))
			var p1 := a.lerp(b, float(k + 1) / float(n))
			var mid := (p0 + p1) * 0.5
			# kuzey kapısının açıklığı
			var gate := i == 0 and absf(mid.x) < 1.6
			posts.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)), Vector3(p0.x, 0.55, p0.y)))
			if gate:
				continue
			var dir := (p1 - p0)
			var yaw := atan2(dir.x, dir.y)
			for y in [0.42, 0.85]:
				rails.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1, 1, dir.length())), Vector3(mid.x, y + rng.randf_range(-0.03, 0.03), mid.y)))
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.06
	post_mesh.bottom_radius = 0.075
	post_mesh.height = 1.1
	post_mesh.radial_segments = 6
	post_mesh.rings = 1
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.06, 0.09, 1.0)
	_mm(post_mesh, posts, Vis.mat(Color(0.4, 0.3, 0.2), 0.95))
	_mm(rail_mesh, rails, Vis.mat(Color(0.5, 0.38, 0.26), 0.95))
	# kapı kanatları (kapalı)
	var wood := Vis.wood_material(true)
	for sx in [-1.0, 1.0]:
		var g := Node3D.new()
		g.position = Vector3(sx * 1.45, 0, r.position.y)
		root.add_child(g)
		for y in [0.35, 0.9]:
			Vis.box(g, Vector3(1.4, 0.1, 0.06), Vector3(-sx * 0.72, y, 0), wood)
		Vis.box(g, Vector3(1.55, 0.08, 0.05), Vector3(-sx * 0.72, 0.62, 0), wood, Vector3(0, 0, sx * 0.38))
		Vis.cyl(g, 0.09, 0.1, 1.5, Vector3(0, 0.75, 0), Vis.wood_material(false), Vector3.ZERO, 8)


# ------------------------------------------------------------------ üretim alanı süsleri
func _production_props() -> void:
	# Düzenli, yaşanmış bir kerpiç atölyesi: alet sundurması, depo sundurması, tuğla
	# yüklü araba, odun yığınları, fıçılar, sandıklar, çuvallar, kütükler ve çiçekler.
	# Hepsi katıdır: usta ve işçiler içlerinden geçemez.
	var light := Vis.wood_material(true)
	_tool_shed(Vector3(11.4, 0, 8.4), PI)
	_lean_to(Vector3(-13.4, 0, -4.2), PI * 0.5)
	_brick_cart(Vector3(-3.4, 0, 9.8), 0.35)
	# sandıklar (kalıpların doğusunda)
	for i in range(3):
		Vis.box(root, Vector3(0.7, 0.55, 0.6), Vector3(11.2, 0.28 + (0.56 if i == 2 else 0.0), 4.2 + (i % 2) * 0.62), light, Vector3(0, 0.1 * i, 0))
	_solid(Vector3(11.2, 0, 4.5), Vector3(0.8, 1.1, 1.4))
	# kereste yığını
	for i in range(6):
		Vis.cyl(root, 0.08, 0.08, 3.0, Vector3(11.6, 0.08 + (i / 3) * 0.16, -2.6 + (i % 3) * 0.17), light, Vector3(PI * 0.5, 0, 0), 7)
	_solid(Vector3(11.6, 0, -2.43), Vector3(0.6, 0.4, 3.0))
	# fıçılar
	for bp in [Vector3(-5.6, 0, 9.6), Vector3(-6.2, 0, 10.2), Vector3(-13.8, 0, 1.0), Vector3(-13.9, 0, 2.0), Vector3(10.2, 0, 6.6)]:
		_barrel(bp)
		_solid(bp, Vector3(0.62, 0.9, 0.62))
	# kovalar
	var band := Vis.mat(Color(0.26, 0.25, 0.24), 0.45, 0.6)
	for p in [Vector3(-9.8, 0, -0.6), Vector3(-14.0, 0, 3.4)]:
		Vis.cyl(root, 0.17, 0.14, 0.3, (p as Vector3) + Vector3(0, 0.15, 0), light, Vector3.ZERO, 12)
		Vis.cyl(root, 0.172, 0.172, 0.025, (p as Vector3) + Vector3(0, 0.26, 0), band, Vector3.ZERO, 12)
		_solid(p, Vector3(0.34, 0.3, 0.34))
	# odun yığınları
	_woodpile(Vector3(-13.6, 0, -7.2), 0.2)
	_solid(Vector3(-13.6, 0, -7.2), Vector3(1.4, 0.7, 0.9), 0.2)
	_woodpile(Vector3(-14.2, 0, 5.0), PI * 0.5)
	_solid(Vector3(-14.2, 0, 5.0), Vector3(1.4, 0.7, 0.9), PI * 0.5)
	# yuvarlak saman yığını
	var straw := Vis.straw_material()
	Vis.sphere(root, 1.1, Vector3(-13.0, 0.6, -1.6), straw, Vector3(1.0, 1.0, 1.0), 12)
	Vis.cyl(root, 0.04, 0.04, 2.2, Vector3(-13.0, 1.2, -1.6), Vis.wood_material(false), Vector3.ZERO, 6)
	_solid(Vector3(-13.0, 0, -1.6), Vector3(2.0, 1.4, 2.0))
	# kütük + balta, tabure
	_stump(Vector3(-4.6, 0, -1.8), true)
	_stump(Vector3(-1.2, 0, 11.2), false)
	_stump(Vector3(8.4, 0, 10.4), false)


## İçinden geçilmeyen görünmez kutu (dünya katmanı değil: kamera çarpmaz)
func _solid(at: Vector3, size: Vector3, rot := 0.0) -> void:
	var sb := Vis.static_box(root, size, at + Vector3(0, size.y * 0.5, 0), rot)
	sb.collision_layer = 4


## Alet sundurması: dört direk, eğik kiremit/tahta çatı, arka tahta duvar, tezgâh, aletler, çuvallar
func _tool_shed(at: Vector3, rot: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	root.add_child(n)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var shingle := Vis.mat(Color(0.36, 0.22, 0.15), 0.9)
	var w := 3.6
	var d := 2.2
	for x in [-w * 0.5, w * 0.5]:
		Vis.box(n, Vector3(0.14, 2.3, 0.14), Vector3(x, 1.15, d * 0.5), wood)
		Vis.box(n, Vector3(0.14, 1.9, 0.14), Vector3(x, 0.95, -d * 0.5), wood)
	Vis.box(n, Vector3(w + 0.2, 0.12, 0.12), Vector3(0, 2.3, d * 0.5), wood)
	Vis.box(n, Vector3(w + 0.2, 0.12, 0.12), Vector3(0, 1.9, -d * 0.5), wood)
	# eğik çatı: kiremit sıraları
	for k in range(6):
		var t := float(k) / 5.0
		var r := Vis.box(n, Vector3(w + 0.6, 0.06, 0.5), Vector3(0, 2.42 - 0.44 * t, d * 0.5 + 0.25 - (d + 0.5) * t), shingle, Vector3(-0.18, 0, 0))
		r.position.y += 0.02 * float(k % 2)
	# arka duvar tahtaları
	for k in range(9):
		Vis.box(n, Vector3(0.4, 1.8, 0.05), Vector3(-w * 0.5 + 0.2 + k * 0.4, 0.9, -d * 0.5 - 0.02), light if k % 2 == 0 else wood)
	# tezgâh + aletler
	Vis.box(n, Vector3(2.0, 0.08, 0.7), Vector3(-0.5, 0.9, -0.5), light)
	for lx in [-1.4, 0.4]:
		for lz in [-0.8, -0.2]:
			Vis.box(n, Vector3(0.07, 0.9, 0.07), Vector3(lx, 0.45, lz), wood)
	Vis.box(n, Vector3(0.5, 0.05, 0.05), Vector3(-0.7, 0.97, -0.5), Vis.mat(Color(0.5, 0.5, 0.52), 0.4, 0.7))
	Vis.cyl(n, 0.025, 0.025, 1.4, Vector3(1.2, 0.8, -0.95), wood, Vector3(0.15, 0, 0.1), 6)
	Vis.box(n, Vector3(0.28, 0.32, 0.03), Vector3(1.25, 0.15, -0.93), Vis.mat(Color(0.45, 0.45, 0.47), 0.5, 0.6))
	var sack := Vis.mat(Color(0.66, 0.56, 0.4), 1.0)
	for k in range(3):
		Vis.sphere(n, 0.3, Vector3(1.0 + (k % 2) * 0.45, 0.28, 0.3 - k * 0.35), sack, Vector3(1.0, 0.95, 0.8), 8)
	_solid(at, Vector3(w + 0.3, 2.2, d + 0.3), rot)


## Sırta yaslı küçük depo sundurması: sandık, çuval, tahta yığını
func _lean_to(at: Vector3, rot: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	root.add_child(n)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var shingle := Vis.mat(Color(0.34, 0.21, 0.14), 0.9)
	for x in [-1.3, 1.3]:
		Vis.box(n, Vector3(0.12, 2.0, 0.12), Vector3(x, 1.0, 0.8), wood)
	Vis.box(n, Vector3(3.0, 0.1, 0.1), Vector3(0, 2.0, 0.8), wood)
	Vis.box(n, Vector3(3.2, 0.06, 2.1), Vector3(0, 2.15, 0.0), shingle, Vector3(-0.25, 0, 0))
	for k in range(7):
		Vis.box(n, Vector3(0.4, 2.3, 0.05), Vector3(-1.2 + k * 0.4, 1.15, -0.85), light if k % 2 == 0 else wood)
	for k in range(3):
		Vis.box(n, Vector3(0.6, 0.5, 0.55), Vector3(-0.8 + k * 0.65, 0.25 + (0.5 if k == 1 else 0.0), -0.4), light, Vector3(0, 0.08 * k, 0))
	var sack := Vis.mat(Color(0.64, 0.55, 0.4), 1.0)
	Vis.sphere(n, 0.32, Vector3(0.9, 0.3, 0.3), sack, Vector3(1.0, 0.9, 0.8), 8)
	_solid(at, Vector3(3.0, 2.0, 2.0), rot)


## İki tekerlekli, kerpiç yüklü ahşap araba (süs)
func _brick_cart(at: Vector3, rot: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	root.add_child(n)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	Vis.box(n, Vector3(1.6, 0.08, 1.1), Vector3(0, 0.62, 0), light)
	for sz in [-1.0, 1.0]:
		Vis.box(n, Vector3(1.6, 0.3, 0.06), Vector3(0, 0.8, sz * 0.55), wood)
		var wh := Vis.cyl(n, 0.48, 0.48, 0.08, Vector3(0.1, 0.48, sz * 0.66), wood, Vector3(PI * 0.5, 0, 0), 14)
		Vis.cyl(n, 0.1, 0.1, 0.1, Vector3(0.1, 0.48, sz * 0.67), Vis.mat(Color(0.2, 0.2, 0.2), 0.5, 0.6), Vector3(PI * 0.5, 0, 0), 8)
	Vis.box(n, Vector3(1.4, 0.06, 0.06), Vector3(-1.4, 0.55, 0.35), wood, Vector3(0, 0, 0.15))
	Vis.box(n, Vector3(1.4, 0.06, 0.06), Vector3(-1.4, 0.55, -0.35), wood, Vector3(0, 0, 0.15))
	var bm := Vis.brick_material(false, 1.0)
	var mesh := Vis.brick_mesh()
	for i in range(18):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = bm
		var layer := i / 6
		var j := i % 6
		mi.position = Vector3(-0.5 + (j % 3) * 0.5, 0.75 + layer * Vis.BRICK_H, -0.22 + (j / 3) * 0.44)
		n.add_child(mi)
	_solid(at, Vector3(2.0, 1.2, 1.5), rot)


func _stump(at: Vector3, axe: bool) -> void:
	var wood := Vis.wood_material(false)
	Vis.cyl(root, 0.32, 0.36, 0.45, at + Vector3(0, 0.22, 0), wood, Vector3.ZERO, 10)
	Vis.cyl(root, 0.3, 0.3, 0.02, at + Vector3(0, 0.455, 0), Vis.wood_material(true), Vector3.ZERO, 10)
	if axe:
		Vis.cyl(root, 0.025, 0.025, 0.8, at + Vector3(0.05, 0.75, 0), wood, Vector3(0, 0, 0.35), 6)
		Vis.box(root, Vector3(0.22, 0.14, 0.03), at + Vector3(0.12, 0.52, 0), Vis.mat(Color(0.45, 0.45, 0.47), 0.4, 0.7), Vector3(0, 0, 0.35))
	_solid(at, Vector3(0.7, 0.5, 0.7))


## Çimenlerde küçük kır çiçekleri (beyaz, sarı, mor)
func _flowers(zones: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.06
	sm.radial_segments = 6
	sm.rings = 3
	mm.mesh = sm
	var pts: Array = []
	var tries := 0
	while pts.size() < 700 and tries < 8000:
		tries += 1
		var c := Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-40.0, 24.0))
		if _is_dirt(c, zones):
			continue
		var cnt := rng.randi_range(3, 7)
		for k in range(cnt):
			pts.append([c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)), k])
	mm.instance_count = pts.size()
	var cols := [Color(0.98, 0.97, 0.92), Color(0.98, 0.86, 0.3), Color(0.72, 0.6, 0.92), Color(0.95, 0.95, 0.95)]
	for i in range(pts.size()):
		var p2: Vector2 = pts[i][0]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p2.x, rng.randf_range(0.12, 0.22), p2.y)))
		mm.set_instance_color(i, cols[(i / 5) % cols.size()])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


# ------------------------------------------------------------------ kale
## Uzakta tepenin üstünde Orta Çağ kalesi: sur duvarları, mazgallar, yuvarlak kuleler,
## konik çatılar, iç kale ve sancaklar.
func _castle(at: Vector3) -> void:
	# Gerçekçi, mütevazı bir taş kale: düz mazgallı kuleler, ahşap çatılı ana burç.
	# Masal şatosu gibi sivri renkli külahlar yok; uzakta, puslu ve ufak durur.
	var hill := Vis.sphere(root, 30.0, at + Vector3(0, -3.0, 0), ground_mat, Vector3(1.6, 0.26, 1.25), 20)
	hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := Node3D.new()
	c.position = at + Vector3(0, 4.2, 0)
	c.rotation.y = 0.45
	c.scale = Vector3.ONE * 0.62
	root.add_child(c)
	var stone := Vis._shader_mat("stone_castle", Vis.STONE_SHADER, {"noise_a": Vis.noise_tex(41, 0.05), "c1": Color(0.5, 0.48, 0.43), "c2": Color(0.37, 0.35, 0.31)})
	var slate := Vis.mat(Color(0.2, 0.19, 0.18), 0.9)
	var timber := Vis.mat(Color(0.24, 0.17, 0.11), 0.95)
	var dark := Vis.mat(Color(0.07, 0.06, 0.05), 1.0)
	var wx := 30.0
	var wz := 22.0
	var wh := 6.0
	var merlons: Array[Transform3D] = []
	var mt := func(local: Vector3) -> void:
		merlons.append(Transform3D(Basis(), c.transform * local))
	# sur duvarları + mazgallar
	for side in [[Vector3(0, 0, wz * 0.5), wx, true], [Vector3(0, 0, -wz * 0.5), wx, true], [Vector3(wx * 0.5, 0, 0), wz, false], [Vector3(-wx * 0.5, 0, 0), wz, false]]:
		var p: Vector3 = side[0]
		var l: float = side[1]
		var ax: bool = side[2]
		Vis.box(c, Vector3(l, wh, 1.6) if ax else Vector3(1.6, wh, l), p + Vector3(0, wh * 0.5, 0), stone)
		var n := int(l / 1.4)
		for k in range(n):
			if k % 2 == 1:
				continue
			var o := -l * 0.5 + (k + 0.5) * l / float(n)
			mt.call(p + (Vector3(o, wh + 0.4, 0.55 * signf(p.z)) if ax else Vector3(0.55 * signf(p.x), wh + 0.4, o)))
	# köşe kuleleri: kare, düz mazgallı, biraz yüksek
	for x in [-wx * 0.5, wx * 0.5]:
		for z in [-wz * 0.5, wz * 0.5]:
			var th := 9.0
			Vis.box(c, Vector3(4.6, th, 4.6), Vector3(x, th * 0.5, z), stone)
			Vis.box(c, Vector3(5.2, 0.5, 5.2), Vector3(x, th + 0.1, z), stone)
			for k2 in range(4):
				var o2 := -1.95 + k2 * 1.3
				mt.call(Vector3(x + o2, th + 0.75, z + 2.2))
				mt.call(Vector3(x + o2, th + 0.75, z - 2.2))
				mt.call(Vector3(x + 2.2, th + 0.75, z + o2))
				mt.call(Vector3(x - 2.2, th + 0.75, z + o2))
			for k3 in range(2):
				Vis.box(c, Vector3(0.3, 1.0, 0.1), Vector3(x, 3.5 + k3 * 3.0, z + (2.32 if z > 0 else -2.32)), dark)
	# kapı: iki yarım kule, kemer, ahşap kapı
	for x2 in [-3.0, 3.0]:
		Vis.box(c, Vector3(3.2, 8.0, 3.6), Vector3(x2, 4.0, wz * 0.5 + 0.4), stone)
		for k4 in range(3):
			mt.call(Vector3(x2 - 1.0 + k4 * 1.0, 8.6, wz * 0.5 + 2.0))
	Vis.box(c, Vector3(2.8, 4.0, 0.3), Vector3(0, 2.0, wz * 0.5 + 0.9), timber)
	Vis.box(c, Vector3(3.0, 0.5, 0.4), Vector3(0, 4.2, wz * 0.5 + 0.9), dark)
	Vis.box(c, Vector3(3.4, 1.4, 3.0), Vector3(0, 6.6, wz * 0.5 + 0.4), stone)
	# ana burç (donjon): kare taş gövde, ahşap kirişli kırma çatı
	var kx := -3.0
	var kz := -2.0
	Vis.box(c, Vector3(10.0, 13.0, 9.0), Vector3(kx, 6.5, kz), stone)
	Vis.box(c, Vector3(10.6, 0.5, 9.6), Vector3(kx, 13.1, kz), stone)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(10.0, 4.0, 9.0)
	roof.mesh = pm
	roof.material_override = slate
	roof.position = Vector3(kx, 15.3, kz)
	c.add_child(roof)
	for k5 in range(4):
		Vis.box(c, Vector3(0.5, 1.2, 0.15), Vector3(kx - 3.0 + k5 * 2.0, 9.5, kz + 4.55), dark)
		Vis.box(c, Vector3(0.5, 1.0, 0.15), Vector3(kx - 3.0 + k5 * 2.0, 5.5, kz + 4.55), dark)
	# küçük bir yan bina (ahır / kışla)
	Vis.box(c, Vector3(9.0, 3.6, 4.0), Vector3(8.0, 1.8, -7.0), stone)
	var r2 := MeshInstance3D.new()
	var pm2 := PrismMesh.new()
	pm2.size = Vector3(9.4, 2.2, 4.4)
	r2.mesh = pm2
	r2.material_override = timber
	r2.rotation.y = 0.0
	r2.position = Vector3(8.0, 4.7, -7.0)
	c.add_child(r2)
	# tek, küçük, soluk sancak
	var banner := Vis.mat(Color(0.42, 0.12, 0.1), 0.95)
	Vis.cyl(c, 0.06, 0.06, 3.2, Vector3(kx, 18.6, kz), dark, Vector3.ZERO, 6)
	Vis.box(c, Vector3(1.3, 0.8, 0.05), Vector3(kx + 0.7, 19.6, kz), banner)
	var mb := BoxMesh.new()
	mb.size = Vector3(0.8, 0.9, 0.8) * 0.62
	_mm(mb, merlons, stone, false)
	for ch in c.get_children():
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
