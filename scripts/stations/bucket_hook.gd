class_name BucketHook
extends Interactable
## Kuyunun yanında, yerde duran ahşap kova. Usta işe kovasını alarak başlar
## (toprak, su ve çamur kovayla taşınır). Bir kez alınır.

var _bucket: Node3D


func _ready() -> void:
	radius = 1.5
	title = "Kova"
	var wood := Vis.wood_material(false)
	var light := Vis.wood_material(true)
	var band := Vis.mat(Color(0.26, 0.25, 0.24), 0.45, 0.6)
	_bucket = Node3D.new()
	_bucket.position = Vector3(0, 0.15, 0)
	add_child(_bucket)
	Vis.cyl(_bucket, 0.17, 0.14, 0.3, Vector3.ZERO, light, Vector3.ZERO, 14)
	Vis.cyl(_bucket, 0.172, 0.172, 0.025, Vector3(0, 0.11, 0), band, Vector3.ZERO, 14)
	Vis.cyl(_bucket, 0.152, 0.152, 0.025, Vector3(0, -0.1, 0), band, Vector3.ZERO, 14)
	Vis.box(_bucket, Vector3(0.36, 0.018, 0.018), Vector3(0, 0.2, 0), band, Vector3(0, 0, 0.5))
	# yanında küçük bir yedek kova ve tabure (süs)
	Vis.cyl(self, 0.16, 0.13, 0.28, Vector3(-0.45, 0.14, 0.3), light, Vector3(0.0, 0.0, 0.0), 12)
	refresh()


func refresh() -> void:
	_bucket.visible = not Game.has_bucket


func get_action(a: Actor) -> Dictionary:
	if Game.has_bucket or not (a is PlayerController):
		return {}
	if not a.inv.is_empty() or a.cart != null:
		return {"id": "take", "label": "Kovayı Al", "enabled": false, "reason": "Önce elindekini bırak"}
	return {"id": "take", "label": "Kovayı Al", "enabled": true}


func do_action(a: Actor, id: String) -> void:
	if id != "take":
		return
	a.face_point(global_position)
	var commit := func():
		Game.has_bucket = true
		refresh()
		Sfx.play("bucket", global_position, -4.0)
	a.start_action("pick_up", 0.5, commit)
