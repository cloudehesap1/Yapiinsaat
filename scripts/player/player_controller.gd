class_name PlayerController
extends Actor
## Oyuncu: joystick ile hareket (kameraya göre), sağ alanda kamera, bağlama
## duyarlı etkileşim. Aksiyon sırasında joystick hareket ettirilirse aksiyon
## güvenle kesilir ve karakter normal harekete döner.

signal target_changed

var cam_yaw := 0.6
var cam_pitch := -0.4
var cam_dist := 5.0
var move_input := Vector2.ZERO     # UI joystick: x sağ, y ileri
var sprint := false
var _kb_sprint := false
var bot_active := false
var bot_input := Vector2.ZERO
var current_target: Interactable = null
var current_action := {}
var camera: Camera3D
var _pivot: Node3D
var _spring: SpringArm3D
var _scan_t := 0.0
var _turning := 0.0
var world: Node = null
var input_enabled := true
var interior_cam := false        # evin içindeyken kamera dikleşir (duvar ustayı kapatmaz)
var _interior_k := 0.0
var _guide_tw: Tween


func _ready() -> void:
	display_name = "Usta"
	collision_layer = 2
	collision_mask = 1 | 4
	_setup_actor()
	_pivot = Node3D.new()
	_pivot.name = "CamPivot"
	_pivot.top_level = true
	add_child(_pivot)
	_spring = SpringArm3D.new()
	_spring.collision_mask = 1
	_spring.margin = 0.25
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	_spring.shape = sph
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.1
	camera.far = 260.0
	_spring.add_child(camera)
	camera.current = true
	_pivot.global_position = global_position + Vector3(0, 1.45, 0)
	_apply_cam()


func _apply_cam() -> void:
	cam_pitch = clampf(cam_pitch, -1.25, -0.08)
	cam_dist = clampf(cam_dist, 2.8, 22.0)
	_pivot.rotation = Vector3(0, cam_yaw, 0)
	_spring.rotation = Vector3(lerpf(cam_pitch, minf(cam_pitch, -1.05), smoothstep(0.0, 1.0, _interior_k)), 0, 0)
	_spring.spring_length = cam_dist


func rotate_camera(dx: float, dy: float) -> void:
	var k := float(Game.settings.get("cam_sens", 1.0))
	cam_yaw -= dx * 0.006 * k
	cam_pitch -= dy * 0.005 * k
	_apply_cam()


func zoom_camera(factor: float) -> void:
	cam_dist *= factor
	_apply_cam()


func _keyboard_input() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y -= 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1
	return v.limit_length(1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E, KEY_SPACE:
				interact()
			KEY_Q:
				drop()
			KEY_SHIFT:
				_kb_sprint = not _kb_sprint


func _physics_process(delta: float) -> void:
	var inp := bot_input if bot_active else (move_input + _keyboard_input()).limit_length(1.0)
	if not input_enabled:
		inp = Vector2.ZERO
	var mag := inp.length()
	# Hızlı koşu düğmesi yok: yetenek alınmışsa joystick sonuna kadar itilince usta hızlı koşar
	sprint = Game.can_sprint() and (mag > 0.93 or (_kb_sprint and mag > 0.6))
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	_turning = 0.0
	if anim.is_busy():
		if mag > 0.35:
			cancel_action()
		else:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			move_and_slide()
			_post_move()
			_feed_anim()
			_update_camera(delta)
			return
	var fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var dir := right * inp.x + fwd * inp.y
	var hv := Vector3(velocity.x, 0, velocity.z)
	var target_v := Vector3.ZERO
	if mag > 0.08:
		dir = dir.normalized()
		var target_yaw := atan2(-dir.x, -dir.z)
		var diff := angle_difference(facing_yaw, target_yaw)
		var run := mag > 0.62
		var spd := max_speed(sprint, run)
		if not run:
			spd *= lerpf(0.55, 1.0, clampf((mag - 0.08) / 0.54, 0.0, 1.0))
		if absf(diff) > deg_to_rad(110.0) and hv.length() < 0.6 and cart == null:
			# yerinde dönüş
			_turning = -signf(diff)
			facing_yaw += clampf(diff, -7.0 * delta, 7.0 * delta)
		elif cart != null:
			# El arabası: yön değiştirme yavaş; tam ters yöne basılırsa geri çekilir
			var fwdv := -global_transform.basis.z
			var dd := dir.dot(fwdv)
			if dd < -0.8:
				target_v = -fwdv * spd * 0.55
			else:
				facing_yaw += clampf(diff, -3.2 * delta, 3.2 * delta)
				target_v = fwdv * spd * clampf((dd + 0.25) / 1.25, 0.2, 1.0)
		else:
			facing_yaw += clampf(diff, -11.0 * delta, 11.0 * delta)
			# bakış yönü hedefe yaklaştıkça hızlan (ani kaymayı önler)
			var align := clampf(1.0 - absf(diff) / PI, 0.25, 1.0)
			target_v = dir * spd * align
		rotation.y = facing_yaw
	var accel := 14.0 if target_v.length() > hv.length() else 18.0
	hv = hv.move_toward(target_v, accel * delta * maxf(1.0, hv.length()))
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	_post_move()
	_footsteps(delta, hv.length())
	_feed_anim()
	_update_camera(delta)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.1
		_scan_targets()


## Oynanış alanı sınırı + güvenlik: konum/hız bozulursa (NaN) güvenli noktaya dön.
var _bound_toast := 0.0
var last_safe := Vector3.ZERO


func _post_move() -> void:
	var p := global_position
	if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)) or not (is_finite(velocity.x) and is_finite(velocity.z)):
		velocity = Vector3.ZERO
		global_position = last_safe
		return
	if p.y < -2.0:
		p.y = 0.05
	var b: Rect2 = world.get("bounds") if world != null and world.get("bounds") != null else Rect2(-1e6, -1e6, 2e6, 2e6)
	var cx := clampf(p.x, b.position.x, b.end.x)
	var cz := clampf(p.z, b.position.y, b.end.y)
	if cx != p.x or cz != p.z:
		p.x = cx
		p.z = cz
		if cx != global_position.x:
			velocity.x = 0.0
		if cz != global_position.z:
			velocity.z = 0.0
		_bound_toast -= get_physics_process_delta_time()
		if _bound_toast <= 0.0 and input_enabled:
			_bound_toast = 4.0
			Game.toast.emit("Çalışma alanının sınırı — geri dön, usta")
	else:
		_bound_toast = maxf(_bound_toast - get_physics_process_delta_time(), 0.0)
	global_position = p
	last_safe = p


