extends Node
## Autoload "Game": AKÇE ekonomisi (EconomySystem), yetenekler, ödül kayıtları,
## eğitim durumu, ayarlar ve kayıt (SaveSystem).

signal money_changed(value: int)
signal xp_changed(value: int)
signal upgrades_changed
signal toast(text: String)
signal project_completed(index: int, reward: int, xp_gain: int)
signal brick_rewarded(pos: Vector3)

const SAVE_PATH := "user://brickforge_save.json"
const SETTINGS_PATH := "user://settings.cfg"
const SAVE_VERSION := 9

var world: Node = null
var money := 0
var xp := 0
var projects_done := 0
var current_project := 0
var skills := {}
var stats := {"bricks_made": 0, "bricks_placed": 0, "play_time": 0}
var rewarded := {}            # "proje" -> PackedByteArray (her tuğla için 1 bit)
var tutorial_step := 0        # görev zinciri sırası (Tutorial.QUESTS), TUTORIAL_DONE = hepsi tamam
var has_bucket := true        # usta işe kovasıyla başlar
var workers: Array = []       # [{name, model, task, spd, cap}] — satın alınan işçiler
var loaded_from_save := false
var migrated_from := 0        # eski kayıt sürümü (ödül göçü için)
var autotest := false
var launch_mode := ""         # "" = ana menü, "new" = yeni oyun + sinematik, "continue"
var settings := {"volume": 0.8, "shadows": true, "cam_sens": 1.0}

const TUTORIAL_DONE := 19
const PRICE_MULT := [1.0, 1.75, 2.75, 4.0, 5.5, 7.5]

