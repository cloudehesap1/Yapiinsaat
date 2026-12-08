class_name WorldBuilder
extends RefCounted
## Ortam: gökyüzü, güneş, kum zemin, kumullar, palmiyeler, vaha, köy evleri,
## şantiye ekipmanları. Eski bir uygarlığın inşaat sahası havası.

var root: Node3D
var ground_mat: ShaderMaterial
var rng := RandomNumberGenerator.new()


func build(parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "Environment"
	parent.add_child(root)
	rng.seed = 1453
	_sky_and_light()
	_ground()
	_dunes()
	_oasis(Vector3(-30, 0, 16))
	_palms()
	_rocks()
	_village()
	_production_props()
	_far_pyramid()


func _sky_and_light() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.78)
	sm.sky_horizon_color = Color(0.86, 0.8, 0.7)
	sm.ground_bottom_color = Color(0.5, 0.42, 0.33)
	sm.ground_horizon_color = Color(0.84, 0.76, 0.64)
	sm.sun_angle_max = 25.0
	sm.sky_curve = 0.12
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.ambient_light_sky_contribution = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.79, 0.68)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-47, -38, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.light_energy = 1.08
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


## Çalışma bölgeleri (sıkıştırılmış toprak) — x, z, yarıçap, güç
func set_zones(zones: Array) -> void:
	var arr := PackedColorArray()
	for i in range(16):
		if i < zones.size():
			var z: Vector4 = zones[i]
			arr.append(Color(z.x, z.y, z.z, z.w))
		else:
			arr.append(Color(0, 0, 1, 0))
	ground_mat.set_shader_parameter("zones", arr)
	ground_mat.set_shader_parameter("zone_count", mini(zones.size(), 16))


func _dunes() -> void:
	for i in range(22):
		var a := float(i) / 22.0 * TAU + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(95.0, 150.0)
		var p := Vector3(cos(a) * d, -rng.randf_range(2.0, 5.0), sin(a) * d)
		var r := rng.randf_range(18.0, 34.0)
		var mi := Vis.sphere(root, r, p, ground_mat, Vector3(1.6, rng.randf_range(0.28, 0.45), 1.0), 18)
		mi.rotation.y = a
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func palm(at: Vector3, h: float) -> void:
	var p := Node3D.new()
	p.position = at
	p.rotation.y = rng.randf() * TAU
	root.add_child(p)
	var trunk := Vis.mat(Color(0.45, 0.36, 0.26), 0.95)
	var lean := rng.randf_range(0.04, 0.12)
	var seg := 7
	var pos := Vector3.ZERO
	for i in range(seg):
		var sh := h / seg
		var c := Vis.cyl(p, 0.11 - i * 0.008, 0.14 - i * 0.008, sh * 1.05, pos + Vector3(0, sh * 0.5, 0), trunk, Vector3(lean * (1.0 + i * 0.25), 0, 0), 7)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		pos += Vector3(0, sh, sh * lean * (1.0 + i * 0.25))
	var leaf := Vis.mat(Color(0.24, 0.4, 0.17), 0.8)
	var leaf2 := Vis.mat(Color(0.3, 0.47, 0.2), 0.8)
	for k in range(9):
		var lf := Node3D.new()
		lf.position = pos
		lf.rotation = Vector3(0, k * TAU / 9.0 + rng.randf_range(-0.2, 0.2), 0)
		p.add_child(lf)
		var arm := Node3D.new()
		arm.rotation.x = -rng.randf_range(0.25, 0.55)
		lf.add_child(arm)
		for s in range(3):
			var b := Vis.box(arm, Vector3(0.5 - s * 0.12, 0.02, 0.75), Vector3(0, -s * s * 0.09, 0.35 + s * 0.68), leaf if k % 2 == 0 else leaf2, Vector3(-0.2 - s * 0.32, 0, 0))
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	Vis.sphere(p, 0.18, pos + Vector3(0, -0.1, 0), Vis.mat(Color(0.35, 0.24, 0.12), 0.8), Vector3(1, 0.8, 1), 8)


