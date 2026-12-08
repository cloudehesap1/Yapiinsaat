class_name MixTrough
extends Interactable
## Çamur hazırlama: ahşap karıştırma teknesi (çardağın altında).
## Kovayla toprak ve su dökülür, kucakla saman eklenir, çapayla karıştırılınca
## her ölçek toprak + su + saman bir kalıplık çamura dönüşür; çamur kovayla alınır.
## Teknedeki malzemeler görünür: toprak yığıntısı, su birikintisi, saman çöpleri,
## karışınca koyu çamur yüzeyi yükselir. "Karıştırma Teknesi" geliştirmesi tekneyi
## derinleştirir ve donatır.

var soil := 0
var water := 0
var straw := 0
var mud := 0
var menu_preview := false
var _vis: Node3D
var _surface: MeshInstance3D
var _soil_mound: MeshInstance3D
var _water: MeshInstance3D
var _straw_bits: Node3D
var _built_lv := -1
var _hoe_actor: Actor = null
var _hoe: Node3D
var _hoe_handle: MeshInstance3D
var _hoe_blade: MeshInstance3D
var _ripple_t := 0.0
var _info: WorldTag
var _water_mat: ShaderMaterial
var _stream: MeshInstance3D
var _pour_actor: Actor = null
var _rip_t := 99.0
const SIZE := 2.6

signal contents_changed


func _ready() -> void:
	radius = 2.55
	title = "Karıştırma Teknesi"
	var sb := Vis.static_box(self, Vector3(SIZE, 0.45, SIZE), Vector3(0, 0.22, 0))
	sb.collision_layer = 1
	_vis = Node3D.new()
	add_child(_vis)
	Vis.label(self, "KARIŞTIRMA TEKNESİ", Vector3(0, 1.0, -0.7))
	_info = null
	# çapa (karıştırırken ustanın elinde)
	_hoe = Node3D.new()
	_hoe.top_level = true
	add_child(_hoe)
	_hoe_handle = Vis.cyl(_hoe, 0.022, 0.026, 1.0, Vector3.ZERO, Vis.wood_material(true), Vector3.ZERO, 8)
	_hoe_blade = Vis.box(_hoe, Vector3(0.26, 0.2, 0.025), Vector3.ZERO, Vis.mat(Color(0.36, 0.35, 0.33), 0.5, 0.6))
	_hoe.visible = false
	_rebuild()


func cap() -> int:
	return Game.trough_cap()


func _rebuild() -> void:
	_built_lv = Game.skill("tekne")
	for c in _vis.get_children():
		c.queue_free()
	var lv := _built_lv
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var side_h := 0.32 + 0.06 * lv
	for i in range(4):
		var b := Node3D.new()
		b.rotation.y = i * PI * 0.5
		_vis.add_child(b)
		Vis.box(b, Vector3(SIZE + 0.24, side_h, 0.14), Vector3(0, side_h * 0.5, SIZE * 0.5), wood)
		Vis.box(b, Vector3(0.14, side_h + 0.1, 0.14), Vector3(SIZE * 0.5, (side_h + 0.1) * 0.5, SIZE * 0.5), wood)
		if lv >= 1:
			# dikme kazıklar ve üst kuşak
			Vis.box(b, Vector3(SIZE + 0.3, 0.06, 0.2), Vector3(0, side_h + 0.03, SIZE * 0.5), light)
	if lv >= 2:
		# taş bilezik
		var stone := Vis.mat(Color(0.55, 0.52, 0.47), 0.95)
		for i in range(20):
			var a := float(i) / 20.0 * TAU
			var r := SIZE * 0.5 + 0.32
			var p := Vector3(cos(a) * r, 0.08, sin(a) * r)
			p.x = clampf(p.x, -r, r)
			Vis.sphere(_vis, 0.13, Vector3(clampf(p.x, -SIZE * 0.5 - 0.3, SIZE * 0.5 + 0.3), 0.06, clampf(p.z, -SIZE * 0.5 - 0.3, SIZE * 0.5 + 0.3)), stone, Vector3(1.2, 0.6, 1.0), 6)
	if lv >= 3:
		# su oluğu ağzı ve yan bölme
		Vis.box(_vis, Vector3(0.5, 0.12, 0.3), Vector3(-SIZE * 0.5 - 0.15, side_h - 0.02, -0.6), light)
		Vis.box(_vis, Vector3(0.08, side_h * 0.8, SIZE - 0.2), Vector3(0.75, side_h * 0.4, 0), light)
	# zemin
	var floor_m := Vis.mat(Color(0.36, 0.27, 0.18), 1.0)
	Vis.box(_vis, Vector3(SIZE, 0.04, SIZE), Vector3(0, 0.04, 0), floor_m, Vector3.ZERO, false)
	# içerik görselleri
	_surface = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIZE - 0.02, SIZE - 0.02)
	pm.subdivide_width = 6
	pm.subdivide_depth = 6
	_surface.mesh = pm
	_surface.material_override = Vis.mud_material()
	_vis.add_child(_surface)
	_soil_mound = Vis.sphere(_vis, 0.6, Vector3(-0.55, 0.06, -0.45), Vis.mat(Color(0.5, 0.37, 0.24), 1.0), Vector3(1.0, 0.4, 0.9), 12)
	_water = MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(SIZE - 0.04, SIZE - 0.04)
	_water.mesh = wp
	_water_mat = Vis.water_material("still").duplicate() as ShaderMaterial
	_water.material_override = _water_mat
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# kovadan dökülen su / toprak akışı
	_stream = MeshInstance3D.new()
	var stm := CylinderMesh.new()
	stm.top_radius = 0.035
	stm.bottom_radius = 0.062
	stm.height = 1.0
	stm.radial_segments = 10
	stm.rings = 3
	_stream.mesh = stm
	_stream.top_level = true
	_stream.visible = false
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	_water.position = Vector3(0, 0.09, 0)
	_vis.add_child(_water)
	_straw_bits = Node3D.new()
	_vis.add_child(_straw_bits)
	var sm := Vis.straw_material()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(14):
		Vis.box(_straw_bits, Vector3(0.28, 0.015, 0.025), Vector3(rng.randf_range(-0.9, 0.9), 0.1, rng.randf_range(-0.2, 0.9)), sm, Vector3(0, rng.randf() * TAU, 0), false)
	_refresh()