## Satın alınabilir her şey (ekipman, otomasyon, taşıma, yetenek). Her öğe oyunda gerçek
## bir değeri değiştirir (aşağıdaki türetilmiş değerler) ve çoğu dünyada görünür değişir.
## req: [öğe, seviye] — kilitli öğeler de listede görünür.
const SKILLS := [
	# --- ÜRETİM: kova, tekne, kalıp, tezgâh, raf, kuruma
	{"id": "kuyu", "cat": "ÜRETİM", "name": "Kuyu Çıkrığı", "max": 3, "costs": [8, 18, 32],
		"desc": "Kuyuya çıkrık ve daha büyük kova: bir seferde daha çok su, daha hızlı çekiş."},
	{"id": "toprak", "cat": "ÜRETİM", "name": "Toprak Düzeneği", "max": 3, "costs": [8, 18, 32],
		"desc": "Kürek rafı, kazma ve sandık: bir seferde daha çok toprak, daha hızlı kazı."},
	{"id": "tekne", "cat": "ÜRETİM", "name": "Büyük Tekne", "max": 3, "costs": [6, 18, 35],
		"desc": "Tekne büyür: bir karıştırmada daha çok kalıplık çamur. Saman da kucak kucak alınır."},
	{"id": "coklu_kalip", "cat": "ÜRETİM", "name": "Büyük Kalıplar", "max": 3, "costs": [12, 28, 50],
		"desc": "Her kalıp bir dolumda daha çok kerpiç çıkarır."},
	{"id": "verimli_uretim", "cat": "ÜRETİM", "name": "Yeni Kalıp Tezgâhı", "max": 3, "costs": [15, 35, 60],
		"desc": "Kurutma rafının yanına yeni bir kalıp tezgâhı kurulur."},
	{"id": "genis_kurutma", "cat": "ÜRETİM", "name": "Geniş Kurutma Rafı", "max": 3, "costs": [8, 20, 40],
		"desc": "Kurutma rafına yeni sıralar eklenir: aynı anda daha çok kerpiç kurur."},
	{"id": "hizli_kurutma", "cat": "ÜRETİM", "name": "Güneşli Raflar", "max": 3, "costs": [10, 22, 40],
		"desc": "Raflar güneşe çevrilir, altına hasır serilir: kerpiçler daha çabuk kurur."},
	# --- OTOMASYON
	{"id": "oto_su", "cat": "OTOMASYON", "name": "Su Dolabı", "max": 3, "costs": [30, 55, 85], "req": ["kuyu", 1],
		"desc": "Kuyudan tekneye dönen ahşap dolap ve oluk: su kendiliğinden gelir."},
	{"id": "oto_toprak", "cat": "OTOMASYON", "name": "Toprak Kızağı", "max": 3, "costs": [30, 55, 85], "req": ["toprak", 1],
		"desc": "Toprak yığınından tekneye çıkrıklı kızak: toprak kendiliğinden gelir."},
	{"id": "oto_karistirici", "cat": "OTOMASYON", "name": "Karıştırma Değirmeni", "max": 3, "costs": [40, 70, 100], "req": ["tekne", 1],
		"desc": "Teknedeki dönen kollu değirmen samanı ekler ve çamuru kendisi karıştırır."},
	{"id": "silindir_hat", "cat": "OTOMASYON", "name": "Kütük Silindirli Hat", "max": 3, "costs": [50, 85, 130],
		"desc": "Dönen kütükler kerpiçleri evin yığınına taşır. 2. seviye hız ve kapasite, 3. seviye toplayıcı kol."},
	# --- TAŞIMA
	{"id": "el_arabasi", "cat": "TAŞIMA", "name": "El Arabası", "max": 3, "costs": [12, 28, 50],
		"desc": "Ahşap el arabası; her seviyede kasa büyür, son seviyede dört tekerli yük arabası olur."},
	{"id": "guclu_kollar", "cat": "TAŞIMA", "name": "Güçlü Kollar", "max": 3, "costs": [8, 20, 35],
		"desc": "Elde tek seferde daha çok kerpiç taşınır."},
	{"id": "camur_tasima", "cat": "TAŞIMA", "name": "Büyük Çamur Kovası", "max": 3, "costs": [10, 25, 45],
		"desc": "Kova bir seferde daha çok kalıplık çamur alır; tek yürüyüşte birden çok kalıp dolar."},
	# --- YETENEKLER
	{"id": "hizli_kosu", "cat": "YETENEKLER", "name": "Hızlı Koşu", "max": 3, "costs": [10, 25, 55],
		"desc": "Joystick'i sonuna kadar it: usta hızlı koşar. Her seviye biraz daha hızlandırır."},
	{"id": "usta_elleri", "cat": "YETENEKLER", "name": "Çevik Eller", "max": 3, "costs": [12, 28, 50],
		"desc": "Karıştırma, kalıplama, alma, toplama ve bırakma: bütün el işleri hızlanır."},
	{"id": "usta_insaatci", "cat": "YETENEKLER", "name": "Usta İnşaatçı", "max": 3, "costs": [12, 28, 50],
		"desc": "Teslim edilen kerpiçler duvara daha hızlı yerleşir."},
	{"id": "usta_teknigi", "cat": "YETENEKLER", "name": "Usta Tekniği", "max": 3, "costs": [20, 40, 70],
		"desc": "İnşaat evresi ve ev tamamlama ödülleri ile kazanılan tecrübe artar."},
]
const CATEGORIES := ["ÜRETİM", "OTOMASYON", "TAŞIMA", "İŞÇİLER", "YETENEKLER"]
const CART_CAPS := [0, 15, 25, 40]

## İşçiler: tutma fiyatı (sıraya göre) ve geliştirme
const MAX_WORKERS := 5
const WORKER_COSTS := [35, 60, 90, 130, 180]
const WORKER_UP_MAX := 3
const WORKER_NAMES := ["Hasan", "Osman", "Yusuf", "Mehmed", "Ahmed"]


func _ready() -> void:
	autotest = "--autotest" in OS.get_cmdline_user_args() or "--autotest" in OS.get_cmdline_args()
	for s in SKILLS:
		skills[s["id"]] = 0
	load_settings()
	if not autotest:
		_check_last_session()
		_mark_running(true)


## Usta seviyesi tecrübeden (TP) gelir: 2. seviye 60, 3. seviye 180, 4. seviye 360 TP…
static func level_for(x: int) -> int:
	return maxi(1, int(floor((1.0 + sqrt(1.0 + 4.0 * float(maxi(x, 0)) / 30.0)) * 0.5)))


static func xp_for_level(l: int) -> int:
	return 30 * l * (l - 1)


func level() -> int:
	return level_for(xp)


# ------------------------------------------------------------------ yetenekler
func skill_def(id: String) -> Dictionary:
	for s in SKILLS:
		if s["id"] == id:
			return s
	return {}


func skill(id: String) -> int:
	return int(skills.get(id, 0))


## Kilitliyse nedeni ("" = açık)
func skill_locked(id: String) -> String:
	var d := skill_def(id)
	if d.has("req"):
		var r: Array = d["req"]
		if skill(str(r[0])) < int(r[1]):
			var rd := skill_def(str(r[0]))
			return "Gerekli: %s %d" % [str(rd.get("name", r[0])), int(r[1])]
	return ""


