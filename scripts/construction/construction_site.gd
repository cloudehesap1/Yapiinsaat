class_name ConstructionSite
extends Node3D
## Kerpiç evin inşaat alanı. Teslim edilen tuğlaları plandaki sıradaki boşluklara
## otomatik yerleştirir: her tuğla stok yığınından kalkıp yay çizerek (yüksek
## sıralarda vinçle) kendi koordinatına oturur; dört duvar alttan üste sıra sıra yükselir.
## Kapı/pencere üstüne sırası gelince ahşap lento oturur; duvarlar bitince çatı,
## kapı ve pencere kasaları kurulur.

signal progress_changed(site: ConstructionSite)
signal completed(site: ConstructionSite)
signal stage_reached(site: ConstructionSite, stage: int)

var bp: ConstructionBlueprint
var index := 0
var placed := 0        # yerine oturmuş (ardışık) tuğla
var launched := 0      # stoktan kalkmış tuğla
var stock: Array[int] = [0, 0]
var delivered: Array[int] = [0, 0]
var complete := false
var active := false
var waiting_mat := -1
var delivery: DeliveryZone
var stage := 0
var _landed := PackedByteArray()
var _mm: Array[MultiMeshInstance3D] = []
var _vis_count: Array[int] = [0, 0]
var _ghost: MultiMeshInstance3D
var _ghost_mat: ShaderMaterial
var _scaffold: Node3D
var _scaffold_levels := 0
var _hoist: Node3D
var _hoist_h := 0.0
var _walls: Array = []          # [CollisionShape3D, BoxShape3D, sx, sz]
var _pile: Node3D
var _acc := 0.0
var _inflight := 0
var _dust: CPUParticles3D
var _sfx_cool := 0.0
var _lintels: Array = []        # [sıra, Node3D, gösterildi]
var _roof: Node3D
var _roof_mats: Array[ShaderMaterial] = []
var _roof_fade := 0.0
var placement_interval := 0.2


func setup(i: int, done: bool) -> void:
	index = i
	bp = ConstructionBlueprint.make(i)
	position = bp.plot
	complete = done