func _refresh() -> void:
	if _info != null:
		var parts: Array[String] = []
		if soil > 0: parts.append("toprak %d" % soil)
		if water > 0: parts.append("su %d" % water)
		if straw > 0: parts.append("saman %d" % straw)
		if mud > 0: parts.append("çamur %d" % mud)
		_info.text = "  ·  ".join(parts)
	if _surface == null:
		return
	var c := float(maxi(cap(), 1))
	var m := float(mud) / c
	if menu_preview:
		m = 0.85
	_surface.visible = m > 0.001
	_surface.position.y = 0.09 + 0.2 * m
	var s := 0.0 if menu_preview else float(soil) / c
	_soil_mound.visible = s > 0.001
	_soil_mound.scale = Vector3(0.7 + 0.5 * s, 0.25 + 0.5 * s, 0.6 + 0.5 * s)
	_soil_mound.position.y = 0.06 + 0.2 * m
	var w := 0.0 if menu_preview else float(water) / c
	_water.visible = w > 0.001
	# su teknenin tabanını baştan başa kaplar; miktar arttıkça seviye yükselir
	_water.scale = Vector3.ONE
	_water.position.y = 0.105 + 0.2 * m + 0.11 * w
	_straw_bits.visible = straw > 0 and not menu_preview
	for i in range(_straw_bits.get_child_count()):
		var ch := _straw_bits.get_child(i) as Node3D
		ch.visible = i < straw * 3
		ch.position.y = 0.11 + 0.2 * m
	contents_changed.emit()


func set_menu_preview(v: bool) -> void:
	menu_preview = v
	_refresh()


