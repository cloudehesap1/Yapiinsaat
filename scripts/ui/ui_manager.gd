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
var _prod_panel: PanelContainer
var _info_btn: Panel
var _carry_panel: PanelContainer
var _obj_last := ""
var _obj_t := 0.0
var _backdrop: ColorRect
var _shop_intro_wait := 0.0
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
var _shop_tabs: VBoxContainer
var _shop_grid: VBoxContainer
var _shop_cat := "USTALIK"
var _settings: PanelContainer
var _pause: PanelContainer
var _done_panel: PanelContainer
var _done_box: VBoxContainer
var _modal_open := false
var _bubble: PanelContainer
var _bubble_lbl: Label
var _bubble_text := ""
var _bubble_since := 0.0
var _imark: InteractMark
var _tags_root: Control
var _tag_pool: Array = []          # PanelContainer
var _hud_blockers: Array = []      # etiketlerin girmeyeceği HUD parçaları
var _pop_pool: Array = []          # +1 akçe yazıları
var _pop_i := 0
var _waypoint: WaypointMark
var _reason_pill: PanelContainer
var _toast_pill: PanelContainer
var _task_panel: PanelContainer
var _task_pips: StepPips
var _task_style: StyleBoxFlat
var _task_reward: Label
var _quest_seen := -1
var _quest_glow := 0.0
var _shop_pulse := 0.0
var _skills_count: Label
var _afford_prev := 0
var _proj_stage: Label
var _letterbox: Control
var _letter_title: Label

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
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.04, 0.03, 0.02, 0.78)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	_root.add_child(_backdrop)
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
	# --- dünya etiketleri (panellerin arkasında kalır)
	_tags_root = Control.new()
	_tags_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tags_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_tags_root)
	_waypoint = WaypointMark.new()
	_waypoint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint.size = Vector2(1, 1)
	_waypoint.visible = false
	_hud.add_child(_waypoint)
	_waypoint.setup()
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
	_hud_blockers.append(mp)
	# --- sol: ilk adımlar / sıradaki iş kartı
	# görev kartı: altın çerçeveli, ödülü ve ilerlemesi görünür; yeni görevde parlar
	_task_panel = PanelContainer.new()
	_task_style = UITheme.box(Color(0.13, 0.095, 0.06, 0.95), UITheme.GOLD, 14, 2, 14)
	_task_style.shadow_color = Color(0.95, 0.7, 0.3, 0.0)
	_task_style.shadow_size = 14
	_task_panel.add_theme_stylebox_override("panel", _task_style)
	_task_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_task_panel)
	_anchor(_task_panel, 0, 0, 16, 92, 360, 60)
	var tv := _vbox(_task_panel, 3)
	var th := _hbox(tv, 10)
	_task_head = UITheme.label(th, "GÖREV", 13, UITheme.GOLD, "caps")
	_task_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_task_pips = StepPips.new()
	_task_pips.custom_minimum_size = Vector2(120, 12)
	_task_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_task_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(_task_pips)
	_task_title = UITheme.label(tv, "", 17, UITheme.TEXT, "title")
	_task_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_title.custom_minimum_size = Vector2(300, 0)
	_task_desc = UITheme.label(tv, "", 14, UITheme.TEXT_DIM)
	_task_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_task_desc.custom_minimum_size = Vector2(330, 0)
	_task_reward = UITheme.label(tv, "", 13, UITheme.GOLD, "semi")
	_hud_blockers.append(_task_panel)
	# --- üst orta: kerpiç ev ilerlemesi
	var pp := _panel(_hud)
	_anchor(pp, 0.5, 0, -200, 12, 400, 52)
	var pv := _vbox(pp, 5)
	var ph := _hbox(pv, 10)
	_proj_title = UITheme.label(ph, "KERPİÇ EV", 15, UITheme.TEXT, "title")
	_proj_stage = UITheme.label(ph, "", 11, Color(0.9, 0.72, 0.45), "caps")
	_proj_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_proj_stage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_proj_row = UITheme.label(ph, "", 15, UITheme.GOLD, "title")
	_proj_bar = ProgressBar.new()
	_proj_bar.custom_minimum_size = Vector2(360, 6)
	_proj_bar.show_percentage = false
	_proj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_proj_bar)
	_proj_info = UITheme.label(pv, "", 14, UITheme.TEXT_DIM)
	_proj_info.visible = false
	_hud_blockers.append(pp)
	# --- sağ üst: yetenekler + duraklat
	_skills_btn = _touch_button("Geliştir", Vector2(170, 56), 1, 0, Vector2(-262, 14), func(): open_shop(), 21, false)
	_skills_dot = Panel.new()
	var ds := StyleBoxFlat.new()
	ds.bg_color = UITheme.GOLD
	ds.set_corner_radius_all(7)
	_skills_dot.add_theme_stylebox_override("panel", ds)
	ds.set_corner_radius_all(13)
	ds.border_color = Color(0.35, 0.2, 0.06)
	ds.set_border_width_all(2)
	_skills_dot.position = Vector2(150, -10)
	_skills_dot.size = Vector2(26, 26)
	_skills_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skills_btn.add_child(_skills_dot)
	_skills_count = UITheme.label(_skills_dot, "", 14, Color(0.25, 0.13, 0.03), "title")
	_skills_count.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skills_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skills_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skills_count.remove_theme_color_override("font_shadow_color")
	_pause_btn = _touch_button("II", Vector2(64, 56), 1, 0, Vector2(-82, 14), open_pause, 22, false)
	# --- sağ: üretim durumu
	_prod_panel = _panel(_hud)
	_anchor(_prod_panel, 1, 0, -416, 80, 336, 76)
	_prod_lbl = UITheme.label(_prod_panel, "", 13, UITheme.TEXT_DIM, "medium")
	_prod_panel.visible = false
	_hud_blockers.append(_prod_panel)
	_info_btn = _touch_button("≡", Vector2(56, 56), 1, 0, Vector2(-72, 80), toggle_prod_panel, 26)
	# --- yakınlaştırma
	_touch_button("+", Vector2(56, 56), 1, 0, Vector2(-72, 146), func(): player.zoom_camera(0.85), 30)
	_touch_button("−", Vector2(56, 56), 1, 0, Vector2(-72, 208), func(): player.zoom_camera(1.18), 30)
	# --- sağ alt: etkileşim / bırak / koş
	_action_btn = _touch_button("", Vector2(196, 196), 1, 1, Vector2(-226, -226), _on_action, 24)
	_action_lbl = _action_btn.get_meta("label")
	_reason_pill = PanelContainer.new()
	_reason_pill.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.07, 0.05, 0.94), Color(0.95, 0.66, 0.4, 0.8), 18, 1, 16))
	_reason_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reason_pill.anchor_left = 1.0
	_reason_pill.anchor_right = 1.0
	_reason_pill.anchor_top = 1.0
	_reason_pill.anchor_bottom = 1.0
	_reason_pill.offset_right = -30
	_reason_pill.offset_bottom = -284
	_reason_pill.offset_left = -60
	_reason_pill.offset_top = -320
	_reason_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_reason_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_reason_pill.visible = false
	_hud.add_child(_reason_pill)
	_reason_lbl = UITheme.label(_reason_pill, "", 16, Color(1.0, 0.86, 0.7), "medium")
	_drop_btn = _touch_button("Bırak", Vector2(112, 112), 1, 1, Vector2(-356, -138), _on_drop, 20)
	_drop_lbl = _drop_btn.get_meta("label")
	# --- alt orta: elde taşınan
	var cp := _panel(_hud)
	_carry_panel = cp
	_anchor(cp, 0.5, 1, -180, -72, 360, 58)
	var cv := _vbox(cp, 3)
	_carry_lbl = UITheme.label(cv, "", 16, UITheme.TEXT, "semi")
	_carry_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_carry_bar = ProgressBar.new()
	_carry_bar.custom_minimum_size = Vector2(320, 6)
	_carry_bar.show_percentage = false
	_carry_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(_carry_bar)
	_hud_blockers.append(cp)
	for b2 in _buttons:
		_hud_blockers.append(b2[0])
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
	# --- bildirim kutusu ve bant
	_toast_pill = PanelContainer.new()
	_toast_pill.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.075, 0.05, 0.93), UITheme.LINE_SOFT, 18, 1, 18))
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_toast_pill, 0.5, 0, -40, 172, 80, 36)
	_toast_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_pill.visible = false
	_hud.add_child(_toast_pill)
	_toast_lbl = UITheme.label(_toast_pill, "", 17, Color(1, 0.95, 0.84), "medium")
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UITheme.box(Color(0.16, 0.12, 0.07, 0.95), UITheme.GOLD, 12, 1, 20))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_banner, 0.5, 0, -60, 118, 120, 46)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.visible = false
	_hud.add_child(_banner)
	_banner_lbl = UITheme.label(_banner, "", 17, UITheme.TEXT, "title_semi")
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_bubble()
	_build_letterbox()
	_imark = InteractMark.new()
	_imark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_imark.size = Vector2(1, 1)
	_imark.visible = false
	_tags_root.add_child(_imark)


