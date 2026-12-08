class_name Worker
extends Actor
## Satın alınmış işçi. Kendisine verilen görevi ustayla aynı istasyonları ve aynı
## animasyonları kullanarak otomatik yapar: hedefe yürür, engellerin çevresinden
## dolaşır, işi yapar, sonraki işe geçer. Aynı göreve birden çok işçi atanabilir.

const TASKS := ["su", "toprak", "camur", "kalip", "kurutma", "toplama", "insaat"]
const TASK_NAMES := {
	"": "Görevsiz",
	"su": "Su çekme",
	"toprak": "Toprak çıkarma",
	"camur": "Çamur hazırlama",
	"kalip": "Kerpiç kalıplama",
	"kurutma": "Kurutma alanına taşıma",
	"toplama": "Kuruyan kerpiçleri toplama",
	"insaat": "İnşaat alanına taşıma",
}

var index := 0
var world: Node
var status := "Görev bekliyor"
var jobs_done := 0
var _target: Interactable = null
var _act_id := ""
var _goal := Vector3.INF
var _think := 0.0
var _stuck_t := 0.0
var _avoid_t := 0.0
var _avoid_sign := 1.0
var _last_pos := Vector3.ZERO
var _home := Vector3.ZERO
var _mold: MoldStation = null
var _last_task := "-"


func data() -> Dictionary:
	if index < Game.workers.size():
		return Game.workers[index]
	return {}


func task() -> String:
	return str(data().get("task", ""))


func _ready() -> void:
	var d := data()
	display_name = str(d.get("name", "İşçi"))
	collision_layer = 8
	collision_mask = 1 | 4
	var m := WorkerModels.find(str(d.get("model", "koylu")))
	_setup_actor(m.get("tint", Color(1, 1, 1)), str(m.get("fbx", "")))
	_last_pos = global_position
	add_to_group("workers")


func carry_cap() -> int:
	return 6 + 2 * int(data().get("cap", 0))


func speed_mult() -> float:
	return 0.9 * (1.0 + 0.15 * int(data().get("spd", 0)))


func action_mult() -> float:
	return 1.0 + 0.12 * int(data().get("spd", 0))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	if anim.is_busy():
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		move_and_slide()
		_feed()
		return
	_think -= delta
	if _think <= 0.0:
		_think = 0.35
		_decide()
	var hv := Vector3.ZERO
	if _goal != Vector3.INF:
		var d := Vector3(_goal.x - global_position.x, 0, _goal.z - global_position.z)
		var arrived := d.length() < 0.3 or (_target != null and _target.in_range(global_position) and d.length() < 0.9)
		if arrived:
			_arrive()
		else:
			hv = _steer(d, delta)
	var cur := Vector3(velocity.x, 0, velocity.z)
	cur = cur.move_toward(hv, 14.0 * delta * maxf(1.0, cur.length()))
	velocity.x = cur.x
	velocity.z = cur.z
	if cur.length() > 0.2:
		var yaw := atan2(-cur.x, -cur.z)
		facing_yaw = facing_yaw + clampf(angle_difference(facing_yaw, yaw), -9.0 * delta, 9.0 * delta)
		rotation.y = facing_yaw
	move_and_slide()
	_keep_in_bounds()
	_footsteps(delta, cur.length())
	_feed()


func _feed() -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	anim.speed = hv.length()
	anim.forward_speed = hv.dot(-global_transform.basis.z)
	anim.sprinting = false
	anim.carry = carry_state()
	anim.turning = 0.0


## Yön bulma: hedefe doğru, önündeki engeli ışınlarla görüp en uygun açıya döner;
## takılırsa bir süre yana sapar.
func _steer(d: Vector3, delta: float) -> Vector3:
	var dir := d.normalized()
	var spd := max_speed(false, true)
	if d.length() < 1.6:
		spd *= clampf(d.length() / 1.6, 0.45, 1.0)
	var best := dir
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.3, 0)
	var look := minf(1.3, d.length())
	var angles := [0.0, 0.45, -0.45, 0.9, -0.9, 1.35, -1.35]
	if _avoid_t > 0.0:
		_avoid_t -= delta
		angles = [_avoid_sign * 1.2, _avoid_sign * 0.7, _avoid_sign * 1.6, 0.0]
	for a in angles:
		var cand := dir.rotated(Vector3.UP, a)
		var q := PhysicsRayQueryParameters3D.create(from, from + cand * (look + 0.3))
		q.collision_mask = 1 | 4
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		# engel hedeften daha uzaktaysa yol açık sayılır
		if hit.is_empty() or (a == 0.0 and from.distance_to(hit["position"]) > d.length() + 0.05):
			best = cand
			break
	# takılma denetimi
	var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
	_last_pos = global_position
	if moved < spd * delta * 0.25:
		_stuck_t += delta
		if _stuck_t > 0.6:
			_stuck_t = 0.0
			_avoid_t = 0.9
			_avoid_sign = -_avoid_sign
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	return best * spd