func _oasis(c: Vector3) -> void:
	var w := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 7.0
	cm.bottom_radius = 7.0
	cm.height = 0.04
	cm.radial_segments = 32
	w.mesh = cm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.2, 0.42, 0.44, 0.88)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.08
	wm.metallic_specular = 0.9
	w.material_override = wm
	w.position = c + Vector3(0, 0.03, 0)
	w.scale = Vector3(1.0, 1.0, 0.65)
	root.add_child(w)
	var reed := Vis.mat(Color(0.42, 0.5, 0.25), 0.9)
	for i in range(40):
		var a := rng.randf() * TAU
		var r := rng.randf_range(6.2, 7.5)
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r * 0.65)
		Vis.cyl(root, 0.01, 0.02, rng.randf_range(0.5, 1.2), p + Vector3(0, 0.4, 0), reed, Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), 4)
	for i in range(7):
		var a2 := rng.randf() * TAU
		palm(c + Vector3(cos(a2) * 8.5, 0, sin(a2) * 6.0), rng.randf_range(5.0, 7.5))


func _palms() -> void:
	var spots := [Vector3(-14, 0, 10), Vector3(14, 0, 12), Vector3(22, 0, 4), Vector3(-22, 0, -6), Vector3(26, 0, -22),
		Vector3(-28, 0, -24), Vector3(30, 0, -40), Vector3(-30, 0, -50), Vector3(8, 0, 16), Vector3(-6, 0, 17),
		Vector3(36, 0, -8), Vector3(-36, 0, 2), Vector3(28, 0, -60), Vector3(-26, 0, -66)]
	for s in spots:
		palm(s, rng.randf_range(4.5, 7.0))


func _rocks() -> void:
	var m := Vis.mat(Color(0.55, 0.48, 0.4), 0.95)
	for i in range(40):
		var a := rng.randf() * TAU
		var d := rng.randf_range(20.0, 80.0)
		var p := Vector3(cos(a) * d, 0, sin(a) * d - 20.0)
		if absf(p.x) < 26.0 and p.z < 12.0 and p.z > -66.0:
			continue
		var r := rng.randf_range(0.3, 1.2)
		var mi := Vis.sphere(root, r, p, m, Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.4, 0.8), rng.randf_range(0.8, 1.3)), 7)
		mi.rotation.y = rng.randf() * TAU


func adobe_house(at: Vector3, w: float, d: float, h: float, rot: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	root.add_child(n)
	var wall := Vis.brick_material(false, 1.0)
	var plaster := Vis.mat(Color(0.8, 0.68, 0.5), 0.95)
	Vis.box(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0), plaster)
	Vis.box(n, Vector3(w + 0.2, 0.18, d + 0.2), Vector3(0, h + 0.09, 0), wall)
	Vis.box(n, Vector3(0.9, 1.6, 0.06), Vector3(0, 0.8, d * 0.5 + 0.01), Vis.mat(Color(0.16, 0.11, 0.08), 1.0))
	Vis.box(n, Vector3(0.5, 0.45, 0.06), Vector3(w * 0.3, h * 0.62, d * 0.5 + 0.01), Vis.mat(Color(0.12, 0.09, 0.07), 1.0))
	var dark := Vis.wood_material(false)
	for i in range(int(w / 0.6)):
		Vis.cyl(n, 0.05, 0.05, 0.45, Vector3(-w * 0.5 + 0.3 + i * 0.6, h - 0.25, d * 0.5 + 0.18), dark, Vector3(PI * 0.5, 0, 0), 6)
	var sb := Vis.static_box(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0))
	sb.collision_layer = 1


func _village() -> void:
	var spots := [[Vector3(-34, 0, -12), 0.4], [Vector3(-38, 0, -20), 0.9], [Vector3(-32, 0, -32), 1.3],
		[Vector3(38, 0, -28), -0.5], [Vector3(40, 0, -16), -1.2], [Vector3(36, 0, 6), -0.3],
		[Vector3(-40, 0, 6), 1.7], [Vector3(12, 0, 26), 3.0], [Vector3(-14, 0, 28), 2.8]]
	for s in spots:
		adobe_house(s[0], rng.randf_range(3.5, 5.5), rng.randf_range(3.0, 4.5), rng.randf_range(2.4, 3.2), s[1])


