class_name MainMenu
extends CanvasLayer
## Ana menü: arka planda gerçek oyun dünyası ve yaşlı usta (yavaş dönen kamera).

var world: Node
var _root: Control
var _continue_btn: Button
var _progress: VBoxContainer
var _confirm: PanelContainer
var _col: VBoxContainer


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = UITheme.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# sol tarafta okunabilirlik için yumuşak karartma
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.035, 0.025, 0.88))
	g.set_color(1, Color(0.05, 0.035, 0.025, 0.0))
	g.add_point(0.45, Color(0.05, 0.035, 0.025, 0.62))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.62
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var g2 := Gradient.new()
	g2.set_color(0, Color(0, 0, 0, 0.0))
	g2.set_color(1, Color(0.04, 0.03, 0.02, 0.55))
	var gt2 := GradientTexture2D.new()
	gt2.gradient = g2
	gt2.fill_from = Vector2(0, 0)
	gt2.fill_to = Vector2(0, 1)
	gt2.width = 4
	gt2.height = 128
	var bottom := TextureRect.new()
	bottom.texture = gt2
	bottom.stretch_mode = TextureRect.STRETCH_SCALE
	bottom.anchor_top = 0.62
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom)
	# başlık ve butonlar
	_col = VBoxContainer.new()
	_col.position = Vector2(78, 56)
	_col.add_theme_constant_override("separation", 12)
	_root.add_child(_col)
	if ResourceLoader.exists("res://assets/ui/logo_full.png"):
		# oyunun logosu
		var lg := TextureRect.new()
		lg.texture = load("res://assets/ui/logo_full.png")
		lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		lg.custom_minimum_size = Vector2(250, 250)
		lg.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		lg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_col.add_child(lg)
	else:
		UITheme.label(_col, "KERPİÇ USTASININ YOLCULUĞU", 15, Color(0.88, 0.72, 0.46), "caps")
		UITheme.label(_col, "BRICKFORGE", 78, Color(0.98, 0.93, 0.83), "display")
	var line := ColorRect.new()
	line.color = Color(0.85, 0.66, 0.38, 0.8)
	line.custom_minimum_size = Vector2(360, 2)
	_col.add_child(line)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 10)
	_col.add_child(sp)
	var b1 := UITheme.button(_col, "Oyuna Başla", _on_new, Vector2(380, 62))
	_continue_btn = UITheme.button(_col, "Kaldığın Yerden Devam Et", _on_continue, Vector2(380, 62))
	UITheme.button(_col, "Geliştirmeler", _on_skills, Vector2(380, 62))
	UITheme.button(_col, "Ayarlar", _on_settings, Vector2(380, 62))
	for b in [b1, _continue_btn]:
		(b as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT
	for c in _col.get_children():
		if c is Button:
			(c as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT
	# ilerleme kartı
	var card := PanelContainer.new()
	card.anchor_left = 1.0
	card.anchor_right = 1.0
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -440
	card.offset_right = -36
	card.offset_top = -230
	card.offset_bottom = -32
	card.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.075, 0.055, 0.82), UITheme.LINE, 14, 1, 20))
	_root.add_child(card)
	_progress = VBoxContainer.new()
	_progress.add_theme_constant_override("separation", 6)
	card.add_child(_progress)
	var ver := UITheme.label(_root, "v2.0 · çevrimdışı · otomatik kayıt", 15, Color(0.85, 0.78, 0.66, 0.7))
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = 80
	ver.offset_top = -44
	_build_confirm()
	if Game.crash_report != "":
		_build_crash_panel()


func show_menu() -> void:
	visible = true
	_continue_btn.disabled = not Game.loaded_from_save
	_refresh_progress()
	_col.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_col, "modulate:a", 1.0, 0.8)


func hide_menu() -> void:
	visible = false
	_confirm.visible = false


