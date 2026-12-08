class_name AutoMachines
extends Node3D
## Üretim otomasyonu (Orta Çağ ahşap mekanizmaları). Hepsi gerçek oyun mekaniğidir:
##  · Su Dolabı: kuyunun yanında kovalı dönen dolap + ahşap oluk → tekneye su
##  · Toprak Kızağı: toprak yığınında çıkrıklı kova + eğik kızak → tekneye toprak
##  · Karıştırma Değirmeni: teknenin ortasında dönen kollu değirmen + saman yemliği →
##    samanı ekler ve toprak + su + samanı çamura çevirir
## Seviye arttıkça daha hızlı çalışır ve görünümü büyür (ek kovalar, kollar, destekler).

var world: Node
var trough: MixTrough
var well: Node3D
var soil_pile: Node3D
var _water_root: Node3D
var _soil_root: Node3D
var _mixer_root: Node3D
var _wheel: Node3D
var _drum: Node3D
var _soil_bucket: Node3D
var _mill: Node3D
var _water_flow: MeshInstance3D
var _water_fall: MeshInstance3D
var _soil_fall: MeshInstance3D
var _lv := [-1, -1, -1]
var _t := [0.0, 0.0, 0.0]
var _busy := [0.0, 0.0, 0.0]     # görsel hareket süresi
var _sound: AudioStreamPlayer3D
var status := {"su": "", "toprak": "", "karistirici": ""}


func _ready() -> void:
	_water_root = Node3D.new()
	_soil_root = Node3D.new()
	_mixer_root = Node3D.new()
	add_child(_water_root)
	add_child(_soil_root)
	add_child(_mixer_root)
	_sound = AudioStreamPlayer3D.new()
	_sound.unit_size = 5.0
	_sound.volume_db = -18.0
	add_child(_sound)


func _process(delta: float) -> void:
	if trough == null:
		return
	var lv := [Game.skill("oto_su"), Game.skill("oto_toprak"), Game.skill("oto_karistirici")]
	if lv[0] != _lv[0]:
		_lv[0] = lv[0]
		_build_water(lv[0])
	if lv[1] != _lv[1]:
		_lv[1] = lv[1]
		_build_soil(lv[1])
	if lv[2] != _lv[2]:
		_lv[2] = lv[2]
		_build_mixer(lv[2])
	var any := false
	# --- su
	if lv[0] > 0:
		_t[0] += delta
		if _t[0] >= Game.auto_water_interval():
			_t[0] = 0.0
			if trough.auto_add(BrickInventory.Kind.WATER, 1):
				_busy[0] = 1.6
				Sfx.play("pour", trough.global_position, -14.0, 0.2)
		status["su"] = "Tekne suyla dolu" if trough.water >= trough.cap() else "Su taşıyor"
		var working := trough.water < trough.cap()
		if working:
			_wheel.rotation.z -= delta * 0.9 * Game.auto_eff()
			any = true
		_water_flow.visible = working
		_water_fall.visible = _busy[0] > 0.0
	# --- toprak
	if lv[1] > 0:
		_t[1] += delta
		var iv := Game.auto_soil_interval()
		if _t[1] >= iv:
			_t[1] = 0.0
			if trough.auto_add(BrickInventory.Kind.SOIL, 1):
				_busy[1] = 1.2
				Sfx.play("soil", trough.global_position, -12.0, 0.2)
		var working2 := trough.soil < trough.cap()
		status["toprak"] = "Toprak taşıyor" if working2 else "Tekne toprakla dolu"
		if working2:
			_drum.rotation.x += delta * 1.6 * Game.auto_eff()
			var k := fposmod(_t[1] / iv, 1.0)
			_soil_bucket.position.y = 0.4 + 1.4 * sin(k * PI)
			any = true
		_soil_fall.visible = _busy[1] > 0.0
	# --- karıştırma değirmeni
	if lv[2] > 0:
		_t[2] += delta
		var mixing := false
		if _t[2] >= Game.auto_mix_interval():
			_t[2] = 0.0
			# samanı yemlikten ekler (toprak ya da su samandan fazlaysa)
			if trough.straw < maxi(trough.soil, trough.water):
				trough.auto_add(BrickInventory.Kind.STRAW, 1)
			if trough.auto_mix_one():
				_busy[2] = Game.auto_mix_interval() + 0.2
				Sfx.play("squelch", trough.global_position, -14.0, 0.25)
		mixing = _busy[2] > 0.0
		status["karistirici"] = "Çamur karıyor" if mixing else ("Tekne çamurla dolu" if trough.mud >= trough.cap() else "Toprak ve su bekliyor")
		if mixing:
			_mill.rotation.y += delta * 1.1 * Game.auto_eff()
			any = true
	for i in range(3):
		_busy[i] = maxf(0.0, _busy[i] - delta)
	if any and not _sound.playing and not Sfx.muted:
		_sound.stream = Sfx.streams.get("creak")
		_sound.global_position = trough.global_position
		_sound.play()
	elif not any and _sound.playing:
		_sound.stop()


