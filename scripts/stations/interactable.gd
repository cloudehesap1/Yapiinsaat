class_name Interactable
extends Node3D
## Etkileşim noktası tabanı.

var radius := 1.6
var title := ""


func _enter_tree() -> void:
	add_to_group("interactables")


## Aktörün erişim mesafesinde mi (XZ düzlemi)
func in_range(pos: Vector3) -> bool:
	var d := Vector2(pos.x - global_position.x, pos.z - global_position.z).length()
	return d <= radius


func range_score(pos: Vector3) -> float:
	return Vector2(pos.x - global_position.x, pos.z - global_position.z).length() / maxf(radius, 0.1)


## {"id", "label", "enabled", "reason"}  — boş sözlük: bu aktöre bir şey sunulmaz
func get_action(_a: Actor) -> Dictionary:
	return {}


func do_action(_a: Actor, _id: String) -> void:
	pass


## İşçilerin duracağı nokta
## Kova/kucak yalnızca teknenin alabileceği kadar doldurulur (taşıyıp geri getirme yok)
func trough_room(kind: String) -> int:
	var tr: Node = get_parent().get("mud_pit") if get_parent() != null else null
	if tr == null:
		return 99
	var c: int = tr.call("cap")
	return maxi(0, c - int(tr.get(kind)))


func work_point(from: Vector3) -> Vector3:
	var d := Vector3(from.x - global_position.x, 0, from.z - global_position.z)
	if d.length() < 0.01:
		d = Vector3(0, 0, 1)
	return global_position + d.normalized() * radius * 0.7


## Görsel: elden hedefe uçan tuğla (yay çizerek)
static func fly_brick(parent: Node, from: Vector3, to: Vector3, mat: Material, dur: float, delay: float, rot_to := 0.0, on_land := Callable(), arc := 0.45, sx := 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Vis.brick_mesh()
	mi.material_override = mat
	mi.top_level = true
	mi.scale = Vector3(sx, 1.0, 1.0)
	parent.add_child(mi)
	mi.global_position = from
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		var show := func(): mi.visible = true
		tw.tween_callback(show)
	var start_rot := mi.rotation.y
	var step := func(t: float):
		var p := from.lerp(to, t)
		p.y += sin(t * PI) * arc
		mi.global_position = p
		mi.rotation.y = lerp_angle(start_rot, rot_to, t)
		mi.rotation.x = sin(t * PI) * 0.4
	var land := func():
		if on_land.is_valid():
			on_land.call()
		mi.queue_free()
	tw.tween_method(step, 0.0, 1.0, dur)
	tw.tween_callback(land)
