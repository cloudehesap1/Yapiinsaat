class_name Well
extends Interactable
## Su kuyusu. Kovayla ip çekilerek su alınır. "Kuyu Çıkrığı" geliştirmesi kuyuyu
## görünür biçimde büyütür: çıkrık kolu ve çatı (1), büyük tambur ve kova (2),
## yükseltilmiş taş bilezik ve kiremitli çatı (3). Seviye arttıkça kova daha çok su
## alır ve çekiş hızlanır.

var _vis: Node3D
var _rope_bucket: Node3D
var _drum: Node3D
var _built_lv := -1
var _rope: MeshInstance3D


func _ready() -> void:
	radius = 2.1
	title = "Kuyu"
	var sb := Vis.static_box(self, Vector3(2.0, 1.0, 2.0), Vector3(0, 0.5, 0))
	sb.collision_layer = 1
	_vis = Node3D.new()
	add_child(_vis)
	Vis.label(self, "KUYU", Vector3(0, 2.6, 0))
	_rebuild()


func _rebuild() -> void:
	_built_lv = Game.skill("kuyu")
	for c in _vis.get_children():
		c.queue_free()
	var lv := _built_lv
	var stone := Vis.brick_material(false, 1.0, true)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var band := Vis.mat(Color(0.26, 0.25, 0.24), 0.45, 0.6)
	var ring_h := 0.8 + (0.2 if lv >= 3 else 0.0)
	Vis.cyl(_vis, 0.9, 1.0, ring_h, Vector3(0, ring_h * 0.5, 0), stone, Vector3.ZERO, 18)
	Vis.cyl(_vis, 0.96, 0.96, 0.08, Vector3(0, ring_h + 0.02, 0), Vis.mat(Color(0.55, 0.52, 0.48), 0.9), Vector3.ZERO, 18)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.12, 0.2, 0.24)
	wm.roughness = 0.05
	wm.metallic_specular = 0.9
	Vis.cyl(_vis, 0.74, 0.74, 0.03, Vector3(0, ring_h - 0.08, 0), wm, Vector3.ZERO, 18)
	# direkler ve tambur
	var post_h := 1.75 + ring_h
	for x in [-0.86, 0.86]:
		Vis.box(_vis, Vector3(0.11, post_h, 0.11), Vector3(x, post_h * 0.5, 0), wood)
	_drum = Node3D.new()
	_drum.position = Vector3(0, ring_h + 1.15, 0)
	_vis.add_child(_drum)
	var dr := 0.09 + 0.04 * mini(lv, 2)
	Vis.cyl(_drum, dr, dr, 1.6, Vector3.ZERO, light, Vector3(0, 0, PI * 0.5), 10)
	Vis.cyl(_drum, dr + 0.012, dr + 0.012, 0.3, Vector3(0, 0, 0), Vis.mat(Color(0.62, 0.52, 0.36), 1.0), Vector3(0, 0, PI * 0.5), 10)
	if lv >= 1:
		# çıkrık kolu
		var crank := Node3D.new()
		crank.position = Vector3(0.95, 0, 0)
		_drum.add_child(crank)
		Vis.box(crank, Vector3(0.04, 0.36, 0.04), Vector3(0, 0.16, 0), wood)
		Vis.cyl(crank, 0.025, 0.025, 0.22, Vector3(0.1, 0.32, 0), light, Vector3(0, 0, PI * 0.5), 6)
		# beşik çatı
		var roof_y := post_h + 0.05
		var roof_m: Material = light if lv < 3 else Vis.mat(Color(0.55, 0.3, 0.2), 0.85)
		for sgn in [-1.0, 1.0]:
			Vis.box(_vis, Vector3(2.1, 0.05, 0.85), Vector3(0, roof_y + 0.18, sgn * 0.34), roof_m, Vector3(sgn * 0.5, 0, 0))
		Vis.box(_vis, Vector3(2.2, 0.08, 0.08), Vector3(0, roof_y + 0.38, 0), wood)
	# ip ve kova (çekişte yükselir)
	_rope = Vis.box(_vis, Vector3(0.015, 0.8, 0.015), Vector3(0, 0, 0), Vis.mat(Color(0.7, 0.6, 0.42), 1.0), Vector3.ZERO, false)
	_rope_bucket = Node3D.new()
	_vis.add_child(_rope_bucket)
	var bs := 1.0 + 0.15 * mini(lv, 2)
	Vis.cyl(_rope_bucket, 0.15 * bs, 0.12 * bs, 0.26 * bs, Vector3.ZERO, light, Vector3.ZERO, 12)
	Vis.cyl(_rope_bucket, 0.152 * bs, 0.152 * bs, 0.02, Vector3(0, 0.09 * bs, 0), band, Vector3.ZERO, 12)
	_set_bucket_height(0.0)
	if lv >= 2:
		# yanında su teknesi ve ikinci kova
		Vis.box(_vis, Vector3(1.0, 0.3, 0.4), Vector3(0, 0.15, 1.35), light)
		Vis.box(_vis, Vector3(0.9, 0.02, 0.3), Vector3(0, 0.28, 1.35), wm, Vector3.ZERO, false)


## 0 = kova kuyunun dibinde, 1 = ağızda
func _set_bucket_height(k: float) -> void:
	var top := _drum.position.y - 0.12
	var low := 0.35
	var y := lerpf(low, top - 0.45, k)
	_rope_bucket.position = Vector3(0, y, 0)
	var rl := maxf(0.05, top - (y + 0.15))
	_rope.scale = Vector3(1, rl / 0.8, 1)
	_rope.position = Vector3(0, y + 0.15 + rl * 0.5, 0)


func _process(_d: float) -> void:
	if Game.skill("kuyu") != _built_lv:
		_rebuild()


static func needs_bucket(a: Actor) -> bool:
	return a is PlayerController and not Game.has_bucket


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		return {}
	if needs_bucket(a):
		return {"id": "draw", "label": "Su Çek", "enabled": false, "reason": "Önce kovayı al (kuyunun yanındaki direkte)"}
	if a.inv.is_empty():
		return {"id": "draw", "label": "Su Çek", "enabled": true}
	if a.inv.kind == BrickInventory.Kind.WATER:
		return {"id": "draw", "label": "Su Çek", "enabled": false, "reason": "Kova dolu — suyu teknesine dök"}
	return {"id": "draw", "label": "Su Çek", "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	if id != "draw":
		return
	a.face_point(global_position)
	var spd := Game.action_speed("draw_water") * a.action_mult()
	var lift := func():
		var tw := create_tween()
		tw.tween_method(_set_bucket_height, 0.0, 1.0, 1.9 / spd)
		var rot := func(v: float): _drum.rotation.x = v
		tw.parallel().tween_method(rot, 0.0, -TAU * 2.2, 1.9 / spd)
		Sfx.play("water_draw", global_position, -6.0)
	var commit := func():
		a.inv.set_load(BrickInventory.Kind.WATER, Game.water_per_trip())
		_set_bucket_height(0.0)
		Sfx.play("pour", global_position, -12.0, 0.2)
	a.start_action("draw_water", 2.25, commit, [[0.2, lift]])


func work_point(from: Vector3) -> Vector3:
	var d := Vector3(from.x - global_position.x, 0, from.z - global_position.z)
	if d.length() < 0.01:
		d = Vector3(1, 0, 0)
	return global_position + d.normalized() * 1.45
