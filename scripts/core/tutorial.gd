class_name Tutorial
extends Node
## Aşamalı eğitim: 8 görev. Oyuncunun hareketini kısıtlamaz; her görev oyun
## durumundan izlenir (ileri atlanırsa sonraki görevler de kendiliğinden geçer).
## Görev değişince kamera yumuşakça hedefe döner, hedef halka ve okla vurgulanır.

signal step_completed(step: int, title: String)

const TITLES := [
	"İlk malzemeni topla",
	"Kalıbı doldur",
	"İlk tuğlalarını üret",
	"Kururken yeni tuğla yap",
	"Tuğlalarını topla",
	"İnşaat alanına git",
	"İlk tuğlanı yerleştir",
	"İlk akçeni kazan",
]

var world: Node
var _started := false
var _t := 0.0
var _skills_opened := false
var _help_t := 0.0


func begin() -> void:
	_started = true
	_t = 0.0
	if active():
		_guide()


func active() -> bool:
	return _started and Game.tutorial_step < Game.TUTORIAL_DONE


func step() -> int:
	return Game.tutorial_step


func title() -> String:
	if not active():
		return ""
	return TITLES[Game.tutorial_step]


func notify_skills_opened() -> void:
	_skills_opened = true


func _p() -> PlayerController:
	return world.get("player")


func _site() -> ConstructionSite:
	return world.call("active_site")


func _mold_state_any(states: Array) -> MoldStation:
	for m in world.get("molds"):
		var ms := m as MoldStation
		if ms.visible and ms.state in states:
			return ms
	return null


func _yard() -> DryingYard:
	return world.get("yard")


func desc() -> String:
	if not active():
		return ""
	var p := _p()
	var site := _site()
	match Game.tutorial_step:
		0:
			return "Çamur Haznesi'ne git ve büyük butondaki ‘Çamur Al’a bas."
		1:
			if _mold_state_any([MoldStation.S.POURED]) != null:
				return "Çamuru kalıba bastırıp düzle: ‘Kalıbı Doldur’."
			return "Elindeki çamuru ahşap kalıba götür: ‘Kalıba Dök’."
		2:
			if p.inv.kind == BrickInventory.Kind.WET:
				return "Yaş tuğlaları Kurutma Alanı'na götür: ‘Kurumaya Diz’."
			if _mold_state_any([MoldStation.S.DEMOLDED]) != null:
				return "Kalıptan çıkan yaş tuğlaları al."
			if _mold_state_any([MoldStation.S.FILLED]) != null:
				return "Kalıbı kaldır, tuğlalar ortaya çıksın: ‘Kalıbı Kaldır’."
			return "Kalıbı tamamla ve yaş tuğlaları kurutmaya diz."
		3:
			var n3 := _yard().next_dry_in()
			var tail := (" (kurumaya %d sn)" % int(ceil(n3))) if n3 < INF else ""
			if p.inv.kind == BrickInventory.Kind.MUD:
				return "Çamuru boş kalıba dök. Usta, tuğlalar kururken üretmeye devam eder%s." % tail
			return "Tuğlalar kururken boş bekleme: Çamur Haznesi'ne dön, yeni çamur al ve kalıba dök%s." % tail
		4:
			var n := _yard().next_dry_in()
			if _yard().dry_count() > 0:
				return "Tuğlalar kurudu! Kurutma alanında ‘Kuru Tuğla Topla’ya bas."
			if n < INF:
				return "Tuğlalar güneşte kuruyor… %d sn. Kalıptaki yeni tuğlaları da kurutmaya dizebilirsin." % int(ceil(n))
			return "Kuruyan tuğlaları kurutma alanından topla."
		5:
			if site != null:
				return "Kuru tuğlaları %s şantiyesindeki TESLİM halkasına götür." % site.bp.title
			return "İnşaat alanına git."
		6:
			return "TESLİM alanında ‘Teslim Et’e bas — tuğlalar plandaki yerlerine kendiliğinden dizilir."
		7:
			return "Yerleşen her tuğla 1 akçe kazandırır. Akçeni ‘Yetenekler’de ustalığını geliştirmek için harca."
	return ""


## Okun ve baloncuğun ilgilendiği istasyon
func target_node() -> Interactable:
	if not active():
		return null
	var p := _p()
	var site := _site()
	match Game.tutorial_step:
		0:
			return world.get("mud_pit")
		1, 2:
			if p.inv.kind == BrickInventory.Kind.WET:
				return _yard()
			var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
			if m == null:
				m = _mold_state_any([MoldStation.S.EMPTY])
			return m
		3:
			if p.inv.kind == BrickInventory.Kind.MUD:
				var em := _mold_state_any([MoldStation.S.EMPTY])
				return em
			return world.get("mud_pit")
		4:
			return _yard()
		5, 6:
			return site.delivery if site != null else null
	return null