func _refresh_progress() -> void:
	for c in _progress.get_children():
		c.queue_free()
	UITheme.label(_progress, "İLERLEME", 13, Color(0.88, 0.72, 0.46), "caps")
	var site: ConstructionSite = world.call("active_site")
	if not Game.loaded_from_save:
		UITheme.label(_progress, "Henüz başlanmadı", 20, UITheme.TEXT, "title")
		var l0 := UITheme.label(_progress, "Kuyudan su çek, toprak ve samanla çamur karıştır; kalıpla, kurut ve kendi evini ör.", 17, UITheme.TEXT_DIM)
		l0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l0.custom_minimum_size = Vector2(360, 0)
		return
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	_progress.add_child(hb)
	UITheme.label(hb, "Usta Seviyesi %d" % Game.level(), 20, UITheme.TEXT, "title")
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	UITheme.coin(hb, 24)
	UITheme.label(hb, "%d" % Game.money, 20, UITheme.GOLD, "title")
	if site != null:
		UITheme.label(_progress, "%s · %s · %%%d" % [site.bp.title, site.stage_title(), int(site.progress() * 100.0)], 19, UITheme.TEXT_DIM)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(360, 10)
		bar.show_percentage = false
		bar.max_value = site.total()
		bar.value = site.placed
		_progress.add_child(bar)
		UITheme.label(_progress, "%d / %d kerpiç yerleşti" % [site.placed, site.total()], 16, UITheme.TEXT_DIM)
	else:
		UITheme.label(_progress, "Kerpiç ev tamamlandı", 19, UITheme.OK)
	UITheme.label(_progress, "Yerleşen kerpiç: %d  ·  İşçi: %d" % [int(Game.stats.get("bricks_placed", 0)), Game.workers.size()], 16, UITheme.TEXT_DIM)


## Önceki oturum beklenmedik kapandıysa: kısa rapor + tek dokunuşla kopyala
func _build_crash_panel() -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG_SOLID, UITheme.LINE, 14, 1, 20))
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 0.5
	pc.anchor_bottom = 0.5
	pc.offset_left = -330
	pc.offset_right = 330
	pc.offset_top = -150
	pc.offset_bottom = 150
	_root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	UITheme.label(vb, "Oyun geçen sefer beklenmedik şekilde kapandı", 22, UITheme.TEXT, "title")
	var l := UITheme.label(vb, "İlerlemen kaydedildi. Sorunu bulabilmem için \"Raporu Kopyala\"ya dokunup metni sohbete yapıştırman yeterli.", 17, UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(hb)
	var status := UITheme.label(vb, "", 15, UITheme.OK)
	var copy := func():
		DisplayServer.clipboard_set(Game.crash_report)
		status.text = "Rapor kopyalandı."
	var close := func():
		pc.queue_free()
		Game.crash_report = ""
	UITheme.button(hb, "Kapat", close, Vector2(160, 56))
	UITheme.button(hb, "Raporu Kopyala", copy, Vector2(230, 56))


func _build_confirm() -> void:
	_confirm = PanelContainer.new()
	_confirm.anchor_left = 0.5
	_confirm.anchor_right = 0.5
	_confirm.anchor_top = 0.5
	_confirm.anchor_bottom = 0.5
	_confirm.offset_left = -300
	_confirm.offset_right = 300
	_confirm.offset_top = -130
	_confirm.offset_bottom = 130
	_confirm.visible = false
	_root.add_child(_confirm)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	_confirm.add_child(vb)
	UITheme.label(vb, "Yeni oyun başlasın mı?", 25, UITheme.TEXT, "title")
	var l := UITheme.label(vb, "Mevcut ilerlemen, akçelerin ve yeteneklerin silinecek.", 19, UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(hb)
	var cancel := func():
		_confirm.visible = false
	var go := func():
		world.call("start_new_game")
	UITheme.button(hb, "Vazgeç", cancel, Vector2(180, 58))
	UITheme.button(hb, "Yeni Oyun", go, Vector2(200, 58))


func _on_new() -> void:
	if Game.loaded_from_save:
		_confirm.visible = true
	else:
		world.call("start_new_game")


func _on_continue() -> void:
	world.call("continue_game")


func _on_skills() -> void:
	(world.get("ui") as UIManager).open_shop()


func _on_settings() -> void:
	(world.get("ui") as UIManager).open_settings()