func _production_props() -> void:
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var cloth := Vis.mat(Color(0.86, 0.8, 0.66), 1.0)
	var cloth2 := Vis.mat(Color(0.7, 0.36, 0.24), 1.0)
	# kalıp tezgâhlarının üstünde gölgelik
	var c := Vector3(-3.6, 0, 2.2)
	for p in [Vector3(-1.3, 0, -3.2), Vector3(1.3, 0, -3.2), Vector3(-1.3, 0, 3.6), Vector3(1.3, 0, 3.6)]:
		Vis.cyl(root, 0.05, 0.06, 2.6, c + (p as Vector3) + Vector3(0, 1.3, 0), wood)
	# çıtalı gölgelik (kamera aralıklardan görür, zemine çizgili gölge düşer)
	Vis.box(root, Vector3(0.12, 0.12, 7.2), c + Vector3(-1.3, 2.62, 0.2), wood)
	Vis.box(root, Vector3(0.12, 0.12, 7.2), c + Vector3(1.3, 2.62, 0.2), wood)
	for k in range(12):
		Vis.box(root, Vector3(3.0, 0.04, 0.2), c + Vector3(0, 2.72, -3.2 + k * 0.62), light)
	Vis.box(root, Vector3(0.6, 0.02, 7.0), c + Vector3(-1.55, 2.4, 0.2), cloth2, Vector3(0, 0, 0.9))
	# küpler, sandıklar, saman balyaları, kereste
	var jar := Vis.mat(Color(0.66, 0.42, 0.28), 0.7)
	for i in range(5):
		var jp := Vector3(-9.8 + (i % 3) * 0.55, 0, 5.4 + (i / 3) * 0.6)
		Vis.sphere(root, 0.3, jp + Vector3(0, 0.32, 0), jar, Vector3(1, 1.25, 1), 12)
		Vis.cyl(root, 0.12, 0.16, 0.14, jp + Vector3(0, 0.72, 0), jar, Vector3.ZERO, 10)
	for i in range(3):
		Vis.box(root, Vector3(0.7, 0.55, 0.6), Vector3(7.8, 0.28 + (0.56 if i == 2 else 0.0), 5.2 + (i % 2) * 0.62), light, Vector3(0, 0.1 * i, 0))
	var straw := Vis.straw_material()
	for i in range(4):
		Vis.box(root, Vector3(1.0, 0.5, 0.6), Vector3(-10.5, 0.25 + (0.5 if i >= 2 else 0.0), -1.0 + (i % 2) * 0.65), straw)
	for i in range(6):
		Vis.cyl(root, 0.08, 0.08, 3.0, Vector3(9.0, 0.08 + (i / 3) * 0.16, -0.6 + (i % 3) * 0.17), light, Vector3(PI * 0.5, 0, 0), 7)
	# su kuyusu
	var well := Vector3(-11.5, 0, 2.0)
	Vis.cyl(root, 0.9, 1.0, 0.8, well + Vector3(0, 0.4, 0), Vis.brick_material(false, 1.0), Vector3.ZERO, 18)
	Vis.cyl(root, 0.72, 0.72, 0.05, well + Vector3(0, 0.78, 0), Vis.mat(Color(0.1, 0.16, 0.18), 0.1), Vector3.ZERO, 18)
	Vis.box(root, Vector3(0.08, 1.6, 0.08), well + Vector3(-0.8, 1.2, 0), wood)
	Vis.box(root, Vector3(0.08, 1.6, 0.08), well + Vector3(0.8, 1.2, 0), wood)
	Vis.cyl(root, 0.06, 0.06, 1.8, well + Vector3(0, 1.85, 0), wood, Vector3(0, 0, PI * 0.5), 8)
	Vis.static_box(root, Vector3(2.0, 1.0, 2.0), well + Vector3(0, 0.5, 0))


func _far_pyramid() -> void:
	# Uzakta, tamamlanmış büyük bir piramit silueti (hedef hissi)
	var p := Node3D.new()
	p.position = Vector3(-60, 0, -150)
	root.add_child(p)
	var m := Vis.mat(Color(0.78, 0.66, 0.48), 1.0)
	for i in range(10):
		var s := 46.0 - i * 4.6
		var mi := Vis.box(p, Vector3(s, 3.0, s), Vector3(0, 1.5 + i * 3.0, 0), m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
