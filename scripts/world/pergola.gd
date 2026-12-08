class_name Pergola
extends Node3D
## Çamur haznesinin üstündeki çardak: dört kütük direk, köşe payandaları, ip bağlı
## ana kirişler, mertekler ve kamış hasır örtü. Hazneyi güneşten korur.
## Örtü, usta altındayken ya da kamerayla usta arasına girince noktalı geçişle
## saydamlaşır (oyuncu hep görünür); gölge ayrı tutulur ve yerde kalır.

const HALF := 1.95       # direklerin merkeze uzaklığı
const TOP := 2.55        # ana kiriş yüksekliği
const ROOF_Y := 2.78

var _fade_mats: Array[ShaderMaterial] = []
var _fade := 0.0
var fade_enabled := true


func _ready() -> void:
	var wood := Vis.wood_material(false)
	var rope := Vis.mat(Color(0.62, 0.52, 0.36), 1.0)
	var stone := Vis.mat(Color(0.5, 0.45, 0.39), 0.95)
	var corners := [Vector3(-HALF, 0, -HALF), Vector3(HALF, 0, -HALF), Vector3(-HALF, 0, HALF), Vector3(HALF, 0, HALF)]
	var body := StaticBody3D.new()
	body.collision_layer = 4
	add_child(body)
	for c in corners:
		var p: Vector3 = c
		# taş ayak + hafif konik kütük direk
		Vis.sphere(self, 0.2, p + Vector3(0, 0.04, 0), stone, Vector3(1.0, 0.4, 1.0), 8)
		Vis.cyl(self, 0.075, 0.09, TOP + 0.06, p + Vector3(0, (TOP + 0.06) * 0.5, 0), wood, Vector3.ZERO, 9)
		Vis.cyl(self, 0.098, 0.098, 0.12, p + Vector3(0, TOP - 0.16, 0), rope, Vector3.ZERO, 9)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.11
		sh.height = TOP
		cs.shape = sh
		cs.position = p + Vector3(0, TOP * 0.5, 0)
		body.add_child(cs)
	# ---- örtü parçaları: görünür (saydamlaşabilen) + yalnız gölge kopyası
	var wf := Vis.fade_material("wood")
	var wl := Vis.fade_material("wood_light")
	var sf := Vis.fade_material("straw")
	_fade_mats = [wf, wl, sf]
	var parts: Array = []   # [tür, r veya boyut, konum, döndürme, malzeme]
	# ana kirişler (x boyunca), uçları taşar
	for z in [-HALF, HALF]:
		parts.append(["log", Vector2(0.085, HALF * 2.0 + 0.6), Vector3(0, TOP, z), Vector3(0, 0, PI * 0.5), wf])
	# köşe payandaları (direkten kirişe çapraz)
	for c in corners:
		var p: Vector3 = c
		var sx := -signf(p.x)
		parts.append(["log", Vector2(0.04, 0.78), p + Vector3(sx * 0.27, TOP - 0.3, 0), Vector3(0, 0, sx * deg_to_rad(-45.0)), wf])
	# mertekler (z boyunca)
	var n := 7
	for i in range(n):
		var x := -HALF + 2.0 * HALF * float(i) / float(n - 1)
		parts.append(["log", Vector2(0.05, HALF * 2.0 + 0.5), Vector3(x, TOP + 0.13, 0), Vector3(PI * 0.5, 0, 0), wl])
	# kamış hasır örtü + kenar bağları
	parts.append(["box", Vector3(HALF * 2.0 + 0.4, 0.035, HALF * 2.0 + 0.35), Vector3(0, ROOF_Y, 0), Vector3.ZERO, sf])
	for z in [-HALF - 0.16, HALF + 0.16]:
		parts.append(["log", Vector2(0.03, HALF * 2.0 + 0.4), Vector3(0, ROOF_Y + 0.025, z), Vector3(0, 0, PI * 0.5), wl])
	var vis := Node3D.new()
	add_child(vis)
	var shad := Node3D.new()
	add_child(shad)
	var plain := {wf: wood, wl: Vis.wood_material(true), sf: Vis.straw_material()}
	for p in parts:
		for pass_i in range(2):
			var parent: Node3D = vis if pass_i == 0 else shad
			var m: Material = p[4] if pass_i == 0 else plain[p[4]]
			var mi: MeshInstance3D
			if p[0] == "log":
				var d: Vector2 = p[1]
				mi = Vis.cyl(parent, d.x, d.x * 1.06, d.y, p[2], m, p[3], 8)
			else:
				mi = Vis.box(parent, p[1], p[2], m, p[3])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if pass_i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _process(delta: float) -> void:
	var want := 0.0
	if fade_enabled and Game.world != null and bool(Game.world.get("playing")):
		var pl: Node3D = Game.world.get("player")
		var cam := get_viewport().get_camera_3d()
		if pl != null and cam != null:
			want = 0.9 if occludes(cam.global_position, pl.global_position + Vector3(0, 1.1, 0)) else 0.0
	if absf(want - _fade) < 0.001:
		return
	_fade = move_toward(_fade, want, delta * 3.5)
	for m in _fade_mats:
		m.set_shader_parameter("fade", _fade)


## Kameradan ustaya giden çizgi örtüyü kesiyor mu (ya da usta tam altında mı)
func occludes(cam: Vector3, target: Vector3) -> bool:
	var lc := to_local(cam)
	var lt := to_local(target)
	var lim := HALF + 0.45
	if lc.y > ROOF_Y - 0.2 and absf(lt.x) < lim and absf(lt.z) < lim:
		return true
	if (lc.y - ROOF_Y) * (lt.y - ROOF_Y) >= 0.0:
		return false
	var t := (ROOF_Y - lc.y) / (lt.y - lc.y)
	var hit := lc.lerp(lt, t)
	return absf(hit.x) < lim and absf(hit.z) < lim


func fade_amount() -> float:
	return _fade
