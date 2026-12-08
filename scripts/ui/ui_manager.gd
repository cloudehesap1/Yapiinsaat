class_name UIManager
extends CanvasLayer
## Yatay mobil arayüz. Dokunmatik girişleri kendisi dağıtır (çoklu dokunma):
## sol taraf = sanal joystick, sağ taraf = kamera (sürükle / iki parmak yakınlaştır),
## butonlar dokunulduğu anda tepki verir (gecikme yok).

var world: Node
var player: PlayerController

var _root: Control
var _money_lbl: Label
var _level_lbl: Label
var _proj_lbl: Label
var _proj_bar: ProgressBar
var _hint_lbl: Label
var _carry_lbl: Label
var _toast_lbl: Label
var _toast_t := 0.0
var _action_btn: Panel
var _action_lbl: Label
var _reason_lbl: Label
var _drop_btn: Panel
var _drop_lbl: Label
var _sprint_btn: Panel
var _sprint_lbl: Label
var _shop_btn: Panel
var _menu_btn: Panel
var _zoom_in: Panel
var _zoom_out: Panel
var _joy_base: Panel
var _joy_knob: Panel
var _shop: PanelContainer
var _shop_list: VBoxContainer
var _done_panel: PanelContainer
var _done_lbl: Label
var _menu: PanelContainer
var _modal_open := false

var _buttons: Array = []     # [Control, Callable]
var _touch_btn := {}         # index -> Control
var _joy_index := -1
var _joy_center := Vector2.ZERO
var _cam_touches := {}       # index -> pos
var _pinch_d := 0.0
const JOY_R := 95.0

var C_PANEL := Color(0.16, 0.11, 0.07, 0.82)
var C_BORDER := Color(0.85, 0.66, 0.36, 0.9)
var C_TEXT := Color(1.0, 0.94, 0.82)


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var th := Theme.new()
	th.default_font_size = 22
	_root.theme = th
	_build_hud()
	_build_shop()
	_build_done()
	_build_menu()
	Game.money_changed.connect(func(_v): _refresh_top())
	Game.xp_changed.connect(func(_v): _refresh_top())
	Game.toast.connect(show_toast)
	Game.upgrades_changed.connect(_refresh_shop)
	_refresh_top()


