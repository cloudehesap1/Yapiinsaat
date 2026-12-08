class_name MoldStation
extends Interactable
## MoldSystem: ahşap tuğla kalıbı.
## Durumlar: BOŞ → (çamur dökülür) DÖKÜLDÜ → (bastırılıp düzlenir) DOLU →
## (kalıp kaldırılır) KALIPTAN ÇIKTI: yaş tuğlalar tahtada görünür → alınınca BOŞ.

enum S { EMPTY, POURED, FILLED, DEMOLDED }

var state: int = S.EMPTY
var cavities := 3
var bricks_left := 0
var reserved_by: Node = null
var index := 0
var _frame: Node3D
var _fills: Array[MeshInstance3D] = []
var _wet: Array[MeshInstance3D] = []
var _fill_level := 0.0
var _frame_home := Vector3(0, 0.07, 0)
var _pour_tw: Tween
var _body: StaticBody3D


func _notification(what: int) -> void:
	# gizli (henüz alınmamış) tezgâh yolu kapatmasın
	if what == NOTIFICATION_VISIBILITY_CHANGED and _body != null:
		_body.collision_layer = 4 if is_visible_in_tree() else 0


func _ready() -> void:
	_body = Vis.static_box(self, Vector3(0.85, 0.4, 1.3), Vector3(0, 0.2, 0))
	_body.collision_layer = 4 if visible else 0
	radius = 1.55
	title = "Ahşap Kalıp"
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_fills.clear()
	_wet.clear()
	var wood := Vis.wood_material(true)
	var dark := Vis.wood_material(false)
	# kalıp tahtası (zemin)
	var depth := cavities * 0.29 + 0.12
	Vis.box(self, Vector3(0.9, 0.06, depth + 0.35), Vector3(0, 0.03, 0), dark)
	# saman serpintisi
	var straw := Vis.box(self, Vector3(0.8, 0.008, depth + 0.25), Vector3(0, 0.064, 0), Vis.straw_material(), Vector3.ZERO, false)
	straw.transparency = 0.0
	_frame = Node3D.new()
	_frame.position = _frame_home
	add_child(_frame)
	var inner_l := 0.5
	var wall := 0.035
	var h := 0.2
	# uzun kenarlar
	Vis.box(_frame, Vector3(inner_l + wall * 2.0 + 0.24, h, wall), Vector3(0, h * 0.5, depth * 0.5 - 0.06), wood)
	Vis.box(_frame, Vector3(inner_l + wall * 2.0 + 0.24, h, wall), Vector3(0, h * 0.5, -depth * 0.5 + 0.06), wood)
	# kısa kenarlar ve bölmeler
	for i in range(cavities + 1):
		var z := -depth * 0.5 + 0.06 + i * 0.29
		z = clampf(z, -depth * 0.5 + 0.06, depth * 0.5 - 0.06)
		Vis.box(_frame, Vector3(inner_l + wall * 2.0, h, 0.03), Vector3(0, h * 0.5, z), wood)
	Vis.box(_frame, Vector3(wall, h, depth - 0.12), Vector3(inner_l * 0.5 + wall * 0.5, h * 0.5, 0), wood)
	Vis.box(_frame, Vector3(wall, h, depth - 0.12), Vector3(-inner_l * 0.5 - wall * 0.5, h * 0.5, 0), wood)
	# tutamaklar
	Vis.box(_frame, Vector3(0.14, 0.04, 0.05), Vector3(inner_l * 0.5 + 0.11, h * 0.8, 0), dark)
	Vis.box(_frame, Vector3(0.14, 0.04, 0.05), Vector3(-inner_l * 0.5 - 0.11, h * 0.8, 0), dark)
	var mud := Vis.mud_material()
	for i in range(cavities):
		var z := -depth * 0.5 + 0.06 + 0.145 + i * 0.29
		var f := Vis.box(self, Vector3(0.5, 0.2, 0.25), Vector3(0, 0.07, z), mud)
		f.scale.y = 0.001
		_fills.append(f)
		var w := MeshInstance3D.new()
		w.mesh = Vis.brick_mesh()
		w.material_override = Vis.brick_material(false, 0.0)
		w.position = Vector3(0, 0.07 + 0.1, z)
		w.visible = false
		add_child(w)
		_wet.append(w)
	if index == 0:
		Vis.label(self, "KALIP TEZGÂHI", Vector3(0, 0.75, 0))
	_apply_visual()


