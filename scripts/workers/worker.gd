class_name Worker
extends Actor
## WorkerSystem işçisi: gerçek görev döngüsüyle çalışır, oyuncuyla aynı
## istasyonları, aynı animasyonları ve aynı kuralları kullanır.
## Çalışamadığında nedenini başının üstünde gösterir.

enum Role { CARRIER, MAKER }

var role: int = Role.CARRIER
var world: Node
var status := ""
var mold: MoldStation = null
var _label: Label3D
var _goal: Interactable = null
var _goal_action := ""
var _goal_point := Vector3.ZERO
var _think := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _side := 1.0
var _detour := 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var tint := Color(0.86, 0.95, 1.0) if role == Role.CARRIER else Color(1.0, 0.9, 0.8)
	_setup_actor(tint)
	display_name = "Taşıyıcı" if role == Role.CARRIER else "Kalıpçı"
	_label = Label3D.new()
	_label.position = Vector3(0, 2.15, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 30
	_label.pixel_size = 0.005
	_label.outline_size = 8
	_label.outline_modulate = Color(0.1, 0.07, 0.04, 0.9)
	add_child(_label)
	# rol işareti: renkli başlık şeridi
	var band := Vis.box(self, Vector3(0.3, 0.06, 0.3), Vector3(0, 1.78, 0), Vis.mat(Color(0.2, 0.45, 0.75) if role == Role.CARRIER else Color(0.75, 0.35, 0.2), 0.8))
	band.visible = false
	_last_pos = global_position
	_side = 1.0 if (get_instance_id() % 2) == 0 else -1.0


func set_status(s: String, ok := true) -> void:
	status = s
	if _label != null:
		_label.text = display_name + "\n" + s
		_label.modulate = Color(0.85, 1.0, 0.8) if ok else Color(1.0, 0.75, 0.55)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	if anim.is_busy():
		velocity.x = 0
		velocity.z = 0
		move_and_slide()
		_feed(Vector3.ZERO)
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		_decide()
	if _goal != null:
		if _goal.in_range(global_position) and global_position.distance_to(_goal_point) < 1.6:
			_arrive()
			_feed(Vector3.ZERO)
			move_and_slide()
			return
		_move_to(_goal_point, delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		move_and_slide()
		_feed(Vector3(velocity.x, 0, velocity.z))


func _feed(hv: Vector3) -> void:
	anim.speed = hv.length()
	anim.forward_speed = hv.dot(-global_transform.basis.z)
	anim.sprinting = false
	anim.carry = carry_state()
	anim.turning = 0.0


func _set_goal(it: Interactable, action: String, s: String) -> void:
	_goal = it
	_goal_action = action
	if it != null:
		_goal_point = it.work_point(global_position)
	set_status(s, true)


func _idle(s: String) -> void:
	_goal = null
	set_status(s, false)


func _decide() -> void:
	var yard: DryingYard = world.get("yard")
	var pit: MudPit = world.get("mud_pit")
	if role == Role.CARRIER:
		var site: ConstructionSite = world.call("active_site")
		if site == null or site.complete:
			if not inv.is_empty():
				_idle("Aktif proje yok")
			else:
				_idle("Aktif proje yok")
			return
		if inv.kind == BrickInventory.Kind.DRY:
			if site.remaining_need(0) <= 0:
				_idle("Proje için tuğla yeterli")
				return
			_set_goal(site.delivery, "deliver", "Şantiyeye taşıyor")
			return
		if not inv.is_empty():
			_idle("Elindeki yükü kullanamıyor")
			return
		if site.remaining_need(0) <= 0:
			_idle("Proje için tuğla yeterli")
			return
		if yard.dry_count() > 0:
			_set_goal(yard, "collect", "Kuru tuğla topluyor")
		else:
			var n := yard.next_dry_in()
			_goal = yard
			_goal_action = "collect"
			_goal_point = yard.work_point(global_position)
			if n < INF:
				set_status("Kuru tuğla bekliyor (%d sn)" % int(ceil(n)), false)
			else:
				set_status("Kurutma alanı boş — üretim bekleniyor", false)
		return
	# --- Kalıpçı
	if inv.kind == BrickInventory.Kind.WET:
		if yard.free_slots() > 0:
			_set_goal(yard, "place", "Kurumaya diziyor")
		else:
			_idle("Kurutma alanı dolu")
		return
	if mold != null and (not is_instance_valid(mold) or not mold.visible):
		mold = null
	if inv.kind == BrickInventory.Kind.MUD:
		if mold != null and mold.state != MoldStation.S.EMPTY:
			mold.reserved_by = null
			mold = null
		if mold == null:
			mold = _find_free_mold()
			if mold == null:
				_idle("Boş kalıp bekliyor")
				return
			mold.reserved_by = self
		_set_goal(mold, "pour", "Kalıba döküyor")
		return
	if mold != null:
		match mold.state:
			MoldStation.S.POURED:
				_set_goal(mold, "fill", "Kalıbı dolduruyor")
				return
			MoldStation.S.FILLED:
				_set_goal(mold, "lift", "Kalıbı kaldırıyor")
				return
			MoldStation.S.DEMOLDED:
				if inv.is_empty():
					_set_goal(mold, "take", "Yaş tuğla alıyor")
					return
			_:
				mold.reserved_by = null
				mold = null
	if inv.is_empty():
		if yard.free_slots() <= 0:
			_idle("Kurutma alanı dolu")
			return
		if _find_free_mold() == null:
			_idle("Boş kalıp bekliyor")
			return
		_set_goal(pit, "take", "Çamur alıyor")
		return
	_idle("Ellerinde başka yük var")


func _find_free_mold() -> MoldStation:
	var best: MoldStation = null
	var bd := INF
	for m in world.get("molds"):
		var ms := m as MoldStation
		if ms == null or not ms.visible:
			continue
		if ms.reserved_by != null and ms.reserved_by != self:
			continue
		if ms.state != MoldStation.S.EMPTY:
			continue
		var d := ms.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = ms
	return best


func _arrive() -> void:
	var it := _goal
	var id := _goal_action
	_goal = null
	if it == null or not is_instance_valid(it):
		return
	var act := it.get_action(self)
	if act.get("enabled", false) and act.get("id", "") == id:
		it.do_action(self, id)
	else:
		set_status(str(act.get("reason", "Bekliyor")), false)


func _move_to(p: Vector3, delta: float) -> void:
	var to := p - global_position
	to.y = 0
	var dist := to.length()
	if dist < 0.15:
		return
	var dir := to / dist
	# basit engelden kaçınma
	var obstacles: Array = world.call("obstacles")
	var push := Vector3.ZERO
	for o in obstacles:
		var c: Vector3 = o[0]
		var r: float = o[1]
		var rel := global_position - c
		rel.y = 0
		var dd := rel.length()
		if dd < r + 1.2 and dd > 0.01:
			var ahead := (c - global_position).dot(dir)
			if ahead > -0.5:
				var tangent := Vector3(-rel.z, 0, rel.x).normalized() * _side
				push += (rel / dd * 0.6 + tangent) * (1.0 - (dd - r) / 1.2)
	if _detour > 0.0:
		_detour -= delta
		push += Vector3(-dir.z, 0, dir.x) * _side * 1.5
	dir = (dir + push).normalized()
	var spd := max_speed(false, true) * Game.worker_speed() * 0.85
	if dist < 1.5:
		spd *= maxf(0.35, dist / 1.5)
	var target_v := dir * spd
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(target_v, 14.0 * delta * maxf(1.0, spd))
	velocity.x = hv.x
	velocity.z = hv.z
	var yaw := atan2(-dir.x, -dir.z)
	facing_yaw += clampf(angle_difference(facing_yaw, yaw), -9.0 * delta, 9.0 * delta)
	rotation.y = facing_yaw
	move_and_slide()
	_footsteps(delta, hv.length())
	_feed(hv)
	# takılma tespiti
	if global_position.distance_to(_last_pos) < 0.25 * delta * spd:
		_stuck_t += delta
		if _stuck_t > 1.2:
			_stuck_t = 0.0
			_side = -_side
			_detour = 0.8
	else:
		_stuck_t = 0.0
	_last_pos = global_position


func serialize() -> Dictionary:
	return {"role": role, "x": global_position.x, "z": global_position.z, "k": inv.kind, "n": inv.count}
