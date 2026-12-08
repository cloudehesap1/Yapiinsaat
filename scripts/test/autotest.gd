extends Node
## Otomatik kabul testi (yalnızca "-- --autotest" ile çalışır).
## Oyuncuyu sanal joystick girdisiyle yürütür ve gerçek etkileşim butonu yolunu
## kullanır (player.interact). Her adımda oynayan animasyonu ve oyun durumunu
## doğrular, ekran görüntüsü alır, sonuçları JSON'a yazar.

var world: Node
var p: PlayerController
var results: Array = []
var fails := 0
var shots := true
var shot_i := 0
var phase := 1
const SHOT_DIR := "user://shots"
var _t0 := 0
var _wd_fired := false


func _process(_d: float) -> void:
	# bekçi (gerçek zaman): test takılırsa sonuçları yazıp çık
	if not _wd_fired and Time.get_ticks_msec() - _t0 > 1100000:
		_wd_fired = true
		_on_watchdog()


func _ready() -> void:
	shots = DisplayServer.get_name() != "headless"
	phase = 2 if FileAccess.file_exists("user://autotest_phase2") else 1
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	_t0 = Time.get_ticks_msec()
	_run.call_deferred()


func _on_watchdog() -> void:
	_log("BEKÇİ: test zaman aşımı (takıldı)", false, "son adım sonrası ilerleme yok")
	_write_results("user://autotest_results_phase%d.json" % phase)
	DirAccess.remove_absolute("user://autotest_phase2")
	print("AUTOTEST_EXIT 1")
	get_tree().quit(1)


func _log(step: String, ok: bool, detail := "") -> void:
	var st := p.anim.state if p != null else ""
	results.append({"phase": phase, "step": step, "ok": ok, "detail": detail, "anim": st})
	if not ok:
		fails += 1
	print("AUTOTEST %s | %s | %s | anim=%s" % ["OK  " if ok else "FAIL", step, detail, st])


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, false).timeout


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _shot(nm: String, square := false) -> void:
	if not shots:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if square:
		var s := mini(img.get_width(), img.get_height())
		var r := Rect2i((img.get_width() - s) / 2, (img.get_height() - s) / 2, s, s)
		img = img.get_region(r)
		img.resize(300, 300, Image.INTERPOLATE_BILINEAR)
	shot_i += 1
	img.save_jpg("%s/%02d_%d_%s.jpg" % [SHOT_DIR, phase, shot_i, nm], 0.82)


func _seen(names: Array, since: int) -> String:
	var h := p.anim.history
	for i in range(since, h.size()):
		if h[i] in names:
			return h[i]
	return ""


func _hist_mark() -> int:
	return p.anim.history.size()


func _hist_since(m: int) -> String:
	var h := p.anim.history
	var out := []
	for i in range(m, h.size()):
		out.append(h[i])
	return ",".join(out)


## Katı nesneler (kurutma rafları, tekne, kuyu) düz çizgiyi kesiyorsa yanından dolaş
func _walk_to(target: Vector3, mag := 1.0, stop := 0.9, timeout := 25.0) -> bool:
	var rects: Array = []
	var yd: DryingYard = world.get("yard")
	if yd != null:
		rects.append([yd.global_position, DryingYard.COLS * DryingYard.DX * 0.5 + 0.75, yd.rows * DryingYard.DZ * 0.5 + 0.75])
	var trr: Node3D = world.get("mud_pit")
	if trr != null:
		rects.append([trr.global_position, 1.75, 1.75])
	var wl: Node3D = world.get("well")
	if wl != null:
		rects.append([wl.global_position, 1.45, 1.45])
	for rc in rects:
		var c: Vector3 = rc[0]
		var hx: float = rc[1]
		var hz: float = rc[2]
		var a := p.global_position
		# hedef nesnenin kendisiyse (yanına gidiliyorsa) dolaşma
		if absf(target.x - c.x) < hx and absf(target.z - c.z) < hz:
			continue
		var hit := false
		for i in range(1, 24):
			var q := a.lerp(target, float(i) / 24.0)
			if absf(q.x - c.x) < hx and absf(q.z - c.z) < hz:
				hit = true
				break
		if hit:
			var sx1 := c.x - hx - 0.3
			var sx2 := c.x + hx + 0.3
			var sx := sx1 if absf(a.x - sx1) + absf(target.x - sx1) <= absf(a.x - sx2) + absf(target.x - sx2) else sx2
			await _walk_raw(Vector3(sx, 0, a.z), mag, 0.5, 12.0)
			await _walk_raw(Vector3(sx, 0, target.z), mag, 0.5, 12.0)
	return await _walk_raw(target, mag, stop, timeout)


func _walk_raw(target: Vector3, mag := 1.0, stop := 0.9, timeout := 25.0) -> bool:
	p.bot_active = true
	var t := 0.0
	var ok := false
	while t < timeout:
		var d := target - p.global_position
		d.y = 0
		if d.length() < stop:
			ok = true
			break
		var fwd := Vector3(-sin(p.cam_yaw), 0, -cos(p.cam_yaw))
		var right := Vector3(cos(p.cam_yaw), 0, -sin(p.cam_yaw))
		var dir := d.normalized()
		p.bot_input = Vector2(dir.dot(right), dir.dot(fwd)) * mag
		await get_tree().physics_frame
		t += 1.0 / 60.0
	p.bot_input = Vector2.ZERO
	await _frames(20)
	return ok


var _watch_stream: Node = null
var _stream_seen := false


func _do_interact(expect_target: Node, expect_anims: Array, label: String) -> bool:
	p.bot_input = Vector2.ZERO
	await _frames(4)
	p.refresh_target()
	if p.current_target != expect_target:
		var it := expect_target as Interactable
		var dbg := ""
		if it != null:
			dbg = " | oyuncu=%s hedef=%s menzilde=%s eylem=%s grupta=%s görünür=%s" % [str(p.global_position), str(it.global_position), str(it.in_range(p.global_position)), str(it.get_action(p)), str(it.is_in_group("interactables")), str(it.is_visible_in_tree())]
		_log(label, false, "hedef farklı: %s, eylem=%s%s" % [str(p.current_target.name) if p.current_target != null else "yok", str(p.current_action), dbg])
		return false
	var act_label := str(p.current_action.get("label", ""))
	var m := _hist_mark()
	if not p.interact():
		_log(label, false, "etkileşim reddedildi: %s" % str(p.current_action))
		return false
	var t := 0.0
	await _frames(2)
	while (p.anim.is_busy() or _followup_pending()) and t < 10.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if _watch_stream != null and not _stream_seen and _watch_stream.get("_stream") != null and (_watch_stream.get("_stream") as Node3D).visible:
			_stream_seen = true
			await _shot("well_pour" if _watch_stream is Well else "water_pour")
	await _frames(10)
	var seen := []
	for a in expect_anims:
		if _seen([a], m) != "":
			seen.append(a)
	var ok := seen.size() == expect_anims.size()
	_log(label, ok, "buton='%s' animasyonlar=%s" % [act_label, _hist_since(m)])
	return ok