func set_cavities(n: int) -> void:
	if n == cavities:
		return
	if state != S.EMPTY:
		return   # dolu kalıp değiştirilmez; boşalınca güncellenir
	cavities = n
	_build()


func _apply_visual() -> void:
	for i in range(_fills.size()):
		var f := _fills[i]
		var lvl := _fill_level if state == S.POURED or state == S.FILLED else 0.0
		f.visible = lvl > 0.01 and state != S.DEMOLDED
		f.scale.y = maxf(0.001, lvl)
		f.position.y = 0.07 + 0.1 * lvl
		_wet[i].visible = state == S.DEMOLDED and i < bricks_left
	if state == S.DEMOLDED:
		_frame.position = _frame_home + Vector3(0.62, 0.0, 0.0)
		_frame.rotation.z = -0.25
	else:
		_frame.position = _frame_home
		_frame.rotation.z = 0.0


func get_action(a: Actor) -> Dictionary:
	if reserved_by != null and reserved_by != a:
		return {"id": "", "label": "Kalıp", "enabled": false, "reason": "Bu kalıp şu an kullanılıyor"}
	if a.cart != null:
		return {"id": "", "label": "Kalıp", "enabled": false, "reason": "Arabayla kalıpta çalışılmaz"}
	match state:
		S.EMPTY:
			if a.inv.kind == BrickInventory.Kind.MUD:
				return {"id": "pour", "label": "Kalıba Dök", "enabled": true}
			return {"id": "pour", "label": "Kalıba Dök", "enabled": false, "reason": "Önce karıştırma teknesinden kovayla çamur al"}
		S.POURED:
			return {"id": "fill", "label": "Kalıbı Doldur", "enabled": true}
		S.FILLED:
			return {"id": "lift", "label": "Kalıbı Kaldır", "enabled": true}
		S.DEMOLDED:
			if a.inv.is_empty() or (a.inv.kind == BrickInventory.Kind.WET and a.carry_space() > 0):
				return {"id": "take", "label": "Yaş Kerpiç Al (%d)" % bricks_left, "enabled": true}
			if a.inv.kind == BrickInventory.Kind.WET:
				return {"id": "take", "label": "Yaş Kerpiç Al", "enabled": false, "reason": "Taşıma kapasitesi dolu"}
			return {"id": "take", "label": "Yaş Kerpiç Al", "enabled": false, "reason": "Ellerin dolu"}
	return {}