func _keep_in_bounds() -> void:
	var b: Rect2 = world.get("bounds") if world != null else Rect2(-1e6, -1e6, 2e6, 2e6)
	var p := global_position
	if not (is_finite(p.x) and is_finite(p.z)):
		global_position = _home
		velocity = Vector3.ZERO
		return
	p.x = clampf(p.x, b.position.x, b.end.x)
	p.z = clampf(p.z, b.position.y, b.end.y)
	global_position = p


func _go(st: Interactable, id: String, msg: String) -> void:
	status = msg
	if st != _target or id != _act_id:
		_target = st
		_act_id = id
		_goal = st.work_point(global_position)
		_avoid_t = 0.0


func _idle(msg: String) -> void:
	status = msg
	_target = null
	_act_id = ""
	# görev alanının yanında bekle
	var near := _home
	if global_position.distance_to(near) > 1.5:
		_goal = near
	else:
		_goal = Vector3.INF


func _arrive() -> void:
	_goal = Vector3.INF
	if _target == null:
		velocity = Vector3.ZERO
		return
	var act := _target.get_action(self)
	if act.get("enabled", false) and str(act.get("id", "")) == _act_id:
		velocity = Vector3.ZERO
		_target.do_action(self, _act_id)
		jobs_done += 1
	_target = null
	_act_id = ""
	_think = 0.15


# ------------------------------------------------------------------ görev mantığı
func _decide() -> void:
	if _target != null and _goal != Vector3.INF:
		# yoldayken hedefin hâlâ geçerli olup olmadığına bak
		var act := _target.get_action(self)
		if act.get("enabled", false) and str(act.get("id", "")) == _act_id:
			return
		_release_mold()
		_target = null
		_act_id = ""
	var t := task()
	if t != _last_task:
		# görev değişti: elindekini bırak, ayırdığı kalıbı serbest bırak
		_last_task = t
		if _mold != null and is_instance_valid(_mold) and _mold.reserved_by == self:
			_mold.reserved_by = null
		_mold = null
		_drop_any()
	var trough: MixTrough = world.get("mud_pit")
	var inv_k := inv.kind
	_home = _task_home(t)
	match t:
		"":
			_drop_any()
			_idle("Görev bekliyor")
		"su":
			if inv_k == BrickInventory.Kind.WATER:
				if trough.water < trough.cap():
					_go(trough, "add_water", "Suyu tekneye taşıyor")
				else:
					_idle("Tekne suyla dolu")
			elif not inv.is_empty():
				_drop_any()
			elif trough.water < trough.cap():
				_go(world.get("well"), "draw", "Kuyudan su çekiyor")
			else:
				_idle("Tekne suyla dolu")
		"toprak":
			if inv_k == BrickInventory.Kind.SOIL:
				if trough.soil < trough.cap():
					_go(trough, "add_soil", "Toprağı tekneye taşıyor")
				else:
					_idle("Tekne toprakla dolu")
			elif not inv.is_empty():
				_drop_any()
			elif trough.soil < trough.cap():
				_go(world.get("soil_pile"), "take", "Toprak çıkarıyor")
			else:
				_idle("Tekne toprakla dolu")
		"camur":
			if inv_k == BrickInventory.Kind.STRAW:
				if trough.straw < trough.cap():
					_go(trough, "add_straw", "Saman ekliyor")
				else:
					_drop_any()
			elif not inv.is_empty():
				_drop_any()
			elif trough.can_mix() and trough.mud == 0:
				_go(trough, "mix", "Çamuru karıştırıyor")
			elif trough.can_mix() and trough.mud < trough.cap():
				_go(trough, "mix", "Çamuru karıştırıyor")
			elif trough.straw < trough.cap() and trough.straw <= maxi(trough.soil, trough.water):
				_go(world.get("straw_pile"), "take", "Saman getiriyor")
			else:
				_idle("Toprak ve su bekleniyor" if trough.mud < trough.cap() else "Tekne çamurla dolu")
		"kalip":
			_do_molding(trough)
		"kurutma":
			if inv_k == BrickInventory.Kind.WET:
				var yard: DryingYard = world.get("yard")
				if yard.free_slots() > 0:
					_go(yard, "place", "Yaş kerpiçleri kurumaya diziyor")
				else:
					_idle("Kurutma alanı dolu")
			elif not inv.is_empty():
				_drop_any()
			else:
				var m := _find_mold([MoldStation.S.DEMOLDED])
				if m != null:
					_go(m, "take", "Kalıptan yaş kerpiç alıyor")
				else:
					_idle("Kalıptan çıkan kerpiç bekleniyor")
		"toplama":
			var yard2: DryingYard = world.get("yard")
			if inv_k == BrickInventory.Kind.DRY:
				var plat: Interactable = _line_platform()
				if plat != null and plat.get_action(self).get("enabled", false):
					_go(plat, "load", "Kerpiçleri silindirli hatta yüklüyor")
				else:
					var store: BrickStore = world.get("store")
					if store.space() > 0:
						_go(store, "put", "Kerpiçleri depoya istifliyor")
					else:
						_idle("Depo dolu")
			elif not inv.is_empty():
				_drop_any()
			elif yard2.dry_count() > 0:
				_go(yard2, "collect", "Kuruyan kerpiçleri topluyor")
			else:
				_idle("Kuruyan kerpiç bekleniyor")
		"insaat":
			var site: ConstructionSite = world.call("active_site")
			if site == null:
				_drop_any()
				_idle("Ev tamamlandı")
				return
			if inv_k == BrickInventory.Kind.DRY:
				if site.remaining_need(0) > 0:
					_go(site.delivery, "deliver", "Kerpiçleri inşaata taşıyor")
				else:
					_idle("Ev için kerpiç tamam")
			elif not inv.is_empty():
				_drop_any()
			elif site.remaining_need(0) <= 0:
				_idle("Ev için kerpiç tamam")
			else:
				var store2: BrickStore = world.get("store")
				var yard3: DryingYard = world.get("yard")
				if store2.count > 0:
					_go(store2, "take", "Depodan kerpiç alıyor")
				elif yard3.dry_count() > 0:
					_go(yard3, "collect", "Kuru kerpiç alıyor")
				else:
					_idle("Kuru kerpiç bekleniyor")


