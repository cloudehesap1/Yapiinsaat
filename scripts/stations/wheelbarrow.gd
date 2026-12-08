class_name Wheelbarrow
extends Interactable
## TransportSystem: el arabası. Oyuncu tutup iter; yüklenen tuğlalar arabanın
## kasasında fiziksel olarak görünür.

var load_count := 0
var pusher: Actor = null
var _wheel: Node3D
var _bed_items: Node3D
var _home := Vector3.ZERO
var _last_pos := Vector3.ZERO
var _sound: AudioStreamPlayer3D


func _ready() -> void:
	title = "El Arabası"
	radius = 1.5
	_home = global_position
	var wood := Vis.wood_material(true)
	var dark := Vis.wood_material(false)
	var metal := Vis.mat(Color(0.25, 0.24, 0.23), 0.5, 0.6)
	# kasa (+Z = tekerlek tarafı / ön)
	Vis.box(self, Vector3(0.72, 0.05, 0.92), Vector3(0, 0.5, 0.05), wood)
	Vis.box(self, Vector3(0.05, 0.28, 0.92), Vector3(0.36, 0.62, 0.05), wood, Vector3(0, 0, -0.18))
	Vis.box(self, Vector3(0.05, 0.28, 0.92), Vector3(-0.36, 0.62, 0.05), wood, Vector3(0, 0, 0.18))
	Vis.box(self, Vector3(0.78, 0.3, 0.05), Vector3(0, 0.62, 0.52), wood, Vector3(0.25, 0, 0))
	Vis.box(self, Vector3(0.72, 0.26, 0.05), Vector3(0, 0.6, -0.42), wood)
	# kollar
	Vis.box(self, Vector3(0.06, 0.06, 1.7), Vector3(0.3, 0.55, -0.1), dark, Vector3(0.22, 0, 0))
	Vis.box(self, Vector3(0.06, 0.06, 1.7), Vector3(-0.3, 0.55, -0.1), dark, Vector3(0.22, 0, 0))
	# ayaklar
	Vis.box(self, Vector3(0.05, 0.42, 0.05), Vector3(0.28, 0.22, -0.4), dark)
	Vis.box(self, Vector3(0.05, 0.42, 0.05), Vector3(-0.28, 0.22, -0.4), dark)
	_wheel = Node3D.new()
	_wheel.position = Vector3(0, 0.24, 0.72)
	add_child(_wheel)
	Vis.cyl(_wheel, 0.24, 0.24, 0.08, Vector3.ZERO, dark, Vector3(0, 0, PI * 0.5), 16)
	Vis.cyl(_wheel, 0.06, 0.06, 0.12, Vector3.ZERO, metal, Vector3(0, 0, PI * 0.5), 8)
	for i in range(4):
		Vis.box(_wheel, Vector3(0.03, 0.44, 0.03), Vector3.ZERO, metal, Vector3(i * PI * 0.25, 0, 0))
	_bed_items = Node3D.new()
	_bed_items.position = Vector3(0, 0.53, 0.05)
	add_child(_bed_items)
	_sound = AudioStreamPlayer3D.new()
	add_child(_sound)
	_last_pos = global_position
	visible = Game.has_cart()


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
	for i in range(load_count):
		var layer := i / 6
		var j := i % 6
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		var col := j % 2
		var rr := j / 2
		mi.position = Vector3((col - 0.5) * 0.28, 0.12 + layer * 0.205, (rr - 1.0) * 0.27)
		mi.rotation.y = PI * 0.5
		_bed_items.add_child(mi)


func bed_world_point() -> Vector3:
	return _bed_items.global_position + Vector3(0, 0.12 + (load_count / 6) * 0.2, 0)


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
	if pusher != null:
		var b := pusher.global_transform.basis.orthonormalized()
		# Model +Z ön; oyuncu -Z'ye bakar → arabayı oyuncuya göre 180° çevir
		var t := Transform3D(b.rotated(Vector3.UP, PI), pusher.global_position + b * Vector3(0, 0, -1.3))
		t.origin.y = pusher.global_position.y + 0.02
		global_transform = t
		var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
		var fwd := (global_position - _last_pos).dot(-b.z)
		_wheel.rotation.x += signf(fwd) * moved / 0.24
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