func _ready() -> void:
	_landed.resize(bp.brick_count())
	# zemin: kazık ve ip ile çizilmiş temel sınırı
	var w := bp.size.x + 1.6
	var d := bp.size.z + 1.6
	var stake := Vis.wood_material(false)
	for c in [Vector3(-w, 0, -d), Vector3(w, 0, -d), Vector3(-w, 0, d), Vector3(w, 0, d)]:
		Vis.cyl(self, 0.04, 0.05, 0.7, (c as Vector3) * 0.5 + Vector3(0, 0.35, 0), stake)
	var rope := Vis.mat(Color(0.8, 0.72, 0.55), 1.0)
	Vis.box(self, Vector3(w, 0.015, 0.015), Vector3(0, 0.55, -d * 0.5), rope, Vector3.ZERO, false)
	Vis.box(self, Vector3(w, 0.015, 0.015), Vector3(0, 0.55, d * 0.5), rope, Vector3.ZERO, false)
	Vis.box(self, Vector3(0.015, 0.015, d), Vector3(-w * 0.5, 0.55, 0), rope, Vector3.ZERO, false)
	Vis.box(self, Vector3(0.015, 0.015, d), Vector3(w * 0.5, 0.55, 0), rope, Vector3.ZERO, false)
	# temel izi: duvarların altında sıkıştırılmış toprak şeridi
	var footing := Vis.mat(Color(0.5, 0.4, 0.3), 1.0)
	for sg in bp.wall_segments():
		Vis.box(self, Vector3(float(sg[1]) + 0.12, 0.02, float(sg[2]) + 0.12), (sg[0] as Vector3) + Vector3(0, 0.01, 0), footing, Vector3.ZERO, false)
	# yerleşik tuğlalar (malzeme başına MultiMesh; plan sırasıyla)
	for m in range(2):
		var mmi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Vis.brick_mesh()
		var list: Array[Transform3D] = []
		for k in range(bp.brick_count()):
			if bp.mats[k] == m:
				list.append(bp.bricks[k])
		mm.instance_count = list.size()
		for k in range(list.size()):
			mm.set_instance_transform(k, list[k])
			var shade := 0.88 + 0.12 * float((k * 7919) % 13) / 12.0
			mm.set_instance_color(k, Color(shade, shade * (0.98 + 0.02 * float(k % 3)), shade))
		mm.visible_instance_count = 0
		mmi.multimesh = mm
		mmi.material_override = Vis.brick_material(false, 1.0, m == 1)
		add_child(mmi)
		_mm.append(mmi)
	# hayalet plan (yapının tamamı yarı saydam, sıradaki sıra parlar)
	_ghost = MultiMeshInstance3D.new()
	var gm := MultiMesh.new()
	gm.transform_format = MultiMesh.TRANSFORM_3D
	gm.mesh = Vis.brick_mesh()
	gm.instance_count = bp.brick_count()
	for k in range(bp.brick_count()):
		gm.set_instance_transform(k, bp.bricks[k].scaled_local(Vector3(0.97, 0.95, 0.97)))
	_ghost.multimesh = gm
	_ghost_mat = Vis.ghost_material()
	_ghost.material_override = _ghost_mat
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	_scaffold = Node3D.new()
	add_child(_scaffold)
	# çarpışma: her duvar parçası kendi kutusu (kapı boşluğundan girilebilir), örüldükçe yükselir
	var body := StaticBody3D.new()
	body.collision_layer = 4    # usta çarpar; kamera kolu çarpmaz (kamera ev duvarına yapışmaz)
	add_child(body)
	for sg in bp.wall_segments():
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(float(sg[1]), 0.1, float(sg[2]))
		cs.shape = bs
		cs.position = sg[0]
		cs.disabled = true
		body.add_child(cs)
		_walls.append([cs, bs, float(sg[1]), float(sg[2])])
	_build_lintels()
	# teslim alanı (kapının önünde)
	delivery = DeliveryZone.new()
	delivery.site = self
	delivery.position = Vector3(0, 0, bp.size.z * 0.5 + 2.0)
	add_child(delivery)
	_pile = Node3D.new()
	_pile.position = delivery.position + Vector3(-0.9, 0, 0)
	add_child(_pile)
	Vis.box(self, Vector3(1.2, 0.08, 0.9), _pile.position + Vector3(0, 0.04, 0), Vis.wood_material(false))
	_dust = CPUParticles3D.new()
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 10
	_dust.lifetime = 0.7
	_dust.explosiveness = 0.95
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 80.0
	_dust.initial_velocity_min = 0.4
	_dust.initial_velocity_max = 1.0
	_dust.gravity = Vector3(0, -0.6, 0)
	_dust.scale_amount_min = 0.06
	_dust.scale_amount_max = 0.14
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	dm.radial_segments = 6
	dm.rings = 3
	_dust.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.82, 0.7, 0.52, 0.55)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust.material_override = dmat
	add_child(_dust)
	if complete:
		_set_placed_count(bp.brick_count())
		launched = placed
		_finish_visuals(false)
	else:
		_update_ghost_row()
	_update_pile()


func total() -> int:
	return bp.brick_count()


func remaining_need(m: int) -> int:
	return maxi(0, bp.count_mat(m) - delivered[m])


func current_row() -> int:
	if placed >= total():
		return bp.rows
	return bp.row_of[placed]


func built_height() -> float:
	if placed <= 0:
		return 0.0
	return float(bp.row_of[placed - 1] + 1) * ConstructionBlueprint.H


func progress() -> float:
	return float(placed) / float(maxi(1, total()))


func stage_title() -> String:
	if complete:
		return "Ev tamamlandı"
	return ConstructionBlueprint.stage_name(stage)


func pile_top_world() -> Vector3:
	var n := stock[0] + stock[1]
	return _pile.global_position + Vector3(0, 0.12 + minf(n, 24) / 6.0 * 0.2, 0)


