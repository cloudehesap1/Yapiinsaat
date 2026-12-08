class_name ResourcePile
extends Interactable
## Hazır toprak yığını veya saman balyaları. Toprak kovayla, saman kucakla alınır.
## "Toprak Düzeneği" geliştirmesi toprak yığınını görünür biçimde donatır:
## kürek rafı (1), kazma ve yedek kova (2), ahşap bölmeli toprak sandığı (3).

enum Res { SOIL, STRAW }

var res: int = Res.SOIL
var _vis: Node3D
var _built_lv := -1


func _ready() -> void:
	radius = 1.9
	title = "Toprak Yığını" if res == Res.SOIL else "Saman"
	var sb := Vis.static_box(self, Vector3(1.6, 0.6, 1.2), Vector3(0, 0.3, 0))
	sb.collision_layer = 1
	_vis = Node3D.new()
	add_child(_vis)
	Vis.label(self, "TOPRAK" if res == Res.SOIL else "SAMAN", Vector3(0, 1.5, 0))
	_rebuild()


func _lv() -> int:
	return Game.skill("toprak") if res == Res.SOIL else 0


func _rebuild() -> void:
	_built_lv = _lv()
	for c in _vis.get_children():
		c.queue_free()
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	if res == Res.STRAW:
		var straw := Vis.straw_material()
		for i in range(4):
			Vis.box(_vis, Vector3(1.0, 0.5, 0.6), Vector3(-0.1 + (i % 2) * 0.12, 0.25 + (0.5 if i >= 2 else 0.0), -0.33 + (i % 2) * 0.65), straw, Vector3(0, 0.05 * i, 0))
		# yanında yuvarlak saman yığını
		Vis.sphere(_vis, 0.7, Vector3(0.95, 0.3, 0.1), straw, Vector3(1.0, 0.95, 1.0), 10)
		Vis.cyl(_vis, 0.03, 0.03, 1.4, Vector3(0.95, 0.7, 0.1), wood, Vector3(0.1, 0, 0.1), 6)
		return
	var soil := Vis.mat(Color(0.5, 0.37, 0.24), 1.0)
	var soil2 := Vis.mat(Color(0.44, 0.32, 0.2), 1.0)
	Vis.sphere(_vis, 0.85, Vector3(0, 0.05, 0), soil, Vector3(1.0, 0.55, 0.8), 14)
	Vis.sphere(_vis, 0.5, Vector3(0.55, 0.05, 0.25), soil2, Vector3(1.0, 0.5, 1.1), 10)
	Vis.sphere(_vis, 0.4, Vector3(-0.6, 0.03, -0.25), soil2, Vector3(1.2, 0.45, 1.0), 10)
	# kürek (her zaman)
	var sh := Node3D.new()
	sh.position = Vector3(-0.2, 0.0, 0.55)
	sh.rotation = Vector3(-0.5, 0.4, 0.0)
	_vis.add_child(sh)
	Vis.cyl(sh, 0.02, 0.025, 1.2, Vector3(0, 0.7, 0), light, Vector3.ZERO, 6)
	Vis.box(sh, Vector3(0.2, 0.26, 0.02), Vector3(0, 0.08, 0), Vis.mat(Color(0.35, 0.33, 0.3), 0.5, 0.5))
	if _built_lv >= 1:
		# kürek rafı
		Vis.box(_vis, Vector3(0.06, 1.1, 0.06), Vector3(1.05, 0.55, -0.45), wood)
		Vis.box(_vis, Vector3(0.06, 1.1, 0.06), Vector3(1.05, 0.55, 0.45), wood)
		Vis.box(_vis, Vector3(0.06, 0.06, 1.0), Vector3(1.05, 1.0, 0), wood)
		for z in [-0.25, 0.05, 0.3]:
			Vis.cyl(_vis, 0.02, 0.02, 1.1, Vector3(1.12, 0.55, z), light, Vector3(0, 0, 0.12), 6)
	if _built_lv >= 2:
		# toprağa saplanmış kazma ve yedek kova
		var pick := Node3D.new()
		pick.position = Vector3(-0.85, 0.0, 0.45)
		pick.rotation = Vector3(0.0, 0.4, -0.35)
		_vis.add_child(pick)
		Vis.cyl(pick, 0.03, 0.03, 1.05, Vector3(0, 0.52, 0), wood, Vector3.ZERO, 6)
		Vis.box(pick, Vector3(0.55, 0.06, 0.06), Vector3(0, 1.02, 0), Vis.mat(Color(0.42, 0.42, 0.44), 0.4, 0.7), Vector3(0, 0, 0.12))
		Vis.cyl(_vis, 0.16, 0.13, 0.28, Vector3(-1.05, 0.14, -0.35), light, Vector3.ZERO, 12)
	if _built_lv >= 3:
		# bölmeli toprak sandığı
		for x in [-0.8, 0.8]:
			Vis.box(_vis, Vector3(0.06, 0.42, 1.3), Vector3(x, 0.21, 0), light)
		Vis.box(_vis, Vector3(1.66, 0.42, 0.06), Vector3(0, 0.21, -0.62), light)


func _process(_d: float) -> void:
	if res == Res.SOIL and _lv() != _built_lv:
		_rebuild()


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		return {}
	var lbl := "Toprak Al" if res == Res.SOIL else "Saman Al"
	var k: int = BrickInventory.Kind.SOIL if res == Res.SOIL else BrickInventory.Kind.STRAW
	if res == Res.SOIL and Well.needs_bucket(a):
		return {"id": "take", "label": lbl, "enabled": false, "reason": "Önce kovayı al (kuyunun yanında yerde)"}
	if a.inv.is_empty():
		if trough_room("soil" if res == Res.SOIL else "straw") <= 0:
			return {"id": "take", "label": lbl, "enabled": false, "reason": "Teknede yeterince %s var — önce karıştır" % ("toprak" if res == Res.SOIL else "saman")}
		return {"id": "take", "label": lbl, "enabled": true}
	if a.inv.kind == k:
		return {"id": "take", "label": lbl, "enabled": false, "reason": "Zaten taşıyorsun — karıştırma teknesine götür"}
	return {"id": "take", "label": lbl, "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	if id != "take":
		return
	a.face_point(global_position)
	if res == Res.SOIL:
		var ns := clampi(trough_room("soil"), 1, Game.soil_per_trip())
		var commit := func():
			a.inv.set_load(BrickInventory.Kind.SOIL, ns)
		var dig := func(): Sfx.play("soil", global_position, -6.0, 0.2)
		a.start_action("scoop", 0.95, commit, [[0.45, dig], [0.85, dig]])
	else:
		var nw := clampi(trough_room("straw"), 1, Game.straw_per_trip())
		var commit2 := func():
			a.inv.set_load(BrickInventory.Kind.STRAW, nw)
			Sfx.play("straw", global_position, -5.0, 0.2)
		a.start_action("pick_up", 0.5, commit2)


func work_point(from: Vector3) -> Vector3:
	var d := Vector3(from.x - global_position.x, 0, from.z - global_position.z)
	if d.length() < 0.01:
		d = Vector3(1, 0, 0)
	return global_position + d.normalized() * 1.25