func skill_cost(id: String) -> int:
	var d := skill_def(id)
	var lv := skill(id)
	if d.is_empty() or lv >= int(d["max"]):
		return -1
	if d.has("costs"):
		return int((d["costs"] as Array)[mini(lv, (d["costs"] as Array).size() - 1)])
	var c := float(d["base"]) * float(PRICE_MULT[mini(lv, PRICE_MULT.size() - 1)])
	return int(round(c / 5.0) * 5.0)


func can_buy_skill(id: String) -> bool:
	var c := skill_cost(id)
	return c >= 0 and money >= c and skill_locked(id) == ""


func buy_skill(id: String) -> bool:
	if not can_buy_skill(id):
		return false
	add_money(-skill_cost(id))
	skills[id] = skill(id) + 1
	upgrades_changed.emit()
	Sfx.play("buy")
	save_game()
	return true


## Kart üzerinde gösterilen etki (verilen seviyede)
func skill_effect(id: String, lv: int) -> String:
	match id:
		"kuyu": return "Kovada %d ölçek su · çekiş %%%d" % [1 + lv, int(100 * (1.0 + 0.25 * lv))]
		"toprak": return "Kovada %d ölçek toprak · kazı %%%d" % [1 + lv, int(100 * (1.0 + 0.25 * lv))]
		"tekne": return "Tekne %d kalıplık · %d tutam saman" % [1 + lv, 1 + lv]
		"coklu_kalip": return "%d kerpiç / kalıp" % (2 + lv)
		"verimli_uretim": return "%d kalıp tezgâhı" % (1 + lv)
		"genis_kurutma": return "%d kurutma yeri" % (8 * (3 + lv))
		"hizli_kurutma": return "Kuruma %d sn" % int(round(_dry(lv)))
		"oto_su": return "Su dolabı yok" if lv == 0 else "Her %.0f sn 1 ölçek su" % _auto_iv(lv)
		"oto_toprak": return "Kızak yok" if lv == 0 else "Her %.0f sn 1 ölçek toprak" % _auto_iv(lv)
		"oto_karistirici": return "Değirmen yok" if lv == 0 else "Her %.1f sn 1 kalıplık çamur" % _mix_iv(lv)
		"silindir_hat": return ["Hat yok", "Hat kuruldu", "Hız ve kapasite ×2", "Toplayıcı kol + uzun hat"][clampi(lv, 0, 3)]
		"el_arabasi": return "El arabası yok" if lv == 0 else ("Yük arabası %d kerpiç" if lv >= 3 else "El arabası %d kerpiç") % CART_CAPS[clampi(lv, 0, 3)]
		"guclu_kollar": return "Elde %d kerpiç" % _carry(lv)
		"camur_tasima": return "Kovada %d kalıplık çamur" % (1 + lv)
		"hizli_kosu": return "Hızlı koşu kapalı" if lv <= 0 else "Hızlı koşu %%%d" % int(100 * _sprint(lv) / 3.2)
		"usta_elleri": return "El işleri %%%d" % int(100 * (1.0 + 0.2 * lv))
		"usta_insaatci": return "Yerleştirme hızı %%%d" % int(100 * (1.0 + 0.35 * lv))
		"usta_teknigi": return "Ödül %%%d · TP %%%d" % [int(100 * (1.0 + 0.25 * lv)), int(100 * (1.0 + 0.2 * lv))]
	return ""


func _dry(lv: int) -> float: return [24.0, 18.0, 13.0, 9.0][clampi(lv, 0, 3)]
func _carry(lv: int) -> int: return [10, 13, 16, 20][clampi(lv, 0, 3)]
func _sprint(lv: int) -> float: return 3.75 + 0.25 * lv


func _auto_iv(lv: int) -> float:
	return [0.0, 9.0, 6.0, 4.0][clampi(lv, 0, 3)] / auto_eff()


func _mix_iv(lv: int) -> float:
	return [0.0, 4.0, 3.0, 2.0][clampi(lv, 0, 3)] / auto_eff()


