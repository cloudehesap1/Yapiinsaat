class_name DryingYard
extends Interactable
## DryingSystem: güneşte kurutma alanı. Yaş tuğlalar hasır sıralarına dizilir,
## süre ilerledikçe koyu/parlak çamur renginden açık, mat kuru kerpiç rengine döner.
## Kurumamış tuğla toplanamaz ve inşaatta kullanılamaz.

const COLS := 8
const DX := 0.64
const DZ := 0.44
const RACK_H := 0.34

enum Slot { EMPTY, RESERVED, DRYING, DRY, TAKEN }

var rows := 3
var slots: Array = []    # [{s, t}]
var _mm: MultiMeshInstance3D
var _mats: Node3D
var _labels: Node3D
var _timer_label: WorldTag


func _ready() -> void:
	title = "Kurutma Alanı"
	radius = 1.2
	rows = Game.yard_rows()
	_mats = Node3D.new()
	add_child(_mats)
	_mm = MultiMeshInstance3D.new()
	_mm.material_override = Vis.brick_material(true)
	add_child(_mm)
	_rebuild()
	Vis.label(self, "KURUTMA ALANI", Vector3(0, 0.9, 0))
	_timer_label = Vis.label(self, "", Vector3(0, 0.75, -DZ * 3.0 - 0.6), "info", 14.0)


func _rebuild() -> void:
	var old := slots
	slots = []
	for i in range(COLS * rows):
		if i < old.size():
			slots.append(old[i])
		else:
			slots.append({"s": Slot.EMPTY, "t": 0.0})
	for c in _mats.get_children():
		c.queue_free()
	# yükseltilmiş ahşap kurutma rafları (çıtalı tabla, ayaklar, alt kuşak)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var L := COLS * DX + 0.24
	for r in range(rows):
		var z := _row_z(r)
		for k in range(4):
			Vis.box(_mats, Vector3(L, 0.035, DZ * 0.2), Vector3(0, RACK_H - 0.018, z - DZ * 0.33 + k * DZ * 0.22), light)
		for sx in [-1.0, 1.0]:
			Vis.box(_mats, Vector3(L, 0.07, 0.05), Vector3(0, RACK_H - 0.07, z + sx * (DZ * 0.5 - 0.04)), wood)
		for lx in [-L * 0.5 + 0.06, 0.0, L * 0.5 - 0.06]:
			for sz in [-1.0, 1.0]:
				Vis.box(_mats, Vector3(0.06, RACK_H, 0.06), Vector3(lx, RACK_H * 0.5, z + sz * (DZ * 0.5 - 0.05)), wood)
		Vis.box(_mats, Vector3(L - 0.1, 0.04, 0.04), Vector3(0, 0.1, z), wood)
	# raflar katıdır: içinden geçilmez (kenarlardan dizilir/toplanır)
	var sb := Vis.static_box(_mats, Vector3(L, 0.5, rows * DZ), Vector3(0, 0.25, 0))
	sb.collision_layer = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = Vis.brick_mesh()
	mm.instance_count = slots.size()
	_mm.multimesh = mm
	for i in range(slots.size()):
		var c := Color(1, 1, 1).darkened(0.06 * float((i * 37) % 4))
		mm.set_instance_color(i, c)
	_refresh_all()


func _row_z(r: int) -> float:
	return (r - (rows - 1) * 0.5) * DZ


func slot_local(i: int) -> Vector3:
	var c := i % COLS
	var r := i / COLS
	return Vector3((c - (COLS - 1) * 0.5) * DX, RACK_H + 0.005 + Vis.BRICK_H * 0.5, _row_z(r))


func slot_world(i: int) -> Vector3:
	return global_transform * slot_local(i)


func _refresh_all() -> void:
	for i in range(slots.size()):
		_refresh(i)


func _refresh(i: int) -> void:
	var mm := _mm.multimesh
	var s: int = slots[i]["s"]
	var t := Transform3D(Basis(), slot_local(i))
	if s == Slot.EMPTY or s == Slot.RESERVED or s == Slot.TAKEN:
		t = t.scaled_local(Vector3(0.001, 0.001, 0.001))
	mm.set_instance_transform(i, t)
	var d := 0.0
	if s == Slot.DRY:
		d = 1.0
	elif s == Slot.DRYING:
		d = clampf(float(slots[i]["t"]) / Game.dry_time(), 0.0, 0.97)
	mm.set_instance_custom_data(i, Color(d, 0, 0, 0))