# ------------------------------------------------------------------ yardımcılar
func _style(bg: Color, border: Color, radius := 16, bw := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color(0, 0, 0, 0.25)
	s.shadow_size = 4
	return s


func _label(parent: Control, text: String, size := 22, color := Color(1, 0.94, 0.82)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Dokunmatik buton (Panel + yazı). Girişi _input dağıtır.
func _touch_button(text: String, size: Vector2, anchor_right: bool, anchor_bottom: bool, offset: Vector2, cb: Callable, font := 24, round_ := true) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size = size
	p.add_theme_stylebox_override("panel", _style(C_PANEL, C_BORDER, int(size.y * 0.5) - 2 if round_ else 16, 3))
	p.anchor_left = 1.0 if anchor_right else 0.0
	p.anchor_right = p.anchor_left
	p.anchor_top = 1.0 if anchor_bottom else 0.0
	p.anchor_bottom = p.anchor_top
	p.offset_left = offset.x
	p.offset_top = offset.y
	p.offset_right = offset.x + size.x
	p.offset_bottom = offset.y + size.y
	_root.add_child(p)
	var l := _label(p, text, font)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 6
	l.offset_right = -6
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.set_meta("label", l)
	_buttons.append([p, cb])
	return p


func _build_hud() -> void:
	# üst sol: para ve seviye
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _style(C_PANEL, C_BORDER, 14, 2))
	top.position = Vector2(16, 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	var hb := VBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(hb)
	_money_lbl = _label(hb, "", 26, Color(1.0, 0.86, 0.4))
	_level_lbl = _label(hb, "", 18)
	# üst orta: proje durumu
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(C_PANEL, C_BORDER, 14, 2))
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.offset_left = -300
	pc.offset_right = 300
	pc.offset_top = 10
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)
	_proj_lbl = _label(vb, "", 20)
	_proj_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_proj_bar = ProgressBar.new()
	_proj_bar.custom_minimum_size = Vector2(560, 14)
	_proj_bar.show_percentage = false
	_proj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.86, 0.62, 0.3)
	fill.set_corner_radius_all(6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.05, 0.03, 0.8)
	bg.set_corner_radius_all(6)
	_proj_bar.add_theme_stylebox_override("fill", fill)
	_proj_bar.add_theme_stylebox_override("background", bg)
	vb.add_child(_proj_bar)
	_hint_lbl = _label(vb, "", 19, Color(0.95, 0.9, 0.65))
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl.custom_minimum_size = Vector2(560, 0)
	# üst sağ butonlar
	_shop_btn = _touch_button("Mağaza", Vector2(130, 60), true, false, Vector2(-290, 12), open_shop, 22, false)
	_menu_btn = _touch_button("Menü", Vector2(120, 60), true, false, Vector2(-146, 12), open_menu, 22, false)
	# alt sağ: etkileşim
	_action_btn = _touch_button("", Vector2(200, 200), true, true, Vector2(-232, -232), _on_action, 26)
	_action_lbl = _action_btn.get_meta("label")
	_reason_lbl = _label(_root, "", 19, Color(1.0, 0.78, 0.55))
	_reason_lbl.anchor_left = 1.0
	_reason_lbl.anchor_right = 1.0
	_reason_lbl.anchor_top = 1.0
	_reason_lbl.anchor_bottom = 1.0
	_reason_lbl.offset_left = -560
	_reason_lbl.offset_right = -20
	_reason_lbl.offset_top = -300
	_reason_lbl.offset_bottom = -240
	_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drop_btn = _touch_button("Bırak", Vector2(120, 120), true, true, Vector2(-372, -150), _on_drop, 22)
	_drop_lbl = _drop_btn.get_meta("label")
	_sprint_btn = _touch_button("Koş", Vector2(110, 110), true, true, Vector2(-372, -290), _on_sprint, 22)
	_sprint_lbl = _sprint_btn.get_meta("label")
	_zoom_in = _touch_button("+", Vector2(64, 64), true, false, Vector2(-86, 160), func(): player.zoom_camera(0.85), 32)
	_zoom_out = _touch_button("−", Vector2(64, 64), true, false, Vector2(-86, 234), func(): player.zoom_camera(1.18), 32)
	# alt orta: taşınan yük
	var cp := PanelContainer.new()
	cp.add_theme_stylebox_override("panel", _style(C_PANEL, C_BORDER, 14, 2))
	cp.anchor_left = 0.5
	cp.anchor_right = 0.5
	cp.anchor_top = 1.0
	cp.anchor_bottom = 1.0
	cp.offset_left = -170
	cp.offset_right = 170
	cp.offset_top = -64
	cp.offset_bottom = -14
	cp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cp)
	_carry_lbl = _label(cp, "", 21)
	_carry_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# joystick
	_joy_base = Panel.new()
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.size = Vector2(JOY_R * 2, JOY_R * 2)
	_joy_base.add_theme_stylebox_override("panel", _style(Color(0.1, 0.07, 0.04, 0.35), Color(1, 0.9, 0.7, 0.55), int(JOY_R), 3))
	_root.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.size = Vector2(84, 84)
	_joy_knob.add_theme_stylebox_override("panel", _style(Color(0.95, 0.8, 0.55, 0.75), Color(1, 1, 1, 0.8), 42, 2))
	_root.add_child(_joy_knob)
	_reset_joystick()
	# bildirim
	_toast_lbl = _label(_root, "", 26, Color(1, 0.95, 0.7))
	_toast_lbl.anchor_left = 0.5
	_toast_lbl.anchor_right = 0.5
	_toast_lbl.offset_left = -400
	_toast_lbl.offset_right = 400
	_toast_lbl.offset_top = 150
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _joy_home() -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	return Vector2(190, vs.y - 190)


