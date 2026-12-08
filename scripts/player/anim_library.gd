class_name AnimLibrary
extends RefCounted
## Mixamo iskeleti (mixamorig) için prosedürel animasyon kütüphanesi.
## Verilen FBX'te hiç animasyon klibi bulunmadığı için tüm klipler bu iskeletin
## gerçek kemiklerine, kemik dinlenme (rest) pozlarından hesaplanarak üretilir.
##
## Pozlar "karakter uzayında" tanımlanır: +Z ileri, +Y yukarı, +X karakterin solu.
## Her kemik için verilen dönüş (derece, Rx*Ry*Rz) kemiğin T-poz yönelimine göre
## uygulanır ve kemiğin yerel dönüşüne çevrilir:  local = rest_local * (G^-1 * D * G)
## Her anahtar karede ileri kinematik (FK) çalıştırılır; kalçanın yüksekliği,
## ayaklar zemine tam basacak şekilde otomatik hesaplanır (ayak kayması/zemine
## gömülme olmaz). Lokomotion kliplerinde basan ayağın geriye kayma hızı ölçülür
## ve oyunda animasyon hızı gerçek yürüme hızına eşitlenir.

const BONE_KEYS := [
	"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
	"LeftHandIndex1", "LeftHandIndex2", "LeftHandIndex3", "LeftHandThumb1", "LeftHandThumb2",
	"RightHandIndex1", "RightHandIndex2", "RightHandIndex3", "RightHandThumb1", "RightHandThumb2",
]

var skel: Skeleton3D
var anim_root: Node
var idx := {}            # kısa ad -> kemik indeksi
var track_path := {}     # kısa ad -> NodePath
var rest_local := {}     # indeks -> Transform3D
var rest_global := {}    # indeks -> Transform3D (iskelet uzayı)
var parent_of := {}      # indeks -> ebeveyn indeksi
var order: Array[int] = []   # ebeveynden çocuğa sıralı kemikler
var char_to_skel := Basis()  # karakter uzayı -> iskelet uzayı dönüşü (yalnız yönelim)
var skel_to_char := Basis()
var up_s := Vector3.UP
var fwd_s := Vector3.BACK
var left_s := Vector3.RIGHT
var rest_contact := {}   # indeks -> rest yüksekliği (iskelet uzayı)
var ground_speed := {}   # klip adı -> basan ayağın hızı (iskelet birimi / sn)
var missing: Array[String] = []
var key_of := {}         # kemik indeksi -> kısa ad
var library := AnimationLibrary.new()


func setup(skeleton: Skeleton3D, root_for_tracks: Node, model_root: Node3D) -> bool:
	skel = skeleton
	anim_root = root_for_tracks
	for k in BONE_KEYS:
		var bi := _find_bone(k)
		if bi < 0:
			missing.append(k)
			continue
		idx[k] = bi
		key_of[bi] = k
		var bone_name := skel.get_bone_name(bi)
		track_path[k] = NodePath(str(anim_root.get_path_to(skel)) + ":" + bone_name)
	if not idx.has("Hips") or not idx.has("LeftUpLeg") or not idx.has("RightUpLeg"):
		push_error("AnimLibrary: Mixamo kemikleri bulunamadı: %s" % str(missing))
		return false
	# Yalnızca kullanılan kemikler ve ataları için sıralı liste
	var needed := {}
	for k in idx.keys():
		var b: int = idx[k]
		while b >= 0:
			needed[b] = true
			b = skel.get_bone_parent(b)
	for b in range(skel.get_bone_count()):
		if needed.has(b):
			order.append(b)  # Godot iskeletinde ebeveyn her zaman çocuktan önce gelir
			parent_of[b] = skel.get_bone_parent(b)
			rest_local[b] = skel.get_bone_rest(b)
			rest_global[b] = skel.get_bone_global_rest(b)
	# İskelet uzayı ile karakter (model kökü) uzayı arasındaki yönelim
	var rel: Transform3D = model_root.global_transform.affine_inverse() * skel.global_transform
	skel_to_char = rel.basis.orthonormalized()
	char_to_skel = skel_to_char.inverse()
	up_s = (char_to_skel * Vector3.UP).normalized()
	fwd_s = (char_to_skel * Vector3.BACK).normalized()
	left_s = (char_to_skel * Vector3.RIGHT).normalized()
	for k in ["LeftFoot", "RightFoot", "LeftToeBase", "RightToeBase"]:
		if idx.has(k):
			rest_contact[idx[k]] = (rest_global[idx[k]] as Transform3D).origin.dot(up_s)
	_build_all()
	# Kullanıcının verdiği gerçek Mixamo koşu klipleri (varsa prosedürel klibin yerine geçer)
	if import_clip("run", "res://assets/character/anims/run.fbx"):
		_alias("sprint", "run")
	import_clip("carry_run", "res://assets/character/anims/carry_run.fbx")
	return true


