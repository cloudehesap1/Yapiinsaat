class_name UIManager
extends CanvasLayer
## Yatay mobil arayüz (UIManager). Dokunmatik girişleri kendisi dağıtır (çoklu dokunma):
## sol taraf = sanal joystick, sağ taraf = kamera (sürükle / iki parmak yakınlaştır),
## HUD butonları dokunulduğu anda tepki verir.

var world: Node
var player: PlayerController

var _root: Control
var _hud: Control
var _money_lbl: Label
var _money_box: Control
var _level_lbl: Label
var _task_head: Label
var _task_title: Label
var _task_desc: Label
var _proj_title: Label
var _proj_row: Label
var _proj_bar: ProgressBar
var _proj_info: Label
var _prod_lbl: Label
var _carry_lbl: Label
var _carry_bar: ProgressBar
var _toast_lbl: Label
var _toast_t := 0.0
var _banner: PanelContainer
var _banner_lbl: Label
var _action_btn: Panel
var _action_lbl: Label
var _reason_lbl: Label
var _drop_btn: Panel
var _drop_lbl: Label
var _sprint_btn: Panel
var _sprint_lbl: Label
var _skills_btn: Panel
var _skills_dot: Panel
var _pause_btn: Panel
var _joy_base: Panel
var _joy_knob: Panel
var _shop: PanelContainer
var _shop_money: Label
var _shop_tabs: HBoxContainer
var _shop_grid: HBoxContainer
var _shop_cat := "USTALIK"
var _settings: PanelContainer
var _pause: PanelContainer
var _done_panel: PanelContainer
var _done_box: VBoxContainer
var _modal_open := false
var _bubble: PanelContainer
var _bubble_lbl: Label
var _bubble_text := ""

var _buttons: Array = []     # [Control, Callable]
var _touch_btn := {}         # index -> Control
var _joy_index := -1
var _joy_center := Vector2.ZERO
var _cam_touches := {}       # index -> pos
var _pinch_d := 0.0
const JOY_R := 95.0


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.theme()
	add_child(_root)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud)
	_build_hud()
	_build_shop()
	_build_settings()
	_build_pause()
	_build_done()
	Game.money_changed.connect(func(_v): _refresh_top())
	Game.xp_changed.connect(func(_v): _refresh_top())
	Game.toast.connect(show_toast)
	Game.upgrades_changed.connect(_refresh_shop)
	_refresh_top()


func set_hud_visible(v: bool) -> void:
	_hud.visible = v
	if not v:
		_reset_joystick()
		_cam_touches.clear()
	else:
		var tut: Tutorial = world.get("tutorial")
		if tut != null and not tut.step_completed.is_connected(_on_task_done):
			tut.step_completed.connect(_on_task_done)


# ------------------------------------------------------------------ yardımcılar
func _panel(parent: Control, bg := UITheme.BG, radius := 12) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(bg, UITheme.LINE_SOFT, radius, 1, 14))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pc)
	return pc