func _reset_joystick() -> void:
	_joy_index = -1
	var c := _joy_home()
	_joy_base.position = c - Vector2(JOY_R, JOY_R)
	_joy_knob.position = c - _joy_knob.size * 0.5
	_joy_base.modulate.a = 0.6
	if player != null:
		player.move_input = Vector2.ZERO


# ------------------------------------------------------------------ giriş
func _input(event: InputEvent) -> void:
	if _modal_open or player == null:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_down(st.index, st.position)
		else:
			_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touch_drag(sd.index, sd.position, sd.relative)


func _touch_down(i: int, pos: Vector2) -> void:
	for b in _buttons:
		var c: Control = b[0]
		if c.visible and c.get_global_rect().grow(8).has_point(pos):
			_touch_btn[i] = c
			c.modulate = Color(1.25, 1.15, 0.9)
			var cb: Callable = b[1]
			Sfx.play("click", null, -16.0)
			cb.call()
			get_viewport().set_input_as_handled()
			return
	var vs := get_viewport().get_visible_rect().size
	if pos.x < vs.x * 0.42 and pos.y > vs.y * 0.28 and _joy_index < 0:
		_joy_index = i
		_joy_center = pos
		_joy_base.position = pos - Vector2(JOY_R, JOY_R)
		_joy_knob.position = pos - _joy_knob.size * 0.5
		_joy_base.modulate.a = 1.0
		get_viewport().set_input_as_handled()
		return
	_cam_touches[i] = pos
	if _cam_touches.size() == 2:
		var ks := _cam_touches.keys()
		_pinch_d = (_cam_touches[ks[0]] as Vector2).distance_to(_cam_touches[ks[1]])


func _touch_drag(i: int, pos: Vector2, rel: Vector2) -> void:
	if i == _joy_index:
		var d := pos - _joy_center
		if d.length() > JOY_R:
			# taban parmağı takip eder
			_joy_center = pos - d.normalized() * JOY_R
			_joy_base.position = _joy_center - Vector2(JOY_R, JOY_R)
			d = pos - _joy_center
		_joy_knob.position = _joy_center + d - _joy_knob.size * 0.5
		var v := d / JOY_R
		player.move_input = Vector2(v.x, -v.y).limit_length(1.0)
		return
	if _cam_touches.has(i):
		_cam_touches[i] = pos
		if _cam_touches.size() >= 2:
			var ks := _cam_touches.keys()
			var nd := (_cam_touches[ks[0]] as Vector2).distance_to(_cam_touches[ks[1]])
			if _pinch_d > 10.0 and nd > 10.0:
				player.zoom_camera(_pinch_d / nd)
			_pinch_d = nd
		else:
			player.rotate_camera(rel.x, rel.y)


func _touch_up(i: int) -> void:
	if _touch_btn.has(i):
		(_touch_btn[i] as Control).modulate = Color(1, 1, 1)
		_touch_btn.erase(i)
	if i == _joy_index:
		_reset_joystick()
	_cam_touches.erase(i)
	if _cam_touches.size() < 2:
		_pinch_d = 0.0


func _on_action() -> void:
	if player.interact():
		return
	if player.current_target == null:
		show_toast("Yakında etkileşilecek bir şey yok")


func _on_drop() -> void:
	player.drop()


func _on_sprint() -> void:
	player.sprint = not player.sprint


