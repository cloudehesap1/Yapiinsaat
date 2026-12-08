class_name MenuMudScene
extends Node3D
## Ana menü arka planı: yaşlı usta çamur haznesinin başında toprakla suyu karıştırıp
## çamur yapar. Döngü: çapayla karıştır → kovadan su dök → karıştır → tekneden toprak ekle.

var world: Node
var player: PlayerController
var pit: Node3D
var active := false

var _hoe: Node3D
var _hoe_handle: MeshInstance3D
var _hoe_blade: MeshInstance3D
var _bucket: Node3D
var _tray: Node3D
var _stream: MeshInstance3D
var _stream_mat: StandardMaterial3D
var _ground_props: Node3D
var _splash: CPUParticles3D
var _phase := 0
var _phase_t := 0.0
var _last_s := 0.0
var _stash_kind := 0
var _stash_count := 0
const SEQ := [["mix", 5.2], ["water", 1.3], ["mix", 5.2], ["soil", 1.3]]
const WATER := Color(0.42, 0.62, 0.7, 0.85)
const SOIL := Color(0.64, 0.5, 0.34)


func _ready() -> void:
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var metal := Vis.mat(Color(0.36, 0.35, 0.33), 0.5, 0.6)
	# çapa
	_hoe = Node3D.new()
	add_child(_hoe)
	_hoe_handle = Vis.cyl(_hoe, 0.022, 0.026, 1.0, Vector3.ZERO, light, Vector3.ZERO, 8)
	_hoe_blade = Vis.box(_hoe, Vector3(0.26, 0.2, 0.025), Vector3.ZERO, metal)
	# su kovası
	_bucket = Node3D.new()
	add_child(_bucket)
	Vis.cyl(_bucket, 0.17, 0.14, 0.3, Vector3(0, 0.15, 0), wood, Vector3.ZERO, 14)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.3, 0.5, 0.58)
	wm.roughness = 0.05
	wm.metallic_specular = 0.9
	Vis.cyl(_bucket, 0.155, 0.155, 0.02, Vector3(0, 0.27, 0), wm, Vector3.ZERO, 14)
	Vis.box(_bucket, Vector3(0.36, 0.02, 0.02), Vector3(0, 0.34, 0), metal)
	# toprak teknesi
	_tray = Node3D.new()
	add_child(_tray)
	Vis.box(_tray, Vector3(0.56, 0.04, 0.42), Vector3(0, 0.02, 0), light)
	Vis.box(_tray, Vector3(0.56, 0.1, 0.03), Vector3(0, 0.07, 0.2), light)
	Vis.box(_tray, Vector3(0.56, 0.1, 0.03), Vector3(0, 0.07, -0.2), light)
	Vis.box(_tray, Vector3(0.03, 0.1, 0.42), Vector3(0.27, 0.07, 0), light)
	Vis.box(_tray, Vector3(0.03, 0.1, 0.42), Vector3(-0.27, 0.07, 0), light)
	Vis.sphere(_tray, 0.22, Vector3(0, 0.07, 0), Vis.mat(SOIL, 1.0), Vector3(1.1, 0.5, 0.8), 12)
	# dökülen su/toprak akışı
	_stream = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.05
	cm.height = 1.0
	cm.radial_segments = 8
	_stream.mesh = cm
	_stream_mat = StandardMaterial3D.new()
	_stream_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stream_mat.roughness = 0.1
	_stream.material_override = _stream_mat
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	# çamur sıçraması
	_splash = CPUParticles3D.new()
	_splash.emitting = false
	_splash.one_shot = true
	_splash.amount = 14
	_splash.lifetime = 0.6
	_splash.explosiveness = 0.95
	_splash.direction = Vector3(0, 1, 0)
	_splash.spread = 55.0
	_splash.initial_velocity_min = 1.0
	_splash.initial_velocity_max = 2.2
	_splash.gravity = Vector3(0, -9.0, 0)
	_splash.scale_amount_min = 0.025
	_splash.scale_amount_max = 0.06
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	_splash.mesh = sm
	var spm := StandardMaterial3D.new()
	spm.albedo_color = Color(0.3, 0.2, 0.13)
	spm.roughness = 0.2
	_splash.material_override = spm
	add_child(_splash)
	# haznenin yanında toprak yığını ve su kovası (yalnızca menü sahnesinde)
	_ground_props = Node3D.new()
	add_child(_ground_props)
	_set_all_visible(false)


func _set_all_visible(v: bool) -> void:
	_hoe.visible = v
	_bucket.visible = false
	_tray.visible = false
	_stream.visible = false
	_ground_props.visible = v


func start() -> void:
	player = world.get("player")
	pit = world.get("mud_pit")
	active = true
	# elde yük varsa menü boyunca gizle
	_stash_kind = player.inv.kind
	_stash_count = player.inv.count
	player.inv.clear()
	var pp := pit.global_position
	# usta haznenin doğu kenarında, hazneye dönük
	player.global_position = pp + Vector3(1.62, 0, 0.15)
	player.velocity = Vector3.ZERO
	player.face_point(pp + Vector3(0, 0, 0.15))
	player.anim.set_process(false)
	player.rig.anim_player.speed_scale = 1.0
	player.rig.anim_player.play("mix_mud", 0.3)
	if pit.has_method("set_menu_preview"):
		pit.call("set_menu_preview", true)
	_phase = 0
	_phase_t = 0.0
	_set_all_visible(true)