## Baloncuk: ustanın kısa söylemi (birkaç kelime)
func bubble() -> String:
	if not active():
		return ""
	var p := _p()
	var node := target_node()
	# Hedefin yanındaysa ve yapılabilecek iş varsa: hangi butona basacağını söyle
	if node != null and p.current_target == node and p.current_action.get("enabled", false) and not p.anim.is_busy():
		return "Büyük butona bas: %s" % str(p.current_action.get("label", ""))
	if p.anim.is_busy():
		return ""
	var site := _site()
	match Game.tutorial_step:
		0:
			return "Çamur haznesine git"
		1:
			if _mold_state_any([MoldStation.S.POURED]) != null:
				return "Kalıba git, çamuru bastır"
			return "Çamuru kalıba götür"
		2:
			if p.inv.kind == BrickInventory.Kind.WET:
				return "Tuğlaları kurutma alanına taşı"
			if _mold_state_any([MoldStation.S.DEMOLDED]) != null:
				return "Yaş tuğlaları al"
			return "Kalıba git, kalıbı kaldır"
		3:
			if p.inv.kind == BrickInventory.Kind.MUD:
				return "Çamuru boş kalıba dök"
			return "Kururken boş durma: yeni çamur al"
		4:
			if _yard().dry_count() > 0:
				return "Kuru tuğlaları topla"
			var n := _yard().next_dry_in()
			if n < INF:
				return "Tuğlalar kuruyor… %d sn" % int(ceil(n))
			return "Kurutma alanına git"
		5:
			return "Tuğlaları şantiyeye taşı"
		6:
			return "TESLİM halkasına git"
		7:
			return "Akçe kazandın! Yetenekler'e bak"
	return ""


func target() -> Vector3:
	if not active():
		return Vector3.INF
	var p := _p()
	var site := _site()
	match Game.tutorial_step:
		0:
			return (world.get("mud_pit") as Node3D).global_position
		1, 2:
			if p.inv.kind == BrickInventory.Kind.WET:
				return _yard().global_position
			var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
			if m == null:
				m = _mold_state_any([MoldStation.S.EMPTY])
			return m.global_position if m != null else Vector3.INF
		3:
			var tn := target_node()
			return tn.global_position if tn != null else Vector3.INF
		4:
			return _yard().global_position
		5, 6:
			return site.delivery.global_position if site != null else Vector3.INF
	return Vector3.INF


func _done(s: int) -> bool:
	var p := _p()
	var site := _site()
	var yard := _yard()
	var k := p.inv.kind
	var placed := site.placed if site != null else 0
	var delivered := (site.delivered[0] + site.delivered[1]) if site != null else 0
	var yard_n := yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY) + yard.count_state(DryingYard.Slot.RESERVED)
	match s:
		0:
			return k != BrickInventory.Kind.NONE or _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null or yard_n > 0 or placed > 0
		1:
			return _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null or k == BrickInventory.Kind.WET or k == BrickInventory.Kind.DRY or yard_n > 0 or placed > 0
		2:
			return yard_n > 0 or k == BrickInventory.Kind.DRY or placed > 0
		3:
			# ilk tuğlalar kururken kalıp yeniden dolduruldu mu?
			return _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null
		4:
			return k == BrickInventory.Kind.DRY or (p.cart != null and p.cart.load_count > 0) or delivered > 0
		5:
			return (site != null and site.delivery.in_range(p.global_position)) or delivered > 0
		6:
			return placed > 0
		7:
			return Game.money >= 1 and (_skills_opened or _t > 20.0)
	return false


func _process(delta: float) -> void:
	if not active() or not world.get("playing"):
		return
	_t += delta
	var s := Game.tutorial_step
	if _done(s):
		var t: String = TITLES[s]
		Game.tutorial_step += 1
		_t = 0.0
		step_completed.emit(s, t)
		Sfx.play("task", null, -4.0, 0.0)
		if active():
			_guide()
		else:
			Game.toast.emit("Eğitim tamamlandı — artık şantiye senin, usta!")
		Game.save_game()
	# Yanlış yöne uzun süre gidilirse yardım
	_help_t += delta
	var tg := target()
	if tg != Vector3.INF and _help_t > 8.0:
		_help_t = 0.0
		var d := (world.get("player") as Node3D).global_position.distance_to(tg)
		if d > 30.0:
			Game.toast.emit("Hedef uzakta: sarı oku ve halkayı takip et")


func _guide() -> void:
	var tg := target()
	if tg != Vector3.INF:
		_p().guide_camera(tg)