## Teslim: tuğlalar stok yığınına eklenir (elden uçarak).
func receive(m: int, n: int, from: Vector3) -> int:
	var k := mini(n, remaining_need(m))
	if k <= 0:
		return 0
	delivered[m] += k
	var mat := Vis.brick_material(false, 1.0, m == 1)
	for j in range(mini(k, 12)):
		Interactable.fly_brick(get_tree().current_scene, from + Vector3(0, 0.05 * j, 0), pile_top_world(), mat, 0.3, j * 0.04, global_rotation.y, Callable(), 0.4)
	var add_stock := func():
		stock[m] += k
		_update_pile()
		Sfx.play("brick_down", _pile.global_position, -3.0)
	get_tree().create_timer(0.32).timeout.connect(add_stock)
	progress_changed.emit(self)
	return k


## Banttan doğrudan stok
func receive_direct(m: int, n: int) -> int:
	var k := mini(n, remaining_need(m))
	if k <= 0:
		return 0
	delivered[m] += k
	stock[m] += k
	_update_pile()
	progress_changed.emit(self)
	return k


func _update_pile() -> void:
	if _pile == null:
		return
	for c in _pile.get_children():
		c.queue_free()
	var mesh := Vis.brick_mesh()
	var shown := 0
	for m in range(2):
		var mat := Vis.brick_material(false, 1.0, m == 1)
		for k in range(mini(stock[m], 24 - shown)):
			var i := shown
			var layer := i / 6
			var j := i % 6
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = mat
			var rot := layer % 2 == 1
			mi.position = Vector3(((j % 2) - 0.5) * 0.52 if not rot else ((j / 2) - 1.0) * 0.27, 0.18 + layer * 0.2, ((j / 2) - 1.0) * 0.27 if not rot else ((j % 2) - 0.5) * 0.52)
			mi.rotation.y = 0.0 if not rot else PI * 0.5
			_pile.add_child(mi)
			shown += 1


func _process(delta: float) -> void:
	_sfx_cool -= delta
	_update_roof_fade(delta)
	if not active or complete:
		return
	placement_interval = Game.placement_interval()
	_acc += delta
	waiting_mat = -1
	while _acc >= placement_interval and launched < total() and _inflight < 8:
		var m: int = bp.mats[launched]
		if stock[m] <= 0:
			waiting_mat = m
			break
		_acc -= placement_interval
		stock[m] -= 1
		_launch(launched)
		launched += 1
		_update_lintels(true)
		_update_pile()
	_acc = minf(_acc, placement_interval)


func _launch(i: int) -> void:
	_inflight += 1
	var t: Transform3D = bp.bricks[i]
	var to := global_transform * t.origin
	var from := pile_top_world()
	var rot := global_rotation.y + t.basis.get_euler().y
	var m: int = bp.mats[i]
	var sx := 0.5 if bp.halves[i] == 1 else 1.0
	var mat := Vis.brick_material(false, 1.0, m == 1)
	var land := func(): _on_land(i)
	if t.origin.y > 1.2 and _hoist != null:
		_hoist_flight(from, to, rot, mat, land, sx)
	else:
		Interactable.fly_brick(get_tree().current_scene, from, to, mat, 0.5 + t.origin.y * 0.1, 0.0, rot, land, 0.6 + t.origin.y * 0.35, sx)