func _followup_pending() -> bool:
	return p._followup.size() == 2


func _run() -> void:
	p = world.get("player")
	await _frames(30)
	if phase == 1:
		await _phase1()
	else:
		await _phase2()


func _humans() -> int:
	# Sahnedeki insan karakterlerini (Mixamo rig) say
	return _count_rigs(get_tree().root)


func _count_rigs(n: Node) -> int:
	var c := 1 if n is CharacterRig else 0
	for ch in n.get_children():
		c += _count_rigs(ch)
	return c


func _go_use(st: Interactable, anims: Array, label: String, stop := 0.35, timeout := 30.0) -> bool:
	var wp := st.work_point(p.global_position)
	await _walk_to(wp, 1.0, stop, timeout)
	return await _do_interact(st, anims, label)


func _phase1() -> void:
	var rig := p.rig
	var lib: AnimLibrary = rig.lib if rig != null else null
	var tt := 0.0
	var ui: UIManager = world.get("ui")
	# --- Ana menü
	_log("Ana menü açıldı (gerçek oyun dünyası arka planda)", world.get("state") == "menu" and (world.get("menu") as MainMenu).visible, "")
	_log("Başlangıçta yalnızca yaşlı usta var", _humans() == 1, "insan=%d" % _humans())
	await _wait(1.5)
	var ms: MenuMudScene = world.get("menu_scene")
	var tr: MixTrough = world.get("mud_pit")
	_log("Çardak, kova direği, kerpiç deposu ve boş tabela kaldırıldı", world.get("pergola") == null and world.get("store") == null and get_tree().root.find_children("Pergola", "", true, false).is_empty(), "")
	var yd: DryingYard = world.get("yard")
	var m0: MoldStation = world.get("molds")[0]
	_log("Kalıp tezgâhı kurutma alanının yanında", Vector2(m0.global_position.x - yd.global_position.x, m0.global_position.z - yd.global_position.z).length() < 4.5, str(m0.global_position))
	_log("Menüde usta teknede çamur karıyor", ms != null and ms.active and p.rig.anim_player.current_animation == "mix_mud" and ms._hoe.visible, "anim=%s" % p.rig.anim_player.current_animation)
	_log("Sahnede 3D yazı yok (etiketler 2D)", get_tree().root.find_children("*", "Label3D", true, false).is_empty(), "")
	await _shot("menu")
	var wt := 0.0
	while not (ms._bucket.visible and p.rig.anim_player.current_animation == "pour_mud") and wt < 14.0:
		await _wait(0.1)
		wt += 0.1
	await _wait(0.45)
	_log("Menüde usta tekneye su döküyor", p.rig.anim_player.current_animation == "pour_mud" and ms._bucket.visible, "")
	await _shot("menu_water")
	await _hero_menu_shots()
	ui.open_shop()
	await _wait(0.5)
	await _shot("menu_upgrades")
	ui._close(ui._shop)
	# --- Oyuna Başla
	world.call("start_new_game")
	await _frames(10)
	_log("Oyuna Başla → doğrudan oyun (hikâye yok)", world.get("state") == "play" and p.input_enabled, "")
	var tut: Tutorial = world.get("tutorial")
	_log("Görev 1/19: Kuyudan bir kova su çek", tut.active() and tut.step() == 0 and tut.count() == 19 and tut.title() == "Kuyudan bir kova su çek", tut.title())
	_log("Akçe 0, işçi yok; usta kovasıyla başlar (kova alma yok)", Game.money == 0 and Game.workers.is_empty() and Game.has_bucket and world.get("bucket_hook") == null, "")
	await _wait(1.0)
	_log("Görev kartı belirgin: sıra numarası ve ödül", ui._task_panel.visible and ui._task_head.text.begins_with("GÖREV  1 / 19") and ui._task_reward.visible, "%s · %s" % [ui._task_head.text, ui._task_reward.text])
	var well0: Well = world.get("well")
	var guide: Node3D = world.get("_guide")
	var to_t := well0.global_position - p.global_position
	to_t.y = 0
	var fwd_g := -guide.global_transform.basis.z
	fwd_g.y = 0
	_log("Yön oku kuyuyu gösteriyor", guide.visible and fwd_g.normalized().dot(to_t.normalized()) > 0.9, "")
	_log("Ekranda hedef işareti ve mesafe", ui._waypoint.visible and ui._waypoint._lbl.text.ends_with(" m"), ui._waypoint._lbl.text)
	_log("Konuşma baloncuğu yok; uyarı şeridi ekranın üstünde", ui._bubble.get_global_rect().position.y < 140.0, "")
	await _shot("hud_start")
	_log("Karakter: Mixamo FBX yüklendi", rig != null and rig.ok and lib != null and lib.missing.is_empty(), "klip=%d" % lib.library.get_animation_list().size())
	var gs_run := float(lib.ground_speed.get("run", 0.0)) * rig.world_scale if lib != null else 0.0
	var gs_carry := float(lib.ground_speed.get("carry_run", 0.0)) * rig.world_scale if lib != null else 0.0
	_log("Gerçek koşu animasyonları (Running 3 / Running 2) yüklendi", lib != null and "run" in lib.imported and "carry_run" in lib.imported, "aktarılan=%s" % (str(lib.imported) if lib != null else "-"))
	_log("Koşu animasyon hızları makul (m/sn)", gs_run > 1.2 and gs_run < 7.0 and gs_carry > 1.2 and gs_carry < 7.0, "koşu=%.2f yüklü=%.2f" % [gs_run, gs_carry])
	_log("Bellek: başlangıç düğüm/nesne", true, "düğüm=%d nesne=%d bellek=%dMB" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)])
	_log("Yeni animasyonlar hazır (kuyu, kova, karıştırma)", lib.library.has_animation("draw_water") and lib.library.has_animation("scoop") and lib.library.has_animation("mix_batch"), "")
	# --- Hareket
	var m := _hist_mark()
	p.bot_active = true
	p.bot_input = Vector2(0.0, 0.42)
	await _wait(1.2)
	_log("Yürür", _seen(["walk"], m) != "", _hist_since(m))
	m = _hist_mark()
	p.bot_input = Vector2(0.0, 1.0)
	await _wait(1.0)
	_log("Koşar", _seen(["run"], m) != "", "")
	p.bot_input = Vector2.ZERO
	await _wait(0.6)
	# --- 1: kova
	var well: Well = world.get("well")
	var soil: ResourcePile = world.get("soil_pile")
	var straw: ResourcePile = world.get("straw_pile")
	# --- 2: su
	_watch_stream = well
	_stream_seen = false
	await _go_use(well, ["draw_water"], "Kuyudan ip çekerek su alır")
	_watch_stream = null
	_log("Kuyu kovasından ustanın kovasına su akar", _stream_seen, "")
	# kuyunun içi: yukarıdan bakınca iç duvar ve derindeki su görünür
	var wcam := Camera3D.new()
	world.add_child(wcam)
	wcam.fov = 50.0
	wcam.global_position = well.global_position + Vector3(1.3, 2.6, 1.3)
	wcam.look_at(well.global_position + Vector3(0, 0.3, 0), Vector3.UP)
	wcam.make_current()
	await _frames(6)
	await _shot("well_inside")
	p.camera.make_current()
	wcam.queue_free()
	_log("Kovada 1 ölçek su", p.inv.kind == BrickInventory.Kind.WATER and p.inv.count == 1, "su=%d" % p.inv.count)
	await _wait(0.8)
	_log("Görev 1 → 2 (Suyu tekneye dök)", tut.step() == 1, tut.title())
	await _shot("water_bucket")
	_watch_stream = tr
	_stream_seen = false
	await _go_use(tr, ["pour_mud"], "Suyu tekneye döker")
	_watch_stream = null
	_log("Su kovadan akarak tekneye dökülür (akan su sütunu)", _stream_seen, "")
	await _frames(10)
	await _wait(0.8)
	_log("Teknede 1 ölçek su; görev 2 → 3 (toprak)", tr.water == 1 and tut.step() == 2, "su=%d" % tr.water)
	# --- 3: toprak + saman + karıştır
	await _go_use(soil, ["scoop"], "Kovayla toprak alır")
	_log("Kovada toprak", p.inv.kind == BrickInventory.Kind.SOIL, "")
	await _go_use(tr, ["pour_mud"], "Toprağı tekneye döker")
	await _wait(0.8)
	_log("Görev 3 → 4 (saman)", tut.step() == 3, tut.title())
	# çardak direklerinin ve kuyunun yanından dolaşarak samana
	await _walk_to(Vector3(-9.4, 0, 5.6), 1.0, 0.4, 15.0)
	await _go_use(straw, ["pick_up"], "Saman alır")
	_log("Kucakta saman", p.inv.kind == BrickInventory.Kind.STRAW, "")
	await _go_use(tr, ["put_down"], "Samanı tekneye ekler")
	_log("Tarif: 1 su + 1 toprak + 1 tutam saman", tr.soil == 1 and tr.water == 1 and tr.straw == 1, "t=%d s=%d sm=%d" % [tr.soil, tr.water, tr.straw])
	await _wait(0.8)
	_log("Görev 4 → 5 (karıştır)", tut.step() == 4, tut.title())
	p.refresh_target()
	_log("Teknede ‘Karıştır’ düğmesi", str(p.current_action.get("id", "")) == "mix", str(p.current_action.get("label", "")))
	p.interact()
	await _wait(1.4)
	_log("Karıştırırken çapa ustanın elinde", tr._hoe.visible and p.anim.action == "mix_batch", "")
	await _shot("mixing")
	while p.anim.is_busy():
		await _frames(2)
	await _frames(10)
	await _wait(0.8)
	_log("Karıştırma → bir kalıplık çamur", tr.mud == 1 and tr.soil == 0 and tr.water == 0 and tr.straw == 0, "çamur=%d" % tr.mud)
	_log("Görev 5 → 6 (kalıba dök)", tut.step() == 5, tut.title())
	# --- 4: çamur → kalıp
	await _go_use(tr, ["scoop"], "Kovayla tekneden çamur alır")
	_log("Kovada çamur", p.inv.kind == BrickInventory.Kind.MUD and tr.mud == 0, "")
	var mold: MoldStation = world.get("molds")[0]
	await _walk_to(Vector3(-3.5, 0, 5.9), 1.0, 0.5, 15.0)
	await _walk_to(mold.global_position + Vector3(0, 0, 1.05), 0.5, 0.45)
	var t0 := Time.get_ticks_msec()
	await _do_interact(mold, ["pour_mud", "fill_mold"], "Kalıba döker ve doldurur")
	var pour_ms_1 := Time.get_ticks_msec() - t0
	await _do_interact(mold, ["remove_mold"], "Kalıbı kaldırır")
	await _wait(0.8)
	_log("Görev 6 → 7 (kurumaya diz)", tut.step() == 6, tut.title())
	_log("Bir kalıp = 2 kerpiç", mold.bricks_left == 2, "kerpiç=%d" % mold.bricks_left)
	await _do_interact(mold, ["pick_up_brick"], "Yaş kerpiçleri alır")
	var yard: DryingYard = world.get("yard")
	await _walk_to(Vector3(1.5, 0, 5.7), 1.0, 0.5, 10.0)
	await _walk_to(Vector3(1.5, 0, 3.6), 1.0, 0.5, 10.0)
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	var n_wet := p.inv.count
	await _do_interact(yard, ["place_brick"], "Kurumaya dizer")
	await _wait(0.8)
	_log("İlk kerpiçler kururken görev: 'bir tur daha yap'", tut.step() == 7 and tut.title() == "Kerpiçler kururken bir tur daha yap" and tut.target_node() == world.get("well"), "%s → %s" % [tut.title(), tut.desc()])
	await _shot("drying")
	# ikinci turun bittiğini (ikinci kalıp çıktı) simüle et
	Game.stats["bricks_made"] = 2 * Game.cavities()
	await _wait(0.8)
	_log("İkinci tur bitince görev: 'kuru kerpiçleri eve taşı'", tut.step() == 8, tut.title())
	Engine.time_scale = 6.0
	tt = 0.0
	while yard.dry_count() < n_wet and tt < 60.0:
		await _wait(0.5)
		tt += 0.5
	Engine.time_scale = 1.0
	await _do_interact(yard, ["pick_up_brick"], "Kuru kerpiçleri toplar")
	await _wait(0.8)
	_log("Kuru kerpiçler elde, görev 'eve taşı' sürüyor", tut.step() == 8, tut.title())
	var site: ConstructionSite = world.call("active_site")
	await _walk_to(site.delivery.global_position + Vector3(0, 0, 0.8), 1.0, 0.6, 40.0)
	await _frames(10)
	await _do_interact(site.delivery, ["put_down"], "Kerpiçleri teslim eder")
	await _wait(3.5)
	_log("Kerpiçler duvara yerleşti", site.placed == n_wet, "yerleşen=%d" % site.placed)
	_log("AKÇE: kerpiç başına 1 akçe + 'İlk akçeni kazan' görev ödülü (+3)", Game.money == n_wet + 3, "%d kerpiç → %d akçe" % [n_wet, Game.money])
	_log("Görevler sırayla ilerledi: 11. görev 'İlk geliştirmeni al'", tut.active() and tut.step() == 10 and tut.wants_shop(), tut.title())
	await _shot("first_akce")
	# yerleşim: kurutma alanı ve yanındaki kalıp tezgâhı (kullanıcının gösterdiği açı)
	var lc := Camera3D.new()
	world.add_child(lc)
	lc.fov = 58.0
	lc.global_position = Vector3(8.86, 3.85, 7.98)
	lc.look_at(Vector3(3.0, 1.45, 5.0), Vector3.UP)
	lc.make_current()
	await _frames(6)
	await _shot("layout_molds")
	lc.global_position = Vector3(-18.2, 5.96, 12.5)
	lc.look_at(Vector3(-11.6, 1.45, 7.6), Vector3.UP)
	await _frames(6)
	await _shot("layout_straw")
	lc.global_position = Vector3(0.5, 9.0, 18.0)
	lc.look_at(Vector3(-1.0, 0.0, 2.0), Vector3.UP)
	await _frames(6)
	await _shot("layout_overview")
	p.camera.make_current()
	lc.queue_free()
	var money_a := Game.money
	_log("Aynı kerpiç ikinci kez ödül vermez", not Game.reward_brick(site.index, 0) and Game.money == money_a, "")
	# --- İlk geliştirmeye yetecek akçe: geliştirme ekranı kendiliğinden, animasyonla açılır
	_log("Etiketler sade: uzaktaki istasyon adları gizli", _visible_station_tags(ui) <= 2, "görünen=%d" % _visible_station_tags(ui))
	Game.add_money(maxi(0, 22 - Game.money))
	await _wait(1.5)
	_log("Ekran kendiliğinden açılmaz (oyuncuyu zorlamaz)", not ui._shop.visible, "")
	_log("'Geliştir' düğmesi parlıyor, rozette alınabilir sayısı", ui._skills_dot.visible and int(ui._skills_count.text) > 0 and ui._skills_btn.modulate != Color(1, 1, 1), "rozet=%s" % ui._skills_count.text)
	await _shot("shop_button_pulse")
	ui.open_shop()
	await _wait(0.9)
	_log("İlk açılışta tanıtım: Büyük Tekne öne çıktı", ui._shop.visible and ui._shop_highlight == "tekne" and ui._shop_cat == "ÜRETİM" and int(Game.stats.get("shop_intro", 0)) == 1, "%s / %s" % [ui._shop_cat, ui._shop_highlight])
	await _shot("shop_intro")
	ui._close(ui._shop)
	await _wait(0.5)
	ui.open_shop()
	await _frames(4)
	_log("Tanıtım yalnız ilk açılışta", ui._shop_highlight == "", "")
	ui._close(ui._shop)
	_log("Geliştirmeler: solda sekmeler, sağda dikey kaydırılan satırlar", ui._shop_tabs is VBoxContainer and ui._shop_grid is VBoxContainer and ui._shop_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "")
	var m9 := Game.money
	Game.buy_skill("tekne")
	await _wait(0.9)
	_log("Görev 'İlk geliştirme: Büyük Tekne' tamam (6 akçe): +5 akçe, sıradaki 'Duvara 10 kerpiç ör'", tut.step() == 11 and Game.money == m9 - 6 + 5, "%d → %d" % [m9, Game.money])
	Game.tutorial_step = Game.TUTORIAL_DONE   # kalan testler görev ödüllerinden etkilenmesin
	# --- Kilitli öğeler
	_log("Kilitli: Su Dolabı (önce Kuyu Çıkrığı)", Game.skill_locked("oto_su") != "" and not Game.can_buy_skill("oto_su"), Game.skill_locked("oto_su"))
	_log("Kilitli: Toprak Kızağı (önce Toprak Düzeneği)", Game.skill_locked("oto_toprak") != "", Game.skill_locked("oto_toprak"))
	var all3 := true
	for sd in Game.SKILLS:
		if int(sd["max"]) != 3 or (sd["costs"] as Array).size() != 3:
			all3 = false
	_log("Her geliştirme 3 seviye, gereksizler kaldırıldı", all3 and Game.skill_def("hizli_karistirma").is_empty() and Game.skill_def("yuk_arabasi").is_empty() and Game.SKILLS.size() == 18, "öğe=%d" % Game.SKILLS.size())
	_log("Tekne başta bir kalıplık, Büyük Tekne her seviyede +1", Game.trough_cap() == 1 + Game.skill("tekne"), "")
	# --- İşçiler (makinelerden önce: tüm işi işçiler yapar)
	Game.add_money(5000)
	var tasks := ["su", "toprak", "camur", "kalip", "kurutma"]
	for i in range(5):
		var ok := Game.hire_worker(WorkerModels.default_for(i))
		Game.set_worker_task(i, tasks[i])
		_log("İşçi tutuldu ve görev verildi: %s" % Worker.TASK_NAMES[tasks[i]], ok and Game.workers.size() == i + 1, "")
	await _frames(20)
	var ws: Array = world.get("workers")
	_log("İşçiler dünyada gerçek karakter", ws.size() == 5 and _humans() == 6, "insan=%d" % _humans())
	var made0 := int(Game.stats.get("bricks_made", 0))
	var yard_d0 := yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY)
	tr.soil = 0
	tr.water = 0
	tr.straw = 0
	tr.mud = 0
	tr._refresh()
	await _walk_to(Vector3(2.0, 0, 7.0), 1.0, 0.5, 20.0)
	ui.open_shop("İŞÇİLER")
	await _wait(0.6)
	await _shot("workers_panel")
	ui._close(ui._shop)
	Engine.time_scale = 3.0
	var peak_w := 0
	var peak_s := 0
	tt = 0.0
	var shot_w := false
	while tt < 75.0:
		await _wait(0.5)
		tt += 0.5
		peak_w = maxi(peak_w, tr.water)
		peak_s = maxi(peak_s, tr.soil)
		if not shot_w and tt > 6.0:
			shot_w = true
			Engine.time_scale = 1.0
			await _shot("workers_working")
			Engine.time_scale = 3.0
		if int(Game.stats.get("bricks_made", 0)) - made0 >= 6 and yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY) > yard_d0:
			break
	Engine.time_scale = 1.0
	var jobs := []
	for w in ws:
		jobs.append((w as Worker).jobs_done)
	_log("İşçi: su çekip tekneye taşıdı", (ws[0] as Worker).jobs_done >= 2 and peak_w > 0, "iş=%d" % (ws[0] as Worker).jobs_done)
	_log("İşçi: toprak çıkarıp tekneye taşıdı", (ws[1] as Worker).jobs_done >= 2 and peak_s > 0, "iş=%d" % (ws[1] as Worker).jobs_done)
	_log("İşçi: saman ekleyip çamuru karıştırdı", (ws[2] as Worker).jobs_done >= 2, "iş=%d" % (ws[2] as Worker).jobs_done)
	_log("İşçi: kalıpladı (kerpiç üretildi)", int(Game.stats.get("bricks_made", 0)) - made0 >= 3, "üretilen=%d" % (int(Game.stats.get("bricks_made", 0)) - made0))
	_log("İşçi: yaş kerpiçleri kurutmaya taşıdı", yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY) > yard_d0, "işler=%s" % str(jobs))
	# toplama + inşaata taşıma
	Game.set_worker_task(3, "toplama")
	Game.set_worker_task(4, "insaat")
	for i in range(8):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	var del0 := site.delivered[0]
	var store_peak := 0
	Engine.time_scale = 3.0
	tt = 0.0
	while tt < 60.0 and site.delivered[0] - del0 < 4:
		await _wait(0.5)
		tt += 0.5
		store_peak = maxi(store_peak, (ws[3] as Worker).jobs_done)
	Engine.time_scale = 1.0
	_log("İşçi: kuruyan kerpiçleri topladı", (ws[3] as Worker).jobs_done >= 1, "iş=%d" % (ws[3] as Worker).jobs_done)
	_log("İşçi: kerpiçleri inşaata taşıdı", site.delivered[0] > del0, "teslim +%d" % (site.delivered[0] - del0))
	# işçileri görevsiz bırak (sonraki testleri etkilemesin)
	for i in range(5):
		Game.set_worker_task(i, "")
	await _frames(30)
	# --- Geliştirmeler: gerçek etkiler ve görünüm
	var cap0 := Game.carry_cap()
	var wpt0 := Game.water_per_trip()
	var tcap0 := tr.cap()
	var sp0 := p.max_speed(false, true)
	for id in ["kuyu", "toprak", "tekne", "coklu_kalip", "verimli_uretim", "genis_kurutma", "hizli_kurutma",
			"hizli_kosu", "camur_tasima", "guclu_kollar", "usta_elleri", "usta_insaatci", "usta_teknigi"]:
		var lv0 := Game.skill(id)
		var okb := Game.buy_skill(id)
		_log("Satın alındı: %s" % str(Game.skill_def(id)["name"]), okb and Game.skill(id) == lv0 + 1, "fiyatlar=%s" % str(Game.skill_def(id)["costs"]))
	Game.buy_skill("usta_elleri")
	Game.buy_skill("usta_elleri")
	await _frames(20)
	_log("Güçlü Kollar: elde 10 → 13 kerpiç", cap0 == 10 and Game.carry_cap() == 13, "%d → %d" % [cap0, Game.carry_cap()])
	_log("Kuyu Çıkrığı: kovada daha çok su", Game.water_per_trip() == wpt0 + 1 and well._built_lv == 1, "%d → %d" % [wpt0, Game.water_per_trip()])
	_log("Karıştırma Teknesi: kapasite arttı, tekne büyüdü", tr.cap() > tcap0 and tr._built_lv == Game.skill("tekne"), "%d → %d" % [tcap0, tr.cap()])
	_log("Toprak Düzeneği: yığın donatıldı", soil._built_lv == 1, "")
	_log("Hızlı Koşu: yetenekle açılır, koşudan hızlı", Game.can_sprint() and p.max_speed(true, true) > sp0 * 1.2, "%.2f → %.2f" % [sp0, p.max_speed(true, true)])
	_log("Hızlı Koşu: 3 seviye, 10 · 25 · 55 akçe; ilk geliştirme Büyük Tekne 6 akçe", (Game.skill_def("hizli_kosu")["costs"] as Array) == [10, 25, 55] and Game.skill_def("tekne")["costs"][0] == 6, "")
	_log("Ekranda 'Koş' düğmesi yok", ui._sprint_btn == null, "")
	var vis_molds := 0
	for mm in world.get("molds"):
		if (mm as MoldStation).visible:
			vis_molds += 1
	_log("Yeni Kalıp Tezgâhı kuruldu", vis_molds == 2, "kalıp=%d" % vis_molds)
	_log("Geniş Kurutma: 32 yer", yard.slots.size() == 32, "")
	_log("Su Dolabı artık açık", Game.skill_locked("oto_su") == "", "")
	await _shot("upgraded_station")
	# Çift Kova: bir seferde iki kalıplık çamur
	tr.mud = 3
	tr._refresh()
	await _go_use(tr, ["scoop"], "Çift kovayla çamur alır")
	_log("Çift Kova: 2 kalıplık çamur", p.inv.kind == BrickInventory.Kind.MUD and p.inv.count == 2, "çamur=%d" % p.inv.count)
	var mold2: MoldStation = world.get("molds")[1]
	await _walk_to(Vector3(-3.5, 0, 5.9), 1.0, 0.5, 15.0)
	await _walk_to(mold2.global_position + Vector3(0, 0, 1.05), 0.5, 0.45, 30.0)
	t0 = Time.get_ticks_msec()
	await _do_interact(mold2, ["pour_mud", "fill_mold"], "Kalıba döker (Hızlı Kalıplama sonrası)")
	var pour_ms_2 := Time.get_ticks_msec() - t0
	_log("Hızlı Kalıplama: dökme+doldurma kısaldı", pour_ms_2 < pour_ms_1, "%d → %d ms" % [pour_ms_1, pour_ms_2])
	_log("Kovada bir kalıplık çamur kaldı", p.inv.kind == BrickInventory.Kind.MUD and p.inv.count == 1, "")
	p.drop()
	await _wait(0.3)
	while p.anim.is_busy():
		await _frames(2)
	await _frames(6)
	await _do_interact(mold2, ["remove_mold"], "Kalıbı kaldırır (2)")
	_log("Büyük Kalıplar: kalıptan 3 kerpiç çıktı", mold2.bricks_left == 3, "kerpiç=%d" % mold2.bricks_left)
	await _do_interact(mold2, ["pick_up_brick"], "Yaş kerpiç alır (2)")
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	await _do_interact(yard, ["place_brick"], "Kurumaya dizer (2)")
	# --- Otomasyon makineleri
	for id2 in ["oto_su", "oto_toprak", "oto_karistirici"]:
		var okm := Game.buy_skill(id2)
		_log("Otomasyon kuruldu: %s" % str(Game.skill_def(id2)["name"]), okm, "")
	tr.soil = 0
	tr.water = 0
	tr.straw = 0
	tr.mud = 0
	tr._refresh()
	await _frames(20)
	var machines: AutoMachines = world.get("machines")
	await _walk_to(tr.global_position + Vector3(3.5, 0, 3.5), 1.0, 0.5)
	Engine.time_scale = 3.0
	tt = 0.0
	var pw := 0
	var ps := 0
	while tt < 40.0 and tr.mud < 2:
		await _wait(0.5)
		tt += 0.5
		pw = maxi(pw, tr.water)
		ps = maxi(ps, tr.soil)
	Engine.time_scale = 1.0
	_log("Su Dolabı tekneye kendiliğinden su taşıdı", pw > 0 or tr.mud > 0, "")
	_log("Toprak Kızağı tekneye kendiliğinden toprak taşıdı", ps > 0 or tr.mud > 0, "")
	_log("Karıştırma Değirmeni samanı ekleyip çamur yaptı", tr.mud >= 2, "çamur=%d" % tr.mud)
	await _shot("machines")
	# --- El arabası kademeleri
	Game.buy_skill("el_arabasi")
	var cart: Wheelbarrow = world.get("cart")
	await _frames(10)
	_log("El arabası 15 kerpiç", Game.cart_cap() == 15 and cart.visible, "")
	Game.buy_skill("el_arabasi")
	await _frames(10)
	_log("El arabası 2. seviye: 25 kerpiç, kasa büyüdü", Game.cart_cap() == 25 and cart._tier == 4, "")
	await _walk_to(cart.global_position + Vector3(0, 0, 1.6), 0.6, 0.5)
	await _do_interact(cart, [], "El arabasını tutar")
	for i in range(25):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	await _do_interact(yard, ["pick_up_brick"], "Arabaya yükler")
	await _wait(1.6)
	_log("Arabada 25 kerpiç", cart.load_count == 25, "yük=%d" % cart.load_count)
	await _shot("cart")
	var money_c := Game.money
	var placed_c := site.placed
	var sb_c := int(Game.stats.get("stage_bonus", 0))
	await _walk_to(site.delivery.global_position + Vector3(0, 0, 0.9), 1.0, 0.8, 50.0)
	await _do_interact(site.delivery, ["put_down"], "Arabayı inşaatta boşaltır")
	await _wait(6.0)
	var stage_b := 0
	for k in range(sb_c + 1, int(Game.stats.get("stage_bonus", 0)) + 1):
		stage_b += int((world.get("stage_bonus") as Array)[k])
	_log("Arabadan teslim → her kerpiç 1 akçe", Game.money - money_c == site.placed - placed_c + stage_b, "yerleşen=%d akçe +%d" % [site.placed - placed_c, Game.money - money_c])
	p.drop()
	await _frames(5)
	# --- Kütük silindirli hat
	var auto: AutomationSystem = world.get("automation")
	for lv in range(4):
		Game.buy_skill("silindir_hat")
	await _frames(20)
	_log("Silindirli hat 3. seviye: toplayıcı kol + uzun hat", auto.level == 3 and auto._collector != null and auto.path.size() >= 5, "")
	await _walk_to(auto.platform.work_point(p.global_position) + Vector3(0, 0, 1.5), 1.0, 0.6, 40.0)
	# kuru kerpiçler yürüyüşten sonra konur (kol onları yürürken bitirmesin)
	for i in range(20, 30):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	var del1 := site.delivered[0]
	Engine.time_scale = 2.0
	tt = 0.0
	var moving_seen := false
	while tt < 90.0 and (site.delivered[0] - del1 < 5 or not moving_seen):
		await _wait(0.5)
		tt += 0.5
		if auto.items.size() > 0:
			moving_seen = true
	Engine.time_scale = 1.0
	await _shot("roller_line")
	_log("Kerpiçler silindirlerin üstünde ilerliyor", moving_seen, "durum=%s ihtiyaç=%d" % [auto.status, site.remaining_need(0)])
	_log("Hat kerpiçleri eve taşıdı", site.delivered[0] > del1, "teslim %d → %d" % [del1, site.delivered[0]])
	await _shot("hud_late")
	# --- Kayıt
	world.set("allow_save_in_test", true)
	Game.save_game()
	var save := Game.read_save()
	_log("Kayıt: yetenekler, işçiler, kova, eğitim yazıldı", save.has("skills") and (save.get("workers", []) as Array).size() == 5 and bool(save.get("has_bucket", false)) and int(save.get("tutorial_step", -1)) == Game.TUTORIAL_DONE, "")
	var expect := {"money": Game.money, "placed": site.launched, "rewarded0": Game.rewarded_count(0), "sb": int(Game.stats.get("stage_bonus", 0)),
		"skills": Game.skills.duplicate(), "workers": Game.workers.size(), "trough_mud": tr.mud}
	var f := FileAccess.open("user://autotest_expect.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(expect))
	f.close()
	var f2 := FileAccess.open("user://autotest_phase2", FileAccess.WRITE)
	f2.store_string("1")
	f2.close()
	_log("Bellek: 1. evre sonu düğüm/nesne", Performance.get_monitor(Performance.OBJECT_NODE_COUNT) < 60000, "düğüm=%d nesne=%d bellek=%dMB" % [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)])
	_write_results("user://autotest_results_phase1.json")
	print("AUTOTEST PHASE1 DONE fails=%d" % fails)
	world.set("allow_save_in_test", false)
	Game.launch_mode = "continue"
	get_tree().reload_current_scene()


