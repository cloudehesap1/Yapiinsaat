class_name CharacterRig
extends Node3D
## Kullanıcının verdiği Mixamo karakterini (assets/character/peasant.fbx) yükler.
## Modeli değiştirmez: ölçeği 1.78 m boya normalize eder, ayakları zemine oturtur,
## dokuları uygular, iskeleti bulur ve AnimLibrary'yi bu iskelete bağlar.

const MODEL_PATH := "res://assets/character/peasant.fbx"
const TARGET_HEIGHT := 1.78

static var _shared_lib: AnimLibrary = null
static var _libs := {}            # model yolu -> AnimLibrary (her iskelet kendi dinlenme pozuyla)
static var _shared_mat: StandardMaterial3D = null

## Hangi Mixamo modeli (işçiler için farklı modeller eklenebilir)
var model_path := MODEL_PATH

var model: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var lib: AnimLibrary
var meshes: Array[MeshInstance3D] = []
var world_scale := 1.0          # iskelet birimi -> metre
var ok := false
var tint := Color(1, 1, 1)
var _hand_l := -1
var _hand_r := -1
var _idx_l := -1
var _idx_r := -1
var _head := -1


func _ready() -> void:
	var packed: PackedScene = load(model_path) if ResourceLoader.exists(model_path) else load(MODEL_PATH)
	if packed == null:
		push_error("CharacterRig: model yüklenemedi")
		return
	model = packed.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	# Mixamo karakteri +Z yönüne bakar; Godot'da ileri -Z olduğundan 180° çevir.
	model.rotation.y = PI
	skeleton = _find_skeleton(model)
	_collect_meshes(model)
	# Modelde gelen (boş) animasyon oynatıcılarını kaldır
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		ap.queue_free()
	if skeleton == null:
		push_error("CharacterRig: Skeleton3D bulunamadı")
		return
	_normalize()
	_apply_material()
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimPlayer"
	model.add_child(anim_player)
	anim_player.root_node = NodePath("..")
	if not _libs.has(model_path):
		var l := AnimLibrary.new()
		if not l.setup(skeleton, model, model):
			push_error("CharacterRig: animasyon kütüphanesi kurulamadı")
			return
		_libs[model_path] = l
		if _shared_lib == null:
			_shared_lib = l
	lib = _libs[model_path]
	anim_player.add_animation_library("", lib.library)
	anim_player.playback_default_blend_time = 0.2
	_hand_l = lib.idx.get("LeftHand", -1)
	_hand_r = lib.idx.get("RightHand", -1)
	_idx_l = lib.idx.get("LeftHandIndex1", -1)
	_idx_r = lib.idx.get("RightHandIndex1", -1)
	_head = lib.idx.get("Head", -1)
	anim_player.play("idle")
	ok = true


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)


func _normalize() -> void:
	# Kemik dinlenme pozlarından boy ve taban yüksekliği (model kökü uzayında)
	var rel: Transform3D = model.transform.affine_inverse() * model.transform  # kimlik
	var to_model: Transform3D = _xform_to(model, skeleton)
	var top := -INF
	var bottom := INF
	for b in range(skeleton.get_bone_count()):
		var p: Vector3 = to_model * skeleton.get_bone_global_rest(b).origin
		var n := skeleton.get_bone_name(b)
		if n.ends_with("HeadTop_End"):
			top = maxf(top, p.y)
		if n.ends_with("Toe_End") or n.ends_with("ToeBase") or n.ends_with("Foot"):
			bottom = minf(bottom, p.y)
	# Mesh sınırları daha doğru taban verir
	var mesh_bottom := INF
	var mesh_top := -INF
	for m in meshes:
		var aabb := m.get_aabb()
		var mt := _xform_to(model, m)
		for i in range(8):
			var c := mt * aabb.get_endpoint(i)
			mesh_bottom = minf(mesh_bottom, c.y)
			mesh_top = maxf(mesh_top, c.y)
	if mesh_bottom < INF and mesh_top > mesh_bottom:
		bottom = mesh_bottom
		top = maxf(top, mesh_top) if top > -INF else mesh_top
	var h := top - bottom
	if h <= 0.0001 or not is_finite(h):
		h = 1.0
		bottom = 0.0
	var s := TARGET_HEIGHT / h
	model.scale = Vector3.ONE * s
	model.position.y = -bottom * s
	var skel_scale := (_xform_to(model, skeleton)).basis.get_scale().x
	world_scale = s * skel_scale
	if rel != Transform3D.IDENTITY:
		pass


func _xform_to(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _apply_material() -> void:
	if model_path != MODEL_PATH:
		# başka Mixamo modelleri kendi malzemeleriyle gelir; yalnızca gölge açılır
		for m in meshes:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return
	if _shared_mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/character/peasant_diffuse.png")
		m.normal_enabled = true
		m.normal_texture = load("res://assets/character/peasant_normal.png")
		m.normal_scale = 0.8
		m.roughness_texture = load("res://assets/character/peasant_roughness.png")
		m.roughness = 1.0
		m.metallic_specular = 0.35
		_shared_mat = m
	var mat: StandardMaterial3D = _shared_mat
	if tint != Color(1, 1, 1):
		mat = _shared_mat.duplicate()
		mat.albedo_color = tint
	for m in meshes:
		for si in range(m.get_surface_override_material_count()):
			m.set_surface_override_material(si, mat)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func set_tint(c: Color) -> void:
	tint = c
	if ok:
		_apply_material()


## Avuç ortası (dünya uzayı)
func palm_world(left: bool) -> Vector3:
	var h := _hand_l if left else _hand_r
	var i := _idx_l if left else _idx_r
	if h < 0:
		return global_position + Vector3(0, 1.0, 0)
	var hp := skeleton.global_transform * skeleton.get_bone_global_pose(h).origin
	if i >= 0:
		var ip := skeleton.global_transform * skeleton.get_bone_global_pose(i).origin
		return hp.lerp(ip, 0.55)
	return hp


func hands_mid_world() -> Vector3:
	return (palm_world(true) + palm_world(false)) * 0.5


func head_world() -> Vector3:
	if _head < 0:
		return global_position + Vector3(0, 1.7, 0)
	return skeleton.global_transform * skeleton.get_bone_global_pose(_head).origin


static func shared_library() -> AnimLibrary:
	return _shared_lib