func _anchor(c: Control, ax: float, ay: float, ox: float, oy: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = ox
	c.offset_top = oy
	c.offset_right = ox + w
	c.offset_bottom = oy + h


## Dokunmatik HUD butonu (Panel + yazı). Girişi _input dağıtır.
func _touch_button(text: String, size: Vector2, ax: float, ay: float, offset: Vector2, cb: Callable, font := 22, round_ := true) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := UITheme.box(Color(0.12, 0.085, 0.06, 0.78), UITheme.LINE, int(size.y * 0.5) - 2 if round_ else 12, 2, 8)
	p.add_theme_stylebox_override("panel", st)
	_anchor(p, ax, ay, offset.x, offset.y, size.x, size.y)
	_hud.add_child(p)
	var l := UITheme.label(p, text, font, UITheme.TEXT, "semi")
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 8
	l.offset_right = -8
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.set_meta("label", l)
	_buttons.append([p, cb])
	return p


func _vbox(parent: Control, sep := 2) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


func _hbox(parent: Control, sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	return h


func _build_hud() -> void:
	# --- sol üst: akçe + seviye
	var mp := _panel(_hud)
	_anchor(mp, 0, 0, 16, 12, 250, 70)
	var mv := _vbox(mp, 0)
	var mh := _hbox(mv, 10)
	_money_box = UITheme.coin(mh, 30)
	_money_lbl = UITheme.label(mh, "0", 28, UITheme.GOLD, "title")
	var unit := UITheme.label(mh, "AKÇE", 13, UITheme.TEXT_DIM, "caps")
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	_level_lbl = UITheme.label(mv, "", 14, UITheme.TEXT_DIM, "medium")
	# --- sol: görev kartı
	var tp := _panel(_hud)
	_anchor(tp, 0, 0, 16, 96, 380, 110)
	var tv := _vbox(tp, 2)
	_task_head = UITheme.label(tv, "GÖREV", 12, Color(0.9, 0.72, 0.45), "caps")
	_task_title = UITheme.label(tv, "", 19, UITheme.TEXT, "title")
	_task_desc = UITheme.label(tv, "", 15, UITheme.TEXT_DIM)
	_task_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_desc.custom_minimum_size = Vector2(350, 0)
	# --- üst orta: proje
	var pp := _panel(_hud)
	_anchor(pp, 0.5, 0, -250, 12, 500, 84)
	var pv := _vbox(pp, 4)
	var ph := _hbox(pv, 8)
	_proj_title = UITheme.label(ph, "", 18, UITheme.TEXT, "title")
	_proj_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_proj_row = UITheme.label(ph, "", 12, UITheme.TEXT_DIM, "caps")
	_proj_bar = ProgressBar.new()
	_proj_bar.custom_minimum_size = Vector2(460, 10)
	_proj_bar.show_percentage = false
	_proj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_proj_bar)
	_proj_info = UITheme.label(pv, "", 14, UITheme.TEXT_DIM)
	# --- sağ üst: yetenekler + duraklat
	_skills_btn = _touch_button("Yetenekler", Vector2(170, 56), 1, 0, Vector2(-262, 14), open_shop, 21, false)
	_skills_dot = Panel.new()
	var ds := StyleBoxFlat.new()
	ds.bg_color = UITheme.GOLD
	ds.set_corner_radius_all(7)
	_skills_dot.add_theme_stylebox_override("panel", ds)
	_skills_dot.position = Vector2(154, -4)
	_skills_dot.size = Vector2(14, 14)
	_skills_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_btn.add_child(_skills_dot)
	_pause_btn = _touch_button("II", Vector2(64, 56), 1, 0, Vector2(-82, 14), open_pause, 22, false)
	# --- sağ: üretim durumu
	var prp := _panel(_hud, Color(0.1, 0.075, 0.055, 0.7))
	_anchor(prp, 1, 0, -352, 80, 336, 64)
	_prod_lbl = UITheme.label(prp, "", 14, UITheme.TEXT_DIM, "medium")
	# --- yakınlaştırma
	_touch_button("+", Vector2(56, 56), 1, 0, Vector2(-72, 160), func(): player.zoom_camera(0.85), 30)
	_touch_button("−", Vector2(56, 56), 1, 0, Vector2(-72, 224), func(): player.zoom_camera(1.18), 30)
	# --- sağ alt: etkileşim / bırak / koş
	_action_btn = _touch_button("", Vector2(196, 196), 1, 1, Vector2(-226, -226), _on_action, 24)
	_action_lbl = _action_btn.get_meta("label")
	_reason_lbl = UITheme.label(_hud, "", 18, Color(1.0, 0.8, 0.6))
	_anchor(_reason_lbl, 1, 1, -600, -300, 580, 60)
	_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reason_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_drop_btn = _touch_button("Bırak", Vector2(112, 112), 1, 1, Vector2(-356, -138), _on_drop, 20)
	_drop_lbl = _drop_btn.get_meta("label")
	_sprint_btn = _touch_button("Koş", Vector2(100, 100), 1, 1, Vector2(-350, -268), _on_sprint, 20)
	_sprint_lbl = _sprint_btn.get_meta("label")
	# --- alt orta: elde taşınan
	var cp := _panel(_hud)
	_anchor(cp, 0.5, 1, -180, -72, 360, 58)
	var cv := _vbox(cp, 3)
	_carry_lbl = UITheme.label(cv, "", 16, UITheme.TEXT, "semi")
	_carry_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_carry_bar = ProgressBar.new()
	_carry_bar.custom_minimum_size = Vector2(320, 6)
	_carry_bar.show_percentage = false
	_carry_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_carry_bar)
	# --- joystick
	_joy_base = Panel.new()
	_joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.size = Vector2(JOY_R * 2, JOY_R * 2)
	_joy_base.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.06, 0.04, 0.3), Color(1, 0.92, 0.75, 0.45), int(JOY_R), 2, 0))
	_hud.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_knob.size = Vector2(80, 80)
	_joy_knob.add_theme_stylebox_override("panel", UITheme.box(Color(0.9, 0.76, 0.52, 0.7), Color(1, 0.97, 0.9, 0.8), 40, 2, 0))
	_hud.add_child(_joy_knob)
	_reset_joystick()
	# --- bildirim ve görev bandı
	_toast_lbl = UITheme.label(_hud, "", 19, Color(1, 0.95, 0.8), "semi")
	_anchor(_toast_lbl, 0.5, 0, -380, 214, 760, 40)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UITheme.box(Color(0.16, 0.12, 0.07, 0.92), UITheme.GOLD, 10, 1, 18))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_banner, 0.5, 0, -260, 156, 520, 52)
	_banner.visible = false
	_hud.add_child(_banner)
	_banner_lbl = UITheme.label(_banner, "", 17, UITheme.TEXT, "title_semi")
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_bubble()