func _phase2() -> void:
	var f := FileAccess.open("user://autotest_expect.json", FileAccess.READ)
	var expect: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	await _wait(1.0)
	var site: ConstructionSite = world.call("active_site")
	var tr: MixTrough = world.get("mud_pit")
	_log("Yeniden açılış: kaldığı yerden devam", Game.loaded_from_save and world.get("state") == "play", "")
	# kayıt anında havadaki / stoktaki kerpiçler açılışta yerine oturur: her biri yalnız bir kez akçe
	var sbx := 0
	for k in range(int(expect["sb"]) + 1, int(Game.stats.get("stage_bonus", 0)) + 1):
		sbx += int((world.get("stage_bonus") as Array)[k])
	var new_rewards := Game.rewarded_count(0) - int(expect["rewarded0"])
	_log("Akçe korundu (yalnız yeni yerleşenler eklendi)", Game.money == int(expect["money"]) + new_rewards + sbx, "%d = %d + %d + %d" % [Game.money, int(expect["money"]), new_rewards, sbx])
	_log("Ödül kimlikleri korundu (tekrar ödül yok)", Game.rewarded_count(0) >= int(expect["rewarded0"]) and Game.rewarded_count(0) <= site.launched, "%d ≤ %d" % [Game.rewarded_count(0), site.launched])
	var sk: Dictionary = expect["skills"]
	var sk_ok := true
	for k in sk.keys():
		if Game.skill(k) != int(sk[k]):
			sk_ok = false
	_log("Geliştirme seviyeleri korundu", sk_ok, "")
	_log("İşçiler korundu (dünyada)", Game.workers.size() == int(expect["workers"]) and (world.get("workers") as Array).size() == int(expect["workers"]), "")
	_log("Ev ilerlemesi korundu", site != null and site.launched >= int(expect["placed"]), "%d ≥ %d" % [site.launched, int(expect["placed"])])
	_log("Teknedeki çamur korundu", tr.mud == int(expect["trough_mud"]), "")
	_log("Kova kayıtta, eğitim tekrar başlamadı", Game.has_bucket and not (world.get("tutorial") as Tutorial).active(), "")
	var m0 := Game.money
	_log("Kayıttan sonra eski kerpiç tekrar ödül vermez", not Game.reward_brick(site.index, 0) and Game.money == m0, "")
	await _shot("after_reload")
	# --- Harita sınırı
	var bnd: Rect2 = world.get("bounds")
	await _walk_to(Vector3(40, 0, 6), 1.0, 0.5, 9.0)
	_log("Harita sınırı: çitin dışına çıkılamaz", p.global_position.x <= bnd.end.x + 0.05, "x=%.2f" % p.global_position.x)
	await _shot("fence")
	# --- Evi bitir (test hızlandırması)
	var remain := site.total() - site.placed
	var money_b := Game.money
	var sb0 := int(Game.stats.get("stage_bonus", 0))
	await _walk_to(site.delivery.global_position + Vector3(2.5, 0, 2.5), 1.0, 0.8, 40.0)
	site.receive_direct(0, site.remaining_need(0))
	Engine.time_scale = 4.0
	var tt := 0.0
	var mid_shot := false
	var lintel_ok := false
	while not site.complete and tt < 260.0:
		await _wait(0.2)
		tt += 0.2
		if not mid_shot and site.current_row() >= 11:
			mid_shot = true
			Engine.time_scale = 1.0
			await _wait(0.3)
			lintel_ok = true
			for l in site._lintels:
				if int(l[0]) <= 10 and not (l[1] as Node3D).visible:
					lintel_ok = false
			await _shot("house_walls")
			Engine.time_scale = 4.0
	Engine.time_scale = 1.0
	_log("Lentolar sırası gelince oturdu", lintel_ok, "")
	await _wait(3.0)
	await _shot("finale")
	await _wait(5.5)
	var gained := Game.money - money_b
	var bonus := int(round(site.bp.reward * Game.bonus_mult()))
	var stage_b := 0
	for k in range(sb0 + 1, (world.get("stage_bonus") as Array).size()):
		stage_b += int((world.get("stage_bonus") as Array)[k])
	_log("Ev tamamlandı: kerpiç akçesi + evre + tamamlama bonusu", site.complete and gained == remain + bonus + stage_b, "kazanç=%d (kerpiç %d + evre %d + bonus %d)" % [gained, remain, stage_b, bonus])
	_log("Ödül verilen kerpiç = toplam", Game.rewarded_count(0) == site.total(), "")
	_log("Çatı, kapı ve pencereler kuruldu", site._roof != null, "")
	var ui0: UIManager = world.get("ui")
	_log("Ev bitince oyun biter: bitiş ekranı (Ana Menü / Yeni Oyun)", ui0._done_panel.visible and not ui0._hud.visible, "")
	_log("Ev iki katı büyük (~2× kerpiç)", site.total() >= 700, "kerpiç=%d" % site.total())
	await _shot("completed_panel")
	if ui0.is_modal_open():
		ui0._close(ui0._done_panel)
	await _frames(10)
	# --- Duvar çarpışması
	var hz := site.bp.size.z * 0.5
	var hx := site.bp.size.x * 0.5
	await _walk_to(site.global_position + Vector3(hx + 1.6, 0, 0), 1.0, 0.4, 30.0)
	await _walk_to(site.global_position, 1.0, 0.3, 4.0)
	var lp := site.to_local(p.global_position)
	_log("Duvara çarpınca içinden geçmez", is_finite(p.global_position.x) and lp.x > hx - 0.05, "yerel x=%.2f" % lp.x)
	await _walk_to(site.global_position + Vector3(0, 0, hz + 1.6), 1.0, 0.4, 25.0)
	await _walk_to(site.global_position + Vector3(0, 0, hz - 1.2), 0.6, 0.3, 8.0)
	await _walk_to(site.global_position, 0.6, 0.4, 6.0)
	lp = site.to_local(p.global_position)
	_log("Kapıdan evin içine girilir", lp.z < hz - 0.8 and absf(lp.x) < hx, "")
	await _wait(0.8)
	_log("İçeride dam saydamlaşır, kamera dikleşir", site.roof_fade() > 0.5 and p._interior_k > 0.5, "")
	await _walk_to(site.global_position + Vector3(0, 0, hz + 1.8), 0.6, 0.4, 10.0)
	# --- Geliştirme ekranı ekran görüntüleri
	var ui2: UIManager = world.get("ui")
	var icons_ok := true
	for cat in Game.CATEGORIES:
		ui2.open_shop(cat)
		await _frames(8)
		if cat != "İŞÇİLER":
			for card in ui2._shop_grid.get_children():
				var trs := card.find_children("*", "TextureRect", true, false)
				if trs.is_empty() or (trs[0] as TextureRect).texture == null:
					icons_ok = false
		await _shot("upgrades_%s" % str(cat).to_lower())
		ui2._close(ui2._shop)
	_log("Her geliştirme kartında görsel var", icons_ok, "")
	ui2.open_pause()
	await _frames(10)
	await _shot("pause")
	ui2._close(ui2._pause)
	await _hero_shots(site)
	_write_results("user://autotest_results_phase2.json")
	DirAccess.remove_absolute("user://autotest_phase2")
	print("AUTOTEST PHASE2 DONE fails=%d" % fails)
	print("AUTOTEST_EXIT %d" % (1 if fails > 0 else 0))
	get_tree().quit(1 if fails > 0 else 0)


