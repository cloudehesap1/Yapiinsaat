class_name AutomationSystem
extends Node3D
## Kütük silindirli taşıma hattı (Orta Çağ ahşap teknolojisi). Ahşap kirişlerden bir
## yatak, üzerinde dönen kütük silindirler ve bunları taşıyan ayaklar. Kerpiçler
## silindirlerin üstünde gerçekten ilerleyerek evin stok yığınına ulaşır.
## Seviye 1: yükleme sehpası + hat (kuru kerpiç sehpaya konur, hat taşır)
## Seviye 2: daha hızlı · Seviye 3: daha çok kerpiç aynı anda (kapasite ×2)
## Seviye 4: kurutma alanına toplayıcı kol ve hattın uzatılması (tam otomatik)

const H := 0.6
const PLATFORM_POS := Vector3(6.6, 0, -0.4)
const COLLECTOR_POS := Vector3(6.6, 0, 2.2)

var world: Node
var level := 0
var site: ConstructionSite = null
var path := PackedVector3Array()
var seg_len := PackedFloat32Array()
var total_len := 0.0
var items: Array = []    # [{d, mi}]
var platform: LinePlatform
var _belts: Node3D
var _collector: Node3D
var _arm: Node3D
var _timer := 0.0
var _launch_t := 0.0
var _sound: AudioStreamPlayer3D
var _brick_mat: Material
var _roller_mat: ShaderMaterial
var status := ""

