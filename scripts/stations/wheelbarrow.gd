class_name Wheelbarrow
extends Interactable
## TransportSystem: el arabası. Oyuncu tutup iter; yüklenen tuğlalar arabanın
## kasasında fiziksel olarak görünür.

var load_count := 0
var pusher: Actor = null
var _bed_items: Node3D
var _home := Vector3.ZERO
var _last_pos := Vector3.ZERO
var _sound: AudioStreamPlayer3D


var _model: Node3D
var _wheels: Array[Node3D] = []
var _tier := -1
var _per_layer := 6
var _cols := 2
var _bed_w := 0.72
var _bed_l := 0.92
var _bed_y := 0.5


func _ready() -> void:
	title = "El Arabası"
	radius = 1.5
	_home = global_position
	_sound = AudioStreamPlayer3D.new()
	add_child(_sound)
	_last_pos = global_position
	_build_model()
	visible = Game.has_cart()


## Arabanın görünümü seviyeye göre değişir: 1–5 el arabası (kasa genişler, yan
## tahtaları yükselir, demir çemberler eklenir), 6–7 dört tekerli yük arabası.
func _build_model() -> void:
	_tier = maxi(1, Game.cart_tier())
	if _model != null:
		_model.queue_free()
	_wheels.clear()
	_model = Node3D.new()
	add_child(_model)
	var wood := Vis.wood_material(true)
	var dark := Vis.wood_material(false)
	var metal := Vis.mat(Color(0.25, 0.24, 0.23), 0.5, 0.6)
	if _tier <= 5:
		var g: float = [0.0, 0.0, 0.0, 0.12, 0.16, 0.24][_tier]
		_bed_w = 0.72 + g
		_bed_l = 0.92 + g * 1.2
		_bed_y = 0.5
		var side := 0.28 + 0.06 * mini(_tier - 1, 3)
		_cols = 2 if _tier <= 2 else 3
		_per_layer = _cols * (3 if _tier <= 4 else 4)
		Vis.box(_model, Vector3(_bed_w, 0.05, _bed_l), Vector3(0, _bed_y, 0.05), wood)
		Vis.box(_model, Vector3(0.05, side, _bed_l), Vector3(_bed_w * 0.5, _bed_y + side * 0.45, 0.05), wood, Vector3(0, 0, -0.18))
		Vis.box(_model, Vector3(0.05, side, _bed_l), Vector3(-_bed_w * 0.5, _bed_y + side * 0.45, 0.05), wood, Vector3(0, 0, 0.18))
		Vis.box(_model, Vector3(_bed_w + 0.06, side + 0.02, 0.05), Vector3(0, _bed_y + side * 0.42, _bed_l * 0.5 + 0.06), wood, Vector3(0.25, 0, 0))
		Vis.box(_model, Vector3(_bed_w, side - 0.02, 0.05), Vector3(0, _bed_y + side * 0.4, -_bed_l * 0.5 + 0.04), wood)
		if _tier >= 3:
			# demir köşe çemberleri
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					Vis.box(_model, Vector3(0.07, side * 0.9, 0.07), Vector3(x * _bed_w * 0.5, _bed_y + side * 0.42, 0.05 + z * _bed_l * 0.48), metal)
		Vis.box(_model, Vector3(0.06, 0.06, 1.7 + g), Vector3(0.3, 0.55, -0.1 - g * 0.3), dark, Vector3(0.22, 0, 0))
		Vis.box(_model, Vector3(0.06, 0.06, 1.7 + g), Vector3(-0.3, 0.55, -0.1 - g * 0.3), dark, Vector3(0.22, 0, 0))
		Vis.box(_model, Vector3(0.05, 0.42, 0.05), Vector3(0.28, 0.22, -0.4), dark)
		Vis.box(_model, Vector3(0.05, 0.42, 0.05), Vector3(-0.28, 0.22, -0.4), dark)
		var wr := 0.24 + 0.02 * mini(_tier - 1, 3)
		var w := Node3D.new()
		w.position = Vector3(0, wr, _bed_l * 0.5 + 0.26)
		_model.add_child(w)
		Vis.cyl(w, wr, wr, 0.08 + 0.02 * float(_tier >= 4), Vector3.ZERO, dark, Vector3(0, 0, PI * 0.5), 16)
		Vis.cyl(w, 0.06, 0.06, 0.12, Vector3.ZERO, metal, Vector3(0, 0, PI * 0.5), 8)
		for i in range(4):
			Vis.box(w, Vector3(0.03, wr * 1.85, 0.03), Vector3.ZERO, metal, Vector3(i * PI * 0.25, 0, 0))
		if _tier >= 4:
			Vis.cyl(w, wr + 0.012, wr + 0.012, 0.05, Vector3.ZERO, metal, Vector3(0, 0, PI * 0.5), 16)
		_wheels.append(w)
		title = "El Arabası"
	else:
		# dört tekerli yük arabası
		_bed_w = 1.25 if _tier == 6 else 1.4
		_bed_l = 1.8 if _tier == 6 else 2.1
		_bed_y = 0.62
		_cols = 4
		_per_layer = 24
		Vis.box(_model, Vector3(_bed_w, 0.08, _bed_l), Vector3(0, _bed_y, 0.1), wood)
		for x in [-1.0, 1.0]:
			Vis.box(_model, Vector3(0.06, 0.42, _bed_l), Vector3(x * _bed_w * 0.5, _bed_y + 0.22, 0.1), wood)
			for k in range(4):
				Vis.box(_model, Vector3(0.08, 0.5, 0.06), Vector3(x * _bed_w * 0.5, _bed_y + 0.22, 0.1 - _bed_l * 0.45 + k * _bed_l * 0.3), dark)
		Vis.box(_model, Vector3(_bed_w, 0.42, 0.06), Vector3(0, _bed_y + 0.22, 0.1 + _bed_l * 0.5), wood)
		Vis.box(_model, Vector3(_bed_w, 0.3, 0.06), Vector3(0, _bed_y + 0.16, 0.1 - _bed_l * 0.5), wood)
		# sap (oyuncu arkadan iter)
		Vis.box(_model, Vector3(0.07, 0.07, 1.0), Vector3(0.28, _bed_y - 0.02, -_bed_l * 0.5 - 0.35), dark, Vector3(0.1, 0, 0))
		Vis.box(_model, Vector3(0.07, 0.07, 1.0), Vector3(-0.28, _bed_y - 0.02, -_bed_l * 0.5 - 0.35), dark, Vector3(0.1, 0, 0))
		Vis.box(_model, Vector3(0.66, 0.06, 0.06), Vector3(0, _bed_y + 0.03, -_bed_l * 0.5 - 0.82), dark)
		var wr2 := 0.34
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var w2 := Node3D.new()
				w2.position = Vector3(x * (_bed_w * 0.5 + 0.08), wr2, 0.1 + z * _bed_l * 0.33)
				_model.add_child(w2)
				Vis.cyl(w2, wr2, wr2, 0.09, Vector3.ZERO, dark, Vector3(0, 0, PI * 0.5), 18)
				Vis.cyl(w2, wr2 + 0.012, wr2 + 0.012, 0.05, Vector3.ZERO, metal, Vector3(0, 0, PI * 0.5), 18)
				for i in range(4):
					Vis.box(w2, Vector3(0.03, wr2 * 1.85, 0.03), Vector3.ZERO, metal, Vector3(i * PI * 0.25, 0, 0))
				_wheels.append(w2)
		title = "Yük Arabası"
	_bed_items = Node3D.new()
	_bed_items.position = Vector3(0, _bed_y + 0.03, 0.05)
	_model.add_child(_bed_items)
	set_load(load_count)


