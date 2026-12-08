extends Node
## Autoload "Game": ekonomi (EconomySystem), ilerleme, yükseltmeler ve kayıt (SaveSystem).

signal money_changed(value: int)
signal xp_changed(value: int)
signal upgrades_changed
signal toast(text: String)
signal project_completed(index: int, reward: int, xp_gain: int)

const SAVE_PATH := "user://brickforge_save.json"
const SAVE_VERSION := 3

var world: Node = null
var money := 50
var xp := 0
var projects_done := 0
var current_project := 0
var upgrades := {
	"molds": 1, "cavities": 3, "yard": 0, "dry_speed": 0, "carry": 0, "cart": 0,
	"carriers": 0, "makers": 0, "worker_speed": 0, "conveyor": 0,
}
var stats := {"bricks_made": 0, "bricks_placed": 0}
var loaded_from_save := false
var autotest := false

# id, ad, açıklama, fiyatlar (seviye başına), gereken usta seviyesi (seviye başına), değer başlangıcı
const UPGRADES := [
	{"id": "molds", "name": "Ahşap Kalıp", "desc": "Üretim alanına yeni bir kalıp tezgâhı ekler.",
		"costs": [80, 190, 380], "req": [1, 2, 3], "base": 1},
	{"id": "carry", "name": "Taşıma Kapasitesi", "desc": "Elde taşınabilen tuğla: 6 → 8 → 10 → 12",
		"costs": [90, 220, 480], "req": [1, 2, 4], "base": 0},
	{"id": "yard", "name": "Kurutma Alanı", "desc": "Kurutma zeminine yeni hasır sıraları ekler.",
		"costs": [120, 260, 520], "req": [1, 2, 3], "base": 0},
	{"id": "dry_speed", "name": "Hızlı Kurutma", "desc": "Güneş yansıtıcılar: kuruma 24 sn → 17 → 12 → 8",
		"costs": [150, 340, 700], "req": [2, 3, 5], "base": 0},
	{"id": "cavities", "name": "Çok Gözlü Kalıp", "desc": "Her dolumda çıkan tuğla: 3 → 4 → 5",
		"costs": [220, 520], "req": [2, 4], "base": 3},
	{"id": "cart", "name": "El Arabası", "desc": "Tek seferde 16 (yükseltmeyle 24) kuru tuğla taşı.",
		"costs": [260, 600], "req": [2, 4], "base": 0},
	{"id": "carriers", "name": "Taşıyıcı İşçi", "desc": "Kuru tuğlaları toplayıp şantiyeye teslim eder.",
		"costs": [300, 450, 650, 900], "req": [3, 3, 4, 5], "base": 0},
	{"id": "makers", "name": "Kalıpçı İşçi", "desc": "Çamur alır, kalıbı doldurur, yaş tuğlayı kurutmaya dizer.",
		"costs": [380, 560, 800, 1100], "req": [4, 4, 5, 6], "base": 0},
	{"id": "worker_speed", "name": "İşçi Verimliliği", "desc": "İşçiler %20 daha hızlı çalışır.",
		"costs": [320, 700], "req": [4, 6], "base": 0},
	{"id": "conveyor", "name": "Toplayıcı + Taşıma Bandı", "desc": "Kuruyan tuğlaları otomatik toplayıp banttan şantiyeye taşır.",
		"costs": [1200, 1900], "req": [5, 7], "base": 0},
]


func _ready() -> void:
	autotest = "--autotest" in OS.get_cmdline_user_args() or "--autotest" in OS.get_cmdline_args()


func level() -> int:
	return projects_done + 1


func upgrade_def(id: String) -> Dictionary:
	for u in UPGRADES:
		if u["id"] == id:
			return u
	return {}


func upgrade_level(id: String) -> int:
	var d := upgrade_def(id)
	return int(upgrades.get(id, 0)) - int(d.get("base", 0))


func next_cost(id: String) -> int:
	var d := upgrade_def(id)
	var lv := upgrade_level(id)
	var costs: Array = d.get("costs", [])
	if lv >= costs.size():
		return -1
	return int(costs[lv])


func next_req(id: String) -> int:
	var d := upgrade_def(id)
	var lv := upgrade_level(id)
	var req: Array = d.get("req", [])
	if lv >= req.size():
		return 99
	return int(req[lv])


func can_buy(id: String) -> bool:
	var c := next_cost(id)
	return c >= 0 and money >= c and level() >= next_req(id)


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	add_money(-next_cost(id))
	upgrades[id] = int(upgrades.get(id, 0)) + 1
	upgrades_changed.emit()
	Sfx.play("coin")
	save_game()
	return true


func add_money(v: int) -> void:
	money = maxi(0, money + v)
	money_changed.emit(money)


func add_xp(v: int) -> void:
	xp += v
	xp_changed.emit(xp)


# --- türetilmiş değerler
func mold_count() -> int: return int(upgrades["molds"])
func cavities() -> int: return int(upgrades["cavities"])
func yard_rows() -> int: return 3 + int(upgrades["yard"])
func dry_time() -> float: return [24.0, 17.0, 12.0, 8.0][clampi(int(upgrades["dry_speed"]), 0, 3)]
func carry_cap() -> int: return [6, 8, 10, 12][clampi(int(upgrades["carry"]), 0, 3)]
func has_cart() -> bool: return int(upgrades["cart"]) > 0
func cart_cap() -> int: return 24 if int(upgrades["cart"]) >= 2 else 16
func worker_speed() -> float: return 1.0 + 0.2 * int(upgrades["worker_speed"])
func conveyor_level() -> int: return int(upgrades["conveyor"])


func complete_project(index: int, reward: int, xp_gain: int) -> void:
	add_money(reward)
	add_xp(xp_gain)
	projects_done = maxi(projects_done, index + 1)
	project_completed.emit(index, reward, xp_gain)


# ------------------------------------------------------------------ SaveSystem
func save_game() -> void:
	if world == null or autotest and not world.get("allow_save_in_test"):
		return
	var data := {
		"version": SAVE_VERSION,
		"time": Time.get_unix_time_from_system(),
		"money": money, "xp": xp, "projects_done": projects_done,
		"current_project": current_project,
		"upgrades": upgrades, "stats": stats,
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
	money = int(d.get("money", money))
	xp = int(d.get("xp", xp))
	projects_done = int(d.get("projects_done", 0))
	current_project = int(d.get("current_project", 0))
	var up: Dictionary = d.get("upgrades", {})
	for k in up.keys():
		upgrades[k] = int(up[k])
	var st: Dictionary = d.get("stats", {})
	for k in st.keys():
		stats[k] = int(st[k])
	loaded_from_save = true
	var w: Dictionary = d.get("world", {})
	w["_elapsed"] = maxf(0.0, Time.get_unix_time_from_system() - float(d.get("time", Time.get_unix_time_from_system())))
	return w


func reset_state() -> void:
	money = 50
	xp = 0
	projects_done = 0
	current_project = 0
	upgrades = {
		"molds": 1, "cavities": 3, "yard": 0, "dry_speed": 0, "carry": 0, "cart": 0,
		"carriers": 0, "makers": 0, "worker_speed": 0, "conveyor": 0,
	}
	stats = {"bricks_made": 0, "bricks_placed": 0}
	loaded_from_save = false


func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()
