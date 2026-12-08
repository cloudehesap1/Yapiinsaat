class_name AutomationSystem
extends Node3D
## AutomationSystem: kurutma alanının yanında otomatik toplayıcı + şantiyeye
## giden taşıma bandı. Toplayıcı kuruyan tuğlayı alıp banda koyar; tuğlalar bant
## üzerinde fiziksel olarak ilerler ve şantiyenin stok yığınına aktarılır.

var world: Node
var level := 0
var site: ConstructionSite = null
var path := PackedVector3Array()
var seg_len := PackedFloat32Array()
var total_len := 0.0
var items: Array = []    # [{d, mi}]
var _belts: Node3D
var _collector: Node3D
var _arm: Node3D
var _timer := 0.0
var _sound: AudioStreamPlayer3D
var _brick_mat: Material
var status := ""


func _ready() -> void:
	_belts = Node3D.new()
	add_child(_belts)
	_brick_mat = Vis.brick_material(false, 1.0)
	_sound = AudioStreamPlayer3D.new()
	_sound.unit_size = 4.0
	_sound.volume_db = -16.0
	add_child(_sound)


func speed() -> float:
	return 1.7 if level <= 1 else 2.8


func pick_interval() -> float:
	return 1.3 if level <= 1 else 0.7


func refresh(new_level: int, new_site: ConstructionSite) -> void:
	if new_level == level and new_site == site:
		return
	level = new_level
	site = new_site
	_rebuild()


func _rebuild() -> void:
	for c in _belts.get_children():
		c.queue_free()
	for it in items:
		(it["mi"] as Node).queue_free()
	items.clear()
	if _collector != null:
		_collector.queue_free()
		_collector = null
	if level <= 0 or site == null or site.complete:
		path = PackedVector3Array()
		if _sound.playing:
			_sound.stop()
		return
	var yard: DryingYard = world.get("yard")
	var start := yard.global_position + Vector3(DryingYard.COLS * DryingYard.DX * 0.5 + 1.3, 0, 0)
	var end := site.pile_top_world()
	end = Vector3(end.x + 0.9, 0, end.z + 0.2)
	# Manhattan rota: üretim alanının doğusundan kuzeye, sonra şantiyeye
	var lane_x := start.x + 1.2
	path = PackedVector3Array([start, Vector3(lane_x, 0, start.z), Vector3(lane_x, 0, end.z + 1.6), Vector3(end.x, 0, end.z + 1.6), end])
	seg_len = PackedFloat32Array()
	total_len = 0.0
	for i in range(path.size() - 1):
		var l := path[i].distance_to(path[i + 1])
		seg_len.append(l)
		total_len += l
		_build_segment(path[i], path[i + 1])
	_build_collector(start)
	if not Sfx.muted:
		_sound.stream = Sfx.streams.get("machine")
		_sound.global_position = start
		_sound.play()


func _build_segment(a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b)
	if l < 0.05:
		return
	var seg := Node3D.new()
	_belts.add_child(seg)
	seg.global_position = (a + b) * 0.5
	seg.look_at(b + Vector3(0, 0.0001, 0), Vector3.UP)
	var h := 0.62
	var belt := Vis.box(seg, Vector3(0.52, 0.05, l + 0.5), Vector3(0, h, 0), Vis.belt_material())
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var wood := Vis.wood_material(false)
	Vis.box(seg, Vector3(0.06, 0.14, l + 0.5), Vector3(0.3, h + 0.04, 0), wood)
	Vis.box(seg, Vector3(0.06, 0.14, l + 0.5), Vector3(-0.3, h + 0.04, 0), wood)
	var n := int(l / 1.6) + 1
	for i in range(n + 1):
		var z := -l * 0.5 + l * float(i) / float(n)
		Vis.box(seg, Vector3(0.06, h, 0.06), Vector3(0.28, h * 0.5, z), wood)
		Vis.box(seg, Vector3(0.06, h, 0.06), Vector3(-0.28, h * 0.5, z), wood)
		Vis.cyl(seg, 0.05, 0.05, 0.56, Vector3(0, h - 0.04, z), Vis.mat(Color(0.3, 0.29, 0.28), 0.5, 0.6), Vector3(0, 0, PI * 0.5), 8)


