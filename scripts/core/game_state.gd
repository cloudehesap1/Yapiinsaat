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
const SAVE_VERSION := 6

var world: Node = null
var money := 0
var xp := 0
var projects_done := 0
var current_project := 0
var skills := {}
var stats := {"bricks_made": 0, "bricks_placed": 0, "play_time": 0}
var rewarded := {}            # "proje" -> PackedByteArray (her tuğla için 1 bit)
var tutorial_step := 0        # 0..6 aktif görev, 7 = tamamlandı
var loaded_from_save := false
var migrated_from := 0        # eski kayıt sürümü (ödül göçü için)
var autotest := false
var launch_mode := ""         # "" = ana menü, "new" = yeni oyun + sinematik, "continue"
var settings := {"volume": 0.8, "shadows": true, "cam_sens": 1.0}

const TUTORIAL_DONE := 8
const PRICE_MULT := [1.0, 1.75, 2.75, 4.0, 5.5, 7.5]

# Yetenekler: her biri oyunda gerçek bir değeri değiştirir (aşağıdaki türetilmiş değerler)
const SKILLS := [
	{"id": "hizli_kaliplama", "cat": "USTALIK", "name": "Hızlı Kalıplama", "base": 20, "max": 5,
		"desc": "Çamuru kalıba dökme ve bastırma işlemi hızlanır."},
	{"id": "usta_elleri", "cat": "USTALIK", "name": "Usta Elleri", "base": 30, "max": 5,
		"desc": "Alma, bırakma, kalıp kaldırma ve teslim hareketleri hızlanır."},
	{"id": "coklu_kalip", "cat": "USTALIK", "name": "Çoklu Kalıp", "base": 75, "max": 3,
		"desc": "Her kalıp bir dolumda daha fazla tuğla üretir (gözler artar)."},
	{"id": "hizli_adimlar", "cat": "TAŞIMA", "name": "Hızlı Adımlar", "base": 25, "max": 5,
		"desc": "Ustanın yürüme ve koşma hızı artar."},
	{"id": "guclu_kollar", "cat": "TAŞIMA", "name": "Güçlü Kollar", "base": 35, "max": 4,
		"desc": "Elde tek seferde taşınan tuğla sayısı artar."},
	{"id": "usta_tasiyici", "cat": "TAŞIMA", "name": "Usta Taşıyıcı", "base": 60, "max": 4,
		"desc": "El arabasını açar; sonraki seviyeler arabanın kapasitesini artırır."},
	{"id": "hizli_kurutma", "cat": "ÜRETİM", "name": "Hızlı Kurutma", "base": 40, "max": 5,
		"desc": "Tuğlaların güneşte kuruma süresi kısalır."},
	{"id": "genis_kurutma", "cat": "ÜRETİM", "name": "Geniş Kurutma Alanı", "base": 80, "max": 4,
		"desc": "Kurutma alanına yeni hasır sıraları eklenir."},
	{"id": "verimli_uretim", "cat": "ÜRETİM", "name": "Verimli Üretim", "base": 100, "max": 3,
		"desc": "Üretim alanına yeni ahşap kalıp tezgâhı kurulur."},
	{"id": "usta_insaatci", "cat": "İNŞAAT", "name": "Usta İnşaatçı", "base": 50, "max": 5,
		"desc": "Teslim edilen tuğlalar yapıya daha hızlı yerleşir."},
	{"id": "usta_organizasyonu", "cat": "İNŞAAT", "name": "Usta Organizasyonu", "base": 100, "max": 3,
		"desc": "Kuruyan tuğlaları toplayıp banttan inşaata taşıyan sistemi kurar ve hızlandırır."},
	{"id": "usta_teknigi", "cat": "İNŞAAT", "name": "Usta Tekniği", "base": 150, "max": 4,
		"desc": "Ev tamamlama bonusu ve kazanılan tecrübe artar."},
]
const CATEGORIES := ["USTALIK", "TAŞIMA", "ÜRETİM", "İNŞAAT"]


func _ready() -> void:
	autotest = "--autotest" in OS.get_cmdline_user_args() or "--autotest" in OS.get_cmdline_args()
	for s in SKILLS:
		skills[s["id"]] = 0
	load_settings()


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