func _build_letterbox() -> void:
	_letterbox = Control.new()
	_letterbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_letterbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox.visible = false
	_root.add_child(_letterbox)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0.02, 0.015, 0.01, 1.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		if top:
			bar.anchor_bottom = 0.0
			bar.offset_bottom = 74
		else:
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = -74
		_letterbox.add_child(bar)
	_letter_title = UITheme.label(_letterbox, "", 30, Color(0.98, 0.9, 0.74), "display")
	_letter_title.anchor_left = 0.0
	_letter_title.anchor_right = 1.0
	_letter_title.anchor_top = 1.0
	_letter_title.anchor_bottom = 1.0
	_letter_title.offset_top = -60
	_letter_title.offset_bottom = -14
	_letter_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_letter_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func show_letterbox(on: bool, title: String) -> void:
	_letterbox.visible = true
	_letter_title.text = title
	var tw := _letterbox.create_tween()
	if on:
		_letterbox.modulate.a = 0.0
		tw.tween_property(_letterbox, "modulate:a", 1.0, 0.6)
		_letter_title.modulate.a = 0.0
		tw.tween_interval(1.4)
		tw.tween_property(_letter_title, "modulate:a", 1.0, 0.8)
	else:
		tw.tween_property(_letterbox, "modulate:a", 0.0, 0.4)
		var hide := func(): _letterbox.visible = false
		tw.tween_callback(hide)


## Ustanın başının üstündeki konuşma baloncuğu (yeni başlayanlara ne yapacağını söyler)
func _build_bubble() -> void:
	# Uyarılar baloncukla değil, ekranın üstünde ince bir şeritte yazar
	_bubble = PanelContainer.new()
	_bubble.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.075, 0.05, 0.9), Color(0.86, 0.68, 0.4, 0.75), 14, 1, 16))
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	_anchor(_bubble, 0.5, 0, -40, 72, 80, 34)
	_bubble.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.add_child(_bubble)
	_bubble_lbl = UITheme.label(_bubble, "", 16, Color(1.0, 0.9, 0.72), "medium")
	_bubble_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


var _cur_reason := ""


func _update_bubble() -> void:
	var tut: Tutorial = world.get("tutorial")
	var tip := ""
	if tut != null and tut.active() and not _modal_open:
		tip = tut.bubble()
	if tip != _bubble_text:
		_bubble_text = tip
		_bubble_since = 0.0
	_bubble_since += get_process_delta_time()
	# öncelik: etkileşimin neden yapılamadığı; yoksa öğreticinin kısa yönlendirmesi (birkaç saniye)
	var txt := _cur_reason
	if txt == "" and tip != "" and _bubble_since < 3.6:
		txt = tip
	if txt == "" or _modal_open:
		_bubble.visible = false
		return
	if _bubble_lbl.text != txt or not _bubble.visible:
		_bubble_lbl.text = txt
		_bubble.reset_size()
		_bubble.offset_left = -_bubble.size.x * 0.5
		_bubble.offset_right = _bubble.size.x * 0.5
		if not _bubble.visible:
			_bubble.modulate.a = 0.0
			_bubble.create_tween().tween_property(_bubble, "modulate:a", 1.0, 0.18)
	_bubble.visible = true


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
	if _shop != null and _shop.visible:
		_shop_input(event)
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
		show_toast("Yakında yapılacak bir iş yok — yerdeki oku takip et")


func _on_drop() -> void:
	player.drop()


func _on_sprint() -> void:
	player.sprint = not player.sprint