var imported: Array[String] = []


func _alias(dst: String, src: String) -> void:
	if library.has_animation(dst):
		library.remove_animation(dst)
	library.add_animation(dst, library.get_animation(src))
	if ground_speed.has(src):
		ground_speed[dst] = ground_speed[src]


static func _short(n: String) -> String:
	var c := n.rfind(":")
	if c >= 0:
		n = n.substr(c + 1)
	var i := n.to_lower().find("mixamorig")
	if i >= 0:
		n = n.substr(i + 9)
		while n.length() > 0 and (n[0] == "_" or n[0] == ":" or n[0].is_valid_int()):
			n = n.substr(1)
	return n


static func _find_node_of(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for ch in n.get_children():
		var r := _find_node_of(ch, cls)
		if r != null:
			return r
	return null


static func _xf_to(root: Node, n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Mixamo FBX klibini bu iskelete aktarır. Dönüşler dinlenme pozuna göre
## (hedef = hedef_dinlenme · kaynak_dinlenme⁻¹ · kaynak) taşınır; kalçanın ileri
## kayması (kök hareketi) çıkarılır, salınımı boy oranında korunur. Kök hareketinin
## hızı, oyundaki gerçek hızla animasyon hızını eşlemek için saklanır.
func import_clip(clip_name: String, path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var ps := load(path) as PackedScene
	if ps == null:
		return false
	var inst := ps.instantiate()
	var ap := _find_node_of(inst, "AnimationPlayer") as AnimationPlayer
	var sk := _find_node_of(inst, "Skeleton3D") as Skeleton3D
	if ap == null or sk == null:
		inst.free()
		return false
	var src: Animation = null
	for ln in ap.get_animation_list():
		if str(ln) != "RESET":
			src = ap.get_animation(ln)
			break
	if src == null or src.length <= 0.05:
		inst.free()
		return false
	var src_idx := {}
	for b in range(sk.get_bone_count()):
		src_idx[_short(sk.get_bone_name(b))] = b
	var src_xf := _xf_to(inst, sk)
	var anim := Animation.new()
	anim.length = src.length
	anim.loop_mode = Animation.LOOP_LINEAR
	var ok_rot := 0
	var speed := 0.0
	for t in range(src.get_track_count()):
		var ty := src.track_get_type(t)
		if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
			continue
		var np := src.track_get_path(t)
		var bn := _short(str(np.get_concatenated_subnames()))
		if not idx.has(bn) or not src_idx.has(bn):
			continue
		var tb: int = idx[bn]
		var sb: int = src_idx[bn]
		var kc := src.track_get_key_count(t)
		if kc == 0:
			continue
		var s_rest := sk.get_bone_rest(sb)
		var t_rest: Transform3D = rest_local[tb]
		if ty == Animation.TYPE_ROTATION_3D:
			var nt := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(nt, track_path[bn])
			anim.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
			var sq_inv := s_rest.basis.get_rotation_quaternion().inverse()
			var tq := t_rest.basis.get_rotation_quaternion()
			for k in range(kc):
				var q: Quaternion = src.track_get_key_value(t, k)
				anim.rotation_track_insert_key(nt, src.track_get_key_time(t, k), (tq * (sq_inv * q)).normalized())
			ok_rot += 1
		elif bn == "Hips":
			# kalça: kaynak iskelet uzayı → karakter uzayı → hedef iskelet uzayı
			var sp := sk.get_bone_parent(sb)
			var pb := sk.get_bone_global_rest(sp).basis if sp >= 0 else Basis()
			var to_char := src_xf.basis * pb
			var p0: Vector3 = src.track_get_key_value(t, 0)
			var p1: Vector3 = src.track_get_key_value(t, kc - 1)
			var t0 := src.track_get_key_time(t, 0)
			var t1 := src.track_get_key_time(t, kc - 1)
			var drift_c := to_char * ((p1 - p0) / maxf(t1 - t0, 0.001))
			drift_c.y = 0.0
			var h_s := (src_xf * sk.get_bone_global_rest(sb).origin).y
			var h_t := (rest_global[tb] as Transform3D).origin.dot(up_s)
			var r := h_t / h_s if absf(h_s) > 0.0001 else 1.0
			var base_c := to_char * s_rest.origin
			var nt2 := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(nt2, track_path["Hips"])
			anim.track_set_interpolation_type(nt2, Animation.INTERPOLATION_LINEAR)
			for k in range(kc):
				var tk := src.track_get_key_time(t, k)
				var pc := to_char * (src.track_get_key_value(t, k) as Vector3) - drift_c * (tk - t0)
				var off_c := pc - base_c
				off_c.x = 0.0
				off_c.z = 0.0
				var off_s := (char_to_skel * off_c) * r
				anim.position_track_insert_key(nt2, tk, t_rest.origin + _hips_local_offset(off_s))
			speed = drift_c.length() * r
	inst.free()
	if ok_rot < 8:
		return false
	if library.has_animation(clip_name):
		library.remove_animation(clip_name)
	library.add_animation(clip_name, anim)
	if speed > 0.001:
		ground_speed[clip_name] = speed
	imported.append(clip_name)
	return true


func _find_bone(key: String) -> int:
	for b in range(skel.get_bone_count()):
		var n := skel.get_bone_name(b)
		var nn := n.replace(":", "_")
		if nn == "mixamorig_" + key or n == key or nn.ends_with("_" + key) or nn.ends_with(":" + key):
			return b
	return -1


# ---------------------------------------------------------------- yardımcılar
static func R(x: float, y: float = 0.0, z: float = 0.0) -> Vector3:
	return Vector3(x, y, z)


static func mir(e: Vector3) -> Vector3:
	return Vector3(e.x, -e.y, -e.z)


func _d_basis(e: Vector3) -> Basis:
	var bx := Basis(Vector3(1, 0, 0), deg_to_rad(e.x))
	var by := Basis(Vector3(0, 1, 0), deg_to_rad(e.y))
	var bz := Basis(Vector3(0, 0, 1), deg_to_rad(e.z))
	return bx * by * bz


## Simetrik kollar: sol kol değerleri verilir, sağ kol aynalanır.
static func arms(p: Dictionary, arm: Vector3, fore: Vector3, hand := Vector3.ZERO, grip := 0.0) -> void:
	p["LeftArm"] = arm
	p["RightArm"] = mir(arm)
	p["LeftForeArm"] = fore
	p["RightForeArm"] = mir(fore)
	p["LeftHand"] = hand
	p["RightHand"] = mir(hand)
	fingers(p, grip)


static func fingers(p: Dictionary, grip: float) -> void:
	var g := clampf(grip, 0.0, 1.0)
	var i1 := R(0, 0, -15 - 55 * g)
	var i2 := R(0, 0, -10 - 65 * g)
	var i3 := R(0, 0, -5 - 45 * g)
	var t1 := R(0, -10 * g, -5 - 20 * g)
	p["LeftHandIndex1"] = i1
	p["LeftHandIndex2"] = i2
	p["LeftHandIndex3"] = i3
	p["LeftHandThumb1"] = t1
	p["LeftHandThumb2"] = R(0, 0, -15 * g)
	p["RightHandIndex1"] = mir(i1)
	p["RightHandIndex2"] = mir(i2)
	p["RightHandIndex3"] = mir(i3)
	p["RightHandThumb1"] = mir(t1)
	p["RightHandThumb2"] = mir(R(0, 0, -15 * g))


## Bacak: uyluk (negatif x = ileri), diz (pozitif = bükülme), ayak tabanı düz tutulur.
static func leg(p: Dictionary, side: String, thigh: float, knee: float, foot_extra := 0.0, spread := 0.0) -> void:
	var s := 1.0 if side == "Left" else -1.0
	p[side + "UpLeg"] = R(thigh, 0, spread * s)
	p[side + "Leg"] = R(knee)
	p[side + "Foot"] = R(-(thigh + knee) + foot_extra)
	p[side + "ToeBase"] = R(0)


static func lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a.keys():
		var va = a[k]
		if b.has(k):
			var vb = b[k]
			if va is Vector3 and vb is Vector3:
				out[k] = (va as Vector3).lerp(vb, t)
			elif va is float and vb is float:
				out[k] = lerpf(va, vb, t)
			else:
				out[k] = vb if t > 0.5 else va
		else:
			out[k] = va
	for k in b.keys():
		if not out.has(k):
			out[k] = b[k]
	return out


static func smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------- temel pozlar
func pose_idle(t: float) -> Dictionary:
	var p := {}
	var br := sin(t * TAU)          # nefes
	var sway := sin(t * TAU) * 0.5
	p["Hips"] = R(0, 0, 1.2 * sway)
	p["Spine"] = R(2.0 + br * 0.8, 0, -0.6 * sway)
	p["Spine1"] = R(1.0 + br * 0.6)
	p["Spine2"] = R(0.5 + br * 0.8)
	p["Neck"] = R(-2.0)
	p["Head"] = R(-1.0 - br * 0.6, 2.0 * sin(t * TAU * 0.5))
	p["LeftShoulder"] = R(0, 0, -br * 1.0)
	p["RightShoulder"] = mir(R(0, 0, -br * 1.0))
	arms(p, R(4, 0, -74 - br * 1.2), R(0, -10, 0), R(0, 0, 8), 0.25)
	leg(p, "Left", -2.0, 4.0, 0.0, 3.0)
	leg(p, "Right", 2.0, 3.0, 0.0, 3.0)
	return p


func pose_carry_arms(p: Dictionary, bounce := 0.0) -> void:
	# Yük göğüs önünde, iki elle tutulur
	arms(p, R(-20 + bounce, 0, -76), R(0, -84 + bounce * 0.5, 0), R(0, 0, 14), 0.85)
	p["LeftShoulder"] = R(0, -4, 2)
	p["RightShoulder"] = mir(R(0, -4, 2))
	p["Spine2"] = R(-2.0)
	p["Spine1"] = R(-2.0)


func pose_cart_arms(p: Dictionary, bounce := 0.0) -> void:
	# El arabası kolları: eller önde, kalça hizasında
	arms(p, R(-38 + bounce, 0, -76), R(0, -18, 0), R(0, 0, 0), 1.0)
	p["LeftShoulder"] = R(0, -6, 0)
	p["RightShoulder"] = mir(R(0, -6, 0))


func pose_carry_idle(t: float) -> Dictionary:
	var p := pose_idle(t)
	pose_carry_arms(p, sin(t * TAU) * 1.0)
	p["Spine"] = R(-2.0 + sin(t * TAU) * 0.5)
	return p


func pose_cart_idle(t: float) -> Dictionary:
	var p := pose_idle(t)
	pose_cart_arms(p, sin(t * TAU) * 0.6)
	p["Spine"] = R(10.0)
	p["Spine1"] = R(4.0)
	p["Neck"] = R(-8.0)
	return p


## Yürüme döngüsü. kind: walk / run / sprint / carry / carry_run / cart / cart_back
func pose_gait(t: float, kind: String) -> Dictionary:
	var p := {}
	var dir := -1.0 if kind == "cart_back" else 1.0
	var ph := t * TAU * dir
	var s := sin(ph)
	var c := cos(ph)
	var thigh_a := 31.0
	var knee_sw := 42.0
	var knee_st := 6.0
	var lean := 4.0
	var arm_a := 20.0
	var elbow := 14.0
	var hips_y := 6.0
	match kind:
		"run":
			thigh_a = 46.0; knee_sw = 92.0; knee_st = 18.0; lean = 11.0; arm_a = 32.0; elbow = 78.0; hips_y = 9.0
		"sprint":
			thigh_a = 56.0; knee_sw = 112.0; knee_st = 24.0; lean = 18.0; arm_a = 46.0; elbow = 88.0; hips_y = 11.0
		"carry":
			thigh_a = 27.0; knee_sw = 42.0; knee_st = 8.0; lean = -2.0
		"carry_run":
			thigh_a = 38.0; knee_sw = 74.0; knee_st = 16.0; lean = 4.0
		"cart", "cart_back":
			thigh_a = 28.0; knee_sw = 44.0; knee_st = 10.0; lean = 14.0
	# Sol bacak p=0.25'te en önde; salınım fazında (c>0) diz bükülür
	var swing_l := pow(maxf(0.0, c), 1.4)
	var swing_r := pow(maxf(0.0, -c), 1.4)
	var toe_l := maxf(0.0, -s) * maxf(0.0, -c) * 1.4
	var toe_r := maxf(0.0, s) * maxf(0.0, c) * 1.4
	leg(p, "Left", -thigh_a * s, knee_st + knee_sw * swing_l, -10.0 * swing_l + 18.0 * toe_l, 2.0)
	leg(p, "Right", thigh_a * s, knee_st + knee_sw * swing_r, -10.0 * swing_r + 18.0 * toe_r, 2.0)
	p["LeftToeBase"] = R(-20.0 * toe_l)
	p["RightToeBase"] = R(-20.0 * toe_r)
	p["Hips"] = R(0.0, hips_y * s, 1.0 * sin(ph * 2.0))
	p["Spine"] = R(lean + 1.5 * cos(ph * 2.0), -hips_y * 0.7 * s)
	p["Spine1"] = R(lean * 0.3, -hips_y * 0.3 * s)
	p["Spine2"] = R(0.0)
	p["Neck"] = R(-lean * 0.5)
	p["Head"] = R(-lean * 0.3 - 1.5 * cos(ph * 2.0), hips_y * 0.4 * s)
	if kind == "carry" or kind == "carry_run":
		pose_carry_arms(p, 2.0 * cos(ph * 2.0))
		p["Spine2"] = R(-3.0)
	elif kind == "cart" or kind == "cart_back":
		pose_cart_arms(p, 2.5 * cos(ph * 2.0))
		p["Spine1"] = R(5.0)
	else:
		# Kollar bacaklara zıt salınır
		var la := R(arm_a * s, 0, -76)
		var ra := mir(R(-arm_a * s, 0, -76))
		p["LeftArm"] = la
		p["RightArm"] = ra
		p["LeftForeArm"] = R(0, -(elbow + 12.0 * maxf(0.0, -s)), 0)
		p["RightForeArm"] = mir(R(0, -(elbow + 12.0 * maxf(0.0, s)), 0))
		p["LeftHand"] = R(0, 0, 6)
		p["RightHand"] = mir(R(0, 0, 6))
		fingers(p, 0.45 if kind == "walk" else 0.8)
		p["LeftShoulder"] = R(0, 3.0 * s, 0)
		p["RightShoulder"] = mir(R(0, -3.0 * s, 0))
	return p


func pose_turn(t: float, sign_: float) -> Dictionary:
	var p := pose_idle(0.0)
	var s := sin(t * TAU)
	var c := cos(t * TAU)
	leg(p, "Left", -6.0 * s, 4.0 + 26.0 * maxf(0.0, c), 8.0 * maxf(0.0, c), 4.0)
	leg(p, "Right", 6.0 * s, 4.0 + 26.0 * maxf(0.0, -c), 8.0 * maxf(0.0, -c), 4.0)
	p["Hips"] = R(0, sign_ * (8.0 + 4.0 * s), 0)
	p["Spine"] = R(2, sign_ * 8.0, 0)
	p["Spine1"] = R(1, sign_ * 5.0, 0)
	p["Head"] = R(0, sign_ * 12.0, 0)
	return p


## Yere eğilme (çömelme + öne eğilme) pozu. depth 0..1, reach: kolların öne uzanması
func pose_crouch(depth: float, reach: float, grip: float) -> Dictionary:
	var p := {}
	var th := -78.0 * depth
	var kn := 112.0 * depth
	leg(p, "Left", th, kn, 0.0, 6.0)
	leg(p, "Right", th + 4.0 * depth, kn - 6.0 * depth, 0.0, 6.0)
	p["Hips"] = R(0.0)
	p["Spine"] = R(36.0 * depth)
	p["Spine1"] = R(14.0 * depth)
	p["Spine2"] = R(8.0 * depth)
	p["Neck"] = R(-12.0 * depth)
	p["Head"] = R(-10.0 * depth)
	arms(p, R(-20.0 - 58.0 * reach, 0, -78 + 6.0 * reach), R(0, -12.0 - 10.0 * (1.0 - reach), 0), R(0, 0, 12), grip)
	p["LeftShoulder"] = R(0, -6.0 * reach, 0)
	p["RightShoulder"] = mir(R(0, -6.0 * reach, 0))
	return p


## Çapayla çamur karıştırma (toprak + su): öne eğik, kollar çapayı ileri-geri çeker
func pose_mix(t: float) -> Dictionary:
	var s := sin(t * TAU)
	var c := cos(t * TAU)
	var p := pose_crouch(0.38, 0.55, 1.0)
	p["Spine"] = R(26.0 + 6.0 * s, 4.0 * c, 0)
	p["Spine1"] = R(10.0 + 3.0 * s, 3.0 * c, 0)
	p["Spine2"] = R(4.0)
	p["Neck"] = R(-14.0 - 4.0 * s)
	p["Head"] = R(-8.0)
	arms(p, R(-48.0 - 24.0 * s, 0, -64), R(0, -34.0 - 16.0 * s, 0), R(0, 0, 10), 1.0)
	p["RightArm"] = mir(R(-40.0 - 24.0 * s, 0, -66))
	p["LeftShoulder"] = R(0, -6.0 - 3.0 * s, 0)
	p["RightShoulder"] = mir(R(0, -6.0 - 3.0 * s, 0))
	leg(p, "Left", -30.0 - 4.0 * s, 40.0 + 6.0 * s, 0.0, 6.0)
	leg(p, "Right", -14.0 - 3.0 * s, 30.0 + 5.0 * s, 0.0, 6.0)
	return p


# ---------------------------------------------------------------- klip tanımları
## Her tek seferlik klip: [ [zaman, poz], ... ]
func _clip_keys(name: String) -> Array:
	var idle := pose_idle(0.0)
	var carry := pose_carry_idle(0.0)
	match name:
		"start_walk":
			var a := pose_idle(0.0)
			var b := lerp_pose(a, pose_gait(0.0, "walk"), 0.5)
			b["Spine"] = R(9.0)
			b["Hips"] = R(4.0)
			var c := pose_gait(0.12, "walk")
			return [[0.0, a], [0.18, b], [0.36, c]]
		"stop_walk":
			var a := pose_gait(0.25, "walk")
			var b := lerp_pose(a, idle, 0.6)
			b["Spine"] = R(-4.0)
			b["Hips"] = R(-2.0)
			leg(b, "Left", -6.0, 10.0)
			leg(b, "Right", 4.0, 14.0)
			var c := idle.duplicate()
			c["Spine"] = R(3.0)
			return [[0.0, a], [0.2, b], [0.42, c]]
		"pick_up", "pick_up_brick":
			# Eğil, yerden al, kaldırıp taşıma pozuna gel
			var down := pose_crouch(1.0, 1.0, 0.2)
			var grab := pose_crouch(1.0, 0.95, 0.95)
			var rise := pose_crouch(0.45, 0.4, 0.95)
			pose_carry_arms(rise, -8.0)
			var sp := 1.0 if name == "pick_up" else 0.85
			return [[0.0, idle], [0.32 * sp, down], [0.5 * sp, grab], [0.78 * sp, rise], [1.05 * sp, carry]]
		"place_brick", "put_down":
			var lvl := 1.0 if name == "place_brick" else 0.7
			var down := pose_crouch(lvl, 0.95, 0.9)
			var rel := pose_crouch(lvl, 1.0, 0.1)
			var up := lerp_pose(pose_crouch(0.35, 0.3, 0.2), idle, 0.3)
			return [[0.0, carry], [0.34, down], [0.52, rel], [0.78, up], [1.0, idle]]
		"pour_mud":
			var hold := carry.duplicate()
			var tilt := pose_crouch(0.35, 0.75, 0.95)
			tilt["Spine"] = R(22.0)
			tilt["Spine1"] = R(10.0)
			tilt["LeftForeArm"] = R(0, -40, 0)
			tilt["RightForeArm"] = mir(R(0, -40, 0))
			tilt["LeftHand"] = R(0, 0, 40)
			tilt["RightHand"] = mir(R(0, 0, 40))
			var shake := tilt.duplicate()
			shake["LeftArm"] = (tilt["LeftArm"] as Vector3) + R(-8)
			shake["RightArm"] = (tilt["RightArm"] as Vector3) + R(-8)
			var after := lerp_pose(tilt, idle, 0.5)
			return [[0.0, hold], [0.3, tilt], [0.55, shake], [0.75, tilt], [0.95, shake], [1.3, after]]
		"fill_mold":
			# Çömelip eller kalıpta, çamuru bastırıp düzleme (ileri-geri sıvama)
			var base := pose_crouch(0.95, 0.85, 0.3)
			var keys := [[0.0, lerp_pose(idle, base, 0.3)], [0.25, base]]
			var tt := 0.25
			for i in range(4):
				var a := base.duplicate()
				var off := 10.0 if i % 2 == 0 else -6.0
				a["LeftArm"] = (base["LeftArm"] as Vector3) + R(-off, 0, 4)
				a["RightArm"] = (base["RightArm"] as Vector3) + R(-off, 0, -4)
				a["Spine"] = (base["Spine"] as Vector3) + R(off * 0.3)
				tt += 0.2
				keys.append([tt, a])
			keys.append([tt + 0.3, lerp_pose(base, idle, 0.55)])
			return keys
		"remove_mold":
			var grab := pose_crouch(1.0, 0.9, 0.95)
			var lift := pose_crouch(0.55, 0.5, 0.95)
			lift["LeftArm"] = R(-62, 0, -70)
			lift["RightArm"] = mir(R(-62, 0, -70))
			lift["LeftForeArm"] = R(0, -40, 0)
			lift["RightForeArm"] = mir(R(0, -40, 0))
			var side := lift.duplicate()
			side["Spine"] = R(10, 22, 0)
			side["Spine1"] = R(4, 12, 0)
			return [[0.0, idle], [0.28, grab], [0.55, lift], [0.78, side], [1.05, idle]]
		"draw_water":
			# Kuyudan ip çekme: kollar yukarı-ileri uzanır, ip göğse doğru çekilir (4 çekiş),
			# sonra dolu kova kuyunun ağzından alınır
			var reach := idle.duplicate()
			arms(reach, R(-98, 0, -52), R(0, -22, 0), R(0, 0, 8), 1.0)
			reach["Spine"] = R(6.0)
			reach["Spine1"] = R(4.0)
			reach["Head"] = R(-10.0)
			var pull := idle.duplicate()
			arms(pull, R(-38, 0, -68), R(0, -98, 0), R(0, 0, 8), 1.0)
			pull["Spine"] = R(14.0)
			pull["Spine1"] = R(6.0)
			leg(pull, "Left", -14.0, 22.0, 0.0, 4.0)
			leg(pull, "Right", -10.0, 18.0, 0.0, 4.0)
			var grab := pose_crouch(0.45, 0.85, 0.95)
			var keys := [[0.0, idle]]
			var tt := 0.22
			for i in range(4):
				keys.append([tt, reach])
				keys.append([tt + 0.3, pull])
				tt += 0.58
			keys.append([tt + 0.1, grab])
			keys.append([tt + 0.45, carry])
			return keys
		"scoop":
			# Kovayla yığından toprak alma: eğil, kovayı daldır, iki kez doldur, kalk
			var down := pose_crouch(0.9, 1.0, 0.95)
			var dig := pose_crouch(1.0, 0.75, 0.95)
			dig["Spine"] = R(44.0)
			var rise := pose_crouch(0.45, 0.4, 0.95)
			pose_carry_arms(rise, -8.0)
			return [[0.0, idle], [0.3, down], [0.5, dig], [0.7, down], [0.9, dig], [1.15, rise], [1.4, carry]]
		"mix_batch":
			# Çapayla karıştırma: üç tam çekiş (döngüdeki pozun tek seferlik hali)
			var keys2 := [[0.0, idle], [0.3, pose_mix(0.0)]]
			var per := 1.0
			var t2 := 0.0
			while t2 < 3.0 - 0.001:
				t2 += 0.125
				keys2.append([0.3 + t2 * per, pose_mix(t2)])
			keys2.append([0.3 + 3.0 * per + 0.4, idle])
			return keys2
		"celebrate":
			var up := idle.duplicate()
			arms(up, R(-10, 0, 72), R(0, -18, 0), R(0, 0, 0), 0.9)
			up["Spine"] = R(-6)
			up["Head"] = R(-14)
			var crouch := lerp_pose(idle, pose_crouch(0.35, 0.0, 0.9), 1.0)
			arms(crouch, R(-20, 0, 30), R(0, -70, 0), R(0, 0, 0), 0.9)
			var jump := up.duplicate()
			jump["lift"] = 0.16
			leg(jump, "Left", -12.0, 30.0, 15.0)
			leg(jump, "Right", -8.0, 26.0, 15.0)
			var pump := up.duplicate()
			arms(pump, R(-10, 0, 52), R(0, -60, 0), R(0, 0, 0), 1.0)
			return [[0.0, idle], [0.25, crouch], [0.45, jump], [0.62, crouch], [0.82, jump], [1.0, up], [1.2, pump], [1.4, up], [1.6, pump], [2.0, idle]]
	return [[0.0, idle]]


const ONE_SHOTS := ["start_walk", "stop_walk", "pick_up", "pick_up_brick", "place_brick", "put_down",
	"pour_mud", "fill_mold", "remove_mold", "celebrate", "draw_water", "scoop", "mix_batch"]
# Ayakların sabit kalması gereken (kalça yatayda dengelenir) klipler
const PLANTED := ["pick_up", "pick_up_brick", "place_brick", "put_down", "pour_mud", "fill_mold",
	"remove_mold", "celebrate", "stop_walk", "draw_water", "scoop", "mix_batch"]

# ad -> [süre, örnek sayısı, tür]
const LOOPS := {
	"idle": [4.0, 12, "idle"],
	"carry_idle": [3.0, 10, "carry_idle"],
	"cart_idle": [3.0, 10, "cart_idle"],
	"walk": [1.10, 20, "walk"],
	"run": [0.72, 18, "run"],
	"sprint": [0.58, 18, "sprint"],
	"carry_walk": [1.16, 20, "carry"],
	"carry_run": [0.80, 18, "carry_run"],
	"push_cart": [1.2, 20, "cart"],
	"pull_cart": [1.3, 20, "cart_back"],
	"turn_left": [0.62, 12, "turn_l"],
	"turn_right": [0.62, 12, "turn_r"],
	"mix_mud": [2.0, 16, "mix"],
}


func _loop_pose(kind: String, t: float) -> Dictionary:
	match kind:
		"idle": return pose_idle(t)
		"carry_idle": return pose_carry_idle(t)
		"cart_idle": return pose_cart_idle(t)
		"turn_l": return pose_turn(t, 1.0)
		"turn_r": return pose_turn(t, -1.0)
		"mix": return pose_mix(t)
	return pose_gait(t, kind)


func _build_all() -> void:
	for n in LOOPS.keys():
		var info: Array = LOOPS[n]
		var length: float = info[0]
		var samples: int = info[1]
		var kind: String = info[2]
		var keys := []
		for i in range(samples):
			var t := float(i) / float(samples)
			keys.append([t * length, _loop_pose(kind, t)])
		var anim := _make_anim(keys, length, true, kind == "mix")
		library.add_animation(n, anim)
		# basan ayağın geriye kayma hızı (sol ayak t=0.25 -> 0.75 arası yerde)
		if kind in ["walk", "run", "sprint", "carry", "carry_run", "cart", "cart_back"]:
			var a := _fk(_loop_pose(kind, 0.25))
			var b := _fk(_loop_pose(kind, 0.75))
			var foot: int = idx["LeftFoot"]
			var za := (a[foot] as Transform3D).origin.dot(fwd_s)
			var zb := (b[foot] as Transform3D).origin.dot(fwd_s)
			ground_speed[n] = absf(za - zb) / (0.5 * length)
	for n in ONE_SHOTS:
		var keys: Array = _clip_keys(n)
		var length: float = keys[keys.size() - 1][0]
		library.add_animation(n, _make_anim(keys, length, false, n in PLANTED))


## İleri kinematik: poz sözlüğünden kemiklerin iskelet uzayı dönüşümleri.
func _fk(pose: Dictionary, hips_off := Vector3.ZERO) -> Dictionary:
	var glob := {}
	for b in order:
		var lt: Transform3D = rest_local[b]
		var q := _local_basis(b, pose)
		var t := Transform3D(q, lt.origin)
		if b == idx["Hips"]:
			t.origin = lt.origin + _hips_local_offset(hips_off)
		var p: int = parent_of[b]
		if p >= 0 and glob.has(p):
			glob[b] = (glob[p] as Transform3D) * t
		else:
			glob[b] = t
	return glob


func _hips_local_offset(off_s: Vector3) -> Vector3:
	var hb: int = idx["Hips"]
	var p: int = parent_of[hb]
	if p >= 0 and rest_global.has(p):
		return (rest_global[p] as Transform3D).basis.orthonormalized().inverse() * off_s
	return off_s


func _local_basis(b: int, pose: Dictionary) -> Basis:
	var lt: Transform3D = rest_local[b]
	var key: String = key_of.get(b, "")
	if key == "" or not pose.has(key):
		return lt.basis.orthonormalized()
	var e: Vector3 = pose[key]
	if e == Vector3.ZERO:
		return lt.basis.orthonormalized()
	var g: Basis = (rest_global[b] as Transform3D).basis.orthonormalized()
	var d_s: Basis = char_to_skel * _d_basis(e) * skel_to_char
	var q: Basis = g.inverse() * d_s * g
	return (lt.basis.orthonormalized() * q).orthonormalized()


## Kalça ofsetini (iskelet uzayı) bul: en alçak temas noktası zemine değsin,
## planted=true ise iki ayağın ortası yatayda rest konumunda kalsın.
func _solve_hips(pose: Dictionary, planted: bool) -> Vector3:
	var off := Vector3.ZERO
	for _it in range(2):
		var g := _fk(pose, off)
		var min_gap := INF
		for b in rest_contact.keys():
			var h := (g[b] as Transform3D).origin.dot(up_s) - float(rest_contact[b])
			min_gap = minf(min_gap, h)
		off -= up_s * min_gap
		if planted:
			var lf: int = idx["LeftFoot"]
			var rf: int = idx["RightFoot"]
			var mid := ((g[lf] as Transform3D).origin + (g[rf] as Transform3D).origin) * 0.5
			var rest_mid := ((rest_global[lf] as Transform3D).origin + (rest_global[rf] as Transform3D).origin) * 0.5
			var d := mid - rest_mid
			d -= up_s * d.dot(up_s)
			off -= d
	if pose.has("lift"):
		var hb: int = idx["Hips"]
		var unit := (rest_global[hb] as Transform3D).origin.dot(up_s) / 0.95  # kalça ~0.95 m
		off += up_s * float(pose["lift"]) * unit
	return off


func _make_anim(keys: Array, length: float, loop: bool, planted: bool) -> Animation:
	var anim := Animation.new()
	anim.length = maxf(length, 0.05)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := {}
	for k in idx.keys():
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, track_path[k])
		anim.track_set_interpolation_type(tr, Animation.INTERPOLATION_CUBIC if loop else Animation.INTERPOLATION_LINEAR)
		tracks[k] = tr
	var ptr := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(ptr, track_path["Hips"])
	anim.track_set_interpolation_type(ptr, Animation.INTERPOLATION_CUBIC if loop else Animation.INTERPOLATION_LINEAR)
	var hb: int = idx["Hips"]
	for kv in keys:
		var time: float = kv[0]
		var pose: Dictionary = kv[1]
		for k in idx.keys():
			var b: int = idx[k]
			anim.rotation_track_insert_key(tracks[k], time, _local_basis(b, pose).get_rotation_quaternion())
		var off := _solve_hips(pose, planted)
		anim.position_track_insert_key(ptr, time, (rest_local[hb] as Transform3D).origin + _hips_local_offset(off))
	return anim