func _feed_anim() -> void:
	var hv := Vector3(velocity.x, 0, velocity.z)
	anim.speed = hv.length()
	anim.forward_speed = hv.dot(-global_transform.basis.z)
	anim.sprinting = sprint
	anim.carry = carry_state()
	anim.turning = _turning


func _update_camera(delta: float) -> void:
	var target := global_position + Vector3(0, 1.45, 0)
	_pivot.global_position = _pivot.global_position.lerp(target, 1.0 - exp(-10.0 * delta))
	var want := 1.0 if interior_cam else 0.0
	if absf(_interior_k - want) > 0.0001:
		_interior_k = move_toward(_interior_k, want, delta * 1.8)
		var k := smoothstep(0.0, 1.0, _interior_k)
		_spring.rotation.x = lerpf(cam_pitch, minf(cam_pitch, -1.05), k)


func _scan_targets() -> void:
	var best: Interactable = null
	var best_act := {}
	var best_score := INF
	for n in get_tree().get_nodes_in_group("interactables"):
		var it := n as Interactable
		if it == null or not it.is_visible_in_tree():
			continue
		# El arabası iterken araba da erişim noktası sayılır (oyuncu 1.3 m arkada)
		var probe := global_position
		if not it.in_range(probe):
			if cart != null and it.in_range(cart.global_position):
				probe = cart.global_position
			else:
				continue
		var act := it.get_action(self)
		if act.is_empty():
			continue
		var score := it.range_score(probe)
		if act.get("enabled", false):
			score -= 10.0
			# elindekini bir yere koyan/teslim eden iş, aynı yükten daha fazla almaktan önce gelir
			if str(act.get("id", "")) in ["place", "put_down", "deliver", "load", "load_cart", "pour", "add_water", "add_soil", "add_straw", "unload"]:
				score -= 2.0
		if score < best_score:
			best_score = score
			best = it
			best_act = act
	var changed: bool = best != current_target or best_act.get("label", "") != current_action.get("label", "") or best_act.get("enabled", false) != current_action.get("enabled", false)
	current_target = best
	current_action = best_act
	if changed:
		target_changed.emit()


func refresh_target() -> void:
	_scan_targets()


func interact() -> bool:
	if anim.is_busy():
		return false
	_scan_targets()
	if current_target == null or not current_action.get("enabled", false):
		if current_target != null:
			Sfx.play("click", null, -10.0)
		return false
	current_target.do_action(self, current_action.get("id", ""))
	return true


## Bırak: arabayı park et / tuğlaları yere yığ / çamuru dök
func drop() -> bool:
	if anim.is_busy():
		return false
	if cart != null:
		cart.detach()
		return true
	if inv.is_empty():
		return false
	if not BrickInventory.is_brick(inv.kind):
		# kova (toprak/su/çamur) boşaltılır, saman bırakılır
		var was := inv.kind
		var discard := func():
			inv.clear()
			Sfx.play("pour" if was == BrickInventory.Kind.WATER else ("straw" if was == BrickInventory.Kind.STRAW else "splat"), global_position, -4.0)
		start_action("place_brick", 0.5, discard)
		return true
	var k := inv.kind
	var n := inv.count
	var spot := global_position - global_transform.basis.z * 0.75
	var commit := func():
		inv.clear()
		var pile := BrickPile.new()
		pile.setup(k, n)
		get_tree().current_scene.add_child(pile)
		pile.global_position = Vector3(spot.x, 0.0, spot.z)
		pile.rotation.y = facing_yaw
		Sfx.play("brick_down", spot, -3.0)
	start_action("place_brick", 0.5, commit)
	return true


## Eğitim: kamerayı yumuşakça hedefe çevir (oyuncunun kontrolünü kilitlemez)
func guide_camera(target: Vector3) -> void:
	var d := target - global_position
	d.y = 0
	if d.length() < 1.0:
		return
	var want := atan2(-d.x, -d.z)
	var start := cam_yaw
	var delta_y := angle_difference(start, want)
	if absf(delta_y) < 0.35:
		return
	if _guide_tw != null and _guide_tw.is_valid():
		_guide_tw.kill()
	_guide_tw = create_tween()
	var step := func(t: float):
		cam_yaw = start + delta_y * t
		_apply_cam()
	_guide_tw.tween_method(step, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func snap_camera() -> void:
	_pivot.global_position = global_position + Vector3(0, 1.45, 0)
	_apply_cam()