# ------------------------------------------------------------------ görseller
func _clear(n: Node3D) -> void:
	for c in n.get_children():
		c.queue_free()


func _beam(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, a.distance_to(b))
	mi.mesh = bm
	mi.material_override = m
	parent.add_child(mi)
	var z := (b - a).normalized()
	var up := Vector3.UP if absf(z.y) < 0.98 else Vector3.FORWARD
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	mi.global_transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	return mi


func _water_mat() -> StandardMaterial3D:
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.32, 0.52, 0.6, 0.85)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.05
	wm.metallic_specular = 0.9
	return wm


func _build_water(lv: int) -> void:
	_clear(_water_root)
	if lv <= 0:
		return
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var wp := well.global_position
	var base := wp + Vector3(0.2, 0, -1.55)
	# dolap çerçevesi
	for x in [-0.45, 0.45]:
		_beam(_water_root, base + Vector3(x, 0, 0), base + Vector3(x, 2.6, 0), 0.12, 0.12, wood)
	_beam(_water_root, base + Vector3(-0.5, 2.6, 0), base + Vector3(0.5, 2.6, 0), 0.12, 0.12, wood)
	# dönen kovalı tekerlek
	_wheel = Node3D.new()
	_water_root.add_child(_wheel)
	_wheel.global_position = base + Vector3(0, 1.45, 0)
	_wheel.rotation.y = PI * 0.5
	var r := 1.05 + 0.1 * lv
	var spokes := 8 + 2 * lv
	for i in range(spokes):
		var a := float(i) / float(spokes) * TAU
		Vis.box(_wheel, Vector3(0.06, r * 2.0, 0.05), Vector3.ZERO, light, Vector3(0, 0, a))
		var bk := Vis.cyl(_wheel, 0.1, 0.08, 0.16, Vector3(cos(a) * r, sin(a) * r, 0.0), wood, Vector3(PI * 0.5, 0, 0), 8)
		bk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in range(spokes):
		var a0 := float(k) / float(spokes) * TAU
		var a1 := float(k + 1) / float(spokes) * TAU
		var p0 := Vector3(cos(a0) * r, sin(a0) * r, 0.0)
		var p1 := Vector3(cos(a1) * r, sin(a1) * r, 0.0)
		var rim := Vis.box(_wheel, Vector3(p0.distance_to(p1) + 0.04, 0.07, 0.09), (p0 + p1) * 0.5, light, Vector3(0, 0, (a0 + a1) * 0.5 + PI * 0.5))
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	Vis.cyl(_wheel, 0.12, 0.12, 0.3, Vector3.ZERO, wood, Vector3(PI * 0.5, 0, 0), 10)
	# oluk: dolabın tepesinden teknenin kuzey kenarına
	var a2 := base + Vector3(0.3, 2.55, 0)
	var tp := trough.global_position + Vector3(-0.75, 0, -1.05)
	var b2 := Vector3(tp.x, 1.55, tp.z)
	var g := _beam(_water_root, a2, b2, 0.32, 0.05, light)
	var s1 := _beam(_water_root, a2 + Vector3(0, 0.08, 0) + (b2 - a2).cross(Vector3.UP).normalized() * 0.15, b2 + Vector3(0, 0.08, 0) + (b2 - a2).cross(Vector3.UP).normalized() * 0.15, 0.04, 0.16, wood)
	var s2 := _beam(_water_root, a2 + Vector3(0, 0.08, 0) - (b2 - a2).cross(Vector3.UP).normalized() * 0.15, b2 + Vector3(0, 0.08, 0) - (b2 - a2).cross(Vector3.UP).normalized() * 0.15, 0.04, 0.16, wood)
	_water_flow = _beam(_water_root, a2 + Vector3(0, 0.04, 0), b2 + Vector3(0, 0.04, 0), 0.22, 0.02, _water_mat())
	_water_flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	s1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	s2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# oluk ayakları
	for t in [0.35, 0.7]:
		var p: Vector3 = a2.lerp(b2, t)
		_beam(_water_root, Vector3(p.x, 0, p.z), p, 0.09, 0.09, wood)
	# tekneye dökülen su
	_water_fall = _beam(_water_root, b2, Vector3(b2.x + (b2.x - a2.x) * 0.04, 0.35, b2.z + (b2.z - a2.z) * 0.04), 0.1, 0.1, _water_mat())
	_water_fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_fall.visible = false
	if lv >= 3:
		# ikinci oluk desteği ve su haznesi
		Vis.box(_water_root, Vector3(0.8, 0.5, 0.8), Vector3.ZERO, light).global_position = base + Vector3(1.0, 0.25, 0.0)
	_water_root.scale = Vector3.ONE
	_pop(_water_root)