# ------------------------------------------------------------------ güncelleme
func _process(delta: float) -> void:
	if player == null:
		return
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_lbl.modulate.a = clampf(_toast_t, 0.0, 1.0)
	# etkileşim butonu
	var act := player.current_action
	if player.anim.is_busy():
		_action_lbl.text = "…"
		_action_btn.modulate.a = 0.7
		_reason_lbl.text = ""
	elif act.is_empty():
		_action_lbl.text = "Etkileşim"
		_action_btn.modulate.a = 0.45
		_reason_lbl.text = ""
	else:
		_action_lbl.text = str(act.get("label", ""))
		var en: bool = act.get("enabled", false)
		_action_btn.modulate.a = 1.0 if en else 0.55
		_reason_lbl.text = "" if en else str(act.get("reason", ""))
	# bırak butonu
	if player.cart != null:
		_drop_lbl.text = "Arabayı\nBırak"
		_drop_btn.visible = true
	elif not player.inv.is_empty():
		_drop_lbl.text = "Bırak" if BrickInventory.is_brick(player.inv.kind) else "Çamuru\nDök"
		_drop_btn.visible = true
	else:
		_drop_btn.visible = false
	_sprint_lbl.text = "Koşu\nAÇIK" if player.sprint else "Koş"
	_sprint_btn.modulate = Color(1.2, 1.1, 0.8) if player.sprint else Color(1, 1, 1)
	# yük
	if player.cart != null:
		_carry_lbl.text = "El arabası: %d / %d kuru tuğla" % [player.cart.load_count, player.cart.capacity()]
	elif player.inv.is_empty():
		_carry_lbl.text = "Eller boş  ·  kapasite %d" % Game.carry_cap()
	elif player.inv.kind == BrickInventory.Kind.MUD:
		_carry_lbl.text = "Elde: bir tekne çamur"
	else:
		_carry_lbl.text = "Elde: %d / %d %s" % [player.inv.count, Game.carry_cap(), BrickInventory.kind_name(player.inv.kind)]
	# proje
	var site: ConstructionSite = world.call("active_site")
	if site != null:
		_proj_lbl.text = site.status_text()
		_proj_bar.max_value = site.total()
		_proj_bar.value = site.placed
	else:
		_proj_lbl.text = "Tüm projeler tamamlandı!"
		_proj_bar.value = _proj_bar.max_value
	_hint_lbl.text = str(world.call("objective_text"))


func _refresh_top() -> void:
	_money_lbl.text = "◉ %d akçe" % Game.money
	_level_lbl.text = "Usta Seviyesi %d  ·  %d TP" % [Game.level(), Game.xp]


func show_toast(t: String) -> void:
	_toast_lbl.text = t
	_toast_t = 3.0
	_toast_lbl.modulate.a = 1.0


# ------------------------------------------------------------------ paneller
func _modal(title: String) -> Array:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0.13, 0.09, 0.06, 0.96), C_BORDER, 18, 3))
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 0.5
	pc.anchor_bottom = 0.5
	pc.visible = false
	_root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	var t := _label(hb, title, 30, Color(1, 0.85, 0.5))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _button(hb, "Kapat", func(): _close(pc))
	close.custom_minimum_size = Vector2(130, 56)
	return [pc, vb]


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(150, 58)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", _style(Color(0.35, 0.22, 0.12), C_BORDER, 12, 2))
	b.add_theme_stylebox_override("hover", _style(Color(0.45, 0.3, 0.16), C_BORDER, 12, 2))
	b.add_theme_stylebox_override("pressed", _style(Color(0.55, 0.36, 0.18), C_BORDER, 12, 2))
	b.add_theme_stylebox_override("disabled", _style(Color(0.2, 0.16, 0.13), Color(0.4, 0.35, 0.3), 12, 2))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _open(pc: Control, w: float, h: float) -> void:
	pc.offset_left = -w * 0.5
	pc.offset_right = w * 0.5
	pc.offset_top = -h * 0.5
	pc.offset_bottom = h * 0.5
	pc.visible = true
	_modal_open = true
	for i in _touch_btn.keys():
		(_touch_btn[i] as Control).modulate = Color(1, 1, 1)
	_touch_btn.clear()
	_reset_joystick()
	_cam_touches.clear()


