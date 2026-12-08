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
	if not _wd_fired and Time.get_ticks_msec() - _t0 > 480000:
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


func _walk_to(target: Vector3, mag := 1.0, stop := 0.9, timeout := 25.0) -> bool:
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


func _phase1() -> void:
	var rig := p.rig
	var lib: AnimLibrary = rig.lib if rig != null else null
	var tt := 0.0
	# --- Ana menü
	_log("Ana menü açıldı (gerçek oyun dünyası arka planda)", world.get("state") == "menu" and (world.get("menu") as MainMenu).visible, "")
	_log("Yalnızca yaşlı usta var (insan sayısı)", _humans() == 1, "insan=%d" % _humans())
	await _wait(1.5)
	var ms: MenuMudScene = world.get("menu_scene")
	_log("Menüde usta çamur yapıyor (çapayla karıştırma)", ms != null and ms.active and p.rig.anim_player.current_animation == "mix_mud" and ms._hoe.visible,
		"anim=%s" % p.rig.anim_player.current_animation)
	await _shot("menu")
	var wt := 0.0
	while not (ms._bucket.visible and p.rig.anim_player.current_animation == "pour_mud") and wt < 14.0:
		await _wait(0.1)
		wt += 0.1
	await _wait(0.45)
	_log("Menüde usta su döküyor (toprak + su)", p.rig.anim_player.current_animation == "pour_mud" and ms._bucket.visible, "anim=%s" % p.rig.anim_player.current_animation)
	await _shot("menu_water")
	var ui: UIManager = world.get("ui")
	ui.open_shop()
	await _wait(0.4)
	await _shot("menu_skills")
	ui._close(ui._shop)
	# --- Oyuna Başla: hikâye sahnesi yok, doğrudan oyun
	world.call("start_new_game")
	await _frames(10)
	_log("Hikâye sahnesi yok: Oyuna Başla → doğrudan oyun", world.get("state") == "play" and p.input_enabled and world.get("cinematic") == null, "")
	var tut: Tutorial = world.get("tutorial")
	_log("Eğitim başladı: Görev 1", tut.active() and tut.step() == 0, tut.title())
	_log("Akçe 0'dan başlıyor", Game.money == 0, "akçe=%d" % Game.money)
	await _wait(1.0)
	var pit0: MudPit = world.get("mud_pit")
	var guide: Node3D = world.get("_guide")
	var to_t := pit0.global_position - p.global_position
	to_t.y = 0
	var fwd_g := -guide.global_transform.basis.z
	fwd_g.y = 0
	var dotp := fwd_g.normalized().dot(to_t.normalized())
	_log("Yön oku hedefi (çamur haznesi) gösteriyor", guide.visible and dotp > 0.9, "yön uyumu=%.2f" % dotp)
	_log("Baloncuk ne yapılacağını söylüyor", ui._bubble.visible and ui._bubble_lbl.text == "Çamur haznesine git", "'%s'" % ui._bubble_lbl.text)
	await _shot("hud_start")
	_log("Karakter: Mixamo FBX yüklendi", rig != null and rig.ok and lib != null and lib.missing.is_empty(),
		"kemik=%d, klip=%d" % [rig.skeleton.get_bone_count(), lib.library.get_animation_list().size()])
	# --- Hareket
	var m := _hist_mark()
	p.bot_active = true
	p.bot_input = Vector2(0.0, 0.42)
	await _wait(1.2)
	_log("Yürür (Start Walking → Walk)", _seen(["walk"], m) != "", _hist_since(m))
	m = _hist_mark()
	p.bot_input = Vector2(0.0, 1.0)
	await _wait(1.0)
	var spd0 := Vector2(p.velocity.x, p.velocity.z).length()
	_log("Koşar (Run)", _seen(["run"], m) != "", "hız=%.2f m/s" % spd0)
	p.bot_input = Vector2.ZERO
	await _wait(0.8)
	# --- Görev 1: çamur
	var pit: MudPit = world.get("mud_pit")
	await _walk_to(pit.global_position + Vector3(1.75, 0, 0.2), 1.0, 0.3)
	await _frames(12)
	_log("Hedefte baloncuk hangi butona basılacağını söylüyor", ui._bubble_lbl.text.contains("Çamur Al"), "'%s'" % ui._bubble_lbl.text)
	_log("Hedefe varınca yön oku gizlenir", not guide.visible, "")
	await _shot("bubble_at_pit")
	await _do_interact(pit, ["pick_up"], "Çamur alır (Pick Up)")
	await _frames(10)
	_log("Baloncuk sonraki işi söylüyor", ui._bubble_lbl.text == "Çamuru kalıba götür", "'%s'" % ui._bubble_lbl.text)
	await _wait(0.3)
	await _shot("bubble_to_mold")
	await _frames(10)
	_log("Eğitim: Görev 1 → 2 (İlk malzemeni topla)", tut.step() == 1, "görev=%d" % (tut.step() + 1))
	# --- Görev 2: kalıp
	var mold: MoldStation = world.get("molds")[0]
	await _walk_to(mold.global_position + Vector3(1.0, 0, 0.0), 0.5, 0.45)
	var t0 := Time.get_ticks_msec()
	await _do_interact(mold, ["pour_mud", "fill_mold"], "Kalıba döker ve doldurur")
	var pour_ms_1 := Time.get_ticks_msec() - t0
	await _frames(10)
	_log("Eğitim: Görev 2 → 3 (Kalıbı doldur)", tut.step() == 2, "görev=%d" % (tut.step() + 1))
	await _do_interact(mold, ["remove_mold"], "Kalıbı kaldırır")
	await _do_interact(mold, ["pick_up_brick"], "Yaş tuğlayı alır")
	var yard: DryingYard = world.get("yard")
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	var n_wet := p.inv.count
	await _do_interact(yard, ["place_brick"], "Kurumaya dizer")
	await _wait(1.0)
	_log("Eğitim: Görev 3 → 4 (İlk tuğlalarını üret)", tut.step() == 3, "görev=%d" % (tut.step() + 1))
	_log("Yeni görev: kururken yeni tuğla yap", tut.title() == "Kururken yeni tuğla yap", tut.title())
	_log("Baloncuk: kururken boş durma", ui._bubble_lbl.text == "Kururken boş durma: yeni çamur al", "'%s'" % ui._bubble_lbl.text)
	var to_pit := pit.global_position - p.global_position
	to_pit.y = 0
	var gfw := -guide.global_transform.basis.z
	gfw.y = 0
	_log("Yön işareti çamur haznesine döndü", guide.visible and gfw.normalized().dot(to_pit.normalized()) > 0.85, "")
	await _shot("tutorial_drying")
	# ilk tuğlalar kururken geri dön, yeni çamur al ve kalıba dök
	await _walk_to(pit.global_position + Vector3(1.75, 0, 0.2), 1.0, 0.3)
	await _do_interact(pit, ["pick_up"], "Kururken yeniden çamur alır")
	await _walk_to(mold.global_position + Vector3(1.0, 0, 0.0), 0.5, 0.45)
	await _do_interact(mold, ["pour_mud", "fill_mold"], "Kururken kalıbı yeniden doldurur")
	await _frames(10)
	_log("Eğitim: Görev 4 → 5 (Kururken yeni tuğla yap)", tut.step() == 4, "görev=%d" % (tut.step() + 1))
	_log("İlk tuğlalar hâlâ kurutmada", yard.count_state(DryingYard.Slot.DRYING) + yard.dry_count() == n_wet, "")
	await _shot("refill_while_drying")
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	Engine.time_scale = 6.0
	tt = 0.0
	while yard.dry_count() < n_wet and tt < 60.0:
		await _wait(0.5)
		tt += 0.5
	Engine.time_scale = 1.0
	await _do_interact(yard, ["pick_up_brick"], "Kuru tuğlaları toplar")
	await _frames(10)
	_log("Eğitim: Görev 5 → 6 (Tuğlalarını topla)", tut.step() == 5, "görev=%d" % (tut.step() + 1))
	var site: ConstructionSite = world.call("active_site")
	await _walk_to(site.delivery.global_position + Vector3(0, 0, 0.8), 1.0, 0.6, 40.0)
	await _frames(10)
	_log("Eğitim: Görev 6 → 7 (İnşaat alanına git)", tut.step() == 6, "görev=%d" % (tut.step() + 1))
	_log("Şantiyede baloncuk: Teslim Et", ui._bubble_lbl.text.contains("Teslim Et"), "'%s'" % ui._bubble_lbl.text)
	await _shot("bubble_deliver")
	await _do_interact(site.delivery, ["put_down"], "Tuğlaları teslim eder")
	await _wait(3.0)
	_log("Tuğlalar doğru yerlere yerleşti", site.placed == n_wet, "yerleşen=%d" % site.placed)
	_log("AKÇE: tuğla başına 1 akçe", Game.money == n_wet, "%d tuğla → %d akçe" % [n_wet, Game.money])
	await _shot("first_akce")
	_log("Eğitim: Görev 7 → 8 (İlk tuğlanı yerleştir)", tut.step() >= 7, "görev=%d" % (tut.step() + 1))
	ui.open_shop()
	await _frames(10)
	await _shot("skills_usta")
	ui._close(ui._shop)
	await _frames(10)
	_log("Eğitim tamamlandı (8 görev sırayla)", not tut.active() and Game.tutorial_step == 8, "")
	# --- Suistimal: aynı tuğla ikinci kez ödül vermez
	var money_a := Game.money
	var again := Game.reward_brick(site.index, 0)
	_log("Aynı tuğlaya ikinci ödül verilmez", not again and Game.money == money_a, "")
	# --- Tamamlama: kalan tuğlalar (test hızlandırması: doğrudan stoğa)
	var remain := site.total() - site.placed
	var money_b := Game.money
	site.receive_direct(0, site.remaining_need(0))
	Engine.time_scale = 3.0
	tt = 0.0
	var mid_shot := false
	while not site.complete and tt < 90.0:
		await _wait(0.2)
		tt += 0.2
		if not mid_shot and site.placed > site.total() / 2:
			mid_shot = true
			Engine.time_scale = 1.0
			await _shot("reward_popups")
			Engine.time_scale = 3.0
	Engine.time_scale = 1.0
	await _wait(0.5)
	var gained := Game.money - money_b
	var bonus := int(round(site.bp.reward * Game.bonus_mult()))
	_log("Yapı tamamlandı: tuğla akçesi + bonus", site.complete and gained == remain + bonus, "kazanç=%d (tuğla %d + bonus %d)" % [gained, remain, bonus])
	_log("Ödül verilen tuğla sayısı = toplam", Game.rewarded_count(site.index) == site.total(), "%d / %d" % [Game.rewarded_count(site.index), site.total()])
	await _wait(2.5)
	await _shot("completed_panel")
	if ui.is_modal_open():
		ui._close(ui._done_panel)
	var next: ConstructionSite = world.call("active_site")
	_log("Sonraki proje açıldı", next != null and next.index == 1, next.bp.title if next != null else "")
	# --- Yetenekler: gerçek etkiler
	Game.add_money(4000)
	var sp0 := p.max_speed(false, true)
	var cap0 := Game.carry_cap()
	var dry0 := Game.dry_time()
	var pi0 := Game.placement_interval()
	for id in ["hizli_kaliplama", "usta_elleri", "coklu_kalip", "hizli_adimlar", "guclu_kollar", "usta_tasiyici",
			"hizli_kurutma", "genis_kurutma", "verimli_uretim", "usta_insaatci", "usta_teknigi"]:
		var lv0 := Game.skill(id)
		var ok := Game.buy_skill(id)
		_log("Yetenek satın alındı: %s" % str(Game.skill_def(id)["name"]), ok and Game.skill(id) == lv0 + 1, "fiyat sv1=%d" % int(Game.skill_def(id)["base"]))
	Game.buy_skill("hizli_kaliplama")
	Game.buy_skill("hizli_kaliplama")
	await _frames(20)
	_log("Hızlı Adımlar: hareket hızı arttı", p.max_speed(false, true) > sp0 * 1.05, "%.2f → %.2f m/s" % [sp0, p.max_speed(false, true)])
	_log("Güçlü Kollar: taşıma kapasitesi arttı", Game.carry_cap() == cap0 + 2, "%d → %d" % [cap0, Game.carry_cap()])
	_log("Hızlı Kurutma: kuruma süresi kısaldı", Game.dry_time() < dry0, "%.1f → %.1f sn" % [dry0, Game.dry_time()])
	_log("Usta İnşaatçı: yerleştirme hızlandı", Game.placement_interval() < pi0, "%.3f → %.3f sn" % [pi0, Game.placement_interval()])
	var vis_molds := 0
	for mm in world.get("molds"):
		if (mm as MoldStation).visible:
			vis_molds += 1
	_log("Verimli Üretim: yeni kalıp tezgâhı kuruldu", vis_molds == 2, "kalıp=%d" % vis_molds)
	var mold2: MoldStation = world.get("molds")[1]
	_log("Çoklu Kalıp: kalıp gözleri arttı", mold2.cavities == 4, "göz=%d" % mold2.cavities)
	_log("Geniş Kurutma: kurutma yeri arttı", yard.slots.size() == 32, "yer=%d" % yard.slots.size())
	_log("Usta Taşıyıcı: el arabası açıldı", (world.get("cart") as Wheelbarrow).visible, "")
	# Hızlı Kalıplama: ikinci döngü ölçümü
	await _walk_to(pit.global_position + Vector3(1.75, 0, 0.2), 1.0, 0.3)
	await _do_interact(pit, ["pick_up"], "Çamur alır (2)")
	await _walk_to(mold2.global_position + Vector3(1.0, 0, 0.0), 0.5, 0.45)
	t0 = Time.get_ticks_msec()
	await _do_interact(mold2, ["pour_mud", "fill_mold"], "Kalıba döker (Hızlı Kalıplama sonrası)")
	var pour_ms_2 := Time.get_ticks_msec() - t0
	_log("Hızlı Kalıplama: dökme+doldurma kısaldı", pour_ms_2 < pour_ms_1, "%d ms → %d ms" % [pour_ms_1, pour_ms_2])
	await _do_interact(mold2, ["remove_mold"], "Kalıbı kaldırır (2)")
	_log("Çoklu Kalıp: 4 yaş tuğla çıktı", mold2.bricks_left == 4, "tuğla=%d" % mold2.bricks_left)
	# --- El arabası
	await _do_interact(mold2, ["pick_up_brick"], "Yaş tuğla alır (2)")
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	await _do_interact(yard, ["place_brick"], "Kurumaya dizer (2)")
	var cart: Wheelbarrow = world.get("cart")
	await _walk_to(cart.global_position + Vector3(0, 0, 1.6), 0.6, 0.5)
	await _do_interact(cart, [], "El arabasını tutar")
	for i in range(8):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	await _do_interact(yard, ["pick_up_brick"], "Arabaya yükler")
	await _wait(1.0)
	_log("Arabada tuğlalar", cart.load_count >= 8, "yük=%d" % cart.load_count)
	await _shot("cart")
	var money_c := Game.money
	await _walk_to(next.delivery.global_position + Vector3(0, 0, 0.9), 1.0, 0.8, 50.0)
	await _do_interact(next.delivery, ["put_down"], "Arabayı şantiyede boşaltır")
	await _wait(4.0)
	_log("Arabadan teslim → yerleşen her tuğla 1 akçe", Game.money - money_c == next.placed, "yerleşen=%d, akçe +%d" % [next.placed, Game.money - money_c])
	p.drop()
	await _frames(5)
	# --- Bant
	for i in range(8, 14):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	var auto: AutomationSystem = world.get("automation")
	var okb := Game.buy_skill("usta_organizasyonu")
	await _frames(10)
	_log("Usta Organizasyonu: toplayıcı + bant kuruldu", okb and auto.path.size() >= 2, "")
	var del1 := next.delivered[0]
	Engine.time_scale = 3.0
	await _wait(45.0)
	Engine.time_scale = 1.0
	_log("Toplayıcı + bant şantiyeye taşıyor", next.delivered[0] > del1, "teslim %d → %d" % [del1, next.delivered[0]])
	_log("Oyunda yalnızca yaşlı usta var", _humans() == 1 and get_tree().root.find_children("Worker*", "", true, false).is_empty(), "insan=%d" % _humans())
	await _shot("hud_late")
	# --- Kayıt
	world.set("allow_save_in_test", true)
	Game.save_game()
	var save := Game.read_save()
	_log("Kayıt: yetenekler, ödül kimlikleri, eğitim yazıldı", save.has("skills") and save.has("rewarded") and int(save.get("tutorial_step", -1)) == 8, "")
	var expect := {"money": Game.money, "project": Game.current_project, "placed": next.launched,
		"rewarded1": Game.rewarded_count(1), "skills": Game.skills.duplicate()}
	var f := FileAccess.open("user://autotest_expect.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(expect))
	f.close()
	var f2 := FileAccess.open("user://autotest_phase2", FileAccess.WRITE)
	f2.store_string("1")
	f2.close()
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
	_log("Yeniden açılış: kaldığı yerden devam", Game.loaded_from_save and world.get("state") == "play", "")
	_log("Akçe korundu (yeniden girişte ödül tekrarlanmadı)", Game.money == int(expect["money"]), "%d / %d" % [Game.money, int(expect["money"])])
	_log("Ödül kimlikleri korundu", Game.rewarded_count(1) == int(expect["rewarded1"]), "%d" % Game.rewarded_count(1))
	var sk: Dictionary = expect["skills"]
	var sk_ok := true
	for k in sk.keys():
		if Game.skill(k) != int(sk[k]):
			sk_ok = false
	_log("Yetenek seviyeleri korundu", sk_ok, "")
	_log("Proje ilerlemesi korundu", site != null and site.launched == int(expect["placed"]), "%d" % (site.launched if site != null else -1))
	_log("Eğitim tekrar başlamadı", not (world.get("tutorial") as Tutorial).active(), "")
	var m0 := Game.money
	var r0 := Game.reward_brick(site.index, 0)
	_log("Kayıttan sonra eski tuğla tekrar ödül vermez", not r0 and Game.money == m0, "")
	_log("Yalnızca yaşlı usta var (yeniden açılış)", _humans() == 1, "")
	await _shot("after_reload")
	var ui2: UIManager = world.get("ui")
	ui2.open_shop()
	var icons_ok := true
	for cat in Game.CATEGORIES:
		ui2._shop_cat = cat
		ui2._refresh_shop()
		await _frames(8)
		for card in ui2._shop_grid.get_children():
			var trs := card.find_children("*", "TextureRect", true, false)
			if trs.is_empty() or (trs[0] as TextureRect).texture == null:
				icons_ok = false
		await _shot("skills_%s" % str(cat).to_lower())
	_log("Her yetenek kartında görsel var (12/12)", icons_ok, "")
	ui2._close(ui2._shop)
	(world.get("ui") as UIManager).open_pause()
	await _frames(10)
	await _shot("pause")
	(world.get("ui") as UIManager).open_settings()
	await _frames(10)
	await _shot("settings")
	_write_results("user://autotest_results_phase2.json")
	DirAccess.remove_absolute("user://autotest_phase2")
	print("AUTOTEST PHASE2 DONE fails=%d" % fails)
	print("AUTOTEST_EXIT %d" % (1 if fails > 0 else 0))
	get_tree().quit(1 if fails > 0 else 0)


func _write_results(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"fails": fails, "results": results}, "  "))
	f.close()