func capacity() -> int:
	return Game.cart_cap()


func space() -> int:
	return maxi(0, capacity() - load_count)


func set_load(n: int) -> void:
	load_count = clampi(n, 0, capacity())
	for c in _bed_items.get_children():
		c.queue_free()
	var mesh := Vis.brick_mesh()
	var m := Vis.brick_material(false, 1.0)
	var rows := _per_layer / _cols
	for i in range(mini(load_count, _per_layer * 4)):
		var layer := i / _per_layer
		var j := i % _per_layer
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		var col := j % _cols
		var rr := j / _cols
		mi.position = Vector3((col - (_cols - 1) * 0.5) * 0.28, 0.12 + layer * 0.205, (rr - (rows - 1) * 0.5) * minf(0.27, _bed_l / float(rows)))
		mi.rotation.y = PI * 0.5
		_bed_items.add_child(mi)


func bed_world_point() -> Vector3:
	return _bed_items.global_position + Vector3(0, 0.12 + mini(load_count / maxi(_per_layer, 1), 4) * 0.2, 0)


func get_action(a: Actor) -> Dictionary:
	if not visible:
		return {}
	if pusher != null:
		return {}
	if a.cart != null:
		return {}
	if not a.inv.is_empty():
		return {"id": "grab", "label": "Arabayı Tut", "enabled": false, "reason": "Önce elindekini bırak"}
	return {"id": "grab", "label": "Arabayı Tut", "enabled": true}


func do_action(a: Actor, id: String) -> void:
	if id == "grab":
		attach(a)


func attach(a: Actor) -> void:
	pusher = a
	a.cart = self
	remove_from_group("interactables")
	Sfx.play("wood", global_position, -6.0)


func detach() -> void:
	if pusher != null:
		pusher.cart = null
	pusher = null
	add_to_group("interactables")
	global_position.y = 0.0
	Sfx.play("wood", global_position, -6.0)


func _physics_process(delta: float) -> void:
	if not visible and Game.has_cart():
		visible = true
	if Game.has_cart() and Game.cart_tier() != _tier:
		_build_model()
	if pusher != null:
		var b := pusher.global_transform.basis.orthonormalized()
		# Model +Z ön; oyuncu -Z'ye bakar → arabayı oyuncuya göre 180° çevir
		var off := 1.3 if _tier <= 5 else _bed_l * 0.5 + 1.15
		var t := Transform3D(b.rotated(Vector3.UP, PI), pusher.global_position + b * Vector3(0, 0, -off))
		t.origin.y = pusher.global_position.y + 0.02
		global_transform = t
		var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
		var fwd := (global_position - _last_pos).dot(-b.z)
		for w in _wheels:
			w.rotation.x += signf(fwd) * moved / 0.3
		if moved / maxf(delta, 0.001) > 0.4:
			if not _sound.playing and not Sfx.muted:
				_sound.stream = Sfx.streams.get("cart")
				_sound.volume_db = -14.0
				_sound.play()
		elif _sound.playing:
			_sound.stop()
		# kollarda hafif kaldırma (itme pozu)
		rotation.x = -0.06
	else:
		rotation.x = 0.0
		if _sound.playing:
			_sound.stop()
	_last_pos = global_position


func serialize() -> Dictionary:
	return {"x": global_position.x, "z": global_position.z, "ry": rotation.y, "load": load_count}


func deserialize(d: Dictionary) -> void:
	global_position = Vector3(float(d.get("x", _home.x)), 0.0, float(d.get("z", _home.z)))
	rotation.y = float(d.get("ry", 0.0))
	set_load(int(d.get("load", 0)))
