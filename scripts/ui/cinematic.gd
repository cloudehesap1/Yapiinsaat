class_name Cinematic
extends CanvasLayer
## Açılış sinematiği (~30 sn). Mevcut harita ve modellerle: kamera üretim alanını,
## kurutma alanını ve ilk şantiyeyi farklı açılardan gösterir, sonra yaşlı ustaya
## yaklaşır; usta çalışmaya hazırlanır ve kamera oyuncuya geçer.

signal finished

var world: Node
var cam: Camera3D
var _bar_top: ColorRect
var _bar_bot: ColorRect
var _caption: Label
var _skip: Button
var _fade: ColorRect
var _done := false
var _shots: Array = []
var _elapsed := 0.0
var _captions: Array = []   # [zaman, metin, süre]
var _cap_i := 0
var _anim_events: Array = []
var total := 0.0


func _ready() -> void:
	layer = 20
	cam = Camera3D.new()
	cam.fov = 48.0
	cam.cull_mask = 1
	world.add_child(cam)
	cam.make_current()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_bar_top = ColorRect.new()
	_bar_top.color = Color(0.02, 0.015, 0.01)
	_bar_top.anchor_right = 1.0
	_bar_top.offset_bottom = 0.0
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_top)
	_bar_bot = ColorRect.new()
	_bar_bot.color = Color(0.02, 0.015, 0.01)
	_bar_bot.anchor_top = 1.0
	_bar_bot.anchor_right = 1.0
	_bar_bot.anchor_bottom = 1.0
	_bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bar_bot)
	_caption = Label.new()
	_caption.anchor_left = 0.1
	_caption.anchor_right = 0.9
	_caption.anchor_top = 1.0
	_caption.anchor_bottom = 1.0
	_caption.offset_top = -86
	_caption.offset_bottom = -14
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", load("res://assets/fonts/CrimsonText-SemiBold.ttf"))
	_caption.add_theme_font_size_override("font_size", 38)
	_caption.add_theme_color_override("font_color", Color(0.98, 0.93, 0.82))
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.modulate.a = 0.0
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_caption)
	_skip = Button.new()
	_skip.text = "Geç  ›"
	_skip.flat = true
	_skip.anchor_left = 1.0
	_skip.anchor_right = 1.0
	_skip.offset_left = -170
	_skip.offset_right = -24
	_skip.offset_top = 16
	_skip.offset_bottom = 70
	_skip.add_theme_font_override("font", load("res://assets/fonts/FiraSans-SemiBold.ttf"))
	_skip.add_theme_font_size_override("font_size", 24)
	_skip.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72, 0.85))
	_skip.pressed.connect(skip)
	root.add_child(_skip)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func play() -> void:
	var p: Node3D = world.get("player")
	var pp := p.global_position
	var yard: Node3D = world.get("yard")
	var site: ConstructionSite = world.call("active_site")
	var sp := site.global_position if site != null else Vector3(0, 0, -13)
	var pc: Camera3D = (world.get("player") as PlayerController).camera
	# [süre, başlangıç konumu, bitiş konumu, başlangıç bakış, bitiş bakış]
	_shots = [
		[7.0, Vector3(34, 20, 30), Vector3(18, 14, 26), Vector3(0, 0, -8), Vector3(-2, 0, -6)],
		[6.5, Vector3(11, 3.2, 8.5), Vector3(-1.5, 2.6, 9.5), yard.global_position, Vector3(-4, 0.4, 2.0)],
		[6.5, sp + Vector3(9, 4.5, 9), sp + Vector3(-6, 6.5, 8), sp + Vector3(0, 0.8, 0), sp + Vector3(0, 1.0, -2)],
		[7.0, pp + Vector3(5.5, 3.2, 6.0), pp + Vector3(1.1, 1.55, 2.4), pp + Vector3(0, 1.3, 0), pp + Vector3(0, 1.45, 0)],
		[3.0, pp + Vector3(1.1, 1.55, 2.4), pc.global_position, pp + Vector3(0, 1.45, 0), pp + Vector3(0, 1.45, 0)],
	]
	total = 0.0
	for s in _shots:
		total += float(s[0])
	_captions = [
		[1.2, "Her büyük yapı küçük bir başlangıçla yükselir.", 5.0],
		[14.2, "Malzemeni hazırla, tuğlalarını üret ve ustalığını göster.", 5.2],
		[23.6, "Şimdi inşa etme zamanı.", 4.0],
	]
	# Usta: yaklaşırken çalışmaya hazırlanır (eğilip yerden alır, doğrulur)
	var pl := world.get("player") as PlayerController
	pl.face_point(pp + Vector3(1.0, 0, 2.0))
	var prepare := func():
		pl.face_point(pp + Vector3(-1.0, 0, -1.0))
		pl.start_action("pick_up", 99.0, Callable())
	var turn_to_work := func():
		pl.face_point((world.get("mud_pit") as Node3D).global_position)
	_anim_events = [[22.0, prepare, false], [25.5, turn_to_work, false]]
	_elapsed = 0.0
	var tw := create_tween()
	tw.tween_property(_bar_top, "offset_bottom", 64.0, 1.2)
	tw.parallel().tween_property(_bar_bot, "offset_top", -64.0, 1.2)
	tw.parallel().tween_property(_fade, "color:a", 0.0, 1.4)
	_apply_camera(0.0)


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	_apply_camera(_elapsed)
	for e in _anim_events:
		if not e[2] and _elapsed >= e[0]:
			e[2] = true
			(e[1] as Callable).call()
	if _cap_i < _captions.size() and _elapsed >= float(_captions[_cap_i][0]):
		_show_caption(str(_captions[_cap_i][1]), float(_captions[_cap_i][2]))
		_cap_i += 1
	if _elapsed >= total:
		_finish()


func _apply_camera(t: float) -> void:
	var acc := 0.0
	for i in range(_shots.size()):
		var s: Array = _shots[i]
		var d: float = s[0]
		if t <= acc + d or i == _shots.size() - 1:
			var k := clampf((t - acc) / d, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			var pos: Vector3 = (s[1] as Vector3).lerp(s[2], k)
			var look: Vector3 = (s[3] as Vector3).lerp(s[4], k)
			cam.global_position = pos
			if pos.distance_to(look) > 0.05:
				cam.look_at(look, Vector3.UP)
			return
		acc += d


func _show_caption(text: String, dur: float) -> void:
	_caption.text = text
	var tw := create_tween()
	tw.tween_property(_caption, "modulate:a", 1.0, 0.8)
	tw.tween_interval(maxf(0.5, dur - 1.6))
	tw.tween_property(_caption, "modulate:a", 0.0, 0.8)


func skip() -> void:
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	var pl := world.get("player") as PlayerController
	if pl.anim.is_busy():
		pl.anim.interrupt()
	var tw := create_tween()
	tw.tween_property(_bar_top, "offset_bottom", 0.0, 0.5)
	tw.parallel().tween_property(_bar_bot, "offset_top", 0.0, 0.5)
	tw.parallel().tween_property(_caption, "modulate:a", 0.0, 0.3)
	var end := func():
		cam.queue_free()
		finished.emit()
	tw.tween_callback(end)
