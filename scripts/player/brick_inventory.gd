class_name BrickInventory
extends Node3D
## Bir aktörün elinde taşıdığı yük: kova (toprak / su / çamur), saman demeti veya kerpiç yığını.
## Yük gerçekten görünür: yığın her karede iki avucun ortasına oturtulur, böylece
## eğilme/kalkma animasyonlarında eller nereye giderse yük de oraya gider.

enum Kind { NONE, MUD, WET, DRY, STONE, SOIL, WATER, STRAW }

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
		Kind.WET: return "yaş kerpiç"
		Kind.DRY: return "kuru kerpiç"
		Kind.STONE: return "taş blok"
		Kind.SOIL: return "toprak"
		Kind.WATER: return "su"
		Kind.STRAW: return "saman"
	return ""


static func is_bucket(k: int) -> bool:
	return k == Kind.MUD or k == Kind.SOIL or k == Kind.WATER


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


const BUCKET_FILL := {
	Kind.MUD: Color(0.27, 0.18, 0.11),
	Kind.SOIL: Color(0.52, 0.38, 0.24),
	Kind.WATER: Color(0.3, 0.5, 0.6),
}


func _rebuild() -> void:
	for c in _vis.get_children():
		c.queue_free()
	_items.clear()
	_tray = null
	_mound = null
	if kind == Kind.NONE:
		return
	if is_bucket(kind):
		# ahşap kova: çember bantlı, sapı var; içindeki dolgu türüne göre renklenir
		_tray = Node3D.new()
		_vis.add_child(_tray)
		var wood := Vis.wood_material(true)
		var band := Vis.mat(Color(0.26, 0.25, 0.24), 0.45, 0.6)
		Vis.cyl(_tray, 0.17, 0.14, 0.3, Vector3(0, 0.06, 0), wood, Vector3.ZERO, 14)
		Vis.cyl(_tray, 0.172, 0.172, 0.025, Vector3(0, 0.17, 0), band, Vector3.ZERO, 14)
		Vis.cyl(_tray, 0.152, 0.152, 0.025, Vector3(0, -0.04, 0), band, Vector3.ZERO, 14)
		Vis.box(_tray, Vector3(0.36, 0.018, 0.018), Vector3(0, 0.3, 0), band)
		var fm: Material = Vis.mud_material() if kind == Kind.MUD else (Vis.water_material("small") if kind == Kind.WATER else Vis.mat(BUCKET_FILL[kind], 1.0))
		_mound = Vis.cyl(_tray, 0.155, 0.155, 0.04, Vector3(0, 0.18, 0), fm, Vector3.ZERO, 14)
		if kind == Kind.SOIL:
			_mound.scale = Vector3(1, 2.0, 1)
		return
	if kind == Kind.STRAW:
		_tray = Node3D.new()
		_vis.add_child(_tray)
		var straw := Vis.straw_material()
		Vis.cyl(_tray, 0.2, 0.2, 0.62, Vector3(0, 0.08, -0.05), straw, Vector3(0, 0, PI * 0.5), 10)
		var tie := Vis.mat(Color(0.5, 0.36, 0.2), 1.0)
		for x in [-0.18, 0.18]:
			Vis.cyl(_tray, 0.205, 0.205, 0.04, Vector3(x, 0.08, -0.05), tie, Vector3(0, 0, PI * 0.5), 10)
		return
	var mesh := Vis.brick_mesh()
	var m: Material
	if kind == Kind.WET:
		m = Vis.brick_material(false, 0.0)
	elif kind == Kind.STONE:
		m = Vis.brick_material(false, 1.0, true)
	else:
		m = Vis.brick_material(false, 1.0)
	# en çok 9 kerpiç görünür (3 × 3); sayı arayüzde yazar
	for i in range(mini(count, 9)):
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
	if is_bucket(kind):
		origin += b * Vector3(0, -0.16, -0.1)
	_vis.global_transform = Transform3D(b, origin)
	if _tray != null:
		_tray.rotation.x = -deg_to_rad(95.0 if is_bucket(kind) else 58.0) * tray_tilt
		if _mound != null:
			var a := clampf(mud_amount, 0.0, 1.0)
			_mound.visible = a > 0.02
			_mound.position.y = 0.18 - 0.2 * (1.0 - a)


## Elden bir hedefe uçan tuğla görselleri için başlangıç noktaları
func item_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for mi in _items:
		out.append(mi.global_position)
	return out