const ROLLER_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform float spin = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float ang = atan(lp.z, lp.x) + TIME * spin;
	float g = texture(noise_a, vec2(lp.y * 0.6, ang * 0.25)).r;
	float rings = sin(g * 30.0) * 0.5 + 0.5;
	float knot = smoothstep(0.92, 1.0, sin(ang * 2.0)) * 0.6;
	vec3 c = mix(vec3(0.30, 0.20, 0.12), vec3(0.55, 0.40, 0.25), rings * 0.7 + g * 0.3);
	c = mix(c, vec3(0.2, 0.13, 0.08), knot);
	ALBEDO = c;
	ROUGHNESS = 0.8;
}
"""


func _ready() -> void:
	_belts = Node3D.new()
	add_child(_belts)
	_brick_mat = Vis.brick_material(false, 1.0)
	var sh := Shader.new()
	sh.code = ROLLER_SHADER
	_roller_mat = ShaderMaterial.new()
	_roller_mat.shader = sh
	_roller_mat.set_shader_parameter("noise_a", Vis.noise_tex(5, 0.03))
	_sound = AudioStreamPlayer3D.new()
	_sound.unit_size = 4.0
	_sound.volume_db = -15.0
	add_child(_sound)
	platform = LinePlatform.new()
	platform.line = self
	platform.position = PLATFORM_POS
	add_child(platform)
	platform.visible = false


func speed() -> float:
	return (1.0 if level <= 1 else 1.75) * Game.auto_eff()


func launch_interval() -> float:
	return (1.0 if level < 2 else 0.5) / Game.auto_eff()


func max_in_flight() -> int:
	return int(total_len / (0.9 if level < 2 else 0.55))


func pick_interval() -> float:
	return 0.9 / Game.auto_eff()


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
	var on := level > 0 and site != null and not site.complete
	platform.visible = on
	if on:
		if not platform.is_in_group("interactables"):
			platform.add_to_group("interactables")
	else:
		platform.remove_from_group("interactables")
	if not on:
		path = PackedVector3Array()
		if _sound.playing:
			_sound.stop()
		return
	var end := site.pile_top_world()
	end = Vector3(end.x + 0.9, 0, end.z + 0.2)
	var lane_x := PLATFORM_POS.x
	var pts: Array[Vector3] = []
	if level >= 3:
		pts.append(COLLECTOR_POS)
	pts.append(PLATFORM_POS + Vector3(0, 0, -0.9))
	pts.append(Vector3(lane_x, 0, end.z + 1.6))
	pts.append(Vector3(end.x, 0, end.z + 1.6))
	pts.append(end)
	path = PackedVector3Array(pts)
	seg_len = PackedFloat32Array()
	total_len = 0.0
	for i in range(path.size() - 1):
		var l := path[i].distance_to(path[i + 1])
		seg_len.append(l)
		total_len += l
		_build_segment(path[i], path[i + 1])
	if level >= 3:
		_build_collector(COLLECTOR_POS)
	_roller_mat.set_shader_parameter("spin", -speed() / 0.07)
	if not Sfx.muted:
		_sound.stream = Sfx.streams.get("roller")
		_sound.global_position = PLATFORM_POS
		_sound.play()


func _build_segment(a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b)
	if l < 0.05:
		return
	var seg := Node3D.new()
	_belts.add_child(seg)
	seg.global_position = (a + b) * 0.5
	seg.look_at(b + Vector3(0, 0.0001, 0), Vector3.UP)
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var ext := l + 0.5
	# yan kirişler
	Vis.box(seg, Vector3(0.1, 0.16, ext), Vector3(0.36, H, 0), wood)
	Vis.box(seg, Vector3(0.1, 0.16, ext), Vector3(-0.36, H, 0), wood)
	# kütük silindirler (dönen)
	var n := int(ext / 0.34)
	for i in range(n + 1):
		var z := -ext * 0.5 + ext * float(i) / float(maxi(n, 1))
		var r := Vis.cyl(seg, 0.07, 0.07, 0.64, Vector3(0, H + 0.02, z), _roller_mat, Vector3(0, 0, PI * 0.5), 10)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# ayaklar ve çapraz destekler
	var legs := int(l / 1.6) + 1
	for i in range(legs + 1):
		var z2 := -l * 0.5 + l * float(i) / float(legs)
		Vis.box(seg, Vector3(0.09, H, 0.09), Vector3(0.34, H * 0.5, z2), light)
		Vis.box(seg, Vector3(0.09, H, 0.09), Vector3(-0.34, H * 0.5, z2), light)
		Vis.box(seg, Vector3(0.68, 0.06, 0.06), Vector3(0, 0.16, z2), wood)
		Vis.box(seg, Vector3(0.06, 0.06, 0.8), Vector3(0.34, H * 0.45, z2), wood, Vector3(0.6, 0, 0))


func _build_collector(at: Vector3) -> void:
	_collector = Node3D.new()
	add_child(_collector)
	_collector.global_position = at
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	Vis.box(_collector, Vector3(1.0, 0.5, 1.0), Vector3(0.6, 0.25, 0), light)
	Vis.cyl(_collector, 0.09, 0.11, 2.0, Vector3(0.6, 1.25, 0), wood)
	_arm = Node3D.new()
	_arm.position = Vector3(0.6, 2.25, 0)
	_collector.add_child(_arm)
	Vis.box(_arm, Vector3(2.6, 0.09, 0.09), Vector3(-1.0, 0, 0), wood)
	Vis.box(_arm, Vector3(0.6, 0.06, 0.06), Vector3(0.5, -0.1, 0), wood, Vector3(0, 0, -0.4))
	Vis.sphere(_arm, 0.2, Vector3(0.75, -0.25, 0), Vis.mat(Color(0.5, 0.47, 0.42), 0.95), Vector3.ONE, 8)
	Vis.box(_arm, Vector3(0.03, 0.9, 0.03), Vector3(-2.2, -0.45, 0), Vis.mat(Color(0.75, 0.66, 0.48), 1.0))
	Vis.box(_arm, Vector3(0.4, 0.06, 0.3), Vector3(-2.2, -0.92, 0), light)
	Vis.label(_collector, "TOPLAYICI KOL", Vector3(0.6, 2.6, 0), "station", 12.0)


func _process(delta: float) -> void:
	if level <= 0 or path.size() < 2 or site == null:
		return
	if site.complete:
		return
	status = ""
	var room := site.remaining_need(0) - items.size()
	# toplayıcı kol (seviye 4): kuruyan kerpiçleri kurutma alanından hatta koyar
	if level >= 3 and _arm != null:
		_arm.rotation.y = sin(Time.get_ticks_msec() * 0.0015) * 0.55
		_timer -= delta
		if _timer <= 0.0:
			_timer = pick_interval()
			if room - platform.queue > 0 and items.size() < max_in_flight():
				var yard: DryingYard = world.get("yard")
				var si := yard.take_one_dry()
				if si >= 0:
					var from := yard.slot_world(si)
					var land := func(): _spawn_item(0.0)
					Interactable.fly_brick(get_tree().current_scene, from, path[0] + Vector3(0, H + 0.2, 0), _brick_mat, 0.45, 0.0, 0.0, land, 0.8)
	# sehpadan hatta
	_launch_t -= delta
	if _launch_t <= 0.0 and platform.queue > 0:
		if room <= 0:
			status = "Ev için kerpiç tamam"
		elif items.size() >= max_in_flight():
			status = "Hat dolu"
		else:
			_launch_t = launch_interval()
			platform.add_queue(-1)
			_spawn_item(_platform_d())
	var spd := speed()
	var arrived: Array = []
	for it in items:
		var d: float = it["d"]
		d += spd * delta
		it["d"] = d
		if d >= total_len:
			arrived.append(it)
			continue
		var mi2: MeshInstance3D = it["mi"]
		mi2.global_position = _point_at(d) + Vector3(0, H + 0.19, 0)
		mi2.rotation.y = _yaw_at(d)
	for it in arrived:
		items.erase(it)
		var mi3: MeshInstance3D = it["mi"]
		var landf := func(): site.receive_direct(0, 1)
		Interactable.fly_brick(get_tree().current_scene, mi3.global_position, site.pile_top_world(), _brick_mat, 0.3, 0.0, 0.0, landf, 0.3)
		mi3.queue_free()
		Sfx.play("clack", mi3.global_position, -10.0)
	if status == "" and platform.queue <= 0 and items.is_empty():
		status = "Sehpada kerpiç yok"


func _spawn_item(d0: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Vis.brick_mesh()
	mi.material_override = _brick_mat
	mi.top_level = true
	add_child(mi)
	mi.global_position = _point_at(d0) + Vector3(0, H + 0.19, 0)
	items.append({"d": d0, "mi": mi})


## Sehpanın hat üzerindeki konumu (seviye 4'te hat toplayıcıdan başlar)
func _platform_d() -> float:
	return seg_len[0] if level >= 3 else 0.0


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


func serialize() -> Dictionary:
	# hatta olanlar sehpaya geri sayılır (kayıpsız)
	return {"q": platform.queue + items.size()}


func deserialize(d: Dictionary) -> void:
	platform.queue = clampi(int(d.get("q", 0)), 0, LinePlatform.MAX_Q)
	platform.refresh()


## Hattın yükleme sehpası: kuru kerpiç elden veya arabadan buraya konur.
class LinePlatform extends Interactable:
	const MAX_Q := 60
	var line: AutomationSystem
	var queue := 0
	var _stack: Node3D

	func _ready() -> void:
		radius = 1.6
		title = "Hat Sehpası"
		var wood := Vis.wood_material(false)
		var light := Vis.wood_material(true)
		Vis.box(self, Vector3(1.4, 0.08, 1.0), Vector3(-0.9, 0.62, 0), light)
		for x in [-1.5, -0.3]:
			for z in [-0.4, 0.4]:
				Vis.box(self, Vector3(0.08, 0.62, 0.08), Vector3(x, 0.31, z), wood)
		_stack = Node3D.new()
		add_child(_stack)
		Vis.label(self, "SİLİNDİRLİ HAT", Vector3(-0.9, 1.5, 0))
		remove_from_group("interactables")
		refresh()

	func add_queue(n: int) -> void:
		queue = clampi(queue + n, 0, MAX_Q)
		refresh()

	func refresh() -> void:
		if _stack == null:
			return
		for c in _stack.get_children():
			c.queue_free()
		var mesh := Vis.brick_mesh()
		var m := Vis.brick_material(false, 1.0)
		for i in range(mini(queue, 12)):
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = m
			mi.position = Vector3(-0.9 + ((i % 2) - 0.5) * 0.52, 0.76 + (i / 4) * 0.2, (((i / 2) % 2) - 0.5) * 0.27)
			_stack.add_child(mi)

	func _room() -> int:
		if line == null or line.site == null:
			return 0
		return mini(MAX_Q - queue, line.site.remaining_need(0) - queue - line.items.size())

	func get_action(a: Actor) -> Dictionary:
		if not visible:
			return {}
		if a.cart != null:
			if a.cart.load_count <= 0:
				return {}
			if _room() <= 0:
				return {"id": "unload", "label": "Arabayı Hatta Boşalt", "enabled": false, "reason": "Hat dolu ya da ev için kerpiç tamam"}
			return {"id": "unload", "label": "Arabayı Hatta Boşalt (%d)" % a.cart.load_count, "enabled": true}
		if a.inv.kind == BrickInventory.Kind.DRY:
			if _room() <= 0:
				return {"id": "load", "label": "Hatta Yükle", "enabled": false, "reason": "Hat dolu ya da ev için kerpiç tamam"}
			return {"id": "load", "label": "Hatta Yükle (%d)" % a.inv.count, "enabled": true}
		return {"id": "load", "label": "Hatta Yükle", "enabled": false, "reason": "Kuru kerpiçleri buraya koy — hat eve taşır"}

	func do_action(a: Actor, id: String) -> void:
		a.face_point(global_position + Vector3(-0.9, 0, 0))
		if id == "load":
			var c := func():
				var k := mini(a.inv.count, _room())
				a.inv.take(k)
				add_queue(k)
				Sfx.play("brick_down", global_position, -4.0)
			a.start_action("put_down", 0.5, c)
		elif id == "unload":
			var cart := a.cart
			var c2 := func():
				var k := mini(cart.load_count, _room())
				cart.set_load(cart.load_count - k)
				add_queue(k)
				Sfx.play("brick_down", global_position, -4.0)
			a.start_action("put_down", 0.5, c2)

	func work_point(from: Vector3) -> Vector3:
		return global_position + Vector3(-0.9, 0, 1.1)