func _do_molding(trough: MixTrough) -> void:
	# önce kendi başladığı kalıbı bitir (dök → bastır → kaldır)
	var m := _find_mold([MoldStation.S.POURED, MoldStation.S.FILLED])
	if m != null:
		_mold = m
		m.reserved_by = self
		var id := "fill" if m.state == MoldStation.S.POURED else "lift"
		_go(m, id, "Kerpiç kalıplıyor")
		return
	_release_mold()
	if inv.kind == BrickInventory.Kind.MUD:
		var e := _find_mold([MoldStation.S.EMPTY])
		if e != null:
			_mold = e
			e.reserved_by = self
			_go(e, "pour", "Çamuru kalıba döküyor")
		else:
			_idle("Boş kalıp bekleniyor")
		return
	if not inv.is_empty():
		_drop_any()
		return
	if trough.mud > 0 and _find_mold([MoldStation.S.EMPTY]) != null:
		_go(trough, "take_mud", "Tekneden çamur alıyor")
	elif trough.mud <= 0:
		_idle("Çamur bekleniyor")
	else:
		_idle("Kalıplar dolu — yaş kerpiçler taşınmalı")


func _find_mold(states: Array) -> MoldStation:
	var best: MoldStation = null
	var bd := INF
	for mm in world.get("molds"):
		var ms := mm as MoldStation
		if not ms.visible or not (ms.state in states):
			continue
		if ms.reserved_by != null and ms.reserved_by != self and is_instance_valid(ms.reserved_by):
			continue
		var d := ms.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = ms
	return best


func _release_mold() -> void:
	if _mold != null and is_instance_valid(_mold) and _mold.reserved_by == self:
		if _mold.state == MoldStation.S.EMPTY or _mold.state == MoldStation.S.DEMOLDED:
			_mold.reserved_by = null
	if _mold != null and (_mold.state == MoldStation.S.EMPTY or _mold.state == MoldStation.S.DEMOLDED):
		_mold = null


func _line_platform() -> Interactable:
	var auto: AutomationSystem = world.get("automation")
	if auto == null or auto.level <= 0 or not auto.platform.visible:
		return null
	return auto.platform


func _drop_any() -> void:
	if not inv.is_empty():
		inv.clear()


func _task_home(t: String) -> Vector3:
	var p := Vector3.ZERO
	match t:
		"su":
			p = (world.get("well") as Node3D).global_position + Vector3(1.6, 0, 1.0)
		"toprak":
			p = (world.get("soil_pile") as Node3D).global_position + Vector3(1.4, 0, 0.6)
		"camur":
			p = (world.get("mud_pit") as Node3D).global_position + Vector3(0, 0, -1.8)
		"kalip":
			p = (world.get("molds")[0] as Node3D).global_position + Vector3(1.3, 0, 0.6)
		"kurutma":
			p = (world.get("yard") as Node3D).global_position + Vector3(-3.2, 0, 0.0)
		"toplama":
			p = (world.get("store") as Node3D).global_position + Vector3(0, 0, 1.4)
		"insaat":
			p = (world.get("store") as Node3D).global_position + Vector3(-1.4, 0, -0.4)
		_:
			p = Vector3(-1.5 + index * 0.9, 0, 6.5)
	return p + Vector3(float(index % 3) * 0.5 - 0.5, 0, float(index / 3) * 0.5)


func status_text() -> String:
	if anim.is_busy():
		return status
	return status
