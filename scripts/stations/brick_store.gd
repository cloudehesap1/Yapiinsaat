class_name BrickStore
extends Interactable
## Kerpiç deposu: kurutma alanının yanında ahşap paletler. Kuruyan kerpiçler toplanıp
## burada istiflenir; buradan inşaata taşınır. İşçiler "toplama" ve "inşaata taşıma"
## görevlerinde bu depoyu kullanır; usta da koyup alabilir.

const CAP := 120
var count := 0
var _stack: Node3D


func _ready() -> void:
	radius = 1.7
	title = "Kerpiç Deposu"
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	for x in [-0.65, 0.65]:
		Vis.box(self, Vector3(1.2, 0.1, 1.0), Vector3(x, 0.05, 0), light)
		for z in [-0.4, 0.0, 0.4]:
			Vis.box(self, Vector3(1.2, 0.04, 0.1), Vector3(x, 0.12, z), wood)
	_stack = Node3D.new()
	add_child(_stack)
	Vis.label(self, "KERPİÇ DEPOSU", Vector3(0, 1.4, 0))
	_refresh()


func _refresh() -> void:
	for c in _stack.get_children():
		c.queue_free()
	var mesh := Vis.brick_mesh()
	var m := Vis.brick_material(false, 1.0)
	var shown := mini(count, 48)
	for i in range(shown):
		var pallet := i / 24
		var j := i % 24
		var layer := j / 6
		var k := j % 6
		var rot := layer % 2 == 1
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		var lx := ((k % 2) - 0.5) * 0.52 if not rot else ((k / 2) - 1.0) * 0.27
		var lz := ((k / 2) - 1.0) * 0.27 if not rot else ((k % 2) - 0.5) * 0.52
		mi.position = Vector3((-0.65 if pallet == 0 else 0.65) + lx, 0.24 + layer * 0.2, lz)
		mi.rotation.y = 0.0 if not rot else PI * 0.5
		_stack.add_child(mi)


func space() -> int:
	return CAP - count


func put(n: int) -> int:
	var k := mini(n, space())
	count += k
	_refresh()
	return k


func take(n: int) -> int:
	var k := mini(n, count)
	count -= k
	_refresh()
	return k


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		if a.cart.load_count > 0:
			return {"id": "unload", "label": "Arabayı Depoya Boşalt", "enabled": space() > 0, "reason": "Depo dolu"}
		if count > 0:
			return {"id": "load", "label": "Arabaya Yükle (%d)" % count, "enabled": a.cart.space() > 0, "reason": "Araba dolu"}
		return {}
	if a.inv.kind == BrickInventory.Kind.DRY:
		if space() <= 0:
			return {"id": "put", "label": "Depoya Koy", "enabled": false, "reason": "Depo dolu"}
		return {"id": "put", "label": "Depoya Koy (%d)" % a.inv.count, "enabled": true}
	if a.inv.is_empty():
		if count <= 0:
			return {"id": "take", "label": "Depodan Al", "enabled": false, "reason": "Depo boş — kuruyan kerpiçleri buraya topla"}
		return {"id": "take", "label": "Depodan Al (%d)" % count, "enabled": true}
	if a.inv.kind == BrickInventory.Kind.WET:
		return {"id": "put", "label": "Depoya Koy", "enabled": false, "reason": "Yaş kerpiç depolanmaz — önce kurut"}
	return {"id": "take", "label": "Depodan Al", "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	a.face_point(global_position)
	match id:
		"put":
			var c1 := func():
				var k := put(a.inv.count)
				a.inv.take(k)
				Sfx.play("brick_down", global_position, -4.0)
			a.start_action("put_down", 0.5, c1)
		"take":
			var c2 := func():
				var k := take(a.carry_space())
				if k > 0:
					a.inv.add(BrickInventory.Kind.DRY, k)
					Sfx.play("clack", global_position, -6.0)
			a.start_action("pick_up_brick", 0.42, c2)
		"unload":
			var cart := a.cart
			var c3 := func():
				var k := put(cart.load_count)
				cart.set_load(cart.load_count - k)
				Sfx.play("brick_down", global_position, -4.0)
			a.start_action("put_down", 0.5, c3)
		"load":
			var cart2 := a.cart
			var c4 := func():
				var k := take(cart2.space())
				cart2.set_load(cart2.load_count + k)
				Sfx.play("clack", global_position, -6.0)
			a.start_action("pick_up_brick", 0.45, c4)


func serialize() -> Dictionary:
	return {"n": count}


func deserialize(d: Dictionary) -> void:
	count = clampi(int(d.get("n", 0)), 0, CAP)
	_refresh()