# --- türetilmiş değerler (oyun sistemleri bunları okur)
func hands_speed() -> float: return 1.0 + 0.2 * skill("usta_elleri")
func mold_fill_speed() -> float: return hands_speed()
func mold_count() -> int: return 1 + skill("verimli_uretim")
func cavities() -> int: return 2 + skill("coklu_kalip")
func yard_rows() -> int: return 3 + skill("genis_kurutma")
func dry_time() -> float: return _dry(skill("hizli_kurutma"))
func carry_cap() -> int: return _carry(skill("guclu_kollar"))
func move_speed_mult() -> float: return 1.0 + 0.03 * skill("hizli_kosu")
func can_sprint() -> bool: return skill("hizli_kosu") > 0
## Hızlı koşu hızı (m/sn): koşu 3.2; 1. seviye 4.0, 2. seviye 4.25, 3. seviye 4.5
func sprint_speed() -> float: return _sprint(skill("hizli_kosu"))
func has_cart() -> bool: return skill("el_arabasi") > 0
## Arabanın görünümü (1–5 el arabası büyür, 6+ dört tekerli yük arabası)
func cart_tier() -> int: return [0, 1, 4, 6][clampi(skill("el_arabasi"), 0, 3)]
func cart_cap() -> int: return CART_CAPS[clampi(skill("el_arabasi"), 0, 3)]
func cart_speed_mult() -> float: return 1.0 + 0.08 * skill("el_arabasi")
func placement_interval() -> float: return 0.2 / (1.0 + 0.35 * skill("usta_insaatci"))
func conveyor_level() -> int: return skill("silindir_hat")
func bonus_mult() -> float: return 1.0 + 0.25 * skill("usta_teknigi")
func xp_mult() -> float: return 1.0 + 0.2 * skill("usta_teknigi")
## Tarif: 1 kova su + 1 kova toprak + 1 tutam saman = 1 kalıplık çamur = 2 kerpiç.
## Tekne yalnızca bir kalıplık malzeme alır; Büyük Tekne her seviyede bir kalıplık daha.
## Kuyu Çıkrığı / Toprak Düzeneği kovayı büyütür (tekneye sığmayan kovada kalır).
func water_per_trip() -> int: return 1 + skill("kuyu")
func soil_per_trip() -> int: return 1 + skill("toprak")
func straw_per_trip() -> int: return 1 + skill("tekne")
func trough_cap() -> int: return 1 + skill("tekne")
func mix_speed() -> float: return hands_speed() + 0.1 * skill("tekne")
func mud_carry() -> int: return 1 + skill("camur_tasima")
func collect_speed() -> float: return 1.0
func auto_eff() -> float: return 1.0
func auto_water_interval() -> float: return _auto_iv(skill("oto_su"))
func auto_soil_interval() -> float: return _auto_iv(skill("oto_toprak"))
func auto_mix_interval() -> float: return _mix_iv(skill("oto_karistirici"))


## Animasyon/aksiyon hız çarpanı (yeteneklere göre)
func action_speed(anim_name: String) -> float:
	match anim_name:
		"pour_mud", "fill_mold":
			return mold_fill_speed()
		"mix_batch":
			return mix_speed()
		"draw_water":
			return 1.0 + 0.25 * skill("kuyu")
		"scoop":
			return 1.0 + 0.25 * skill("toprak")
		"pick_up_brick":
			return hands_speed() * collect_speed()
		"pick_up", "place_brick", "put_down", "remove_mold":
			return hands_speed()
	return 1.0


# ------------------------------------------------------------------ işçiler
func worker_cost(slot: int) -> int:
	if slot >= MAX_WORKERS:
		return -1
	return WORKER_COSTS[slot]


func worker_up_cost(w: Dictionary, key: String) -> int:
	var lv := int(w.get(key, 0))
	if lv >= WORKER_UP_MAX:
		return -1
	return [15, 30, 50][lv]


func hire_worker(model_id: String) -> bool:
	var c := worker_cost(workers.size())
	if c < 0 or money < c:
		return false
	add_money(-c)
	workers.append({"name": WORKER_NAMES[workers.size() % WORKER_NAMES.size()], "model": model_id, "task": "", "spd": 0, "cap": 0})
	upgrades_changed.emit()
	Sfx.play("buy")
	save_game()
	return true


func upgrade_worker(i: int, key: String) -> bool:
	if i < 0 or i >= workers.size():
		return false
	var w: Dictionary = workers[i]
	var c := worker_up_cost(w, key)
	if c < 0 or money < c:
		return false
	add_money(-c)
	w[key] = int(w.get(key, 0)) + 1
	upgrades_changed.emit()
	Sfx.play("buy")
	save_game()
	return true