## Kovadan tekneye ince, akan bir su (ya da toprak) sütunu; düştüğü yerde halkalar
func _update_stream(delta: float) -> void:
	if _stream == null:
		return
	var a := _pour_actor
	var pouring := a != null and is_instance_valid(a) and a.anim.action == "pour_mud" and a.inv.tray_tilt > 0.45
	if pouring:
		pouring = (a.inv.kind == BrickInventory.Kind.WATER or a.inv.kind == BrickInventory.Kind.SOIL) and a.inv._tray != null
	if not pouring:
		if _stream.visible:
			_stream.visible = false
			_water_mat.set_shader_parameter("rip_on", 0.0)
		if a != null and (not is_instance_valid(a) or a.anim.action != "pour_mud"):
			_pour_actor = null
	else:
		var is_w := a.inv.kind == BrickInventory.Kind.WATER
		var top: Vector3 = (a.inv._tray as Node3D).global_transform * Vector3(0, 0.16, -0.17)
		var surf_y := _water.global_position.y if (is_w and _water.visible) else global_position.y + 0.12
		var c := global_position
		var flat := Vector2(top.x - c.x, top.z - c.z)
		var bottom := Vector3(top.x, surf_y, top.z)
		if flat.length() > 0.01:
			var inward := -Vector3(flat.x, 0, flat.y).normalized()
			bottom += inward * 0.08
		var dv := top - bottom
		var ln := maxf(dv.length(), 0.05)
		var y := dv / ln
		var x := y.cross(Vector3.FORWARD)
		if x.length() < 0.01:
			x = y.cross(Vector3.RIGHT)
		x = x.normalized()
		var z := x.cross(y).normalized()
		_stream.global_transform = Transform3D(Basis(x, y * ln, z), (top + bottom) * 0.5)
		var sm: Material = Vis.water_material("flow" if is_w else "soil")
		if _stream.material_override != sm:
			_stream.material_override = sm
		if not _stream.visible:
			_stream.visible = true
			var lpnt := _water.to_local(bottom)
			_water_mat.set_shader_parameter("rip_c", Vector2(lpnt.x, lpnt.z))
			_water_mat.set_shader_parameter("rip_on", 1.0)



func _ripple() -> void:
	_ripple_t = 0.35


func can_mix() -> bool:
	return soil > 0 and water > 0 and straw > 0 and mud < cap()