func _hoist_flight(from: Vector3, to: Vector3, rot: float, mat: Material, land: Callable, sx := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Vis.brick_mesh()
	mi.material_override = mat
	mi.top_level = true
	mi.scale = Vector3(sx, 1, 1)
	get_tree().current_scene.add_child(mi)
	mi.global_position = from
	var base := _hoist.global_position + Vector3(0, 0.3, 0)
	var top := Vector3(base.x, to.y + 0.6, base.z)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", base, 0.25)
	tw.tween_property(mi, "global_position", top, 0.25 + (to.y) * 0.12)
	var arc := func(tt: float):
		var p := top.lerp(to, tt)
		p.y += sin(tt * PI) * 0.3
		mi.global_position = p
		mi.rotation.y = lerp_angle(0.0, rot, tt)
	tw.tween_method(arc, 0.0, 1.0, 0.4)
	var done := func():
		land.call()
		mi.queue_free()
	tw.tween_callback(done)


func _on_land(i: int) -> void:
	_inflight -= 1
	_landed[i] = 1
	var before := placed
	while placed < total() and _landed[placed] == 1:
		var m: int = bp.mats[placed]
		_vis_count[m] += 1
		# Her tuğla yalnızca bir kez 1 akçe kazandırır (kimlik: proje + plan sırası)
		Game.reward_brick(index, placed, global_transform * bp.bricks[placed].origin)
		placed += 1
	if placed != before:
		for m in range(2):
			_mm[m].multimesh.visible_instance_count = _vis_count[m]
		Game.add_xp(placed - before)
		Game.stats["bricks_placed"] = int(Game.stats.get("bricks_placed", 0)) + (placed - before)
		var p := global_transform * bp.bricks[i].origin
		_dust.global_position = p
		_dust.restart()
		if _sfx_cool <= 0.0:
			Sfx.play("brick_place", p, -2.0)
			_sfx_cool = 0.08
		_update_ghost_row()
		_update_structure_height()
		var ns := bp.stage_index(current_row())
		if ns > stage and placed < total():
			stage = ns
			stage_reached.emit(self, stage)
		progress_changed.emit(self)
		if placed >= total():
			_complete()


func _set_placed_count(n: int) -> void:
	placed = clampi(n, 0, total())
	_vis_count = [0, 0]
	for k in range(placed):
		_landed[k] = 1
		_vis_count[bp.mats[k]] += 1
	for m in range(2):
		_mm[m].multimesh.visible_instance_count = _vis_count[m]
	stage = bp.stage_index(current_row())
	_update_structure_height()


func _update_ghost_row() -> void:
	if _ghost_mat == null:
		return
	var r := current_row()
	var y0 := global_position.y + r * ConstructionBlueprint.H
	_ghost_mat.set_shader_parameter("row_y0", y0)
	_ghost_mat.set_shader_parameter("row_y1", y0 + ConstructionBlueprint.H)


func _update_structure_height() -> void:
	var h := built_height()
	for w in _walls:
		var cs: CollisionShape3D = w[0]
		var bs: BoxShape3D = w[1]
		cs.disabled = h < 0.15
		bs.size = Vector3(w[2], maxf(0.1, h), w[3])
		cs.position.y = maxf(0.1, h) * 0.5
	# iskele katları
	if bp.scaffold and not complete:
		var want := int(floor((h + 0.35) / 1.0))
		want = mini(want, int(ceil(bp.size.y / 1.0)) - 1)
		while _scaffold_levels < want:
			_scaffold_levels += 1
			_add_scaffold_level(_scaffold_levels)
	if h > 1.0 and _hoist == null and not complete:
		_build_hoist()
	if _hoist != null:
		var need := maxf(2.6, h + 1.4)
		if need > _hoist_h + 0.05:
			_set_hoist_height(need)


# ------------------------------------------------------------------ lentolar
func _build_lintels() -> void:
	var wood := Vis.wood_material(false)
	for o in bp.openings:
		var g := bp.opening_geom(o)
		var c: Vector3 = g[0]
		var w: float = g[1]
		var along_x: bool = g[2]
		var top := int(o[4])
		var n := Node3D.new()
		n.position = Vector3(c.x, top * ConstructionBlueprint.H - 0.055, c.z)
		add_child(n)
		var sz := Vector3(w + 0.42, 0.1, ConstructionBlueprint.U + 0.03) if along_x else Vector3(ConstructionBlueprint.U + 0.03, 0.1, w + 0.42)
		Vis.box(n, sz, Vector3.ZERO, wood)
		n.visible = false
		_lintels.append([top, n, false])


## Sıra, açıklığın üstüne geldiğinde lento oturur (önce lento, sonra üstündeki tuğlalar)
func _update_lintels(animated: bool) -> void:
	for l in _lintels:
		if l[2]:
			continue
		var r: int = l[0]
		if r >= bp.row_start.size() - 1:
			continue
		if launched > bp.row_start[r] or placed > bp.row_start[r]:
			l[2] = true
			var n: Node3D = l[1]
			n.visible = true
			if animated:
				var y := n.position.y
				n.position.y = y + 0.8
				var tw := n.create_tween()
				tw.tween_property(n, "position:y", y, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				var thud := func(): Sfx.play("wood", n.global_position, -6.0)
				tw.tween_callback(thud)


# ------------------------------------------------------------------ iskele ve vinç
func _add_scaffold_level(level: int) -> void:
	var wood := Vis.wood_material(true)
	var dark := Vis.wood_material(false)
	var hx := bp.size.x * 0.5 + 0.55
	var hz := bp.size.z * 0.5 + 0.55
	var y := float(level) * 1.0
	var lvl := Node3D.new()
	_scaffold.add_child(lvl)
	var nx := maxi(1, int(ceil(hx * 2.0 / 2.2)))
	var nz := maxi(1, int(ceil(hz * 2.0 / 2.2)))
	var posts: Array[Vector3] = []
	for i in range(nx + 1):
		var x := -hx + 2.0 * hx * float(i) / float(nx)
		posts.append(Vector3(x, 0, -hz))
		posts.append(Vector3(x, 0, hz))
	for i in range(1, nz):
		var z := -hz + 2.0 * hz * float(i) / float(nz)
		posts.append(Vector3(-hx, 0, z))
		posts.append(Vector3(hx, 0, z))
	for p in posts:
		Vis.cyl(lvl, 0.035, 0.04, 1.0, p + Vector3(0, y - 0.5, 0), dark, Vector3.ZERO, 6)
	Vis.box(lvl, Vector3(hx * 2.0, 0.04, 0.42), Vector3(0, y, -hz + 0.2), wood)
	Vis.box(lvl, Vector3(hx * 2.0, 0.04, 0.42), Vector3(0, y, hz - 0.2), wood)
	Vis.box(lvl, Vector3(0.42, 0.04, hz * 2.0), Vector3(-hx + 0.2, y, 0), wood)
	Vis.box(lvl, Vector3(0.42, 0.04, hz * 2.0), Vector3(hx - 0.2, y, 0), wood)
	Vis.box(lvl, Vector3(hx * 2.0, 0.04, 0.04), Vector3(0, y + 0.55, -hz), dark)
	Vis.box(lvl, Vector3(hx * 2.0, 0.04, 0.04), Vector3(0, y + 0.55, hz), dark)
	Vis.box(lvl, Vector3(0.04, 0.04, hz * 2.0), Vector3(-hx, y + 0.55, 0), dark)
	Vis.box(lvl, Vector3(0.04, 0.04, hz * 2.0), Vector3(hx, y + 0.55, 0), dark)
	Vis.box(lvl, Vector3(hx * 2.0 * 1.05, 0.035, 0.035), Vector3(0, y - 0.5, -hz - 0.03), dark, Vector3(0, 0, atan2(1.0, hx * 2.0)))
	var lad := Node3D.new()
	lad.position = Vector3(-hx - 0.45, y - 0.5, -hz + 0.6)
	lad.rotation.x = 0.18
	lvl.add_child(lad)
	Vis.box(lad, Vector3(0.04, 1.1, 0.04), Vector3(-0.18, 0, 0), dark)
	Vis.box(lad, Vector3(0.04, 1.1, 0.04), Vector3(0.18, 0, 0), dark)
	for k in range(4):
		Vis.box(lad, Vector3(0.36, 0.03, 0.03), Vector3(0, -0.4 + k * 0.27, 0), wood)
	lvl.scale = Vector3(1, 0.01, 1)
	var tw := lvl.create_tween()
	tw.tween_property(lvl, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play("wood", global_position + Vector3(0, y, 0), -4.0)


func _build_hoist() -> void:
	_hoist = Node3D.new()
	_hoist.position = delivery.position + Vector3(1.3, 0, -0.9)
	add_child(_hoist)
	_set_hoist_height(2.6)
	_hoist.scale = Vector3(1, 0.01, 1)
	var tw := _hoist.create_tween()
	tw.tween_property(_hoist, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK)


func _set_hoist_height(h: float) -> void:
	_hoist_h = h
	for c in _hoist.get_children():
		c.queue_free()
	var dark := Vis.wood_material(false)
	var rope := Vis.mat(Color(0.75, 0.66, 0.48), 1.0)
	for sx in [-0.5, 0.5]:
		Vis.box(_hoist, Vector3(0.08, h, 0.08), Vector3(sx, h * 0.5, 0), dark, Vector3(0, 0, -sx * 0.12))
	Vis.box(_hoist, Vector3(1.3, 0.1, 0.1), Vector3(0, h, 0), dark)
	Vis.box(_hoist, Vector3(0.1, 0.1, 1.6), Vector3(0, h, -0.6), dark)
	Vis.cyl(_hoist, 0.12, 0.12, 0.06, Vector3(0, h - 0.12, -1.3), dark, Vector3(PI * 0.5, 0, PI * 0.5), 12)
	Vis.box(_hoist, Vector3(0.015, h - 0.3, 0.015), Vector3(0, (h - 0.3) * 0.5 + 0.15, 0), rope, Vector3.ZERO, false)


# ------------------------------------------------------------------ tamamlanma
func _complete() -> void:
	complete = true
	active = false
	_finish_visuals(true)
	completed.emit(self)


func _finish_visuals(animated: bool) -> void:
	if _ghost != null:
		_ghost.visible = false
	if _scaffold != null:
		if animated:
			var tw := _scaffold.create_tween()
			tw.tween_interval(1.2)
			tw.tween_property(_scaffold, "position:y", -6.0, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_scaffold.queue_free)
		else:
			_scaffold.queue_free()
		_scaffold = null
	if _hoist != null:
		if animated:
			var tw2 := _hoist.create_tween()
			tw2.tween_interval(1.5)
			tw2.tween_property(_hoist, "scale", Vector3(1, 0.01, 1), 0.6)
			tw2.tween_callback(_hoist.queue_free)
		else:
			_hoist.queue_free()
		_hoist = null
	for l in _lintels:
		(l[1] as Node3D).visible = true
		l[2] = true
	_add_roof(animated)
	_add_door_and_windows(animated)
	if delivery != null:
		delivery.visible = false
		delivery.remove_from_group("interactables")
	if _pile != null:
		_pile.visible = false
	_update_structure_height()


## Toprak dam: ahşap kirişler (uçları dışarı taşar) + kamış hasır + sıkıştırılmış çamur + korkuluk.
## Görünen parçalar oyuncu evin içindeyken yumuşakça saydamlaşır; gölge ayrı ve hep kalır.
func _add_roof(animated: bool) -> void:
	_roof = Node3D.new()
	_roof.position.y = bp.size.y
	add_child(_roof)
	var sx := bp.size.x
	var sz := bp.size.z
	var parts: Array = []   # [tür, boyut/yarıçap, konum, döndürme]
	var n := int(sx / 0.5)
	for i in range(n):
		var x := -sx * 0.5 + 0.3 + i * (sx - 0.6) / float(n - 1)
		parts.append(["log", Vector3(0.075, sz + 0.7, 0), Vector3(x, 0.075, 0), Vector3(PI * 0.5, 0, 0)])
	parts.append(["straw", Vector3(sx + 0.06, 0.04, sz + 0.06), Vector3(0, 0.17, 0), Vector3.ZERO])
	parts.append(["plaster", Vector3(sx + 0.1, 0.16, sz + 0.1), Vector3(0, 0.27, 0), Vector3.ZERO])
	parts.append(["plaster", Vector3(sx + 0.1, 0.24, 0.22), Vector3(0, 0.47, sz * 0.5 - 0.06), Vector3.ZERO])
	parts.append(["plaster", Vector3(sx + 0.1, 0.24, 0.22), Vector3(0, 0.47, -sz * 0.5 + 0.06), Vector3.ZERO])
	parts.append(["plaster", Vector3(0.22, 0.24, sz - 0.34), Vector3(sx * 0.5 - 0.06, 0.47, 0), Vector3.ZERO])
	parts.append(["plaster", Vector3(0.22, 0.24, sz - 0.34), Vector3(-sx * 0.5 + 0.06, 0.47, 0), Vector3.ZERO])
	# yağmur oluğu (arka cephe)
	for ox in [-sx * 0.28, sx * 0.28]:
		parts.append(["wood", Vector3(0.16, 0.1, 0.7), Vector3(ox, 0.42, -sz * 0.5 - 0.3), Vector3(-0.12, 0, 0)])
	var wood_f := Vis.fade_material("wood")
	var straw_f := Vis.fade_material("straw")
	var plaster_f := Vis.fade_material("plaster")
	_roof_mats = [wood_f, straw_f, plaster_f]
	var shadow_root := Node3D.new()
	_roof.add_child(shadow_root)
	var visual := Node3D.new()
	_roof.add_child(visual)
	var plain := {"log": Vis.wood_material(false), "wood": Vis.wood_material(false), "straw": Vis.straw_material(), "plaster": Vis.mat(Color(0.66, 0.52, 0.38), 1.0)}
	for p in parts:
		var kind: String = p[0]
		var fm: Material = wood_f if kind == "log" or kind == "wood" else (straw_f if kind == "straw" else plaster_f)
		for pass_i in range(2):
			var parent: Node3D = visual if pass_i == 0 else shadow_root
			var mi: MeshInstance3D
			if kind == "log":
				var dims: Vector3 = p[1]
				mi = Vis.cyl(parent, dims.x, dims.x * 1.08, dims.y, p[2], fm if pass_i == 0 else plain[kind], p[3], 8)
			else:
				mi = Vis.box(parent, p[1], p[2], fm if pass_i == 0 else plain[kind], p[3])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pass_i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if animated:
		visual.scale = Vector3(1, 0.01, 1)
		visual.position.y = 1.2
		var tw := visual.create_tween()
		tw.tween_interval(0.8)
		tw.tween_property(visual, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(visual, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_BACK)
		var thud := func(): Sfx.play("wood", global_position + Vector3(0, bp.size.y, 0), -2.0)
		tw.tween_callback(thud)


func _add_door_and_windows(animated: bool) -> void:
	var dark := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var root := Node3D.new()
	add_child(root)
	for o in bp.openings:
		var g := bp.opening_geom(o)
		var c: Vector3 = g[0]
		var w: float = g[1]
		var along_x: bool = g[2]
		var y0 := int(o[3]) * ConstructionBlueprint.H
		var y1 := int(o[4]) * ConstructionBlueprint.H - 0.1
		var hgt := y1 - y0
		var holder := Node3D.new()
		holder.position = Vector3(c.x, y0, c.z)
		holder.rotation.y = 0.0 if along_x else PI * 0.5
		root.add_child(holder)
		if int(o[3]) == 0:
			# kapı: kalın tahtalardan, menteşede hafif aralık
			var hinge := Node3D.new()
			hinge.position = Vector3(-w * 0.5 + 0.03, 0, 0)
			hinge.rotation.y = 0.55
			holder.add_child(hinge)
			var planks := 5
			for k in range(planks):
				var pw := (w - 0.06) / planks
				Vis.box(hinge, Vector3(pw - 0.008, hgt - 0.02, 0.05), Vector3(pw * (k + 0.5), hgt * 0.5, 0), dark if k % 2 == 0 else light)
			for yy in [0.35, hgt - 0.35]:
				Vis.box(hinge, Vector3(w - 0.1, 0.09, 0.03), Vector3((w - 0.06) * 0.5, yy, 0.04), dark)
			Vis.box(holder, Vector3(w + 0.1, 0.05, ConstructionBlueprint.U + 0.12), Vector3(0, 0.025, 0), light)
		else:
			# pencere: kasa, iki dikme ve dışa taşan denizlik
			var d := ConstructionBlueprint.U + 0.02
			Vis.box(holder, Vector3(w, 0.06, d), Vector3(0, 0.03, 0), dark)
			Vis.box(holder, Vector3(0.06, hgt, d), Vector3(-w * 0.5 + 0.03, hgt * 0.5, 0), dark)
			Vis.box(holder, Vector3(0.06, hgt, d), Vector3(w * 0.5 - 0.03, hgt * 0.5, 0), dark)
			for k in [-1, 1]:
				Vis.box(holder, Vector3(0.035, hgt, 0.035), Vector3(k * w / 6.0, hgt * 0.5, 0), dark)
			# denizlik dışarı taşar (yerel +z: ön ve sağ duvarda dışarısı)
			var out := 1.0 if (str(o[0]) == "front" or str(o[0]) == "right") else -1.0
			Vis.box(holder, Vector3(w + 0.16, 0.05, 0.14), Vector3(0, -0.01, out * (d * 0.5 + 0.04)), light)
	if animated:
		root.scale = Vector3(1, 0.01, 1)
		var tw := root.create_tween()
		tw.tween_interval(1.6)
		tw.tween_property(root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK)


func _update_roof_fade(delta: float) -> void:
	var pl: Node3D = Game.world.get("player") if Game.world != null else null
	if pl != null and pl is PlayerController:
		var lp0 := to_local(pl.global_position)
		var ins := absf(lp0.x) < bp.size.x * 0.5 and absf(lp0.z) < bp.size.z * 0.5 and placed > 0 and built_height() > 1.0
		(pl as PlayerController).interior_cam = ins
	if _roof == null or _roof_mats.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	if pl != null and cam != null and bool(Game.world.get("playing")):
		var lp := to_local(pl.global_position)
		var inside := absf(lp.x) < bp.size.x * 0.5 + 0.2 and absf(lp.z) < bp.size.z * 0.5 + 0.2
		if inside and cam.global_position.y > global_position.y + bp.size.y - 0.3:
			want = 1.0
	if absf(want - _roof_fade) < 0.001:
		return
	_roof_fade = move_toward(_roof_fade, want, delta * 3.0)
	for m in _roof_mats:
		m.set_shader_parameter("fade", _roof_fade)


func roof_fade() -> float:
	return _roof_fade


func status_text() -> String:
	if complete:
		return "%s tamamlandı" % bp.title
	return "%s · Sıra %d/%d · %d/%d kerpiç" % [bp.title, mini(current_row() + 1, bp.rows), bp.rows, placed, total()]


func serialize() -> Dictionary:
	return {"index": index, "placed": launched, "stock": stock, "delivered": delivered, "plan": "ev1"}


func deserialize(d: Dictionary) -> void:
	if str(d.get("plan", "")) != "ev1":
		return   # eski (10 projeli) kayıt: ev sıfırdan başlar
	var n := int(d.get("placed", 0))
	var st: Array = d.get("stock", [0, 0])
	var dl: Array = d.get("delivered", [n, 0])
	stock = [int(st[0]), int(st[1])]
	delivered = [int(dl[0]), int(dl[1])]
	launched = clampi(n, 0, total())
	_set_placed_count(launched)
	for i in range(launched):
		Game.reward_brick(index, i)            # kayıt anında havada olanlar; verilmişse tekrar verilmez
	_update_lintels(false)
	_update_ghost_row()
	_update_pile()
	if placed >= total() and total() > 0:
		_complete()