func set_worker_task(i: int, task: String) -> void:
	if i >= 0 and i < workers.size():
		(workers[i] as Dictionary)["task"] = task
		upgrades_changed.emit()


# ------------------------------------------------------------------ akçe
func add_money(v: int) -> void:
	money = maxi(0, money + v)
	money_changed.emit(money)


func add_xp(v: int) -> void:
	var before := level()
	xp += v
	xp_changed.emit(xp)
	if level() > before:
		toast.emit("Usta seviyesi %d!" % level())
		Sfx.play("task", null, -6.0, 0.0)


func _bits(project: int) -> PackedByteArray:
	var k := str(project)
	if not rewarded.has(k):
		rewarded[k] = PackedByteArray()
	return rewarded[k]


func is_rewarded(project: int, idx: int) -> bool:
	var b := _bits(project)
	var byte := idx >> 3
	if byte >= b.size():
		return false
	return (b[byte] & (1 << (idx & 7))) != 0


## Tuğla başına 1 akçe. Aynı tuğla (proje + sıra kimliği) ikinci kez ödül vermez.
func reward_brick(project: int, idx: int, pos := Vector3.ZERO) -> bool:
	var b := _bits(project)
	var byte := idx >> 3
	if byte >= b.size():
		b.resize(byte + 1)
	var mask := 1 << (idx & 7)
	if (b[byte] & mask) != 0:
		return false
	b[byte] = b[byte] | mask
	rewarded[str(project)] = b
	add_money(1)
	brick_rewarded.emit(pos)
	return true


func rewarded_count(project: int) -> int:
	var b := _bits(project)
	var n := 0
	for v in b:
		var x: int = v
		while x != 0:
			n += x & 1
			x >>= 1
	return n


func mark_rewarded_upto(project: int, n: int) -> void:
	for i in range(n):
		var b := _bits(project)
		var byte := i >> 3
		if byte >= b.size():
			b.resize(byte + 1)
		b[byte] = b[byte] | (1 << (i & 7))
		rewarded[str(project)] = b


## Proje tamamlama bonusu (tuğla başına akçenin yerine geçmez, üstüne eklenir)
func complete_project(index: int, bonus: int, xp_gain: int) -> Array:
	var b := int(round(bonus * bonus_mult()))
	var x := int(round(xp_gain * xp_mult()))
	add_money(b)
	add_xp(x)
	projects_done = maxi(projects_done, index + 1)
	project_completed.emit(index, b, x)
	return [b, x]


# ------------------------------------------------------------------ ayarlar
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("s", k, settings[k])
	apply_settings()


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("s", k, settings[k])
	cf.save(SETTINGS_PATH)
	apply_settings()


func apply_settings() -> void:
	var v := clampf(float(settings["volume"]), 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.01)


# ------------------------------------------------------------------ SaveSystem
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	if world == null or (autotest and not world.get("allow_save_in_test")):
		return
	if not world.get("playing"):
		return
	var rw := {}
	for k in rewarded.keys():
		rw[k] = Marshalls.raw_to_base64(rewarded[k])
	var data := {
		"version": SAVE_VERSION,
		"time": Time.get_unix_time_from_system(),
		"money": money, "xp": xp, "projects_done": projects_done,
		"current_project": current_project,
		"skills": skills, "stats": stats,
		"rewarded": rw,
		"tutorial_step": tutorial_step,
		"has_bucket": has_bucket,
		"workers": workers,
		"world": world.call("serialize"),
	}
	var f := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)


func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed
	return {}