func _process(delta: float) -> void:
	if Game.yard_rows() != rows:
		rows = Game.yard_rows()
		_rebuild()
	var dt := Game.dry_time()
	var nearest := INF
	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		if sl["s"] == Slot.DRYING:
			sl["t"] = float(sl["t"]) + delta
			var q := int(float(sl["t"]) / dt * 8.0)
			if float(sl["t"]) >= dt:
				sl["s"] = Slot.DRY
				q = 99
			nearest = minf(nearest, dt - float(sl["t"]))
			# GPU arabelleği her karede değil, yalnız görünüm adımı değişince yenilenir
			# (Mali sürücüsünde her kare yeniden yükleme bellek eşlemelerini tüketip çöküyordu)
			if int(sl.get("q", -1)) != q:
				sl["q"] = q
				_refresh(i)
	if nearest < INF:
		_timer_label.text = "Kuruyor · %d sn" % int(ceil(nearest))
	else:
		_timer_label.text = ""
	var dry := count_state(Slot.DRY)
	if dry > 0:
		_timer_label.text = ("%d kuru kerpiç hazır" % dry) + (("   ·   " + _timer_label.text) if _timer_label.text != "" else "")


func count_state(st: int) -> int:
	var n := 0
	for sl in slots:
		if sl["s"] == st:
			n += 1
	return n


func free_slots() -> int:
	return count_state(Slot.EMPTY)


func dry_count() -> int:
	return count_state(Slot.DRY)


func next_dry_in() -> float:
	var best := INF
	for sl in slots:
		if sl["s"] == Slot.DRYING:
			best = minf(best, Game.dry_time() - float(sl["t"]))
	return best


## Aktör yakınlığı: alanın dikdörtgenine yakın mı
func in_range(pos: Vector3) -> bool:
	var lp := global_transform.affine_inverse() * pos
	var hx := COLS * DX * 0.5 + 1.2
	var hz := rows * DZ * 0.5 + 1.2
	return absf(lp.x) <= hx and absf(lp.z) <= hz


func range_score(pos: Vector3) -> float:
	var lp := global_transform.affine_inverse() * pos
	return Vector2(lp.x / (COLS * DX * 0.5 + 1.0), lp.z / (rows * DZ * 0.5 + 1.0)).length()


func work_point(from: Vector3) -> Vector3:
	var lp := global_transform.affine_inverse() * from
	var hz := rows * DZ * 0.5 + 0.6
	var x := clampf(lp.x, -COLS * DX * 0.5, COLS * DX * 0.5)
	var z := hz if lp.z >= 0.0 else -hz
	return global_transform * Vector3(x, 0, z)


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		if a.cart.space() <= 0:
			return {"id": "load_cart", "label": "Arabaya Yükle", "enabled": false, "reason": "Araba dolu — inşaata götür"}
		if dry_count() > 0:
			return {"id": "load_cart", "label": "Arabaya Yükle (%d)" % mini(dry_count(), a.cart.space()), "enabled": true}
		return {"id": "load_cart", "label": "Arabaya Yükle", "enabled": false, "reason": _wait_reason()}
	if a.inv.kind == BrickInventory.Kind.WET:
		if free_slots() > 0:
			return {"id": "place", "label": "Kurumaya Diz (%d)" % a.inv.count, "enabled": true}
		return {"id": "place", "label": "Kurumaya Diz", "enabled": false, "reason": "Kurutma alanı dolu — kuru kerpiçleri topla"}
	if a.inv.kind == BrickInventory.Kind.MUD:
		return {"id": "", "label": "Kurutma", "enabled": false, "reason": "Çamuru önce kalıba dök"}
	if a.inv.is_empty() or (a.inv.kind == BrickInventory.Kind.DRY and a.carry_space() > 0):
		if dry_count() > 0:
			return {"id": "collect", "label": "Kuru Kerpiç Topla (%d)" % mini(dry_count(), a.carry_space()), "enabled": true}
		return {"id": "collect", "label": "Kuru Kerpiç Topla", "enabled": false, "reason": _wait_reason()}
	return {"id": "", "label": "Kurutma", "enabled": false, "reason": "Ellerin dolu"}


func _wait_reason() -> String:
	var n := next_dry_in()
	if n < INF:
		return "Kerpiçler henüz kurumadı (%d sn)" % int(ceil(n))
	return "Kurutma alanında kerpiç yok"