## Ustanın başının üstündeki konuşma baloncuğu (yeni başlayanlara ne yapacağını söyler)
func _build_bubble() -> void:
	_bubble = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.98, 0.95, 0.88, 0.97)
	st.border_color = Color(0.78, 0.6, 0.34)
	st.set_border_width_all(2)
	st.set_corner_radius_all(16)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 9
	st.content_margin_bottom = 9
	st.shadow_color = Color(0, 0, 0, 0.3)
	st.shadow_size = 6
	st.shadow_offset = Vector2(0, 3)
	_bubble.add_theme_stylebox_override("panel", st)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	_hud.add_child(_bubble)
	_bubble_lbl = UITheme.label(_bubble, "", 18, Color(0.24, 0.15, 0.08), "title_semi")
	_bubble_lbl.remove_theme_color_override("font_shadow_color")
	_bubble_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tail := BubbleTail.new()
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.size = Vector2(1, 1)
	_hud.add_child(tail)
	_bubble.set_meta("tail", tail)


## Baloncuğun ustayı gösteren kuyruğu
class BubbleTail extends Control:
	func _draw() -> void:
		var c := Vector2.ZERO
		draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -2), c + Vector2(13, -2), c + Vector2(0, 15)]), Color(0.98, 0.95, 0.88, 0.97))
		draw_polyline(PackedVector2Array([c + Vector2(-13, 0), c + Vector2(0, 16), c + Vector2(13, 0)]), Color(0.78, 0.6, 0.34), 2.0, true)


func _update_bubble() -> void:
	var tail := _bubble.get_meta("tail") as Control
	var tut: Tutorial = world.get("tutorial")
	var txt := ""
	if tut != null and tut.active() and not _modal_open:
		txt = tut.bubble()
	var cam := get_viewport().get_camera_3d()
	if txt == "" or cam == null or player.rig == null or not player.rig.ok:
		_bubble.visible = false
		tail.visible = false
		_bubble_text = ""
		return
	var head := player.rig.head_world() + Vector3(0, 0.55, 0)
	if cam.is_position_behind(head):
		_bubble.visible = false
		tail.visible = false
		return
	if txt != _bubble_text:
		_bubble_text = txt
		_bubble_lbl.text = txt
		_bubble.reset_size()
		_bubble.modulate.a = 0.0
		var tw := _bubble.create_tween()
		tw.tween_property(_bubble, "modulate:a", 1.0, 0.2)
	_bubble.visible = true
	tail.visible = true
	var sz := _bubble.size
	var p := cam.unproject_position(head)
	var vs := get_viewport().get_visible_rect().size
	var pos := p - Vector2(sz.x * 0.5, sz.y + 18)
	pos.x = clampf(pos.x, 12, vs.x - sz.x - 12)
	pos.y = clampf(pos.y, 110, vs.y - sz.y - 120)
	# hafif süzülme
	pos.y += sin(Time.get_ticks_msec() * 0.003) * 3.0
	_bubble.position = pos
	tail.position = Vector2(clampf(p.x, pos.x + 22, pos.x + sz.x - 22), pos.y + sz.y)
	tail.modulate.a = _bubble.modulate.a
	tail.queue_redraw()


