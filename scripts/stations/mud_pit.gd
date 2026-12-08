class_name MudPit
extends Interactable
## MudSystem: hazır çamur haznesi. Çamur hazırdır (kazma/karıştırma yok).

var _surface: MeshInstance3D
var _dent: MeshInstance3D
var stone := false   # true ise hazır taş blok yığını (Taş Ocağı)
var _body: StaticBody3D


func _ready() -> void:
	radius = 2.55
	title = "Taş Yığını" if stone else "Çamur Haznesi"
	if stone:
		_build_stone()
	else:
		_build_mud()


func _build_mud() -> void:
	var wood := Vis.wood_material(false)
	var size := 2.6
	# çerçeve kalası
	for i in range(4):
		var rot := i * PI * 0.5
		var b := Node3D.new()
		b.rotation.y = rot
		add_child(b)
		Vis.box(b, Vector3(size + 0.24, 0.32, 0.14), Vector3(0, 0.16, size * 0.5), wood)
		Vis.box(b, Vector3(0.14, 0.42, 0.14), Vector3(size * 0.5, 0.21, size * 0.5), wood)
	_surface = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	pm.subdivide_width = 8
	pm.subdivide_depth = 8
	_surface.mesh = pm
	_surface.material_override = Vis.mud_material()
	_surface.position.y = 0.24
	add_child(_surface)
	# çamur tümsekleri
	var mm := Vis.mud_material()
	Vis.sphere(self, 0.6, Vector3(-0.5, 0.2, -0.4), mm, Vector3(1.2, 0.25, 1.0))
	Vis.sphere(self, 0.5, Vector3(0.6, 0.2, 0.3), mm, Vector3(1.0, 0.22, 1.2))
	_dent = Vis.sphere(self, 0.35, Vector3(0, 0.25, 1.0), mm, Vector3(1.0, 0.15, 0.8))
	# kürek ve kovalar
	var shovel := Node3D.new()
	shovel.position = Vector3(1.55, 0.0, -0.9)
	shovel.rotation = Vector3(0.3, 0.6, 0.0)
	add_child(shovel)
	Vis.cyl(shovel, 0.025, 0.025, 1.3, Vector3(0, 0.75, 0), wood)
	Vis.box(shovel, Vector3(0.22, 0.28, 0.02), Vector3(0, 0.1, 0), Vis.mat(Color(0.35, 0.33, 0.3), 0.5, 0.5))
	Vis.cyl(self, 0.17, 0.13, 0.3, Vector3(-1.7, 0.15, 0.9), wood, Vector3.ZERO, 12)
	Vis.cyl(self, 0.15, 0.15, 0.02, Vector3(-1.7, 0.28, 0.9), Vis.mud_material(), Vector3.ZERO, 12)
	var sb := Vis.static_box(self, Vector3(size, 0.4, size), Vector3(0, 0.2, 0))
	sb.collision_layer = 1
	var lbl := Vis.label(self, "ÇAMUR HAZNESİ", Vector3(0, 1.6, 0), 40)
	lbl.modulate = Color(1, 0.92, 0.75)


func _build_stone() -> void:
	var m := Vis.brick_material(false, 1.0, true)
	var mesh := Vis.brick_mesh()
	var wood := Vis.wood_material(false)
	Vis.box(self, Vector3(2.0, 0.1, 1.4), Vector3(0, 0.05, 0), wood)
	for layer in range(4):
		for i in range(4 - layer):
			for j in range(4):
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.material_override = m
				mi.position = Vector3((i - (3 - layer) * 0.5) * 0.52, 0.2 + layer * 0.2, (j - 1.5) * 0.27)
				add_child(mi)
	Vis.sphere(self, 0.5, Vector3(1.6, 0.2, 0.5), Vis.mat(Color(0.5, 0.48, 0.45), 0.9), Vector3(1.2, 0.6, 1.0))
	_body = Vis.static_box(self, Vector3(2.0, 1.0, 1.4), Vector3(0, 0.5, 0))
	Vis.label(self, "TAŞ OCAĞI", Vector3(0, 1.8, 0), 40)


func set_active(on: bool) -> void:
	visible = on
	if on:
		add_to_group("interactables")
	else:
		remove_from_group("interactables")
	if _body != null:
		_body.collision_layer = 1 if on else 0


func get_action(a: Actor) -> Dictionary:
	if a.cart != null:
		return {"id": "take", "label": "Çamur Al" if not stone else "Taş Al", "enabled": false, "reason": "Önce arabayı bırak"}
	if stone:
		if a.inv.is_empty() or (a.inv.kind == BrickInventory.Kind.STONE and a.carry_space() > 0):
			return {"id": "take", "label": "Taş Al", "enabled": true}
		return {"id": "take", "label": "Taş Al", "enabled": false, "reason": "Ellerin dolu"}
	if a.inv.is_empty():
		return {"id": "take", "label": "Çamur Al", "enabled": true}
	if a.inv.kind == BrickInventory.Kind.MUD:
		return {"id": "take", "label": "Çamur Al", "enabled": false, "reason": "Çamur elinde — kalıba götür"}
	return {"id": "take", "label": "Çamur Al", "enabled": false, "reason": "Ellerin dolu"}


func do_action(a: Actor, id: String) -> void:
	if id != "take":
		return
	a.face_point(global_position)
	if stone:
		var n := a.carry_space() / 2 if a.inv.is_empty() else 0
		n = maxi(1, mini(n, Game.carry_cap() / 2))
		var take_stone := func():
			a.inv.add(BrickInventory.Kind.STONE, n)
			Sfx.play("brick_down", global_position, -4.0)
		a.start_action("pick_up_brick", 0.45, take_stone)
		return
	var take_mud := func():
		a.inv.set_load(BrickInventory.Kind.MUD, 1)
		Sfx.play("squelch", global_position)
		_ripple()
	var splat := func():
		Sfx.play("splat", global_position, -8.0)
	a.start_action("pick_up", 0.5, take_mud, [[0.3, splat]])


func _ripple() -> void:
	if _dent == null:
		return
	var tw := create_tween()
	_dent.scale = Vector3(1.0, 0.02, 0.8)
	tw.tween_property(_dent, "scale", Vector3(1.0, 0.15, 0.8), 4.0)