func _nearest_slots(pos: Vector3, st: int, n: int) -> Array[int]:
	var cand: Array = []
	for i in range(slots.size()):
		if slots[i]["s"] == st:
			cand.append([slot_world(i).distance_squared_to(pos), i])
	cand.sort_custom(func(x, y): return x[0] < y[0])
	var out: Array[int] = []
	for k in range(mini(n, cand.size())):
		out.append(int(cand[k][1]))
	return out


func do_action(a: Actor, id: String) -> void:
	match id:
		"place":
			var n := a.inv.count
			var target := _nearest_slots(a.global_position, Slot.EMPTY, n)
			if target.is_empty():
				return
			a.face_point(slot_world(target[0]))
			var commit := func():
				place_wet_from(a.rig.hands_mid_world(), target, a.inv.take(target.size()))
			a.start_action("place_brick", 0.5, commit)
		"collect":
			var k := mini(a.carry_space(), dry_count())
			var picks := _nearest_slots(a.global_position, Slot.DRY, k)
			if picks.is_empty():
				return
			a.face_point(slot_world(picks[0]))
			var commit2 := func():
				var got := take_dry(picks)
				a.inv.add(BrickInventory.Kind.DRY, got)
				Sfx.play("clack", global_position, -4.0)
			a.start_action("pick_up_brick", 0.45, commit2)
		"load_cart":
			var cart := a.cart
			var k2 := mini(cart.space(), dry_count())
			var picks2 := _nearest_slots(a.global_position, Slot.DRY, k2)
			if picks2.is_empty():
				return
			var commit3 := func():
				var got := take_dry(picks2)
				var m := Vis.brick_material(false, 1.0)
				for j in range(picks2.size()):
					var from := slot_world(picks2[j])
					var to := cart.bed_world_point()
					var land := func():
						Sfx.play("clack", to, -10.0)
					Interactable.fly_brick(get_tree().current_scene, from, to, m, 0.35, j * 0.05, 0.0, land, 0.6)
				var add_load := func():
					cart.set_load(cart.load_count + got)
				get_tree().create_timer(0.35 + picks2.size() * 0.05).timeout.connect(add_load)
			a.start_action("pick_up_brick", 0.45, commit3)


## Yaş tuğlaları elden yuvalara uçurarak diz (oyuncu ve otomasyon ortak)
func place_wet_from(from: Vector3, target: Array[int], n: int) -> void:
	var m := Vis.brick_material(false, 0.0)
	for j in range(mini(n, target.size())):
		var si: int = target[j]
		slots[si] = {"s": Slot.RESERVED, "t": 0.0}
		var to := slot_world(si)
		var land := func():
			slots[si] = {"s": Slot.DRYING, "t": 0.0}
			_refresh(si)
			Sfx.play("brick_down", to, -6.0)
		Interactable.fly_brick(get_tree().current_scene, from + Vector3(0, 0.1 * j, 0), to, m, 0.32, j * 0.09, global_rotation.y, land, 0.35)


## Kuru tuğlaları al (yuvaları boşalt). Dönen: alınan adet
func take_dry(idxs: Array[int]) -> int:
	var got := 0
	for si in idxs:
		if slots[si]["s"] == Slot.DRY:
			slots[si] = {"s": Slot.EMPTY, "t": 0.0}
			_refresh(si)
			got += 1
	return got


func take_one_dry() -> int:
	for i in range(slots.size()):
		if slots[i]["s"] == Slot.DRY:
			slots[i] = {"s": Slot.EMPTY, "t": 0.0}
			_refresh(i)
			return i
	return -1


func serialize() -> Dictionary:
	var arr := []
	for sl in slots:
		var st: int = sl["s"]
		if st == Slot.RESERVED:
			st = Slot.DRYING
		arr.append([st, snappedf(float(sl["t"]), 0.1)])
	return {"slots": arr}


func deserialize(d: Dictionary, elapsed: float) -> void:
	var arr: Array = d.get("slots", [])
	rows = Game.yard_rows()
	slots = []
	for i in range(COLS * rows):
		if i < arr.size():
			var st := int(arr[i][0])
			var t := float(arr[i][1])
			if st == Slot.DRYING:
				t += minf(elapsed, 3600.0)   # oyun kapalıyken de güneşte kurur
				if t >= Game.dry_time():
					st = Slot.DRY
			slots.append({"s": st, "t": t})
		else:
			slots.append({"s": Slot.EMPTY, "t": 0.0})
	_rebuild()