func _visible_station_tags(ui: UIManager) -> int:
	var n := 0
	for pc in ui._tag_pool:
		var c := pc as Control
		if c.visible and c.modulate.a > 0.3 and str(c.get_meta("kind")) == "station":
			n += 1
	return n


## Menü sahnesinde (usta teknede çamur karıyor) yakın plan, sıcak ışıklı çekimler
func _hero_menu_shots() -> void:
	if not shots:
		return
	var menu = world.get("menu")
	menu.visible = false
	var sun := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
	var s_rot := sun.rotation_degrees
	var s_col := sun.light_color
	var s_en := sun.light_energy
	sun.rotation_degrees = Vector3(-24, -70, 0)
	sun.light_color = Color(1.0, 0.82, 0.6)
	sun.light_energy = 1.5
	var cam := Camera3D.new()
	world.add_child(cam)
	var o := p.global_position
	var fwd := -p.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var sets := [
		[fwd * 2.3 + right * 0.8 + Vector3(0, 1.55, 0), Vector3(0, 1.25, 0), 40.0],
		[fwd * 2.0 - right * 1.1 + Vector3(0, 0.95, 0), Vector3(0, 1.35, 0), 46.0],
		[fwd * 3.2 + right * 1.9 + Vector3(0, 2.1, 0), Vector3(0, 0.9, 0), 44.0],
		[-fwd * 0.4 + right * 2.4 + Vector3(0, 1.4, 0), Vector3(0, 1.2, 0) + fwd * 0.4, 42.0],
	]
	var k := 0
	for st in sets:
		cam.fov = float(st[2])
		cam.global_position = o + (st[0] as Vector3)
		cam.look_at(o + (st[1] as Vector3), Vector3.UP)
		cam.make_current()
		for rep in range(2):
			await _wait(0.7)
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png("%s/hero_menu_%d_%d.png" % [SHOT_DIR, k, rep])
		k += 1
	cam.queue_free()
	(world.get("menu_cam") as Camera3D).make_current()
	sun.rotation_degrees = s_rot
	sun.light_color = s_col
	sun.light_energy = s_en
	menu.visible = true