func _build_soil(lv: int) -> void:
	_clear(_soil_root)
	if lv <= 0:
		return
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var sp := soil_pile.global_position
	var top := sp + Vector3(1.1, 0, -0.6)
	# çıkrık çatısı (A çerçeve)
	for z in [-0.4, 0.4]:
		_beam(_soil_root, top + Vector3(-0.5, 0, z), top + Vector3(0, 2.3, z), 0.1, 0.1, wood)
		_beam(_soil_root, top + Vector3(0.5, 0, z), top + Vector3(0, 2.3, z), 0.1, 0.1, wood)
	_drum = Node3D.new()
	_soil_root.add_child(_drum)
	_drum.global_position = top + Vector3(0, 2.2, 0)
	Vis.cyl(_drum, 0.13, 0.13, 0.9, Vector3.ZERO, light, Vector3(PI * 0.5, 0, 0), 10)
	for i in range(4):
		Vis.box(_drum, Vector3(0.05, 0.6, 0.05), Vector3(0, 0, 0.5), wood, Vector3(i * PI * 0.25, 0, 0))
	_soil_bucket = Node3D.new()
	_soil_root.add_child(_soil_bucket)
	_soil_bucket.global_position = top + Vector3(0, 0.4, 0)
	_soil_bucket.top_level = false
	Vis.cyl(_soil_bucket, 0.2, 0.16, 0.3, Vector3.ZERO, light, Vector3.ZERO, 10)
	Vis.cyl(_soil_bucket, 0.18, 0.18, 0.04, Vector3(0, 0.14, 0), Vis.mat(Color(0.5, 0.37, 0.24), 1.0), Vector3.ZERO, 10)
	# eğik kızak: yükseltilmiş hazneden teknenin güney-doğu köşesine
	var hop := top + Vector3(-0.3, 1.7, 0.0)
	var tp := trough.global_position + Vector3(0.7, 0, 1.05)
	var end := Vector3(tp.x, 0.85, tp.z)
	Vis.box(_soil_root, Vector3(0.7, 0.4, 0.7), Vector3.ZERO, light).global_position = hop + Vector3(0, 0.1, 0)
	_beam(_soil_root, hop, end, 0.42, 0.05, light)
	var side := (end - hop).cross(Vector3.UP).normalized() * 0.2
	_beam(_soil_root, hop + side + Vector3(0, 0.08, 0), end + side + Vector3(0, 0.08, 0), 0.04, 0.16, wood)
	_beam(_soil_root, hop - side + Vector3(0, 0.08, 0), end - side + Vector3(0, 0.08, 0), 0.04, 0.16, wood)
	for t in [0.0, 0.5]:
		var p: Vector3 = hop.lerp(end, t)
		_beam(_soil_root, Vector3(p.x, 0, p.z), p, 0.09, 0.09, wood)
	_soil_fall = _beam(_soil_root, end, Vector3(end.x, 0.3, end.z), 0.14, 0.14, Vis.mat(Color(0.5, 0.37, 0.24), 1.0))
	_soil_fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_soil_fall.visible = false
	if lv >= 2:
		Vis.cyl(_soil_root, 0.25, 0.25, 0.08, Vector3.ZERO, Vis.mat(Color(0.5, 0.47, 0.42), 0.95), Vector3.ZERO, 10).global_position = top + Vector3(0.6, 0.04, 0.6)
	_pop(_soil_root)


func _build_mixer(lv: int) -> void:
	_clear(_mixer_root)
	if lv <= 0:
		return
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var tp := trough.global_position
	# orta direk ve döner kollar
	var post := Vis.cyl(_mixer_root, 0.09, 0.11, 1.9, Vector3.ZERO, wood, Vector3.ZERO, 10)
	post.global_position = tp + Vector3(0, 0.95, 0)
	_mill = Node3D.new()
	_mixer_root.add_child(_mill)
	_mill.global_position = tp + Vector3(0, 1.55, 0)
	var arms := 2 if lv < 3 else 4
	for i in range(arms):
		var arm := Node3D.new()
		arm.rotation.y = float(i) / float(arms) * TAU
		_mill.add_child(arm)
		Vis.box(arm, Vector3(0.09, 0.09, 1.1), Vector3(0, 0, 0.55), light)
		Vis.box(arm, Vector3(0.06, 1.25, 0.06), Vector3(0, -0.62, 1.0), wood)
		Vis.box(arm, Vector3(0.36, 0.3, 0.04), Vector3(0, -1.2, 1.0), light)
		if lv >= 2:
			Vis.box(arm, Vector3(0.04, 1.0, 0.04), Vector3(0, -0.55, 0.55), wood, Vector3(0.5, 0, 0))
	# kuzey kenarında saman yemliği
	var rack := Node3D.new()
	_mixer_root.add_child(rack)
	rack.global_position = tp + Vector3(0.75, 0, -1.6)
	for x in [-0.4, 0.4]:
		Vis.box(rack, Vector3(0.07, 0.9, 0.07), Vector3(x, 0.45, 0), wood)
	Vis.box(rack, Vector3(0.9, 0.35, 0.4), Vector3(0, 0.75, 0), light)
	Vis.box(rack, Vector3(0.8, 0.25, 0.32), Vector3(0, 0.92, 0), Vis.straw_material())
	_pop(_mixer_root)


func _pop(n: Node3D) -> void:
	n.scale = Vector3(1, 0.01, 1)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK)