func skill_cost(id: String) -> int:
	var d := skill_def(id)
	var lv := skill(id)
	if d.is_empty() or lv >= int(d["max"]):
		return -1
	var c := float(d["base"]) * float(PRICE_MULT[mini(lv, PRICE_MULT.size() - 1)])
	return int(round(c / 5.0) * 5.0)


func can_buy_skill(id: String) -> bool:
	var c := skill_cost(id)
	return c >= 0 and money >= c


func buy_skill(id: String) -> bool:
	if not can_buy_skill(id):
		return false
	add_money(-skill_cost(id))
	skills[id] = skill(id) + 1
	upgrades_changed.emit()
	Sfx.play("coin")
	save_game()
	return true


## Kart üzerinde gösterilen etki: [şu an, sonraki]
func skill_effect(id: String, lv: int) -> String:
	match id:
		"hizli_kaliplama": return "Kalıplama hızı %%%d" % int(100 * (1.0 + 0.15 * lv))
		"usta_elleri": return "İş hızı %%%d" % int(100 * (1.0 + 0.12 * lv))
		"coklu_kalip": return "%d tuğla / kalıp" % (3 + lv)
		"hizli_adimlar": return "Hareket hızı %%%d" % int(100 * (1.0 + 0.07 * lv))
		"guclu_kollar": return "Elde %d tuğla" % (6 + 2 * lv)
		"usta_tasiyici": return "El arabası yok" if lv == 0 else "Araba %d tuğla" % (16 + 8 * (lv - 1))
		"hizli_kurutma": return "Kuruma %d sn" % int(round(24.0 * (1.0 - 0.13 * lv)))
		"genis_kurutma": return "%d kurutma yeri" % (8 * (3 + lv))
		"verimli_uretim": return "%d kalıp tezgâhı" % (1 + lv)
		"usta_insaatci": return "Yerleştirme hızı %%%d" % int(100 * (1.0 + 0.3 * lv))
		"usta_organizasyonu": return "Bant yok" if lv == 0 else "Bant seviye %d" % lv
		"usta_teknigi": return "Bonus %%%d, TP %%%d" % [int(100 * (1.0 + 0.25 * lv)), int(100 * (1.0 + 0.2 * lv))]
	return ""


# --- türetilmiş değerler (oyun sistemleri bunları okur)
func mold_fill_speed() -> float: return 1.0 + 0.15 * skill("hizli_kaliplama")
func hands_speed() -> float: return 1.0 + 0.12 * skill("usta_elleri")
func mold_count() -> int: return 1 + skill("verimli_uretim")
func cavities() -> int: return 3 + skill("coklu_kalip")
func yard_rows() -> int: return 3 + skill("genis_kurutma")
func dry_time() -> float: return 24.0 * (1.0 - 0.13 * skill("hizli_kurutma"))
func carry_cap() -> int: return 6 + 2 * skill("guclu_kollar")
func move_speed_mult() -> float: return 1.0 + 0.07 * skill("hizli_adimlar")
func has_cart() -> bool: return skill("usta_tasiyici") > 0
func cart_cap() -> int: return 16 + 8 * maxi(0, skill("usta_tasiyici") - 1)
func placement_interval() -> float: return 0.2 / (1.0 + 0.3 * skill("usta_insaatci"))
func conveyor_level() -> int: return skill("usta_organizasyonu")
func bonus_mult() -> float: return 1.0 + 0.25 * skill("usta_teknigi")
func xp_mult() -> float: return 1.0 + 0.2 * skill("usta_teknigi")


## Animasyon/aksiyon hız çarpanı (yeteneklere göre)
func action_speed(anim_name: String) -> float:
	match anim_name:
		"pour_mud", "fill_mold":
			return mold_fill_speed()
		"pick_up", "pick_up_brick", "place_brick", "put_down", "remove_mold":
			return hands_speed()
	return 1.0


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
		for k in sk.keys():
			if skills.has(k):
				skills[k] = int(sk[k])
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
	# v5: 4. sıraya "Kururken yeni tuğla yap" görevi eklendi → eski numaralar kayar
	if ver == 4 and tutorial_step >= 3:
		tutorial_step += 1
	if ver < 4:
		tutorial_step = TUTORIAL_DONE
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
	skills["usta_tasiyici"] = clampi(int(up.get("cart", 0)), 0, 4)
	skills["usta_organizasyonu"] = clampi(int(up.get("conveyor", 0)), 0, 3)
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
	loaded_from_save = false
	migrated_from = 0


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()
