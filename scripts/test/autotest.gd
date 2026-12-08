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


func _phase1() -> void:
	var rig := p.rig
	var lib: AnimLibrary = rig.lib if rig != null else null
	_log("Karakter: Mixamo FBX yüklendi", rig != null and rig.ok and lib != null and lib.missing.is_empty(),
		"kemik=%d, eksik=%s, ölçek=%.4f, klip=%d" % [rig.skeleton.get_bone_count() if rig != null and rig.skeleton != null else -1,
		str(lib.missing) if lib != null else "?", rig.world_scale if rig != null else 0.0, lib.library.get_animation_list().size() if lib != null else 0])
	if lib != null:
		var gs := []
		for k in lib.ground_speed.keys():
			gs.append("%s=%.2f m/s" % [k, float(lib.ground_speed[k]) * rig.world_scale])
		_log("Ayak kayması senkronu: klip zemin hızları", lib.ground_speed.size() >= 5, ", ".join(gs))
	# 1. Boşta bekleme
	await _wait(1.0)
	_log("1. Karakter boşta bekler (Idle)", p.anim.state == "idle")
	await _shot("idle")
	# 2. Yürüme
	var m := _hist_mark()
	p.bot_active = true
	p.bot_input = Vector2(0.0, 0.42)
	await _wait(1.4)
	var walk_ok := _seen(["walk"], m) != "" and _seen(["start_walk"], m) != ""
	var spd := Vector2(p.velocity.x, p.velocity.z).length()
	_log("2. Joystick ile yürür (Start Walking → Walk)", walk_ok, "hız=%.2f m/s, anim hız ölçeği=%.2f, geçmiş=%s" % [spd, rig.anim_player.speed_scale, _hist_since(m)])
	await _shot("walk")
	# 3. Koşma + hızlı koşma
	m = _hist_mark()
	p.bot_input = Vector2(0.0, 1.0)
	await _wait(1.2)
	var run_ok := _seen(["run"], m) != ""
	spd = Vector2(p.velocity.x, p.velocity.z).length()
	_log("3. Koşar (Run)", run_ok, "hız=%.2f m/s, anim hız ölçeği=%.2f" % [spd, rig.anim_player.speed_scale])
	await _shot("run")
	m = _hist_mark()
	p.sprint = true
	await _wait(1.2)
	spd = Vector2(p.velocity.x, p.velocity.z).length()
	_log("3b. Hızlı koşar (Sprint)", _seen(["sprint"], m) != "", "hız=%.2f m/s" % spd)
	await _shot("sprint")
	p.sprint = false
	m = _hist_mark()
	p.bot_input = Vector2.ZERO
	await _wait(1.2)
	_log("3c. Durur (Stop Walking → Idle)", _seen(["stop_walk"], m) != "" and p.anim.state == "idle", _hist_since(m))
	# Yerinde dönüş
	m = _hist_mark()
	var back := -Vector3(-sin(p.facing_yaw), 0, -cos(p.facing_yaw))
	var fwd := Vector3(-sin(p.cam_yaw), 0, -cos(p.cam_yaw))
	var right := Vector3(cos(p.cam_yaw), 0, -sin(p.cam_yaw))
	p.bot_input = Vector2(back.dot(right), back.dot(fwd)) * 0.5
	await _wait(0.5)
	p.bot_input = Vector2.ZERO
	await _wait(0.8)
	_log("Dönüş (Turn Left / Right)", _seen(["turn_left", "turn_right"], m) != "", _hist_since(m))
	# 4-5. Çamur
	var pit: MudPit = world.get("mud_pit")
	await _walk_to(pit.global_position + Vector3(2.0, 0, 0.3), 1.0, 0.5)
	_log("4. Çamur alanına gider", pit.in_range(p.global_position), "mesafe=%.2f" % p.global_position.distance_to(pit.global_position))
	await _shot("at_mud")
	var ok := await _do_interact(pit, ["pick_up"], "5. Eğilerek çamur alır (Pick Up)")
	_log("5b. Elinde çamur var, yük animasyonu", p.inv.kind == BrickInventory.Kind.MUD and p.anim.state == "carry_idle", "anim=%s" % p.anim.state)
	await _shot("mud_in_hands")
	# 6-7. Kalıp
	var mold: MoldStation = world.get("molds")[0]
	m = _hist_mark()
	await _walk_to(mold.global_position + Vector3(1.0, 0, 0.0), 0.5, 0.45)
	_log("6. Kalıba gider (yükle yürüyüş: Carry)", _seen(["carry_walk", "carry_run"], m) != "", _hist_since(m))
	ok = await _do_interact(mold, ["pour_mud", "fill_mold"], "7. Çamuru kalıba döker ve doldurur (Pour Mud → Fill Mold)")
	_log("7b. Kalıp dolu, çamur elden çıktı", mold.state == MoldStation.S.FILLED and p.inv.is_empty(), "kalıp durumu=%d" % mold.state)
	await _shot("mold_filled")
	# Kesme testi: aksiyon sırasında hareket edilirse güvenli iptal
	ok = await _do_interact(mold, ["remove_mold"], "8. Kalıbı kaldırır (Remove Mold)")
	_log("8b. Yaş tuğlalar fiziksel olarak oluştu", mold.state == MoldStation.S.DEMOLDED and mold.bricks_left == mold.cavities, "tuğla=%d" % mold.bricks_left)
	await _shot("wet_bricks")
	ok = await _do_interact(mold, ["pick_up_brick"], "8c. Yaş tuğlayı alır (Pick Up Brick)")
	_log("8d. Elde yaş tuğla", p.inv.kind == BrickInventory.Kind.WET and p.inv.count == mold.cavities, "elde=%d" % p.inv.count)
	# 9. Kurutma
	var yard: DryingYard = world.get("yard")
	m = _hist_mark()
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	_log("9. Tuğlayı kurutma alanına taşır", _seen(["carry_walk", "carry_run"], m) != "", _hist_since(m))
	var n_wet := p.inv.count
	ok = await _do_interact(yard, ["place_brick"], "9b. Kurumaya dizer (Place Brick)")
	await _wait(1.0)
	var drying := yard.count_state(DryingYard.Slot.DRYING)
	_log("9c. Yuvalarda kuruyor", drying == n_wet, "kuruyan=%d" % drying)
	await _shot("drying")
	Engine.time_scale = 6.0
	var tt := 0.0
	while yard.dry_count() < n_wet and tt < 60.0:
		await _wait(0.5)
		tt += 0.5
	Engine.time_scale = 1.0
	_log("10a. Belirli süre sonra kurudu", yard.dry_count() == n_wet, "kuru=%d, süre=%.1f sn (oyun içi)" % [yard.dry_count(), Game.dry_time()])
	await _shot("dried")
	ok = await _do_interact(yard, ["pick_up_brick"], "10. Kuruyan tuğlayı alır")
	_log("10b. Elde kuru tuğla", p.inv.kind == BrickInventory.Kind.DRY and p.inv.count == n_wet, "elde=%d" % p.inv.count)
	# 11-12. Şantiye
	var site: ConstructionSite = world.call("active_site")
	m = _hist_mark()
	await _walk_to(site.delivery.global_position + Vector3(0, 0, 0.8), 1.0, 0.6, 40.0)
	_log("11. İnşaat alanına taşır", site.delivery.in_range(p.global_position) and _seen(["carry_walk", "carry_run"], m) != "", _hist_since(m))
	await _shot("at_site")
	ok = await _do_interact(site.delivery, ["put_down"], "12. Tuğlaları teslim eder (Put Down)")
	await _wait(3.0)
	var placed_ok := site.placed == n_wet
	var pos_ok := true
	for i in range(site.placed):
		if site.bp.row_of[i] != 0:
			pos_ok = false
	_log("12b. Tuğlalar doğru boşluklara otomatik yerleşti", placed_ok and pos_ok, "yerleşen=%d/%d, ilk sıra=%s" % [site.placed, site.total(), str(pos_ok)])
	await _shot("first_bricks")
	# Katman katman yükselme + tamamlanma (test hızlandırması: kalan tuğla doğrudan stoğa)
	var money0 := Game.money
	var rows_seen := []
	site.receive_direct(0, site.remaining_need(0))
	Engine.time_scale = 3.0
	tt = 0.0
	var last_row := -1
	var monotonic := true
	var mid_shot := false
	while not site.complete and tt < 90.0:
		await _wait(0.2)
		tt += 0.2
		var r := site.current_row()
		if r < last_row:
			monotonic = false
		if r != last_row:
			rows_seen.append(r)
		last_row = r
		if not mid_shot and site.placed > site.total() / 2:
			mid_shot = true
			Engine.time_scale = 1.0
			await _shot("half_built")
			Engine.time_scale = 3.0
	Engine.time_scale = 1.0
	_log("Yapı katman katman yükseldi", monotonic and rows_seen.size() >= site.bp.rows - 1, "sıralar=%s" % str(rows_seen))
	await _wait(0.6)
	_log("Yapı tamamlandı + ödül", site.complete and Game.money > money0 and Game.projects_done == 1, "para %d → %d, proje=%d" % [money0, Game.money, Game.projects_done])
	_log("Kutlama animasyonu (Celebrate)", "celebrate" in p.anim.history, "")
	await _wait(1.0)
	await _shot("completed")
	var sites: Array = world.get("sites")
	var next: ConstructionSite = world.call("active_site")
	_log("Yeni proje açıldı", next != null and next.index == 1, next.bp.title if next != null else "yok")
	await _wait(2.5)
	# paneli kapat
	var ui: UIManager = world.get("ui")
	if ui.is_modal_open():
		ui._close(ui._done_panel)
	# El arabası (TransportSystem)
	Game.add_money(5000)
	Game.projects_done = 4
	var bought := Game.buy("cart")
	var cart: Wheelbarrow = world.get("cart")
	await _frames(5)
	_log("El arabası satın alındı", bought and cart.visible, "")
	await _walk_to(cart.global_position + Vector3(0, 0, 1.6), 0.6, 0.5)
	ok = await _do_interact(cart, [], "El arabasını tutar")
	_log("Araba itiliyor", p.cart == cart, "")
	for i in range(8):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	m = _hist_mark()
	await _walk_to(yard.global_position + Vector3(0, 0, 1.3), 1.0, 0.5)
	_log("Araba itme animasyonu (Push Cart)", _seen(["push_cart"], m) != "", _hist_since(m))
	await _shot("push_cart")
	ok = await _do_interact(yard, ["pick_up_brick"], "Arabaya kuru tuğla yükler")
	await _wait(1.0)
	_log("Arabada tuğlalar görünür", cart.load_count == 8, "yük=%d" % cart.load_count)
	await _walk_to(next.delivery.global_position + Vector3(0, 0, 0.9), 1.0, 0.8, 50.0)
	ok = await _do_interact(next.delivery, ["put_down"], "Arabayı şantiyede boşaltır")
	await _wait(2.0)
	_log("Arabadan teslim edildi", next.delivered[0] == 8 and cart.load_count == 0, "teslim=%d" % next.delivered[0])
	p.drop()
	await _frames(5)
	# İşçiler (WorkerSystem)
	Game.buy("carriers")
	Game.buy("makers")
	await _frames(10)
	var workers: Array = world.get("workers")
	_log("İşçiler kiralandı", workers.size() == 2, "")
	var made0 := int(Game.stats["bricks_made"])
	var del0 := next.delivered[0]
	p.global_position = Vector3(6, 0, 9)
	Engine.time_scale = 4.0
	var statuses := {}
	tt = 0.0
	while tt < 70.0:
		await _wait(1.0)
		tt += 1.0
		for w in workers:
			statuses[(w as Worker).status] = true
	Engine.time_scale = 1.0
	await _shot("workers")
	_log("Kalıpçı işçi tuğla üretti", int(Game.stats["bricks_made"]) > made0, "üretilen=%d" % (int(Game.stats["bricks_made"]) - made0))
	_log("Taşıyıcı işçi şantiyeye teslim etti", next.delivered[0] > del0, "teslim %d → %d" % [del0, next.delivered[0]])
	_log("İşçi durumları görünür", statuses.size() >= 3, str(statuses.keys()))
	# Otomasyon (konveyör)
	var bought2 := Game.buy("conveyor")
	var auto: AutomationSystem = world.get("automation")
	await _frames(5)
	for i in range(8, 14):
		yard.slots[i] = {"s": DryingYard.Slot.DRY, "t": 99.0}
		yard._refresh(i)
	var del1 := next.delivered[0]
	Engine.time_scale = 3.0
	await _wait(25.0)
	Engine.time_scale = 1.0
	_log("Toplayıcı + taşıma bandı çalışıyor", bought2 and auto.path.size() >= 2 and next.delivered[0] > del1, "teslim %d → %d" % [del1, next.delivered[0]])
	p.global_position = auto.path[1] + Vector3(2, 0, 2)
	p.snap_camera()
	await _wait(0.5)
	await _shot("conveyor")
	# Kayıt
	world.set("allow_save_in_test", true)
	Game.save_game()
	var save := Game.read_save()
	_log("Kayıt dosyası yazıldı", not save.is_empty(), "boyut=%d anahtar" % save.size())
	var expect := {"money": Game.money, "project": Game.current_project, "placed": next.launched,
		"delivered": next.delivered[0], "workers": workers.size(), "cart": Game.has_cart(), "made": int(Game.stats["bricks_made"])}
	var f := FileAccess.open("user://autotest_expect.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(expect))
	f.close()
	var f2 := FileAccess.open("user://autotest_phase2", FileAccess.WRITE)
	f2.store_string("1")
	f2.close()
	_write_results("user://autotest_results_phase1.json")
	print("AUTOTEST PHASE1 DONE fails=%d" % fails)
	world.set("allow_save_in_test", false)
	get_tree().reload_current_scene()


func _phase2() -> void:
	var f := FileAccess.open("user://autotest_expect.json", FileAccess.READ)
	var expect: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var site: ConstructionSite = world.call("active_site")
	_log("Yeniden açılış: kayıt yüklendi", Game.loaded_from_save, "")
	_log("Para korundu", Game.money == int(expect["money"]), "%d / %d" % [Game.money, int(expect["money"])])
	_log("Proje ilerlemesi korundu", Game.current_project == int(expect["project"]) and site != null and site.launched == int(expect["placed"]),
		"proje=%d, yerleşen=%d/%d" % [Game.current_project, site.launched if site != null else -1, int(expect["placed"])])
	_log("Tamamlanan yapı dünyada duruyor", (world.get("sites") as Array).size() >= 2 and (world.get("sites")[0] as ConstructionSite).complete, "")
	_log("İşçiler ve araba korundu", (world.get("workers") as Array).size() == int(expect["workers"]) and Game.has_cart() == bool(expect["cart"]), "")
	await _shot("after_reload")
	if shots:
		await _pose_gallery()
	_write_results("user://autotest_results_phase2.json")
	DirAccess.remove_absolute("user://autotest_phase2")
	print("AUTOTEST PHASE2 DONE fails=%d" % fails)
	print("AUTOTEST_EXIT %d" % (1 if fails > 0 else 0))
	get_tree().quit(1 if fails > 0 else 0)


func _pose_gallery() -> void:
	# Her klibi yakın kamerayla birkaç karede görüntüle (görsel kontrol)
	if p.cart != null:
		p.cart.detach()
	p.inv.clear()
	p.global_position = Vector3(8, 0, 12)
	p.facing_yaw = 0.0
	p.rotation.y = 0.0
	p.anim.set_process(false)
	p.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var ui: UIManager = world.get("ui")
	ui.visible = false
	var ap := p.rig.anim_player
	var clips := ["idle", "walk", "run", "sprint", "start_walk", "stop_walk", "turn_left", "pick_up", "carry_idle",
		"carry_walk", "put_down", "pour_mud", "fill_mold", "remove_mold", "pick_up_brick", "place_brick",
		"push_cart", "pull_cart", "celebrate"]
	for side in [0, 1]:
		var cp := p.global_position + Vector3(0, 1.0, 0) + (Vector3(0, 0.2, -3.6) if side == 0 else Vector3(3.6, 0.2, 0))
		cam.global_position = cp
		cam.look_at(p.global_position + Vector3(0, 0.85, 0), Vector3.UP)
		cam.make_current()
		for c in clips:
			if not ap.has_animation(c):
				continue
			var a := ap.get_animation(c)
			if c == "pour_mud" or c == "carry_idle" or c == "carry_walk":
				p.inv.set_load(BrickInventory.Kind.MUD if c == "pour_mud" else BrickInventory.Kind.DRY, 1 if c == "pour_mud" else 6)
			else:
				p.inv.clear()
			if c == "push_cart" or c == "pull_cart":
				p.world.get("cart").attach(p)
			for fr in [0.3, 0.62]:
				ap.play(c, 0.0)
				ap.seek(a.length * fr, true)
				ap.pause()
				await _frames(3)
				await _shot("pose_%s_%s_%d" % ["front" if side == 0 else "side", c, int(fr * 100)], true)
			if p.cart != null:
				p.cart.detach()
	p.inv.clear()
	ui.visible = true
	p.camera.make_current()
	p.anim.set_process(true)
	p.set_physics_process(true)


func _write_results(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"fails": fails, "results": results}, "  "))
	f.close()