# ------------------------------------------------------------------ güncelleme
func _process(delta: float) -> void:
	if _shop != null and _shop.visible:
		_update_shop_scroll(delta)
	if _shop != null and _shop.visible and _shop_cat == "İŞÇİLER":
		_shop_tick -= delta
		if _shop_tick <= 0.0:
			_shop_tick = 0.5
			_update_worker_status()
	if player == null or not _hud.visible:
		return
	_update_bubble()
	_update_imark()
	_update_tags(delta)
	_update_waypoint()
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast_pill.modulate.a = clampf(_toast_t * 2.0, 0.0, 1.0)
		if _toast_t <= 0.0:
			_toast_pill.visible = false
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
	_set_reason(_reason_lbl.text)
	# bırak / koş
	if player.cart != null:
		_drop_lbl.text = "Arabayı\nBırak"
		_drop_btn.visible = true
	elif not player.inv.is_empty():
		_drop_lbl.text = "Bırak" if BrickInventory.is_brick(player.inv.kind) else ("Samanı\nBırak" if player.inv.kind == BrickInventory.Kind.STRAW else "Kovayı\nBoşalt")
		_drop_btn.visible = true
	else:
		_drop_btn.visible = false
	# elde taşınan
	if player.cart != null:
		_carry_lbl.text = "El arabası  %d / %d kuru kerpiç" % [player.cart.load_count, player.cart.capacity()]
		_carry_bar.max_value = player.cart.capacity()
		_carry_bar.value = player.cart.load_count
	elif player.inv.is_empty():
		_carry_lbl.text = "Eller boş"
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
	_carry_panel.visible = player.cart != null or not player.inv.is_empty()
	# proje
	var site: ConstructionSite = world.call("active_site")
	if site != null:
		_proj_title.text = "KERPİÇ EV"
		_proj_stage.text = "·  %s" % site.stage_title()
		_proj_row.text = "%%%d" % int(floor(site.progress() * 100.0))
		_proj_bar.max_value = site.total()
		_proj_bar.value = site.placed
		var stock := site.stock[0] + site.stock[1]
		_proj_info.text = "Duvar %.1f / %.1f m   ·   %d / %d kerpiç   ·   stokta %d" % [site.built_height(), site.bp.size.y, site.placed, site.total(), stock]
	else:
		_proj_title.text = "KERPİÇ EV"
		_proj_stage.text = "·  TAMAMLANDI"
		_proj_row.text = "%100"
		_proj_bar.max_value = 1
		_proj_bar.value = 1
		_proj_info.text = "Dört duvar, kapı, pencereler ve dam — ellerine sağlık, usta!"
	# görev kartı
	var tut: Tutorial = world.get("tutorial")
	if tut != null and tut.active():
		_task_head.text = "GÖREV  %d / %d" % [tut.step() + 1, tut.count()]
		_task_pips.visible = true
		_task_pips.set_state(tut.step(), tut.count())
		_task_title.text = tut.title()
		_task_desc.text = tut.desc()
		_task_desc.visible = true
		_task_head.visible = true
		var rw := tut.reward_text()
		_task_reward.text = ("Ödül:  " + rw) if rw != "" else ""
		_task_reward.visible = rw != ""
		if tut.step() != _quest_seen:
			_quest_seen = tut.step()
			_announce_quest()
	else:
		# öğretici bittikten sonra: tek satırlık sade hedef; değişince kısa süre açıklama
		_task_head.text = "SIRADAKİ İŞ"
		_task_pips.visible = false
		var ot := str(world.call("objective_text"))
		if ot != _obj_last:
			_obj_last = ot
			_obj_t = 0.0
		_obj_t += delta
		_task_head.visible = false
		_task_title.text = ot if ot != "" else ("Kerpiç evi bitir" if site != null else "Serbest çalışma")
		_task_desc.visible = false
		_task_reward.visible = false
	_task_panel.reset_size()
	# yeni görev parıltısı (altın gölge söner)
	if _quest_glow > 0.0:
		_quest_glow = maxf(0.0, _quest_glow - delta)
		_task_style.shadow_color = Color(0.98, 0.72, 0.3, 0.65 * minf(1.0, _quest_glow / 1.2))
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
	var tr: MixTrough = world.get("mud_pit")
	_prod_lbl.text = "Tekne   toprak %d · su %d · saman %d · çamur %d\nKalıp   %d boş · %d dolu · %d hazır\nKurutma   %d kuruyor · %d kuru" % [tr.soil, tr.water, tr.straw, tr.mud, free_m, busy_m, ready_m, drying, yard.dry_count()]
	# alınabilir yetenek işareti
	var n_aff := 0
	for sd in Game.SKILLS:
		if Game.can_buy_skill(sd["id"]):
			n_aff += 1
	if Game.workers.size() < Game.MAX_WORKERS and Game.money >= Game.worker_cost(Game.workers.size()):
		n_aff += 1
	_skills_dot.visible = n_aff > 0
	_skills_count.text = str(n_aff)
	_update_shop_attention(delta, n_aff)


## Yeni görev: kart soldan kayarak gelir, altın ışıkla parlar
func _announce_quest() -> void:
	_quest_glow = 3.0
	_task_panel.pivot_offset = Vector2(0, 30)
	var base_x := 16.0
	_task_panel.offset_left = base_x - 380.0
	_task_panel.offset_right = _task_panel.offset_left + 360.0
	_task_panel.modulate.a = 0.0
	var tw := _task_panel.create_tween().set_parallel(true)
	tw.tween_property(_task_panel, "offset_left", base_x, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_task_panel, "offset_right", base_x + 360.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_task_panel, "modulate:a", 1.0, 0.25)


func toggle_prod_panel() -> void:
	_prod_panel.visible = not _prod_panel.visible
	_info_btn.modulate = Color(1.25, 1.12, 0.8) if _prod_panel.visible else Color(1, 1, 1)


## Alınabilir geliştirme varsa "Geliştir" düğmesi nabız gibi parlar, rozet sayıyı gösterir;
## yeni bir geliştirme alınabilir olunca kısa bir bildirim çıkar. Ekran kendiliğinden açılmaz.
func _update_shop_attention(delta: float, n: int) -> void:
	_shop_pulse += delta
	if n > 0 and not _modal_open:
		var k := 0.5 + 0.5 * sin(_shop_pulse * 6.0)
		_skills_btn.modulate = Color(1.0 + 0.45 * k, 1.0 + 0.3 * k, 1.0 - 0.15 * k)
		var sc := 1.0 + 0.12 * k
		_skills_dot.scale = Vector2(sc, sc)
		_skills_dot.pivot_offset = Vector2(13, 13)
	else:
		_skills_btn.modulate = Color(1, 1, 1)
	if n > _afford_prev and str(world.get("state")) == "play":
		show_toast("Yeni geliştirme alabilirsin — ‘Geliştir’e dokun")
		Sfx.play("task", null, -10.0, 0.0)
	_afford_prev = n


var _lvl_prev := 0


func _refresh_top() -> void:
	if _money_lbl == null:
		return
	var lv := Game.level()
	if _lvl_prev > 0 and lv > _lvl_prev and _hud.visible:
		_show_banner("★   USTA SEVİYESİ %d   ★" % lv)
		Sfx.play("buy", null, -2.0, 0.0)
		pulse_money()
	_lvl_prev = lv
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
	_toast_pill.visible = true
	_toast_pill.modulate.a = 1.0
	_toast_pill.reset_size()
	_toast_pill.offset_left = -_toast_pill.size.x * 0.5
	_toast_pill.offset_right = _toast_pill.size.x * 0.5


func _set_reason(t: String) -> void:
	_cur_reason = t
	_reason_pill.visible = false


func _on_task_done(_s: int, title: String) -> void:
	_show_banner("✓   %s" % title)


func show_stage_banner(stage_name: String, st: int, bonus: int) -> void:
	var t := "EVRE %d / %d   ·   %s" % [st + 1, ConstructionBlueprint.STAGES.size(), stage_name]
	if bonus > 0:
		t += "   ·   +%d akçe" % bonus
	_show_banner(t)


func _show_banner(text: String) -> void:
	_banner_lbl.text = text
	_banner.reset_size()
	_banner.offset_left = -_banner.size.x * 0.5
	_banner.offset_right = _banner.size.x * 0.5
	_banner.visible = true
	_banner.modulate.a = 0.0
	var tw := _banner.create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(2.2)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)
	var hide := func(): _banner.visible = false
	tw.tween_callback(hide)