func _close(pc: Control) -> void:
	pc.visible = false
	_modal_open = _shop.visible or _done_panel.visible or _menu.visible


func _build_shop() -> void:
	var r := _modal("Mağaza — Yükseltmeler ve İşçiler")
	_shop = r[0]
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(880, 470)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	(r[1] as VBoxContainer).add_child(sc)
	_shop_list = VBoxContainer.new()
	_shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list.add_theme_constant_override("separation", 8)
	sc.add_child(_shop_list)


func open_shop() -> void:
	_refresh_shop()
	_open(_shop, 940, 600)


func _refresh_shop() -> void:
	if _shop_list == null:
		return
	for c in _shop_list.get_children():
		c.queue_free()
	for u in Game.UPGRADES:
		var id: String = u["id"]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style(Color(0.22, 0.15, 0.1, 0.9), Color(0.5, 0.38, 0.22), 10, 1))
		_shop_list.add_child(row)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row.add_child(hb)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vb)
		var lv := Game.upgrade_level(id)
		var mx: int = (u["costs"] as Array).size()
		_label(vb, "%s   (%d/%d)" % [u["name"], lv, mx], 23, Color(1, 0.88, 0.6))
		var dl := _label(vb, str(u["desc"]), 18)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(560, 0)
		var cost := Game.next_cost(id)
		var btn_text := ""
		var en := false
		if cost < 0:
			btn_text = "Tamamlandı"
		elif Game.level() < Game.next_req(id):
			btn_text = "Seviye %d gerekli" % Game.next_req(id)
		elif Game.money < cost:
			btn_text = "%d akçe\n(yetersiz)" % cost
		else:
			btn_text = "Satın al\n%d akçe" % cost
			en = true
		var b := _button(hb, btn_text, func(): _buy(id))
		b.custom_minimum_size = Vector2(220, 72)
		b.disabled = not en


func _buy(id: String) -> void:
	if Game.buy(id):
		show_toast("%s alındı!" % str(Game.upgrade_def(id).get("name", "")))
	_refresh_shop()


func _build_done() -> void:
	var r := _modal("İnşaat Tamamlandı!")
	_done_panel = r[0]
	_done_lbl = _label(r[1], "", 24)
	_done_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_done_lbl.custom_minimum_size = Vector2(640, 160)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	(r[1] as VBoxContainer).add_child(hb)
	var to_shop := func():
		_close(_done_panel)
		open_shop()
	_button(hb, "Mağazaya Git", to_shop)
	_button(hb, "Devam Et", func(): _close(_done_panel))


func show_completed(title: String, reward: int, xp_gain: int, next_title: String) -> void:
	var t := "%s tamamlandı.\n\nÖdül: %d akçe  ·  %d TP\nUsta Seviyesi: %d" % [title, reward, xp_gain, Game.level()]
	if next_title != "":
		t += "\n\nYeni proje açıldı: %s" % next_title
	else:
		t += "\n\nTüm inşaat projeleri bitti — büyük usta oldun!"
	_done_lbl.text = t
	_open(_done_panel, 720, 420)


func _build_menu() -> void:
	var r := _modal("Menü")
	_menu = r[0]
	var vb: VBoxContainer = r[1]
	var l1 := _label(vb, "Oyun her 15 saniyede ve uygulamadan çıkarken otomatik kaydedilir.", 19)
	l1.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var save_now := func():
		Game.save_game()
		show_toast("Oyun kaydedildi")
	_button(vb, "Şimdi Kaydet", save_now)
	var reset := _button(vb, "Yeni Oyun (kaydı sil)", func(): world.call("reset_game"))
	reset.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	var l2 := _label(vb, "Kontroller: sol taraf joystick · sağ taraf kamera (iki parmak: yakınlaştır) · büyük buton: etkileşim", 18)
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func open_menu() -> void:
	_open(_menu, 760, 420)


func is_modal_open() -> bool:
	return _modal_open