func _joy_home() -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	return Vector2(180, vs.y - 180)


func _reset_joystick() -> void:
	_joy_index = -1
	if _joy_base == null:
		return
	var c := _joy_home()
	_joy_base.position = c - Vector2(JOY_R, JOY_R)
	_joy_knob.position = c - _joy_knob.size * 0.5
	_joy_base.modulate.a = 0.55
	if player != null:
		player.move_input = Vector2.ZERO


# ------------------------------------------------------------------ giriş
func _input(event: InputEvent) -> void:
	if _modal_open or player == null or not _hud.visible:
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
		if c.is_visible_in_tree() and c.get_global_rect().grow(8).has_point(pos):
			_touch_btn[i] = c
			c.modulate = Color(1.25, 1.15, 0.9)
			var cb: Callable = b[1]
			Sfx.play("click", null, -16.0)
			cb.call()
			get_viewport().set_input_as_handled()
			return
	var vs := get_viewport().get_visible_rect().size
	if pos.x < vs.x * 0.42 and pos.y > vs.y * 0.32 and _joy_index < 0:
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
		show_toast("Yakında etkileşilecek bir şey yok — sarı oku takip et")


func _on_drop() -> void:
	player.drop()


func _on_sprint() -> void:
	player.sprint = not player.sprint


# ------------------------------------------------------------------ güncelleme
func _process(delta: float) -> void:
	if player == null or not _hud.visible:
		return
	_update_bubble()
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
		_action_btn.modulate.a = 0.42
		_reason_lbl.text = ""
	else:
		_action_lbl.text = str(act.get("label", ""))
		var en: bool = act.get("enabled", false)
		_action_btn.modulate.a = 1.0 if en else 0.55
		_reason_lbl.text = "" if en else str(act.get("reason", ""))
	# bırak / koş
	if player.cart != null:
		_drop_lbl.text = "Arabayı\nBırak"
		_drop_btn.visible = true
	elif not player.inv.is_empty():
		_drop_lbl.text = "Bırak" if BrickInventory.is_brick(player.inv.kind) else "Çamuru\nDök"
		_drop_btn.visible = true
	else:
		_drop_btn.visible = false
	_sprint_lbl.text = "Koşu\nAÇIK" if player.sprint else "Koş"
	_sprint_btn.modulate = Color(1.2, 1.1, 0.85) if player.sprint else Color(1, 1, 1)
	# elde taşınan
	if player.cart != null:
		_carry_lbl.text = "El arabası  %d / %d kuru tuğla" % [player.cart.load_count, player.cart.capacity()]
		_carry_bar.max_value = player.cart.capacity()
		_carry_bar.value = player.cart.load_count
	elif player.inv.is_empty():
		_carry_lbl.text = "Eller boş  ·  kapasite %d tuğla" % Game.carry_cap()
		_carry_bar.max_value = Game.carry_cap()
		_carry_bar.value = 0
	elif player.inv.kind == BrickInventory.Kind.MUD:
		_carry_lbl.text = "Elde: bir tekne çamur"
		_carry_bar.max_value = 1
		_carry_bar.value = 1
	else:
		_carry_lbl.text = "Elde  %d / %d %s" % [player.inv.count, Game.carry_cap(), BrickInventory.kind_name(player.inv.kind)]
		_carry_bar.max_value = Game.carry_cap()
		_carry_bar.value = player.inv.count
	# proje
	var site: ConstructionSite = world.call("active_site")
	if site != null:
		_proj_title.text = "%d/10 · %s" % [site.index + 1, site.bp.title]
		_proj_row.text = "SIRA %d / %d" % [mini(site.current_row() + 1, site.bp.rows), site.bp.rows]
		_proj_bar.max_value = site.total()
		_proj_bar.value = site.placed
		var stock := site.stock[0] + site.stock[1]
		var need := site.total() - site.delivered[0] - site.delivered[1]
		_proj_info.text = "%d / %d tuğla yerleşti  ·  stokta %d  ·  gereken %d" % [site.placed, site.total(), stock, maxi(0, need)]
	else:
		_proj_title.text = "Tüm projeler tamamlandı"
		_proj_row.text = ""
		_proj_info.text = "Büyük usta oldun!"
	# görev kartı
	var tut: Tutorial = world.get("tutorial")
	if tut != null and tut.active():
		_task_head.text = "GÖREV %d / %d" % [tut.step() + 1, Tutorial.TITLES.size()]
		_task_title.text = tut.title()
		_task_desc.text = tut.desc()
	else:
		_task_head.text = "SIRADAKİ İŞ"
		_task_title.text = site.bp.title if site != null else "Serbest çalışma"
		_task_desc.text = str(world.call("objective_text"))
	# üretim durumu
	var yard: DryingYard = world.get("yard")
	var free_m := 0
	var busy_m := 0
	var ready_m := 0
	for m in world.get("molds"):
		var ms := m as MoldStation
		if not ms.visible:
			continue
		if ms.state == MoldStation.S.EMPTY:
			free_m += 1
		elif ms.state == MoldStation.S.DEMOLDED:
			ready_m += 1
		else:
			busy_m += 1
	var drying := yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.RESERVED)
	_prod_lbl.text = "Kalıplar   %d boş · %d dolu · %d hazır\nKurutma   %d kuruyor · %d kuru · %d yer" % [free_m, busy_m, ready_m, drying, yard.dry_count(), yard.free_slots()]
	# alınabilir yetenek işareti
	var any := false
	for sd in Game.SKILLS:
		if Game.can_buy_skill(sd["id"]):
			any = true
			break
	_skills_dot.visible = any


