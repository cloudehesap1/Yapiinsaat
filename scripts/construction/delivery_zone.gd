class_name DeliveryZone
extends Interactable
## İnşaat sahasının teslim bölgesi. Kuru tuğla (veya taş) buraya bırakılınca
## otomatik yerleştirme sistemi devreye girer.

var site: ConstructionSite


func _ready() -> void:
	radius = 2.0
	title = "Teslim Alanı"
	# zemin işareti
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.25
	tm.outer_radius = 1.4
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.05, 1)
	ring.position.y = 0.02
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.45, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var post := Vis.wood_material(false)
	Vis.cyl(self, 0.05, 0.06, 1.6, Vector3(1.6, 0.8, 0.3), post)
	Vis.box(self, Vector3(0.9, 0.45, 0.05), Vector3(1.6, 1.5, 0.3), Vis.wood_material(true))
	Vis.label(self, "TESLİM ALANI", Vector3(1.6, 1.3, 0.3))


func get_action(a: Actor) -> Dictionary:
	if site == null or site.complete:
		return {}
	if a.cart != null:
		if a.cart.load_count <= 0:
			return {"id": "unload", "label": "Arabayı Boşalt", "enabled": false, "reason": "Araba boş — kurutma alanından yükle"}
		if site.remaining_need(0) <= 0:
			return {"id": "unload", "label": "Arabayı Boşalt", "enabled": false, "reason": "Ev için gereken kerpiç tamam"}
		return {"id": "unload", "label": "Arabayı Boşalt (%d)" % a.cart.load_count, "enabled": true}
	match a.inv.kind:
		BrickInventory.Kind.DRY:
			if site.remaining_need(0) <= 0:
				return {"id": "deliver", "label": "Teslim Et", "enabled": false, "reason": "Ev için gereken kerpiç tamam"}
			return {"id": "deliver", "label": "Teslim Et (%d)" % a.inv.count, "enabled": true}
		BrickInventory.Kind.STONE:
			if site.remaining_need(1) <= 0:
				return {"id": "deliver", "label": "Teslim Et", "enabled": false, "reason": "Bu evde taş gerekmiyor"}
			return {"id": "deliver", "label": "Taş Teslim Et (%d)" % a.inv.count, "enabled": true}
		BrickInventory.Kind.WET:
			return {"id": "deliver", "label": "Teslim Et", "enabled": false, "reason": "Yaş kerpiç inşaatta kullanılamaz — önce kurut"}
		BrickInventory.Kind.MUD:
			return {"id": "deliver", "label": "Teslim Et", "enabled": false, "reason": "Çamurdan önce kerpiç yapmalısın"}
	return {"id": "deliver", "label": "Teslim Et", "enabled": false, "reason": "Elinde kuru kerpiç yok"}


func do_action(a: Actor, id: String) -> void:
	a.face_point(site.pile_top_world())
	if id == "deliver":
		var m := 1 if a.inv.kind == BrickInventory.Kind.STONE else 0
		var commit := func():
			var from := a.rig.hands_mid_world() if a.rig != null and a.rig.ok else a.global_position + Vector3(0, 1, 0)
			var k := site.receive(m, a.inv.count, from)
			a.inv.take(k)
		a.start_action("put_down", 0.5, commit)
	elif id == "unload":
		var cart := a.cart
		var commit2 := func():
			var k := site.receive(0, cart.load_count, cart.bed_world_point())
			cart.set_load(cart.load_count - k)
		a.start_action("put_down", 0.5, commit2)


func work_point(from: Vector3) -> Vector3:
	var d := Vector3(from.x - global_position.x, 0, from.z - global_position.z)
	if d.length() < 0.01:
		d = Vector3(0, 0, 1)
	return global_position + d.normalized() * 1.1