func stop() -> void:
	if not active:
		return
	active = false
	_set_all_visible(false)
	if pit != null and pit.has_method("set_menu_preview"):
		pit.call("set_menu_preview", false)
	player.anim.set_process(true)
	player.rig.anim_player.play("idle", 0.3)
	player.anim.state = "idle"
	if _stash_kind != BrickInventory.Kind.NONE and _stash_count > 0:
		player.inv.set_load(_stash_kind, _stash_count)


func _build_ground_props(pp: Vector3) -> void:
	for c in _ground_props.get_children():
		c.queue_free()
	var soil := Vis.mat(SOIL, 1.0)
	var soil2 := Vis.mat(SOIL.darkened(0.12), 1.0)
	var base := pp + Vector3(1.75, 0, 1.25)
	Vis.sphere(_ground_props, 0.5, base + Vector3(0, 0.08, 0), soil, Vector3(1.2, 0.48, 1.0), 14)
	Vis.sphere(_ground_props, 0.3, base + Vector3(0.35, 0.05, -0.25), soil2, Vector3(1.0, 0.45, 1.1), 10)
	var wood := Vis.wood_material(false)
	var kb := pp + Vector3(2.05, 0, -0.85)
	Vis.cyl(_ground_props, 0.2, 0.17, 0.36, kb + Vector3(0, 0.18, 0), wood, Vector3.ZERO, 14)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.3, 0.5, 0.58)
	wm.roughness = 0.05
	Vis.cyl(_ground_props, 0.185, 0.185, 0.02, kb + Vector3(0, 0.33, 0), wm, Vector3.ZERO, 14)


func _process(delta: float) -> void:
	if not active or player == null or not player.rig.ok:
		return
	_phase_t += delta
	var cur: Array = SEQ[_phase]
	if _phase_t >= float(cur[1]):
		_phase = (_phase + 1) % SEQ.size()
		_phase_t = 0.0
		cur = SEQ[_phase]
		var ap := player.rig.anim_player
		if cur[0] == "mix":
			ap.play("mix_mud", 0.3)
		else:
			ap.play("pour_mud", 0.25)
			ap.seek(0.0, true)
	var hands := player.rig.hands_mid_world()
	var b := player.global_transform.basis.orthonormalized()
	var fwd := -b.z
	var mode: String = cur[0]
	_hoe.visible = mode == "mix"
	_bucket.visible = mode == "water"
	_tray.visible = mode == "soil"
	_stream.visible = false
	if mode == "mix":
		_place_hoe(hands, fwd)
		# her çekişte çamur sıçrar
		var s := sin(player.rig.anim_player.current_animation_position / 2.0 * TAU)
		if signf(s) != signf(_last_s) and s > 0.0:
			_splash.global_position = _hoe_blade.global_position + Vector3(0, 0.05, 0)
			_splash.restart()
			Sfx.play("squelch", _splash.global_position, -14.0, 0.25)
			pit.call("_ripple")
		_last_s = s
	else:
		var t := _phase_t
		var tilt := smoothstep(0.25, 0.55, t) * (1.0 - smoothstep(1.0, 1.25, t))
		var held: Node3D = _bucket if mode == "water" else _tray
		var hb := Basis(b.x, deg_to_rad(-72.0) * tilt) * b
		held.global_transform = Transform3D(hb, hands + Vector3(0, -0.06, 0))
		if tilt > 0.45:
			var lip := hands + fwd * 0.2 + Vector3(0, 0.05, 0)
			var hit := Vector3(lip.x, 0.26, lip.z) + fwd * 0.12
			_set_stream(lip, hit, WATER if mode == "water" else SOIL)
			if _phase_t < 0.62 and _phase_t + delta >= 0.55:
				Sfx.play("pour" if mode == "water" else "splat", hit, -10.0)


func _place_hoe(hands: Vector3, fwd: Vector3) -> void:
	var blade_pt := hands + fwd * 0.8
	blade_pt.y = 0.3
	var dir := (blade_pt - hands).normalized()
	var start := hands - dir * 0.3
	var length := start.distance_to(blade_pt)
	var x := dir.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(dir).normalized()
	_hoe_handle.global_transform = Transform3D(Basis(x, dir * length, z), (start + blade_pt) * 0.5)
	# bıçak sapın ucunda, sapa dik
	_hoe_blade.global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), blade_pt + Vector3(0, 0.06, 0))


func _set_stream(a: Vector3, bpt: Vector3, col: Color) -> void:
	var d := bpt - a
	var l := d.length()
	if l < 0.05:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	_stream.global_transform = Transform3D(Basis(x, y * l, z), (a + bpt) * 0.5)
	_stream_mat.albedo_color = col
	_stream.visible = true