func _refresh_top() -> void:
	if _money_lbl == null:
		return
	_money_lbl.text = "%d" % Game.money
	_level_lbl.text = "Usta Seviyesi %d  ·  %d TP" % [Game.level(), Game.xp]
	if _shop_money != null:
		_shop_money.text = "%d akçe" % Game.money


func pulse_money() -> void:
	if _money_box == null:
		return
	_money_box.pivot_offset = _money_box.size * 0.5
	var tw := _money_box.create_tween()
	tw.tween_property(_money_box, "scale", Vector2(1.25, 1.25), 0.06)
	tw.tween_property(_money_box, "scale", Vector2.ONE, 0.12)


func show_toast(t: String) -> void:
	_toast_lbl.text = t
	_toast_t = 3.2
	_toast_lbl.modulate.a = 1.0


func _on_task_done(_s: int, title: String) -> void:
	_banner_lbl.text = "✓  Görev tamamlandı: %s" % title
	_banner.visible = true
	_banner.modulate.a = 0.0
	var tw := _banner.create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(2.2)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)
	var hide := func(): _banner.visible = false
	tw.tween_callback(hide)


# ------------------------------------------------------------------ pencereler
func _modal(title: String, w: float, h: float) -> Array:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG_SOLID, UITheme.LINE, 16, 1, 22))
	_anchor(pc, 0.5, 0.5, -w * 0.5, -h * 0.5, w, h)
	pc.visible = false
	_root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	vb.add_child(hb)
	var t := UITheme.label(hb, title, 26, UITheme.TEXT, "title")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := func(): _close(pc)
	UITheme.button(hb, "Kapat", close, Vector2(130, 52))
	var line := ColorRect.new()
	line.color = UITheme.LINE_SOFT
	line.custom_minimum_size = Vector2(0, 1)
	vb.add_child(line)
	return [pc, vb, hb]


func _open(pc: Control) -> void:
	for m in [_shop, _settings, _pause, _done_panel]:
		if m != pc:
			(m as Control).visible = false
	pc.visible = true
	pc.modulate.a = 0.0
	var tw := pc.create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.15)
	_modal_open = true
	for i in _touch_btn.keys():
		(_touch_btn[i] as Control).modulate = Color(1, 1, 1)
	_touch_btn.clear()
	_reset_joystick()
	_cam_touches.clear()


