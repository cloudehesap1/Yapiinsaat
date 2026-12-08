class_name Actor
extends CharacterBody3D
## Oyuncu karakterinin tabanı: Mixamo karakteri, animasyon denetleyicisi,
## elde taşınan yük ve el arabası.

signal action_done(anim_name: String, completed: bool)

var rig: CharacterRig
var anim: CharacterAnimationController
var inv: BrickInventory
var cart: Wheelbarrow = null
var facing_yaw := 0.0
var gravity := 18.0
var _followup: Array = []     # [Interactable, id]
var _step_acc := 0.0
var display_name := ""


func _setup_actor(tint := Color(1, 1, 1), model := "") -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	rig = CharacterRig.new()
	rig.name = "Rig"
	rig.tint = tint
	if model != "":
		rig.model_path = model
	add_child(rig)
	anim = CharacterAnimationController.new()
	anim.name = "AnimController"
	add_child(anim)
	if rig.ok:
		anim.setup(rig)
	anim.action_finished.connect(_on_action_finished)
	inv = BrickInventory.new()
	inv.name = "Inventory"
	inv.actor = self
	add_child(inv)
	floor_snap_length = 0.3


## Elde taşınabilecek kerpiç sayısı (işçiler kendi değerini verir)
func carry_cap() -> int:
	return Game.carry_cap()


## Hız çarpanı (işçiler kendi değerini verir)
func speed_mult() -> float:
	return Game.move_speed_mult()


func carry_space() -> int:
	if cart != null:
		return 0
	if inv.is_empty():
		return carry_cap()
	if not BrickInventory.is_brick(inv.kind):
		return 0
	return maxi(0, carry_cap() - inv.count)


func is_busy() -> bool:
	return anim.is_busy()


func face_point(p: Vector3) -> void:
	var d := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
	if d.length() > 0.05:
		facing_yaw = atan2(-d.x, -d.z)
		rotation.y = facing_yaw


## Aksiyon başlat (animasyon + işlem anında oyun etkisi)
func start_action(anim_name: String, commit: float, on_commit: Callable, events: Array = []) -> bool:
	if anim.is_busy():
		return false
	velocity.x = 0
	velocity.z = 0
	if self is PlayerController:
		Game.trace_event(anim_name)
	return anim.play_action(anim_name, commit, on_commit, events, Game.action_speed(anim_name) * action_mult())


## Ek iş hızı çarpanı (işçi geliştirmesi)
func action_mult() -> float:
	return 1.0


## Aksiyon bittiğinde aynı istasyonda otomatik devam (ör. dök → doldur)
func queue_followup(target: Interactable, id: String) -> void:
	_followup = [target, id]


func _on_action_finished(n: String, completed: bool) -> void:
	action_done.emit(n, completed)
	if completed and _followup.size() == 2:
		var t: Interactable = _followup[0]
		var id: String = _followup[1]
		_followup = []
		if is_instance_valid(t):
			var act := t.get_action(self)
			if act.get("enabled", false) and act.get("id", "") == id:
				t.do_action(self, id)
	else:
		_followup = []


func cancel_action() -> void:
	_followup = []
	anim.interrupt()


func carry_state() -> int:
	if cart != null:
		return CharacterAnimationController.Carry.CART
	if not inv.is_empty():
		return CharacterAnimationController.Carry.LOAD
	return CharacterAnimationController.Carry.NONE


func max_speed(sprint: bool, run: bool) -> float:
	var m := speed_mult()
	if cart != null:
		return (2.9 if run else 1.5) * m * Game.cart_speed_mult()
	if not inv.is_empty():
		var heavy := 0.05 * float(mini(inv.count, 12)) if BrickInventory.is_brick(inv.kind) else 0.0
		return ((3.25 - heavy) if run else 1.45) * m
	if sprint:
		return Game.sprint_speed() * m
	return (3.5 if run else 1.6) * m


func _footsteps(delta: float, spd: float) -> void:
	if spd < 0.3:
		_step_acc = 0.0
		return
	_step_acc += delta * spd
	if _step_acc > 0.8:
		_step_acc = 0.0
		Sfx.play("step", global_position, -14.0, 0.2)