# ------------------------------------------------------------------ pencereler
func _modal(title: String, w: float, h: float, full := false) -> Array:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG_SOLID, UITheme.LINE, 16, 1, 22))
	if full:
		pc.set_anchors_preset(Control.PRESET_FULL_RECT)
		pc.offset_left = 22
		pc.offset_right = -22
		pc.offset_top = 16
		pc.offset_bottom = -16
	else:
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
	pc.pivot_offset = pc.size * 0.5
	pc.scale = Vector2(0.96, 0.96)
	var tw := pc.create_tween().set_parallel(true)
	tw.tween_property(pc, "modulate:a", 1.0, 0.18)
	tw.tween_property(pc, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not _backdrop.visible:
		_backdrop.visible = true
		_backdrop.modulate.a = 0.0
		_backdrop.create_tween().tween_property(_backdrop, "modulate:a", 1.0, 0.2)
	_modal_open = true
	for i in _touch_btn.keys():
		(_touch_btn[i] as Control).modulate = Color(1, 1, 1)
	_touch_btn.clear()
	_reset_joystick()
	_cam_touches.clear()


func _close(pc: Control) -> void:
	pc.visible = false
	pc.scale = Vector2.ONE
	if pc == _shop:
		_shop_highlight = ""
		if _intro_ribbon != null:
			_intro_ribbon.visible = false
	_modal_open = _shop.visible or _done_panel.visible or _settings.visible or _pause.visible
	_backdrop.visible = _modal_open


func is_modal_open() -> bool:
	return _modal_open


# --- geliştirme ekranı
## Profesyonel mobil oyunlardaki gibi: solda kategori sekmeleri, sağda parmakla
## kaydırılan dikey liste. Her satırda simge, ad, seviye, açıklama, şimdi → sonraki
## etkisi ve fiyatlı satın alma düğmesi. Kilitliler görünür ama soluk.
var _shop_scroll: ScrollContainer
var _worker_status: Array = []    # [Label, işçi sırası]
var _shop_tick := 0.0
var _shop_highlight := ""
var _intro_ribbon: PanelContainer
var _drag_index := -1
var _drag_moved := 0.0
var _drag_block := false
var _scroll_vel := 0.0
var _scroll_pos := 0.0
const CAT_ICONS := {"ÜRETİM": "tekne", "OTOMASYON": "oto_su", "TAŞIMA": "el_arabasi", "İŞÇİLER": "isci", "YETENEKLER": "hizli_kosu"}


func _build_shop() -> void:
	var r := _modal("Geliştirmeler", 1200, 690, true)
	_shop = r[0]
	var hb: HBoxContainer = r[2]
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	hb.add_child(mh)
	hb.move_child(mh, 1)
	UITheme.coin(mh, 30)
	_shop_money = UITheme.label(mh, "", 23, UITheme.GOLD, "title")
	var vb: VBoxContainer = r[1]
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)
	# sol: kategori sekmeleri
	_shop_tabs = VBoxContainer.new()
	_shop_tabs.add_theme_constant_override("separation", 10)
	_shop_tabs.custom_minimum_size = Vector2(250, 0)
	body.add_child(_shop_tabs)
	for cat in Game.CATEGORIES:
		var c: String = cat
		var pick := func():
			_shop_cat = c
			_refresh_shop()
			_shop_scroll.scroll_vertical = 0
			_scroll_vel = 0.0
		var b := UITheme.button(_shop_tabs, "  " + _cat_title(c), pick, Vector2(250, 74))
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		var ic_path := "res://assets/ui/skills/%s.png" % str(CAT_ICONS.get(c, "isci"))
		if ResourceLoader.exists(ic_path):
			b.icon = load(ic_path)
			b.expand_icon = false
			b.add_theme_constant_override("icon_max_width", 52)
		b.set_meta("cat", c)
		var dot := Panel.new()
		var ds := StyleBoxFlat.new()
		ds.bg_color = UITheme.GOLD
		ds.set_corner_radius_all(7)
		dot.add_theme_stylebox_override("panel", ds)
		dot.size = Vector2(14, 14)
		dot.position = Vector2(226, 10)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.visible = false
		b.add_child(dot)
		b.set_meta("dot", dot)
	var tip := UITheme.label(_shop_tabs, "Listeyi parmağınla yukarı aşağı kaydır.", 14, UITheme.TEXT_DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(240, 0)
	# sağ: dikey liste
	_shop_scroll = ScrollContainer.new()
	_shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shop_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_shop_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE   # kaydırmayı kendimiz yapıyoruz (atalet dahil)
	body.add_child(_shop_scroll)
	_shop_grid = VBoxContainer.new()
	_shop_grid.add_theme_constant_override("separation", 12)
	_shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_scroll.add_child(_shop_grid)


func _cat_title(c: String) -> String:
	match c:
		"ÜRETİM": return "Üretim"
		"OTOMASYON": return "Otomasyon"
		"TAŞIMA": return "Taşıma"
		"İŞÇİLER": return "İşçiler"
		"YETENEKLER": return "Yetenekler"
	return c.capitalize()


func open_shop(cat := "", intro := false, highlight := "") -> void:
	if cat != "":
		_shop_cat = cat
	if not (_shop_cat in Game.CATEGORIES):
		_shop_cat = Game.CATEGORIES[0]
	# oyuncu ilk kez açtığında ve alabileceği bir şey varsa: gösterişli tanıtım + öne çıkan kart
	if int(Game.stats.get("shop_intro", 0)) == 0 and str(world.get("state")) == "play" and cat == "":
		var best := 1 << 30
		for sd in Game.SKILLS:
			if Game.can_buy_skill(sd["id"]) and (Game.skill_cost(sd["id"]) < best or sd["id"] == "tekne"):
				best = -1 if sd["id"] == "tekne" else Game.skill_cost(sd["id"])
				_shop_cat = sd["cat"]
				highlight = sd["id"]
		if highlight != "":
			intro = true
			Game.stats["shop_intro"] = 1
	_shop_highlight = highlight
	_refresh_shop()
	_open(_shop)
	_shop_scroll.scroll_vertical = 0
	_scroll_pos = 0.0
	_scroll_vel = 0.0
	if intro:
		_play_shop_intro()
	var tut: Tutorial = world.get("tutorial")
	if tut != null:
		tut.notify_skills_opened()


## Parmakla sürükleyerek kaydırma (düğmelerin üstünden başlasa da çalışır) + atalet
func _shop_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _shop_scroll.get_global_rect().has_point(st.position):
				_drag_index = st.index
				_drag_moved = 0.0
				_drag_block = false
				_scroll_vel = 0.0
				_scroll_pos = float(_shop_scroll.scroll_vertical)
		elif st.index == _drag_index:
			_drag_index = -1
			if _drag_block:
				# sürükleme bitti: bırakılan düğme satın almasın (bir sonraki karede serbest)
				var unblock := func(): _drag_block = false
				get_tree().create_timer(0.12).timeout.connect(unblock)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index != _drag_index:
			return
		_drag_moved += absf(sd.relative.y)
		if _drag_moved > 14.0:
			_drag_block = true
		_scroll_pos = clampf(_scroll_pos - sd.relative.y, 0.0, _max_scroll())
		_shop_scroll.scroll_vertical = int(_scroll_pos)
		_scroll_vel = -sd.relative.y / maxf(get_process_delta_time(), 0.008)


func _max_scroll() -> float:
	return maxf(0.0, _shop_grid.size.y - _shop_scroll.size.y)


func _update_shop_scroll(delta: float) -> void:
	if _drag_index >= 0 or absf(_scroll_vel) < 5.0:
		return
	_scroll_pos = clampf(_scroll_pos + _scroll_vel * delta, 0.0, _max_scroll())
	_shop_scroll.scroll_vertical = int(_scroll_pos)
	_scroll_vel = lerpf(_scroll_vel, 0.0, minf(1.0, delta * 4.5))


## Satır: parşömen zemin; öne çıkarılan ya da alınabilir olan altın çerçeveli
func _row(glow := false, buyable := false) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.parchment_box(16))
	card.custom_minimum_size = Vector2(0, 128)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_shop_grid.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(h)
	if glow or buyable:
		var fr := Panel.new()
		var st := StyleBoxFlat.new()
		st.draw_center = false
		st.border_color = UITheme.GOLD if glow else Color(0.85, 0.62, 0.25, 0.85)
		st.set_border_width_all(4 if glow else 2)
		st.set_corner_radius_all(12)
		if glow:
			st.shadow_color = Color(1.0, 0.78, 0.3, 0.5)
			st.shadow_size = 12
		fr.add_theme_stylebox_override("panel", st)
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.set_anchors_preset(Control.PRESET_FULL_RECT)
		fr.offset_left = -3
		fr.offset_top = -3
		fr.offset_right = 3
		fr.offset_bottom = 3
		card.add_child(fr)
		card.move_child(fr, 0)
		if glow:
			var tw := fr.create_tween().set_loops()
			tw.tween_property(fr, "modulate:a", 0.35, 0.55).set_trans(Tween.TRANS_SINE)
			tw.tween_property(fr, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
			card.set_meta("glow", true)
	return h


func _ink(parent: Control, text: String, size: int, color := UITheme.INK, kind := "body", center := false) -> Label:
	var l := UITheme.label(parent, text, size, color, kind)
	l.remove_theme_color_override("font_shadow_color")
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _icon(parent: Control, id: String, h := 96.0, dim := false) -> void:
	var icon := TextureRect.new()
	var path := "res://assets/ui/skills/%s.png" % id
	icon.texture = load(path) if ResourceLoader.exists(path) else null
	icon.custom_minimum_size = Vector2(h, h)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	if dim:
		icon.modulate = Color(0.55, 0.52, 0.5)
	parent.add_child(icon)


func _buy_button(parent: Control, text: String, cb: Callable, enabled: bool) -> Button:
	var guard := func():
		if _drag_block:
			return
		cb.call()
	var b := UITheme.button(parent, text, guard, Vector2(220, 70))
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", 19)
	if enabled:
		var st := UITheme.box(Color(0.42, 0.27, 0.1, 1.0), UITheme.GOLD, 12, 2, 10)
		b.add_theme_stylebox_override("normal", st)
		var st2 := UITheme.box(Color(0.52, 0.34, 0.13, 1.0), Color(1, 0.9, 0.6), 12, 2, 10)
		b.add_theme_stylebox_override("hover", st2)
		b.add_theme_stylebox_override("pressed", st2)
	return b


func _refresh_shop() -> void:
	if _shop_grid == null:
		return
	_refresh_top()
	_worker_status.clear()
	for b in _shop_tabs.get_children():
		if b is Button and b.has_meta("cat"):
			var cat := str(b.get_meta("cat"))
			(b as Button).button_pressed = cat == _shop_cat
			var any := false
			for sd in Game.SKILLS:
				if sd["cat"] == cat and Game.can_buy_skill(sd["id"]):
					any = true
			if cat == "İŞÇİLER":
				any = Game.workers.size() < Game.MAX_WORKERS and Game.money >= Game.worker_cost(Game.workers.size())
			(b.get_meta("dot") as Control).visible = any
	for c in _shop_grid.get_children():
		c.queue_free()
	if _shop_cat == "İŞÇİLER":
		_refresh_workers()
		return
	for sd in Game.SKILLS:
		if sd["cat"] != _shop_cat:
			continue
		var id: String = sd["id"]
		var nm: String = sd["name"]
		var lv := Game.skill(id)
		var mx: int = sd["max"]
		var cost := Game.skill_cost(id)
		var lock := Game.skill_locked(id)
		var h := _row(id == _shop_highlight, Game.can_buy_skill(id))
		_icon(h, id, 100.0, lock != "")
		var mid := VBoxContainer.new()
		mid.add_theme_constant_override("separation", 4)
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(mid)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 12)
		top.mouse_filter = Control.MOUSE_FILTER_PASS
		mid.add_child(top)
		_ink(top, nm, 21, UITheme.INK, "title")
		var pc := HBoxContainer.new()
		pc.add_theme_constant_override("separation", 6)
		pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pc.mouse_filter = Control.MOUSE_FILTER_PASS
		top.add_child(pc)
		UITheme.pips(pc, lv, mx)
		_ink(pc, ("SV %d / %d" % [lv, mx]) if cost >= 0 else "EN ÜST SEVİYE", 12, UITheme.INK_DIM, "caps")
		var d := _ink(mid, str(sd["desc"]), 14, UITheme.INK_DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var eff := HBoxContainer.new()
		eff.add_theme_constant_override("separation", 10)
		eff.mouse_filter = Control.MOUSE_FILTER_PASS
		mid.add_child(eff)
		_ink(eff, Game.skill_effect(id, lv), 15, UITheme.INK, "semi")
		if cost >= 0:
			_ink(eff, "→", 15, UITheme.INK_DIM, "semi")
			_ink(eff, Game.skill_effect(id, lv + 1), 15, UITheme.INK_OK, "semi")
		if lock != "":
			_ink(mid, "KİLİTLİ · " + lock, 12, Color(0.55, 0.2, 0.12), "caps")
		var right := VBoxContainer.new()
		right.alignment = BoxContainer.ALIGNMENT_CENTER
		right.mouse_filter = Control.MOUSE_FILTER_PASS
		h.add_child(right)
		var buy := func():
			if Game.buy_skill(id):
				show_toast("%s → seviye %d" % [nm, Game.skill(id)])
			_refresh_shop()
		var txt := "Tamamlandı" if cost < 0 else ("Geliştir\n%d akçe" % cost)
		if lock != "":
			txt = "Kilitli\n%d akçe" % cost
		elif cost >= 0 and Game.money < cost:
			txt = "%d akçe\n%d eksik" % [cost, cost - Game.money]
		_buy_button(right, txt, buy, Game.can_buy_skill(id))


## İşçiler: tutma, görev verme, durum, hız/kapasite geliştirme (satır satır)
func _refresh_workers() -> void:
	for i in range(Game.MAX_WORKERS):
		if i < Game.workers.size():
			var wd: Dictionary = Game.workers[i]
			var h := _row(false, false)
			_icon(h, "isci", 92.0)
			var mid := VBoxContainer.new()
			mid.add_theme_constant_override("separation", 4)
			mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid.mouse_filter = Control.MOUSE_FILTER_PASS
			h.add_child(mid)
			var md := WorkerModels.find(str(wd["model"]))
			_ink(mid, "%s  ·  %s" % [str(wd["name"]), str(md["name"])], 21, UITheme.INK, "title")
			var spd := int(wd.get("spd", 0))
			var cap := int(wd.get("cap", 0))
			_ink(mid, "Hız sv %d / %d  ·  Taşıma %d kerpiç" % [spd, Game.WORKER_UP_MAX, 6 + 2 * cap], 14, UITheme.INK_DIM)
			var st := _ink(mid, "", 14, UITheme.INK_OK, "medium")
			st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_worker_status.append([st, i])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			mid.add_child(row)
			var idx := i
			var cur := str(wd.get("task", ""))
			var opts: Array = [""] + Worker.TASKS
			var ci := maxi(0, opts.find(cur))
			var prev := func():
				if _drag_block:
					return
				Game.set_worker_task(idx, str(opts[(ci - 1 + opts.size()) % opts.size()]))
				_refresh_shop()
			var next := func():
				if _drag_block:
					return
				Game.set_worker_task(idx, str(opts[(ci + 1) % opts.size()]))
				_refresh_shop()
			var pb := UITheme.button(row, "‹", prev, Vector2(52, 48))
			pb.mouse_filter = Control.MOUSE_FILTER_PASS
			var tl := _ink(row, "Görev: " + str(Worker.TASK_NAMES.get(cur, "")), 16, UITheme.INK, "semi", true)
			tl.custom_minimum_size = Vector2(230, 0)
			var nb := UITheme.button(row, "›", next, Vector2(52, 48))
			nb.mouse_filter = Control.MOUSE_FILTER_PASS
			var right := VBoxContainer.new()
			right.add_theme_constant_override("separation", 8)
			right.alignment = BoxContainer.ALIGNMENT_CENTER
			right.mouse_filter = Control.MOUSE_FILTER_PASS
			h.add_child(right)
			for key in ["spd", "cap"]:
				var k2: String = key
				var c2 := Game.worker_up_cost(wd, k2)
				var up := func():
					if Game.upgrade_worker(idx, k2):
						show_toast("%s geliştirildi" % str(wd["name"]))
					_refresh_shop()
				var lbl := ("Hız" if k2 == "spd" else "Kapasite")
				var bt := _buy_button(right, ("%s +  ·  %d akçe" % [lbl, c2]) if c2 >= 0 else "%s en üstte" % lbl, up, c2 >= 0 and Game.money >= c2)
				bt.custom_minimum_size = Vector2(230, 52)
		else:
			var locked := i > Game.workers.size()
			var cost := Game.worker_cost(i)
			var h2 := _row(false, not locked and Game.money >= cost)
			_icon(h2, "isci", 92.0, locked)
			var mid2 := VBoxContainer.new()
			mid2.add_theme_constant_override("separation", 4)
			mid2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid2.mouse_filter = Control.MOUSE_FILTER_PASS
			h2.add_child(mid2)
			var md2 := WorkerModels.find(WorkerModels.default_for(i))
			_ink(mid2, "Yeni İşçi  ·  %s" % str(md2["name"]), 21, UITheme.INK, "title")
			var dd := _ink(mid2, "Tut ve görev ver; kendisi çalışsın: su, toprak, çamur, kalıp, kurutma, toplama ya da inşaata taşıma.", 14, UITheme.INK_DIM)
			dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if locked:
				_ink(mid2, "KİLİTLİ · önce önceki işçiyi tut", 12, Color(0.55, 0.2, 0.12), "caps")
			var right2 := VBoxContainer.new()
			right2.alignment = BoxContainer.ALIGNMENT_CENTER
			right2.mouse_filter = Control.MOUSE_FILTER_PASS
			h2.add_child(right2)
			var hire := func():
				if Game.hire_worker(WorkerModels.default_for(Game.workers.size())):
					show_toast("Yeni işçi tutuldu — görevini seç")
				_refresh_shop()
			_buy_button(right2, "İşçi Tut\n%d akçe" % cost, hire, not locked and Game.money >= cost)
	_update_worker_status()


func _update_worker_status() -> void:
	var ws: Array = world.get("workers")
	for e in _worker_status:
		var l: Label = e[0]
		var i: int = e[1]
		if i < ws.size() and is_instance_valid(l):
			l.text = "Durum: " + str((ws[i] as Worker).status)


## İlk geliştirme anı: kart kart açılan, akçelerin uçtuğu kısa bir gösteri
func _play_shop_intro() -> void:
	Sfx.play("buy")
	_shop.scale = Vector2(0.82, 0.82)
	_shop.modulate.a = 0.0
	var tw := _shop.create_tween().set_parallel(true)
	tw.tween_property(_shop, "modulate:a", 1.0, 0.3)
	tw.tween_property(_shop, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# kartlar sırayla aşağıdan gelir
	var i := 0
	for c in _shop_grid.get_children():
		var cc := c as Control
		cc.modulate.a = 0.0
		var tw2 := cc.create_tween()
		tw2.tween_interval(0.25 + 0.09 * i)
		tw2.tween_property(cc, "modulate:a", 1.0, 0.3)
		i += 1
	# şerit
	if _intro_ribbon == null:
		_intro_ribbon = PanelContainer.new()
		_intro_ribbon.add_theme_stylebox_override("panel", UITheme.box(Color(0.42, 0.24, 0.1, 0.98), UITheme.GOLD, 10, 2, 22))
		_intro_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_intro_ribbon)
		var l := UITheme.label(_intro_ribbon, "İLK GELİŞTİRMEN HAZIR!", 26, Color(1, 0.9, 0.62), "title")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_ribbon.visible = true
	_intro_ribbon.reset_size()
	var vs := _root.size
	_intro_ribbon.pivot_offset = _intro_ribbon.size * 0.5
	_intro_ribbon.position = Vector2((vs.x - _intro_ribbon.size.x) * 0.5, vs.y - _intro_ribbon.size.y - 40)
	_intro_ribbon.scale = Vector2(0.2, 0.2)
	_intro_ribbon.modulate.a = 0.0
	var tw3 := _intro_ribbon.create_tween()
	tw3.tween_interval(0.35)
	tw3.tween_property(_intro_ribbon, "modulate:a", 1.0, 0.01)
	tw3.tween_property(_intro_ribbon, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw3.tween_interval(2.4)
	tw3.tween_property(_intro_ribbon, "modulate:a", 0.0, 0.5)
	# akçeler: akçe kutusundan ekranın ortasına uçuşur
	for k in range(12):
		var coin := UITheme.coin(_root, 30)
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.size = Vector2(30, 30)
		var from := Vector2(60, 40)
		var to := Vector2(vs.x * 0.5 + randf_range(-260, 260), vs.y * 0.45 + randf_range(-90, 90))
		coin.position = from
		coin.modulate.a = 0.0
		var ctrl := Vector2(lerpf(from.x, to.x, 0.5), minf(from.y, to.y) - 140)
		var tw4 := coin.create_tween()
		tw4.tween_interval(0.05 * k)
		tw4.tween_property(coin, "modulate:a", 1.0, 0.05)
		var fly := func(t: float):
			var q := from.lerp(ctrl, t).lerp(ctrl.lerp(to, t), t)
			coin.position = q
		tw4.tween_method(fly, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw4.tween_property(coin, "modulate:a", 0.0, 0.25)
		tw4.tween_callback(coin.queue_free)
	# öne çıkan karta kaydır
	await get_tree().process_frame
	for c2 in _shop_grid.get_children():
		if (c2 as Control).has_meta("glow"):
			_shop_scroll.scroll_vertical = maxi(0, int((c2 as Control).position.y - 20))
			_scroll_pos = float(_shop_scroll.scroll_vertical)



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
	UITheme.button(vb, "Geliştirmeler", skills, Vector2(420, 60))
	UITheme.button(vb, "Ayarlar", sett, Vector2(420, 60))
	UITheme.button(vb, "Kaydet", save, Vector2(420, 60))
	UITheme.button(vb, "Ana Menü", menu, Vector2(420, 60))
	var l := UITheme.label(vb, "Oyun her 15 saniyede ve uygulamadan çıkarken otomatik kaydedilir.", 15, UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func open_pause() -> void:
	_open(_pause)


# --- ev tamamlandı
func _build_done() -> void:
	var r := _modal("OYUN BİTTİ — Tebrikler, Usta!", 820, 560)
	_done_panel = r[0]
	# oyun bittiği için kapatma yok: yalnız ana menü ya da yeni oyun
	for ch in (r[2] as HBoxContainer).get_children():
		if ch is Button:
			(ch as Button).visible = false
	var vb: VBoxContainer = r[1]
	_done_box = VBoxContainer.new()
	_done_box.add_theme_constant_override("separation", 9)
	_done_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_done_box)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	var to_menu := func(): world.call("return_to_menu")
	var again := func():
		_close(_done_panel)
		world.call("start_new_game")
	UITheme.button(hb, "Ana Menü", to_menu, Vector2(200, 58))
	UITheme.button(hb, "Yeni Oyun", again, Vector2(220, 58))


func show_completed(title: String, bonus: int, xp_gain: int, _next_title: String, bricks := 0) -> void:
	set_hud_visible(false)
	for c in _done_box.get_children():
		c.queue_free()
	UITheme.label(_done_box, "%s tamamlandı" % title, 26, UITheme.GOLD, "title")
	var sub := UITheme.label(_done_box, "Çamurdan başlayıp kendi evini ördün: dört duvar, kapı, sekiz pencere ve toprak dam yerinde. Oyunu bitirdin!", 16, UITheme.TEXT_DIM)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sec := int(Game.stats.get("play_time", 0.0))
	var rows := [
		["Örülen kerpiç", "%d kerpiç" % bricks],
		["Kerpiçlerden kazanılan", "+%d akçe" % bricks],
		["Tamamlama bonusu", "+%d akçe" % bonus],
		["Tecrübe", "+%d TP  ·  Usta seviyesi %d" % [xp_gain, Game.level()]],
		["Usta seviyesi · işçi", "%d  ·  %d işçi" % [Game.level(), Game.workers.size()]],
		["Toplam süre", "%d sa %02d dk" % [sec / 3600, (sec / 60) % 60] if sec >= 3600 else "%d dk %02d sn" % [sec / 60, sec % 60]],
	]
	for rw in rows:
		var h := HBoxContainer.new()
		_done_box.add_child(h)
		var a2 := UITheme.label(h, str(rw[0]), 19, UITheme.TEXT_DIM)
		a2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.label(h, str(rw[1]), 19, UITheme.TEXT, "semi")
	_open(_done_panel)


# ------------------------------------------------------------------ dünya etiketleri
func _tag_style(info: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.065, 0.045, 0.84) if not info else Color(0.16, 0.115, 0.06, 0.9)
	st.border_color = Color(0.86, 0.68, 0.42, 0.55) if not info else Color(0.95, 0.76, 0.42, 0.8)
	st.set_border_width_all(1)
	st.set_corner_radius_all(13)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 4
	st.content_margin_bottom = 5
	st.shadow_color = Color(0, 0, 0, 0.22)
	st.shadow_size = 4
	st.anti_aliasing = true
	return st


func _get_tag(i: int) -> PanelContainer:
	while _tag_pool.size() <= i:
		var pc := PanelContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tags_root.add_child(pc)
		var l := UITheme.label(pc, "", 13, Color(0.98, 0.92, 0.8), "caps")
		l.remove_theme_color_override("font_shadow_color")
		pc.set_meta("l", l)
		pc.set_meta("kind", "")
		pc.set_meta("a", 0.0)
		_tag_pool.append(pc)
	return _tag_pool[i]


func _update_tags(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var used := 0
	if cam != null and not _modal_open:
		var pp := player.global_position
		var blockers: Array[Rect2] = []
		for b in _hud_blockers:
			var c := b as Control
			if c.is_visible_in_tree():
				blockers.append(c.get_global_rect().grow(6))
		if _bubble.visible:
			blockers.append(_bubble.get_global_rect().grow(4))
		if _waypoint.visible:
			blockers.append(Rect2(_waypoint.position - Vector2(26, 26), Vector2(52, 72)))
		# usta: ayaktan başa ekran dikdörtgeni
		var feet := player.global_position
		if not cam.is_position_behind(feet):
			var f2 := cam.unproject_position(feet)
			var h2 := cam.unproject_position(feet + Vector3(0, 1.85, 0))
			var w2 := maxf(24.0, absf(f2.y - h2.y) * 0.32)
			blockers.append(Rect2(Vector2(f2.x - w2, h2.y), Vector2(w2 * 2.0, f2.y - h2.y)))
		var list: Array = []
		for n in get_tree().get_nodes_in_group("world_tags"):
			var tg0 := n as WorldTag
			if tg0 == null or tg0.text == "" or not tg0.is_visible_in_tree():
				continue
			# istasyon adları (kuyu, toprak, saman…) yazılmaz; yalnız kısa durum bilgileri
			if tg0.kind == "station":
				continue
			var wp0 := tg0.global_position
			list.append([Vector2(wp0.x - pp.x, wp0.z - pp.z).length(), tg0])
		list.sort_custom(func(x, y): return x[0] < y[0])
		var placed_r: Array[Rect2] = []
		var gt: Vector3 = world.get("guide_target")
		var n_station := 0
		for e in list:
			var tg: WorldTag = e[1]
			var wp := tg.global_position
			var d := Vector2(wp.x - pp.x, wp.z - pp.z).length()
			var a := 1.0 - smoothstep(tg.max_dist - 4.0, tg.max_dist, d)
			if tg.kind == "station":
				# ekran kalabalık olmasın: istasyon adı yalnızca yaklaşınca (ya da yön gösterilen hedefse) belirir
				var is_goal := gt != Vector3.INF and Vector2(wp.x - gt.x, wp.z - gt.z).length() < 3.2
				var near_a := 1.0 - smoothstep(4.5, 6.5, d)
				a = maxf(near_a, a * 0.95 if is_goal else 0.0) if a > 0.0 else 0.0
				a *= smoothstep(1.8, 3.0, d)      # istasyonun başındayken etiket çekilir
				if a > 0.02:
					n_station += 1
					if n_station > 2:
						a = 0.0
			else:
				a *= 1.0 - smoothstep(7.0, 9.0, d)
			if a <= 0.02 or cam.is_position_behind(wp):
				continue
			var pc := _get_tag(used)
			used += 1
			var l: Label = pc.get_meta("l")
			if str(pc.get_meta("kind")) != tg.kind:
				pc.set_meta("kind", tg.kind)
				pc.add_theme_stylebox_override("panel", _tag_style(tg.kind == "info"))
				l.add_theme_font_override("font", UITheme.font("caps" if tg.kind == "station" else "title_semi"))
				l.add_theme_font_size_override("font_size", 13 if tg.kind == "station" else 15)
				l.add_theme_color_override("font_color", Color(0.98, 0.92, 0.8) if tg.kind == "station" else Color(1.0, 0.86, 0.55))
			if l.text != tg.text:
				l.text = tg.text
				pc.reset_size()
			var sp := cam.unproject_position(wp)
			var r := Rect2(sp - Vector2(pc.size.x * 0.5, pc.size.y), pc.size)
			for br in blockers:
				if br.intersects(r):
					a = 0.0
					break
			if a > 0.0:
				for pr in placed_r:
					if pr.intersects(r.grow(3)):
						a = 0.0
						break
			if a > 0.0:
				placed_r.append(r)
			var cur: float = pc.get_meta("a")
			cur = move_toward(cur, a, delta * 5.0)
			pc.set_meta("a", cur)
			pc.position = r.position.round()
			pc.modulate.a = cur
			pc.visible = cur > 0.01
	for i in range(used, _tag_pool.size()):
		var pc2: PanelContainer = _tag_pool[i]
		pc2.visible = false
		pc2.set_meta("a", 0.0)


## Yerine oturan tuğlanın üstünde süzülen "+1" (akçe)
func popup_reward(world_pos: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos) or not _hud.visible:
		return
	if _pop_pool.is_empty():
		for i in range(10):
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 4)
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_tags_root.add_child(hb)
			UITheme.coin(hb, 20)
			var l := UITheme.label(hb, "+1", 22, UITheme.GOLD, "title")
			l.add_theme_color_override("font_outline_color", Color(0.15, 0.09, 0.03, 0.85))
			l.add_theme_constant_override("outline_size", 5)
			hb.visible = false
			_pop_pool.append(hb)
	var h: HBoxContainer = _pop_pool[_pop_i % _pop_pool.size()]
	_pop_i += 1
	h.visible = true
	h.reset_size()
	var sp := cam.unproject_position(world_pos) - h.size * 0.5
	h.position = sp
	h.modulate.a = 1.0
	h.scale = Vector2(0.7, 0.7)
	h.pivot_offset = h.size * 0.5
	var tw := h.create_tween()
	tw.tween_property(h, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(h, "position", sp - Vector2(0, 54), 0.85).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(h, "modulate:a", 0.0, 0.5).set_delay(0.38)
	var hide := func(): h.visible = false
	tw.tween_callback(hide)


# ------------------------------------------------------------------ etkileşim işareti
## Ustanın erişebildiği nesnenin üstünde küçük, şık bir işaret (yapılabilir iş varsa)
func _update_imark() -> void:
	var tg := player.current_target
	var cam := get_viewport().get_camera_3d()
	if tg == null or cam == null or _modal_open or player.anim.is_busy() or not player.current_action.get("enabled", false):
		_imark.visible = false
		return
	var p := tg.global_position + Vector3(0, 1.15, 0)
	if tg is DryingYard or tg is DeliveryZone:
		p = tg.global_position + Vector3(0, 0.9, 0)
	if cam.is_position_behind(p):
		_imark.visible = false
		return
	_imark.visible = true
	_imark.position = cam.unproject_position(p).round()
	_imark.queue_redraw()


class InteractMark extends Control:
	func _draw() -> void:
		var t := Time.get_ticks_msec() * 0.001
		var k := 0.5 + 0.5 * sin(t * 4.0)
		var gold := Color(1.0, 0.84, 0.45)
		draw_circle(Vector2.ZERO, 11.0 + 5.0 * k, Color(1.0, 0.85, 0.5, 0.18 * (1.0 - k)))
		draw_circle(Vector2.ZERO, 9.0, Color(0.1, 0.07, 0.04, 0.85))
		draw_arc(Vector2.ZERO, 9.0, 0, TAU, 24, gold, 2.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(0, -4.5), Vector2(4.5, 0), Vector2(0, 4.5), Vector2(-4.5, 0)]), gold)


# ------------------------------------------------------------------ ekran hedef işareti
func _update_waypoint() -> void:
	var tgt: Vector3 = world.get("guide_target")
	var cam := get_viewport().get_camera_3d()
	if tgt == Vector3.INF or cam == null or _modal_open:
		_waypoint.visible = false
		return
	var wp := tgt + Vector3(0, 2.6, 0)
	var vs := get_viewport().get_visible_rect().size
	var center := vs * 0.5
	var behind := cam.is_position_behind(wp)
	var sp := cam.unproject_position(wp)
	if behind:
		sp = center - (sp - center) * 1000.0
	var safe := Rect2(Vector2(70, 120), vs - Vector2(140, 250))
	var d := Vector2(tgt.x - player.global_position.x, tgt.z - player.global_position.z).length()
	_waypoint.visible = true
	if not behind and safe.has_point(sp):
		_waypoint.set_mark(sp, false, 0.0, d)
	else:
		var dir := (sp - center)
		if dir.length() < 0.001:
			dir = Vector2(0, 1)
		dir = dir.normalized()
		# merkezden çıkan ışını güvenli dikdörtgenin kenarına kırp
		var hx := safe.size.x * 0.5
		var hy := safe.size.y * 0.5
		var sc := INF
		if absf(dir.x) > 0.0001:
			sc = minf(sc, hx / absf(dir.x))
		if absf(dir.y) > 0.0001:
			sc = minf(sc, hy / absf(dir.y))
		var c2 := safe.get_center()
		_waypoint.set_mark(c2 + dir * sc, true, dir.angle(), d)


## Eğitim adımlarını gösteren küçük çubuklar
class StepPips extends Control:
	var cur := 0
	var total := 8

	func set_state(c: int, t: int) -> void:
		if c != cur or t != total:
			cur = c
			total = t
			queue_redraw()

	func _draw() -> void:
		var gap := 4.0
		var w := (size.x - gap * (total - 1)) / float(total)
		for i in range(total):
			var col := Color(0.95, 0.78, 0.42) if i < cur else (Color(1.0, 0.92, 0.75) if i == cur else Color(0.4, 0.32, 0.24, 0.8))
			draw_rect(Rect2(Vector2(i * (w + gap), size.y * 0.5 - 2.5), Vector2(w, 5)), col)


## Ekranda hedefin yeri: hedef görünüyorsa üstünde küçük rozet + mesafe; ekran dışındaysa
## kenarda hedef yönünü gösteren ok.
class WaypointMark extends Control:
	var _edge := false
	var _ang := 0.0
	var _lbl: Label

	func setup() -> void:
		_lbl = UITheme.label(self, "", 14, Color(1.0, 0.95, 0.85), "title_semi")
		_lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02, 0.9))
		_lbl.add_theme_constant_override("outline_size", 5)
		_lbl.remove_theme_color_override("font_shadow_color")

	func set_mark(p: Vector2, edge: bool, ang: float, dist: float) -> void:
		position = p.round()
		_edge = edge
		_ang = ang
		_lbl.text = "%d m" % int(round(dist))
		_lbl.reset_size()
		_lbl.position = Vector2(-_lbl.size.x * 0.5, 20)
		queue_redraw()

	func _draw() -> void:
		var gold := Color(1.0, 0.82, 0.4)
		var dark := Color(0.1, 0.07, 0.04, 0.88)
		var t := Time.get_ticks_msec() * 0.001
		var bob := 0.0 if _edge else sin(t * 3.0) * 2.5
		var c := Vector2(0, bob)
		draw_circle(c, 15.0, dark)
		draw_arc(c, 15.0, 0, TAU, 32, gold, 2.0, true)
		if _edge:
			var d := Vector2.from_angle(_ang)
			var n := Vector2(-d.y, d.x)
			var tip := c + d * 27.0
			draw_colored_polygon(PackedVector2Array([tip, c + d * 17.0 + n * 7.5, c + d * 17.0 - n * 7.5]), gold)
			draw_circle(c, 4.0, gold)
		else:
			# aşağıyı gösteren küçük ok başı
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, 7), c + Vector2(-7, -3), c + Vector2(0, 0), c + Vector2(7, -3)]), gold)
