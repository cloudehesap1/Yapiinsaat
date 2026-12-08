class_name Tutorial
extends Node
## Kısa eğitim: 7 adım. Oyuncunun hareketini kısıtlamaz; her adım oyun durumundan
## izlenir (ileri atlanırsa sonraki adımlar da kendiliğinden geçer). Her adımda yalnızca
## gerekli tek bilgi gösterilir; hedef yerdeki ok ve ekrandaki işaretle gösterilir.

signal step_completed(step: int, title: String)

const TITLES := [
	"Kovayı al",
	"Kuyudan su çek",
	"Çamur hazırla",
	"Kerpiç üret",
	"Kerpiçleri kurut",
	"Kerpiçleri eve taşı",
	"Yerleştir ve akçe kazan",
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


func _trough() -> MixTrough:
	return world.get("mud_pit")


func _mud_stage_target() -> Interactable:
	var p := _p()
	var tr := _trough()
	var k := p.inv.kind
	if k == BrickInventory.Kind.SOIL or k == BrickInventory.Kind.WATER or k == BrickInventory.Kind.STRAW:
		return tr
	if tr.mud > 0 or tr.can_mix():
		return tr
	if tr.soil <= 0:
		return world.get("soil_pile")
	if tr.straw <= 0:
		return world.get("straw_pile")
	if tr.water <= 0:
		return world.get("well")
	return tr


func _brick_stage_target() -> Interactable:
	var p := _p()
	if p.inv.kind == BrickInventory.Kind.MUD:
		return _mold_state_any([MoldStation.S.EMPTY])
	if p.inv.kind == BrickInventory.Kind.WET:
		return _yard()
	var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
	if m != null:
		return m
	return _trough()


## Kart üzerindeki tek satırlık yönlendirme
func desc() -> String:
	if not active():
		return ""
	var p := _p()
	var tr := _trough()
	match Game.tutorial_step:
		0:
			return "Kuyunun yanındaki direkte asılı kovayı al."
		1:
			if p.inv.kind == BrickInventory.Kind.WATER:
				return "Suyu karıştırma teknesine dök."
			return "Kuyuya git ve ‘Su Çek’e bas."
		2:
			var n := _mud_stage_target()
			if n == tr and tr.can_mix():
				return "Tekne hazır: ‘Karıştır’a bas."
			if n == tr:
				return "Taşıdığını tekneye ekle."
			if n == world.get("soil_pile"):
				return "Toprak yığınından kovayla toprak al."
			if n == world.get("straw_pile"):
				return "Saman al ve tekneye ekle."
			return "Kuyudan biraz daha su çek."
		3:
			if p.inv.kind == BrickInventory.Kind.MUD:
				return "Çamuru boş kalıba dök."
			var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED])
			if m != null:
				return "Kalıbı doldur ve kaldır."
			return "Tekneden kovayla çamur al."
		4:
			if p.inv.kind == BrickInventory.Kind.WET:
				return "Yaş kerpiçleri kurutma alanına diz."
			if _mold_state_any([MoldStation.S.DEMOLDED]) != null:
				return "Kalıptaki yaş kerpiçleri al."
			if _yard().dry_count() > 0:
				return "Kuruyan kerpiçleri topla."
			var nd := _yard().next_dry_in()
			if nd < INF:
				return "Kerpiçler kuruyor (%d sn). Bu arada yeni çamur hazırlayabilirsin." % int(ceil(nd))
			return "Kerpiçleri kurutma alanından topla."
		5:
			return "Kuru kerpiçleri evin önündeki teslim alanına götür."
		6:
			return "‘Teslim Et’e bas: her yerleşen kerpiç 1 akçe."
	return ""


