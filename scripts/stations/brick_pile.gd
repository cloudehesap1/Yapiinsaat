class_name BrickPile
extends Interactable
## Oyuncunun "Bırak" ile yere koyduğu tuğla yığını. Tekrar alınabilir.

var kind: int = BrickInventory.Kind.DRY
var count := 0
var _vis: Node3D


func _ready() -> void:
	radius = 1.3
	title = "Kerpiç Yığını"
	_vis = Node3D.new()
	add_child(_vis)
	_rebuild()


func setup(k: int, n: int) -> void:
	kind = k
	count = n
	if is_inside_tree():
		_rebuild()


func _rebuild() -> void:
	if _vis == null:
		return
	for c in _vis.get_children():
		c.queue_free()
	var m: Material
	if kind == BrickInventory.Kind.WET:
		m = Vis.brick_material(false, 0.0)
	elif kind == BrickInventory.Kind.STONE:
		m = Vis.brick_material(false, 1.0, true)
	else:
		m = Vis.brick_material(false, 1.0)
	for i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = Vis.brick_mesh()
		mi.material_override = m
		var layer := i / 4
		var j := i % 4
		var rot := layer % 2 == 1
		var a := (j % 2 - 0.5) * 0.27
		var b := (j / 2 - 0.5) * 0.52
		mi.position = Vector3(b if rot else a, 0.1 + layer * 0.2, a if rot else b)
		mi.rotation.y = PI * 0.5 if not rot else 0.0
		_vis.add_child(mi)


func get_action(a: Actor) -> Dictionary:
	if count <= 0 or a.cart != null:
		return {}
	if a.inv.is_empty() or (a.inv.kind == kind and a.carry_space() > 0):
		return {"id": "take", "label": "Yığından Al (%d)" % mini(count, a.carry_space()), "enabled": true}
	return {"id": "take", "label": "Yığından Al", "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	if id != "take":
		return
	a.face_point(global_position)
	var commit := func():
		var k := mini(count, a.carry_space())
		count -= k
		a.inv.add(kind, k)
		Sfx.play("clack", global_position, -4.0)
		if count <= 0:
			queue_free()
		else:
			_rebuild()
	a.start_action("pick_up_brick", 0.45, commit)


func serialize() -> Dictionary:
	return {"x": global_position.x, "z": global_position.z, "k": kind, "n": count}
