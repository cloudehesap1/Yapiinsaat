class_name BrickInventory
extends Node3D
## Bir aktörün elinde taşıdığı yük (çamur teknesi veya tuğla yığını).
## Yük gerçekten görünür: yığın her karede iki avucun ortasına oturtulur, böylece
## eğilme/kalkma animasyonlarında eller nereye giderse yük de oraya gider.

enum Kind { NONE, MUD, WET, DRY, STONE }

signal changed

var actor: Node3D
var kind: int = Kind.NONE
var count := 0
var tray_tilt := 0.0
var mud_amount := 1.0
var _vis: Node3D
var _items: Array[MeshInstance3D] = []
var _tray: Node3D
var _mound: MeshInstance3D


func _ready() -> void:
	_vis = Node3D.new()
	_vis.name = "CarryVisual"
	_vis.top_level = true
	add_child(_vis)


static func kind_name(k: int) -> String:
	match k:
		Kind.MUD: return "çamur"
		Kind.WET: return "yaş tuğla"
		Kind.DRY: return "kuru tuğla"
		Kind.STONE: return "taş blok"
	return ""


static func is_brick(k: int) -> bool:
	return k == Kind.WET or k == Kind.DRY or k == Kind.STONE


func is_empty() -> bool:
	return kind == Kind.NONE or count <= 0


func set_load(k: int, n: int) -> void:
	kind = k if n > 0 else Kind.NONE
	count = n if k != Kind.NONE else 0
	mud_amount = 1.0
	tray_tilt = 0.0
	_rebuild()
	changed.emit()


func add(k: int, n: int) -> void:
	if is_empty():
		set_load(k, n)
	elif k == kind:
		set_load(k, count + n)


func take(n: int) -> int:
	var t := mini(n, count)
	set_load(kind, count - t)
	return t


func clear() -> void:
	set_load(Kind.NONE, 0)


func _rebuild() -> void:
	for c in _vis.get_children():
		c.queue_free()
	_items.clear()
	_tray = null
	_mound = null
	if kind == Kind.NONE:
		return
	if kind == Kind.MUD:
		_tray = Node3D.new()
		_vis.add_child(_tray)
		var wood := Vis.wood_material(true)
		Vis.box(_tray, Vector3(0.56, 0.04, 0.42), Vector3(0, 0.02, 0), wood)
		Vis.box(_tray, Vector3(0.56, 0.1, 0.03), Vector3(0, 0.07, 0.2), wood)
		Vis.box(_tray, Vector3(0.56, 0.1, 0.03), Vector3(0, 0.07, -0.2), wood)
		Vis.box(_tray, Vector3(0.03, 0.1, 0.42), Vector3(0.27, 0.07, 0), wood)
		Vis.box(_tray, Vector3(0.03, 0.1, 0.42), Vector3(-0.27, 0.07, 0), wood)
		_mound = Vis.sphere(_tray, 0.24, Vector3(0, 0.06, 0), Vis.mud_material(), Vector3(1.05, 0.42, 0.78), 14)
		return
	var mesh := Vis.brick_mesh()
	var m: Material
	if kind == Kind.WET:
		m = Vis.brick_material(false, 0.0)
	elif kind == Kind.STONE:
		m = Vis.brick_material(false, 1.0, true)
	else:
		m = Vis.brick_material(false, 1.0)
	for i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		var col := i % 3
		var layer := i / 3
		mi.position = Vector3((col - 1) * (Vis.BRICK_W + 0.01), 0.1 + layer * Vis.BRICK_H, -0.12)
		mi.rotation.y = PI * 0.5 + 0.04 * float((i * 7) % 3 - 1)
		_vis.add_child(mi)
		_items.append(mi)


func _process(_delta: float) -> void:
	if kind == Kind.NONE or actor == null:
		_vis.visible = false
		return
	_vis.visible = true
	var rig: CharacterRig = actor.get("rig")
	var origin: Vector3
	if rig != null and rig.ok:
		origin = rig.hands_mid_world()
	else:
		origin = actor.global_position + actor.global_transform.basis * Vector3(0, 1.0, -0.4)
	var b: Basis = actor.global_transform.basis.orthonormalized()
	if kind == Kind.MUD:
		origin += b * Vector3(0, -0.02, -0.08)
	_vis.global_transform = Transform3D(b, origin)
	if _tray != null:
		_tray.rotation.x = -deg_to_rad(58.0) * tray_tilt
		if _mound != null:
			var a := clampf(mud_amount, 0.0, 1.0)
			_mound.visible = a > 0.02
			_mound.scale = Vector3(1.05 * (0.5 + 0.5 * a), 0.42 * a, 0.78 * (0.6 + 0.4 * a))
			_mound.position = Vector3(0, 0.06, -0.12 * (1.0 - a))


## Elden bir hedefe uçan tuğla görselleri için başlangıç noktaları
func item_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for mi in _items:
		out.append(mi.global_position)
	return out