## Logo ve uygulama simgesi için oyun içinden "kahraman" çekimleri (PNG)
func _hero_shots(site: ConstructionSite) -> void:
	if not shots:
		return
	var ui: UIManager = world.get("ui")
	ui.set_hud_visible(false)
	var sun := get_tree().root.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-20, -55, 0)
		sun.light_color = Color(1.0, 0.8, 0.58)
		sun.light_energy = 1.55
	var front := site.global_position + Vector3(-1.2, 0, site.bp.size.z * 0.5 + 2.6)
	p.global_position = front
	p.velocity = Vector3.ZERO
	p.input_enabled = false
	p.facing_yaw = PI - 0.35
	p.rotation.y = p.facing_yaw
	p.inv.clear()
	await _wait(1.2)
	var cam := Camera3D.new()
	world.add_child(cam)
	var sets := [
		[Vector3(0.9, 1.45, 2.4), Vector3(0, 1.3, 0), 38.0],
		[Vector3(2.2, 0.75, 4.6), Vector3(0, 1.7, -2.0), 46.0],
		[Vector3(-1.6, 1.2, 2.9), Vector3(0.1, 1.35, 0), 40.0],
	]
	var k := 0
	for st in sets:
		cam.fov = float(st[2])
		cam.global_position = front + (st[0] as Vector3)
		cam.look_at(front + (st[1] as Vector3), Vector3.UP)
		cam.make_current()
		await _frames(12)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png("%s/hero_%d.png" % [SHOT_DIR, k])
		k += 1
	cam.queue_free()


func _write_results(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"fails": fails, "results": results}, "  "))
	f.close()