func _build_collector(at: Vector3) -> void:
	_collector = Node3D.new()
	add_child(_collector)
	_collector.global_position = at
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	Vis.box(_collector, Vector3(1.0, 0.7, 1.0), Vector3(0, 0.35, 0), light)
	Vis.box(_collector, Vector3(1.1, 0.08, 1.1), Vector3(0, 0.72, 0), wood)
	Vis.cyl(_collector, 0.08, 0.1, 1.4, Vector3(0, 1.4, 0), wood)
	_arm = Node3D.new()
	_arm.position = Vector3(0, 2.05, 0)
	_collector.add_child(_arm)
	Vis.box(_arm, Vector3(2.4, 0.08, 0.08), Vector3(-0.9, 0, 0), wood)
	Vis.box(_arm, Vector3(0.04, 0.9, 0.04), Vector3(-2.0, -0.45, 0), Vis.mat(Color(0.75, 0.66, 0.48), 1.0))
	Vis.box(_arm, Vector3(0.36, 0.06, 0.28), Vector3(-2.0, -0.92, 0), light)
	Vis.label(_collector, "TOPLAYICI", Vector3(0, 2.3, 0), "station", 12.0)


func _process(delta: float) -> void:
	if level <= 0 or path.size() < 2 or site == null:
		return
	if site.complete:
		return
	var yard: DryingYard = world.get("yard")
	_arm.rotation.y = sin(Time.get_ticks_msec() * 0.0015) * 0.6
	_timer -= delta
	status = ""
	if _timer <= 0.0:
		_timer = pick_interval()
		var need := site.remaining_need(0) - items.size()
		if need <= 0:
			status = "Proje için tuğla yeterli"
		elif items.size() >= int(total_len / 0.6):
			status = "Bant dolu"
		else:
			var si := yard.take_one_dry()
			if si >= 0:
				var from := yard.slot_world(si)
				var mi := MeshInstance3D.new()
				mi.mesh = Vis.brick_mesh()
				mi.material_override = _brick_mat
				mi.top_level = true
				add_child(mi)
				mi.global_position = from
				var it := {"d": -1.0, "mi": mi}
				items.append(it)
				var to := path[0] + Vector3(0, 0.75, 0)
				var tw := mi.create_tween()
				tw.tween_property(mi, "global_position", to + Vector3(0, 0.5, 0), 0.3)
				tw.tween_property(mi, "global_position", to, 0.15)
				var start_belt := func(): it["d"] = 0.0
				tw.tween_callback(start_belt)
			else:
				status = "Kuru tuğla bekliyor"
	var spd := speed()
	var arrived: Array = []
	for it in items:
		var d: float = it["d"]
		if d < 0.0:
			continue
		# önündekine çarpmasın
		d += spd * delta
		it["d"] = d
		if d >= total_len:
			arrived.append(it)
			continue
		var mi: MeshInstance3D = it["mi"]
		var p := _point_at(d)
		mi.global_position = p + Vector3(0, 0.75, 0)
		mi.rotation.y = _yaw_at(d)
	for it in arrived:
		items.erase(it)
		var mi2: MeshInstance3D = it["mi"]
		var land := func(): site.receive_direct(0, 1)
		Interactable.fly_brick(get_tree().current_scene, mi2.global_position, site.pile_top_world(), _brick_mat, 0.3, 0.0, 0.0, land, 0.3)
		mi2.queue_free()
		Sfx.play("clack", mi2.global_position, -10.0)


func _point_at(d: float) -> Vector3:
	var acc := 0.0
	for i in range(seg_len.size()):
		if d <= acc + seg_len[i]:
			return path[i].lerp(path[i + 1], (d - acc) / maxf(seg_len[i], 0.001))
		acc += seg_len[i]
	return path[path.size() - 1]


func _yaw_at(d: float) -> float:
	var acc := 0.0
	for i in range(seg_len.size()):
		if d <= acc + seg_len[i]:
			var v := path[i + 1] - path[i]
			return atan2(v.x, v.z) + PI * 0.5
		acc += seg_len[i]
	return 0.0