## Okun ve baloncuğun ilgilendiği istasyon
func target_node() -> Interactable:
	if not active():
		return null
	var p := _p()
	var site := _site()
	match Game.tutorial_step:
		0:
			return world.get("bucket_hook")
		1:
			if p.inv.kind == BrickInventory.Kind.WATER:
				return _trough()
			return world.get("well")
		2:
			return _mud_stage_target()
		3:
			return _brick_stage_target()
		4:
			if p.inv.kind == BrickInventory.Kind.WET:
				return _yard()
			var m := _mold_state_any([MoldStation.S.DEMOLDED])
			if m != null:
				return m
			return _yard()
		5, 6:
			return site.delivery if site != null else null
	return null


## Baloncuk: ustanın kısa söylemi (birkaç kelime) — arayüz yalnızca kısa süre gösterir
func bubble() -> String:
	if not active():
		return ""
	var p := _p()
	var node := target_node()
	if node != null and p.current_target == node and p.current_action.get("enabled", false) and not p.anim.is_busy():
		return str(p.current_action.get("label", ""))
	if p.anim.is_busy():
		return ""
	match Game.tutorial_step:
		0:
			return "Önce kovamı alayım"
		1:
			return "Tekneye su lazım" if p.inv.kind != BrickInventory.Kind.WATER else "Suyu tekneye dökeyim"
		2:
			var n := _mud_stage_target()
			if n == world.get("soil_pile"):
				return "Biraz toprak"
			if n == world.get("straw_pile"):
				return "Saman da gerek"
			if n == world.get("well"):
				return "Su azaldı"
			return "Karıştırma zamanı"
		3:
			return "Kalıba dökelim"
		4:
			if _yard().dry_count() > 0:
				return "Kurumuşlar!"
			return "Güneşte kurusun"
		5:
			return "Eve taşıyalım"
		6:
			return "İlk kerpiçler!"
	return ""


func target() -> Vector3:
	var n := target_node()
	return n.global_position if n != null else Vector3.INF


func _done(s: int) -> bool:
	var p := _p()
	var site := _site()
	var yard := _yard()
	var tr := _trough()
	var k := p.inv.kind
	var placed := site.placed if site != null else 0
	var delivered := (site.delivered[0] + site.delivered[1]) if site != null else 0
	var yard_n := yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY) + yard.count_state(DryingYard.Slot.RESERVED)
	var molds_busy := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null
	var later := molds_busy or yard_n > 0 or placed > 0 or k == BrickInventory.Kind.WET or k == BrickInventory.Kind.DRY
	match s:
		0:
			return Game.has_bucket
		1:
			return tr.water > 0 or tr.mud > 0 or k == BrickInventory.Kind.MUD or later
		2:
			return tr.mud > 0 or k == BrickInventory.Kind.MUD or later
		3:
			return _mold_state_any([MoldStation.S.DEMOLDED]) != null or k == BrickInventory.Kind.WET or yard_n > 0 or placed > 0
		4:
			return k == BrickInventory.Kind.DRY or (p.cart != null and p.cart.load_count > 0) or delivered > 0
		5:
			return (site != null and site.delivery.in_range(p.global_position)) or delivered > 0
		6:
			return Game.money >= 1 and _t > 2.0
	return false


func _process(delta: float) -> void:
	if not active() or not world.get("playing"):
		return
	_t += delta
	var s := Game.tutorial_step
	if s == 6 and Game.money < 1:
		_t = 0.0
	if _done(s):
		var t: String = TITLES[s]
		Game.tutorial_step += 1
		_t = 0.0
		step_completed.emit(s, t)
		Sfx.play("task", null, -4.0, 0.0)
		if active():
			_guide()
		else:
			Game.toast.emit("İlk adımlar tamam — şimdi evi bitir, usta!")
		Game.save_game()
	# Yanlış yöne uzun süre gidilirse yardım
	_help_t += delta
	var tg := target()
	if tg != Vector3.INF and _help_t > 8.0:
		_help_t = 0.0
		var d := (world.get("player") as Node3D).global_position.distance_to(tg)
		if d > 30.0:
			Game.toast.emit("Hedef uzakta: yerdeki oku takip et")


func _guide() -> void:
	var tg := target()
	if tg != Vector3.INF:
		_p().guide_camera(tg)