func do_action(a: Actor, id: String) -> void:
	a.face_point(global_position)
	match id:
		"pour":
			if state != S.EMPTY or a.inv.kind != BrickInventory.Kind.MUD:
				return
			var tilt_start := func():
				Sfx.play("pour", global_position, -2.0)
				var tw := create_tween()
				_pour_tw = tw
				var k := 1.0 / Game.mold_fill_speed()
				tw.tween_property(a.inv, "tray_tilt", 1.0, 0.25 * k)
				tw.parallel().tween_property(a.inv, "mud_amount", 0.0, 0.6 * k)
				tw.parallel().tween_method(_set_fill, 0.0, 0.8, 0.6 * k)
			var commit := func():
				# bir kalıplık çamur kalıba aktarıldı (kovada kalan varsa sonraki kalıba)
				a.inv.take(1)
				if not a.inv.is_empty():
					var back := func():
						a.inv.tray_tilt = 0.0
						a.inv.mud_amount = 1.0
					get_tree().create_timer(0.5).timeout.connect(back)
				state = S.POURED
				_set_fill(0.8)
				a.queue_followup(self, "fill")
			var on_done := func(_n: String, completed: bool):
				if not completed and state == S.EMPTY:
					# işlem anından önce iptal: görseller geri alınır, çamur elde kalır
					if _pour_tw != null and _pour_tw.is_valid():
						_pour_tw.kill()
					a.inv.tray_tilt = 0.0
					a.inv.mud_amount = 1.0
					_set_fill(0.0)
			a.action_done.connect(on_done, CONNECT_ONE_SHOT)
			a.start_action("pour_mud", 0.95, commit, [[0.3, tilt_start]])
		"fill":
			if state != S.POURED:
				return
			var press := func():
				Sfx.play("squelch", global_position, -6.0, 0.2)
			var commit2 := func():
				state = S.FILLED
				_set_fill(1.0)
				Sfx.play("wood", global_position, -6.0)
			var lift_more := func():
				_set_fill(0.9)
			a.start_action("fill_mold", 1.25, commit2, [[0.45, press], [0.65, lift_more], [0.85, press], [1.05, press]])
		"lift":
			if state != S.FILLED:
				return
			var commit3 := func():
				state = S.DEMOLDED
				bricks_left = cavities
				Game.stats["bricks_made"] = int(Game.stats.get("bricks_made", 0)) + cavities
				_lift_anim()
			a.start_action("remove_mold", 0.55, commit3, [[0.25, func(): Sfx.play("wood", global_position, -8.0)]])
		"take":
			if state != S.DEMOLDED:
				return
			var commit4 := func():
				var space := a.carry_space()
				var k := mini(space, bricks_left)
				if k <= 0:
					return
				bricks_left -= k
				a.inv.add(BrickInventory.Kind.WET, k)
				Sfx.play("pop", global_position, -4.0)
				if bricks_left <= 0:
					reset_empty()
				else:
					_apply_visual()
			a.start_action("pick_up_brick", 0.42, commit4)


## İşçiler için doğrudan (aynı animasyonlarla) çağrılır
func reset_empty() -> void:
	state = S.EMPTY
	bricks_left = 0
	_fill_level = 0.0
	var tw := create_tween()
	_apply_visual()
	_frame.position = _frame_home + Vector3(0.62, 0.0, 0.0)
	_frame.rotation.z = -0.25
	tw.tween_property(_frame, "position", _frame_home, 0.35)
	tw.parallel().tween_property(_frame, "rotation:z", 0.0, 0.35)
	if cavities != Game.cavities():
		cavities = Game.cavities()
		_build()


func _set_fill(v: float) -> void:
	_fill_level = v
	for f in _fills:
		f.visible = v > 0.01
		f.scale.y = maxf(0.001, v)
		f.position.y = 0.07 + 0.1 * v


func _lift_anim() -> void:
	for i in range(_wet.size()):
		_wet[i].visible = i < bricks_left
	for f in _fills:
		f.visible = false
	var tw := create_tween()
	tw.tween_property(_frame, "position", _frame_home + Vector3(0, 0.45, 0), 0.25)
	tw.tween_property(_frame, "position", _frame_home + Vector3(0.62, 0.0, 0.0), 0.3)
	tw.parallel().tween_property(_frame, "rotation:z", -0.25, 0.3)
	Sfx.play("pop", global_position, -6.0)


func serialize() -> Dictionary:
	return {"state": state, "left": bricks_left, "cav": cavities, "fill": _fill_level}


func deserialize(d: Dictionary) -> void:
	cavities = int(d.get("cav", cavities))
	_build()
	state = int(d.get("state", S.EMPTY))
	bricks_left = int(d.get("left", 0))
	_fill_level = float(d.get("fill", 0.0))
	_apply_visual()