func apply_save(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return {}
	var ver := int(d.get("version", 1))
	money = int(d.get("money", money))
	xp = int(d.get("xp", xp))
	projects_done = int(d.get("projects_done", 0))
	current_project = int(d.get("current_project", 0))
	var st: Dictionary = d.get("stats", {})
	for k in st.keys():
		stats[k] = int(st[k])
	if d.has("skills"):
		var sk: Dictionary = d["skills"]
		# v7: eski adlar yeni katalogda
		var ren := {"usta_tasiyici": "el_arabasi", "usta_organizasyonu": "silindir_hat", "hizli_adimlar": "hizli_kosu"}
		for k in sk.keys():
			var nk: String = ren.get(str(k), str(k))
			if skills.has(nk):
				skills[nk] = clampi(int(sk[k]), 0, int(skill_def(nk)["max"]))
	elif d.has("upgrades"):
		_migrate_upgrades(d["upgrades"])
	rewarded = {}
	var rw: Dictionary = d.get("rewarded", {})
	for k in rw.keys():
		rewarded[str(k)] = Marshalls.base64_to_raw(str(rw[k]))
	# v6: oyunun tek hedefi kerpiç ev. Eski 10 projeli kayıtlarda akçe, tecrübe,
	# yetenekler ve eğitim korunur; ev sıfırdan örülür (eski ödül kimlikleri silinir).
	if ver < 6:
		current_project = 0
		projects_done = 0
		rewarded = {}
	current_project = clampi(current_project, 0, ConstructionBlueprint.PROJECT_COUNT)
	if current_project >= 1:
		mark_rewarded_upto(0, ConstructionBlueprint.make(0).brick_count())
	tutorial_step = int(d.get("tutorial_step", TUTORIAL_DONE if ver < 4 else 0))
	has_bucket = true
	# v8: 18 adımlı görev zinciri. Eski eğitimi (7 adım) bitirenler 9. görevden devam eder.
	if ver >= 7 and ver < 8:
		tutorial_step = 9 if tutorial_step >= 7 else 0
	# v9: 8. sıraya "kururken bir tur daha" görevi eklendi
	elif ver == 8 and tutorial_step >= 7:
		tutorial_step += 1
	# v7: yeni üretim döngüsü (kova → su → toprak → saman → karıştır). Eğitimi bitirmiş
	# eski oyuncular eğitime düşmez; yarıda kalanlar yeni eğitime baştan başlar.
	if ver < 7:
		tutorial_step = 9 if (ver < 4 or tutorial_step >= 8) else 0
	tutorial_step = clampi(tutorial_step, 0, TUTORIAL_DONE)
	workers = []
	for w in d.get("workers", []):
		if w is Dictionary and workers.size() < MAX_WORKERS:
			workers.append({"name": str(w.get("name", "İşçi")), "model": str(w.get("model", "koylu")), "task": str(w.get("task", "")),
				"spd": clampi(int(w.get("spd", 0)), 0, WORKER_UP_MAX), "cap": clampi(int(w.get("cap", 0)), 0, WORKER_UP_MAX)})
	migrated_from = ver if ver < 4 else 0
	loaded_from_save = true
	var w: Dictionary = d.get("world", {})
	w["_elapsed"] = maxf(0.0, Time.get_unix_time_from_system() - float(d.get("time", Time.get_unix_time_from_system())))
	return w


## Sürüm 3 kayıtları: eski yükseltmeler yeni yeteneklere aktarılır.
## İşçi (insan karakter) yükseltmeleri artık yok; harcanan akçe iade edilir.
func _migrate_upgrades(up: Dictionary) -> void:
	skills["verimli_uretim"] = clampi(int(up.get("molds", 1)) - 1, 0, 3)
	skills["coklu_kalip"] = clampi(int(up.get("cavities", 3)) - 3, 0, 3)
	skills["genis_kurutma"] = clampi(int(up.get("yard", 0)), 0, 4)
	skills["hizli_kurutma"] = clampi(int(up.get("dry_speed", 0)), 0, 5)
	skills["guclu_kollar"] = clampi(int(up.get("carry", 0)), 0, 4)
	skills["el_arabasi"] = clampi(int(up.get("cart", 0)), 0, 5)
	skills["silindir_hat"] = clampi(int(up.get("conveyor", 0)), 0, 3)
	var refund := 0
	var carrier_costs := [300, 450, 650, 900]
	var maker_costs := [380, 560, 800, 1100]
	for i in range(clampi(int(up.get("carriers", 0)), 0, 4)):
		refund += carrier_costs[i]
	for i in range(clampi(int(up.get("makers", 0)), 0, 4)):
		refund += maker_costs[i]
	if refund > 0:
		money += refund


func reset_state() -> void:
	money = 0
	xp = 0
	projects_done = 0
	current_project = 0
	for s in SKILLS:
		skills[s["id"]] = 0
	stats = {"bricks_made": 0, "bricks_placed": 0, "play_time": 0}
	rewarded = {}
	tutorial_step = 0
	has_bucket = true
	workers = []
	loaded_from_save = false
	migrated_from = 0


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()
	# Arka plana geçiş / düzgün kapanış "çökme" sayılmaz
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_mark_running(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_mark_running(true)


# ------------------------------------------------------------------ çökme raporu
## Oyun ön plandayken aniden kapanırsa bir sonraki açılışta kısa bir rapor gösterilir
## (son durum kayıtları + motor günlüğü). Kullanıcı tek dokunuşla kopyalayıp iletebilir.
const RUN_FLAG := "user://running.flag"
const TRACE_PATH := "user://trace.txt"
var crash_report := ""
var _trace: PackedStringArray = []
var _trace_t := 0.0
var last_event := ""


func _mark_running(on: bool) -> void:
	if autotest:
		return
	if on:
		var f := FileAccess.open(RUN_FLAG, FileAccess.WRITE)
		if f != null:
			f.store_string(Time.get_datetime_string_from_system())
			f.close()
	elif FileAccess.file_exists(RUN_FLAG):
		DirAccess.remove_absolute(RUN_FLAG)


func _check_last_session() -> void:
	if not FileAccess.file_exists(RUN_FLAG):
		return
	var lines: Array[String] = []
	lines.append("BrickForge çökme raporu · %s · %s %s" % [Time.get_datetime_string_from_system(), OS.get_name(), OS.get_model_name()])
	lines.append("GPU: %s" % RenderingServer.get_video_adapter_name())
	if FileAccess.file_exists(TRACE_PATH):
		lines.append("--- son durum")
		var tf := FileAccess.open(TRACE_PATH, FileAccess.READ)
		if tf != null:
			var tl := tf.get_as_text().split("\n", false)
			for i in range(maxi(0, tl.size() - 22), tl.size()):
				lines.append(tl[i])
			tf.close()
	# önceki oturumun motor günlüğü (Godot açılışta eskisini tarihli ada taşır)
	var newest := ""
	var d := DirAccess.open("user://logs")
	if d != null:
		for fn in d.get_files():
			if fn.ends_with(".log") and fn != "godot.log" and fn > newest:
				newest = fn
	if newest != "":
		var lf := FileAccess.open("user://logs/" + newest, FileAccess.READ)
		if lf != null:
			var ll := lf.get_as_text().split("\n", false)
			lines.append("--- günlük (%s)" % newest)
			for i in range(maxi(0, ll.size() - 24), ll.size()):
				lines.append(ll[i].substr(0, 200))
			lf.close()
	# Android: çöken önceki oturumun sistem kaydı (uygulama kendi kayıtlarını okuyabilir)
	if OS.get_name() == "Android":
		var keys := ["Fatal", "signal", "SIGSEGV", "SIGABRT", "backtrace", "#0", "#1", "#2", "#3", "#4", "#5", "#6", "#7", "#8",
			"Abort", "libGLES", "libgodot", "lowmemory", "ANR", "FATAL", "godot", "Godot", "DEBUG", "tombstone"]
		for args in [["-d", "-b", "crash", "-t", "200"], ["-d", "-t", "1500", "*:W"]]:
			var out := []
			var code := OS.execute("logcat", args, out, true)
			if code != 0 or out.is_empty():
				continue
			var picked: Array[String] = []
			for chunk in out:
				for ln in str(chunk).split("\n", false):
					for k in keys:
						if ln.find(k) >= 0:
							picked.append(ln.substr(0, 220))
							break
			if not picked.is_empty():
				lines.append("--- sistem kaydı (%s)" % " ".join(args))
				for i in range(maxi(0, picked.size() - 45), picked.size()):
					lines.append(picked[i])
	crash_report = "\n".join(lines)


var _events: PackedStringArray = []


func trace_event(e: String) -> void:
	last_event = e
	if autotest:
		return
	_events.append("%s %s" % [Time.get_time_string_from_system(), e])
	if _events.size() > 12:
		_events = _events.slice(_events.size() - 12)
	_write_trace()


func _write_trace() -> void:
	var f := FileAccess.open(TRACE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_trace) + "\n--- son işler\n" + "\n".join(_events))
		f.close()


func _process(delta: float) -> void:
	if autotest:
		return
	_trace_t += delta
	if _trace_t < 5.0:
		return
	_trace_t = 0.0
	var line := "%s fps=%d mem=%dMB vmem=%dMB node=%d obj=%d akçe=%d olay=%s" % [Time.get_time_string_from_system(), int(Engine.get_frames_per_second()),
		int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), money, last_event]
	_trace.append(line)
	if _trace.size() > 30:
		_trace = _trace.slice(_trace.size() - 30)
	_write_trace()