func missing_text() -> String:
	var miss: Array = []
	if soil <= 0:
		miss.append("toprak")
	if water <= 0:
		miss.append("su")
	if straw <= 0:
		miss.append("saman")
	if miss.is_empty():
		return ""
	return "Teknede eksik: " + ", ".join(miss)


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		return {}
	var full := cap()
	match a.inv.kind:
		BrickInventory.Kind.SOIL:
			if soil >= full:
				return {"id": "add_soil", "label": "Toprağı Dök", "enabled": false, "reason": "Teknede yeterince toprak var"}
			return {"id": "add_soil", "label": "Toprağı Dök", "enabled": true}
		BrickInventory.Kind.WATER:
			if water >= full:
				return {"id": "add_water", "label": "Suyu Dök", "enabled": false, "reason": "Teknede yeterince su var"}
			return {"id": "add_water", "label": "Suyu Dök", "enabled": true}
		BrickInventory.Kind.STRAW:
			if straw >= full:
				return {"id": "add_straw", "label": "Samanı Ekle", "enabled": false, "reason": "Teknede yeterince saman var"}
			return {"id": "add_straw", "label": "Samanı Ekle", "enabled": true}
		BrickInventory.Kind.MUD:
			if mud > 0 and a.inv.count < Game.mud_carry():
				return {"id": "take_mud", "label": "Kovaya Çamur Ekle", "enabled": true}
			return {"id": "take_mud", "label": "Çamur Al", "enabled": false, "reason": "Kova dolu — çamuru kalıba dök"}
		BrickInventory.Kind.NONE:
			if mud > 0:
				if Well.needs_bucket(a):
					return {"id": "take_mud", "label": "Çamur Al", "enabled": false, "reason": "Önce kovayı al"}
				return {"id": "take_mud", "label": "Çamur Al (%d)" % mud, "enabled": true}
			if can_mix():
				return {"id": "mix", "label": "Karıştır", "enabled": true}
			if mud >= full:
				return {"id": "mix", "label": "Karıştır", "enabled": false, "reason": "Tekne çamurla dolu — çamuru al"}
			return {"id": "mix", "label": "Karıştır", "enabled": false, "reason": missing_text()}
	return {"id": "mix", "label": "Karıştır", "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	a.face_point(global_position)
	match id:
		"add_soil", "add_water":
			var is_w := id == "add_water"
			_pour_actor = a
			var tilt := func():
				var tw := create_tween()
				tw.tween_property(a.inv, "tray_tilt", 1.0, 0.25)
				tw.parallel().tween_property(a.inv, "mud_amount", 0.0, 0.5)
				Sfx.play("pour" if is_w else "soil", global_position, -4.0)
			var commit := func():
				var room := cap() - (water if is_w else soil)
				var k := mini(a.inv.count, room)
				if is_w:
					water += k
				else:
					soil += k
				# tekneye sığmayan kısım kovada kalır (Büyük Tekne ile hepsi sığar)
				if k >= a.inv.count:
					a.inv.clear()
				else:
					a.inv.take(k)
					a.inv.tray_tilt = 0.0
					a.inv.mud_amount = 1.0
				_ripple()
				_refresh()
			a.start_action("pour_mud", 0.62, commit, [[0.28, tilt]])
		"add_straw":
			var commit2 := func():
				var ks := mini(a.inv.count, cap() - straw)
				straw += ks
				if ks >= a.inv.count:
					a.inv.clear()
				else:
					a.inv.take(ks)
				Sfx.play("straw", global_position, -4.0)
				_refresh()
			a.start_action("put_down", 0.42, commit2)
		"mix":
			_hoe_actor = a
			var stir := func():
				Sfx.play("squelch", global_position, -8.0, 0.25)
				_ripple()
			var commit3 := func():
				var k := mini(mini(soil, water), mini(straw, cap() - mud))
				if k > 0:
					soil -= k
					water -= k
					straw -= k
					mud += k
					Sfx.play("mix_done", global_position, -6.0)
				_refresh()
			var events := [[0.7, stir], [1.7, stir], [2.7, stir]]
			a.start_action("mix_batch", 3.2, commit3, events)
		"take_mud":
			var commit4 := func():
				var have := a.inv.count if a.inv.kind == BrickInventory.Kind.MUD else 0
				var k := mini(mud, Game.mud_carry() - have)
				if k <= 0:
					return
				mud -= k
				a.inv.set_load(BrickInventory.Kind.MUD, have + k)
				Sfx.play("squelch", global_position, -6.0)
				_refresh()
			a.start_action("scoop", 0.95, commit4)


## Otomasyon: makineler malzeme ekler (eklendiyse true)
func auto_add(kind: int, n: int) -> bool:
	var full := cap()
	match kind:
		BrickInventory.Kind.SOIL:
			if soil >= full:
				return false
			soil = mini(full, soil + n)
		BrickInventory.Kind.WATER:
			if water >= full:
				return false
			water = mini(full, water + n)
		BrickInventory.Kind.STRAW:
			if straw >= full:
				return false
			straw = mini(full, straw + n)
		_:
			return false
	_refresh()
	return true


## Karıştırma değirmeni: bir ölçek çamur yapar
func auto_mix_one() -> bool:
	if not can_mix():
		return false
	soil -= 1
	water -= 1
	straw -= 1
	mud += 1
	_ripple()
	_refresh()
	return true


func _process(delta: float) -> void:
	if Game.skill("tekne") != _built_lv:
		_rebuild()
	_update_stream(delta)
	if _ripple_t > 0.0 and _surface != null:
		_ripple_t -= delta
		var k := sin(_ripple_t / 0.35 * PI) * 0.06
		_surface.scale = Vector3(1.0 + k * 0.2, 1.0, 1.0 + k * 0.2)
	# karıştırırken çapa ustanın elinde
	var show := _hoe_actor != null and is_instance_valid(_hoe_actor) and _hoe_actor.anim.action == "mix_batch" and _hoe_actor.rig != null and _hoe_actor.rig.ok
	_hoe.visible = show
	if show:
		var b := _hoe_actor.global_transform.basis.orthonormalized()
		_place_hoe(_hoe_actor.rig.hands_mid_world(), -b.z)
	elif _hoe_actor != null and (not is_instance_valid(_hoe_actor) or _hoe_actor.anim.action != "mix_batch"):
		_hoe_actor = null


func _place_hoe(hands: Vector3, fwd: Vector3) -> void:
	var blade_pt := hands + fwd * 0.8
	blade_pt.y = global_position.y + 0.25
	var dir := (blade_pt - hands).normalized()
	var start := hands - dir * 0.3
	var length := start.distance_to(blade_pt)
	var x := dir.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(dir).normalized()
	_hoe_handle.global_transform = Transform3D(Basis(x, dir * length, z), (start + blade_pt) * 0.5)
	_hoe_blade.global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), blade_pt + Vector3(0, 0.06, 0))


func work_point(from: Vector3) -> Vector3:
	var d := Vector3(from.x - global_position.x, 0, from.z - global_position.z)
	if d.length() < 0.01:
		d = Vector3(1, 0, 0)
	# kenarın ortasına (köşelerdeki çardak direklerinden uzak)
	var ax := Vector3(signf(d.x), 0, 0) if absf(d.x) >= absf(d.z) else Vector3(0, 0, signf(d.z))
	return global_position + ax * 1.72


func serialize() -> Dictionary:
	return {"soil": soil, "water": water, "straw": straw, "mud": mud}


func deserialize(d: Dictionary) -> void:
	soil = int(d.get("soil", 0))
	water = int(d.get("water", 0))
	straw = int(d.get("straw", 0))
	mud = int(d.get("mud", 0))
	_refresh()