func _close(pc: Control) -> void:
	pc.visible = false
	_modal_open = _shop.visible or _done_panel.visible or _settings.visible or _pause.visible


func is_modal_open() -> bool:
	return _modal_open


# --- yetenek mağazası
func _build_shop() -> void:
	var r := _modal("Yetenekler", 1060, 680)
	_shop = r[0]
	var hb: HBoxContainer = r[2]
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	hb.add_child(mh)
	hb.move_child(mh, 1)
	UITheme.coin(mh, 28)
	_shop_money = UITheme.label(mh, "", 21, UITheme.GOLD, "title")
	var vb: VBoxContainer = r[1]
	_shop_tabs = HBoxContainer.new()
	_shop_tabs.add_theme_constant_override("separation", 10)
	vb.add_child(_shop_tabs)
	for cat in Game.CATEGORIES:
		var c: String = cat
		var pick := func():
			_shop_cat = c
			_refresh_shop()
		var b := UITheme.button(_shop_tabs, c, pick, Vector2(200, 52))
		b.toggle_mode = true
		b.set_meta("cat", c)
	_shop_grid = HBoxContainer.new()
	_shop_grid.add_theme_constant_override("separation", 16)
	_shop_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_shop_grid)
	var hint := UITheme.label(vb, "Akçe: inşaatta yerine oturan her tuğla 1 akçe · proje bitince tamamlama bonusu", 14, UITheme.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func open_shop() -> void:
	_refresh_shop()
	_open(_shop)
	var tut: Tutorial = world.get("tutorial")
	if tut != null:
		tut.notify_skills_opened()


func _refresh_shop() -> void:
	if _shop_grid == null:
		return
	_refresh_top()
	for b in _shop_tabs.get_children():
		(b as Button).button_pressed = str(b.get_meta("cat")) == _shop_cat
	for c in _shop_grid.get_children():
		c.queue_free()
	for sd in Game.SKILLS:
		if sd["cat"] != _shop_cat:
			continue
		var id: String = sd["id"]
		var nm: String = sd["name"]
		var lv := Game.skill(id)
		var mx: int = sd["max"]
		var cost := Game.skill_cost(id)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.box(Color(0.18, 0.13, 0.095, 0.95), UITheme.LINE_SOFT, 12, 1, 18))
		card.custom_minimum_size = Vector2(322, 450)
		_shop_grid.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		# üstte büyük yetenek görseli, altında ad ve seviye
		var icon := TextureRect.new()
		icon.texture = load("res://assets/ui/skills/%s.png" % id)
		icon.custom_minimum_size = Vector2(0, 178)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cost >= 0 and Game.money < cost:
			icon.modulate = Color(0.8, 0.78, 0.76)
		v.add_child(icon)
		var nl := UITheme.label(v, nm, 20, UITheme.TEXT, "title")
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var pc := CenterContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pc)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(ph)
		UITheme.pips(ph, lv, mx)
		UITheme.label(ph, ("SV %d / %d" % [lv, mx]) if cost >= 0 else "EN ÜST SEVİYE", 12, UITheme.TEXT_DIM if cost >= 0 else UITheme.GOLD, "caps")
		var d := UITheme.label(v, str(sd["desc"]), 15, UITheme.TEXT_DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(270, 44)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		UITheme.label(v, "Şu an:  " + Game.skill_effect(id, lv), 15, UITheme.TEXT, "semi")
		if cost >= 0:
			UITheme.label(v, "Sonraki:  " + Game.skill_effect(id, lv + 1), 15, UITheme.OK, "semi")
		var buy := func():
			if Game.buy_skill(id):
				show_toast("%s → seviye %d" % [nm, Game.skill(id)])
			_refresh_shop()
		var txt := "Tamamlandı" if cost < 0 else ("Geliştir  ·  %d akçe" % cost)
		var b := UITheme.button(v, txt, buy, Vector2(270, 58))
		b.disabled = cost < 0 or Game.money < cost
		if cost >= 0 and Game.money < cost:
			b.text = "%d akçe gerekli" % cost


# --- ayarlar
func _on_volume(v: float) -> void:
	Game.settings["volume"] = v
	Game.save_settings()


func _on_sens(v: float) -> void:
	Game.settings["cam_sens"] = v
	Game.save_settings()


func _on_shadows(on: bool) -> void:
	Game.settings["shadows"] = on
	Game.save_settings()
	world.call("apply_settings")


func _build_settings() -> void:
	var r := _modal("Ayarlar", 700, 470)
	_settings = r[0]
	var vb: VBoxContainer = r[1]
	UITheme.label(vb, "Ses seviyesi", 19, UITheme.TEXT, "semi")
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.custom_minimum_size = Vector2(600, 36)
	vol.value = float(Game.settings["volume"])
	vol.value_changed.connect(_on_volume)
	vb.add_child(vol)
	UITheme.label(vb, "Kamera hassasiyeti", 19, UITheme.TEXT, "semi")
	var sens := HSlider.new()
	sens.min_value = 0.4
	sens.max_value = 2.0
	sens.step = 0.1
	sens.custom_minimum_size = Vector2(600, 36)
	sens.value = float(Game.settings["cam_sens"])
	sens.value_changed.connect(_on_sens)
	vb.add_child(sens)
	var sh := CheckButton.new()
	sh.text = "Yumuşak gölgeler (kapatmak eski telefonlarda akıcılığı artırır)"
	sh.add_theme_font_size_override("font_size", 19)
	sh.button_pressed = bool(Game.settings["shadows"])
	sh.toggled.connect(_on_shadows)
	vb.add_child(sh)


func open_settings() -> void:
	_open(_settings)


# --- duraklatma
func _build_pause() -> void:
	var r := _modal("Duraklatıldı", 480, 480)
	_pause = r[0]
	var vb: VBoxContainer = r[1]
	var resume := func(): _close(_pause)
	var skills := func(): open_shop()
	var sett := func(): open_settings()
	var save := func():
		Game.save_game()
		show_toast("Oyun kaydedildi")
		_close(_pause)
	var menu := func(): world.call("return_to_menu")
	UITheme.button(vb, "Devam Et", resume, Vector2(420, 60))
	UITheme.button(vb, "Yetenekler", skills, Vector2(420, 60))
	UITheme.button(vb, "Ayarlar", sett, Vector2(420, 60))
	UITheme.button(vb, "Kaydet", save, Vector2(420, 60))
	UITheme.button(vb, "Ana Menü", menu, Vector2(420, 60))
	var l := UITheme.label(vb, "Oyun her 15 saniyede ve uygulamadan çıkarken otomatik kaydedilir.", 15, UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func open_pause() -> void:
	_open(_pause)


# --- proje tamamlandı
func _build_done() -> void:
	var r := _modal("Yapı Tamamlandı", 760, 470)
	_done_panel = r[0]
	var vb: VBoxContainer = r[1]
	_done_box = VBoxContainer.new()
	_done_box.add_theme_constant_override("separation", 8)
	_done_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_done_box)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	var to_shop := func(): open_shop()
	var cont := func(): _close(_done_panel)
	UITheme.button(hb, "Yeteneklere Göz At", to_shop, Vector2(260, 58))
	UITheme.button(hb, "Devam Et", cont, Vector2(200, 58))


func show_completed(title: String, bonus: int, xp_gain: int, next_title: String, bricks := 0) -> void:
	for c in _done_box.get_children():
		c.queue_free()
	UITheme.label(_done_box, title, 24, UITheme.GOLD, "title")
	var rows := [
		["Yerleşen tuğlalardan kazanılan", "+%d akçe" % bricks],
		["Tamamlama bonusu", "+%d akçe" % bonus],
		["Tecrübe", "+%d TP" % xp_gain],
		["Usta seviyesi", "%d" % Game.level()],
	]
	for rw in rows:
		var h := HBoxContainer.new()
		_done_box.add_child(h)
		var a := UITheme.label(h, str(rw[0]), 20, UITheme.TEXT_DIM)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.label(h, str(rw[1]), 20, UITheme.TEXT, "semi")
	var nt := ("Sıradaki proje: %s" % next_title) if next_title != "" else "Tüm projeler bitti — büyük usta oldun!"
	UITheme.label(_done_box, nt, 21, UITheme.OK, "semi")
	_open(_done_panel)
