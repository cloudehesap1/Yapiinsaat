class_name Tutorial
extends Node
## Görev zinciri. Usta Seviyesi 3'e kadar oyuncuya sırayla öğretir: önce kerpiç
## yapımının her adımı (1 kova su + 1 kova toprak + bir tutam saman → bir kalıp çamur
## → 2 kerpiç), sonra geliştirmeler, el arabası, işçiler. Her görev oyun durumundan
## izlenir (ileri atlanırsa kendiliğinden geçer) ve bir kez ödül verir.

signal step_completed(step: int, title: String)

## [başlık, akçe ödülü, TP ödülü]
const QUESTS := [
	["Kuyudan bir kova su çek", 0, 2],
	["Suyu karıştırma teknesine dök", 0, 2],
	["Bir kova toprak getir", 0, 2],
	["Bir tutam saman ekle", 0, 2],
	["Çamuru karıştır", 0, 3],
	["Çamuru kalıba dök", 0, 3],
	["Kerpiçleri kurumaya diz", 0, 3],
	["Kerpiçler kururken bir tur daha yap", 0, 5],
	["Kuru kerpiçleri eve taşı", 0, 3],
	["İlk akçeni kazan", 3, 5],
	["İlk geliştirme: Büyük Tekne al", 5, 5],
	["Duvara 10 kerpiç ör", 8, 8],
	["Kovanı büyüt: Kuyu Çıkrığı ya da Toprak Düzeneği", 6, 8],
	["Büyük Kalıplar al: kalıp başına 3 kerpiç", 10, 10],
	["El arabası al", 10, 10],
	["Duvara 40 kerpiç ör", 20, 15],
	["İlk işçini tut", 15, 15],
	["İşçine bir görev ver", 10, 10],
	["Usta Seviyesi 3'e ulaş", 30, 0],
]
## Eski arayüz kodu için (görev sayısı)
const TITLES := QUESTS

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


func count() -> int:
	return QUESTS.size()


func title() -> String:
	if not active():
		return ""
	return str(QUESTS[Game.tutorial_step][0])


func reward_text() -> String:
	if not active():
		return ""
	var q: Array = QUESTS[Game.tutorial_step]
	var parts: Array[String] = []
	if int(q[1]) > 0:
		parts.append("+%d akçe" % int(q[1]))
	if int(q[2]) > 0:
		parts.append("+%d TP" % int(q[2]))
	return "  ·  ".join(parts)


## Görev geliştirme ekranında mı yapılır (arayüz "Geliştir" düğmesini parlatır)
func wants_shop() -> bool:
	return active() and Game.tutorial_step in [10, 12, 13, 14, 16, 17]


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


func _carrying(k: int) -> bool:
	return _p().inv.kind == k


## Yapım zincirinde sıradaki istasyon (görev ilerledikten sonra da kullanılır)
func _chain_target() -> Interactable:
	var p := _p()
	var tr := _trough()
	var site := _site()
	if p.cart != null:
		return site.delivery if p.cart.load_count > 0 and site != null else _yard()
	match p.inv.kind:
		BrickInventory.Kind.WATER, BrickInventory.Kind.SOIL, BrickInventory.Kind.STRAW:
			return tr
		BrickInventory.Kind.MUD:
			return _mold_state_any([MoldStation.S.EMPTY])
		BrickInventory.Kind.WET:
			return _yard()
		BrickInventory.Kind.DRY:
			return site.delivery if site != null else null
	var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
	if m != null:
		return m
	if _yard().dry_count() > 0:
		return _yard()
	if tr.mud > 0 or tr.can_mix():
		return tr
	if tr.water <= 0:
		return world.get("well")
	if tr.soil <= 0:
		return world.get("soil_pile")
	if tr.straw <= 0:
		return world.get("straw_pile")
	return tr


## İkinci tur: kuruma beklenirken üretim zincirinin sıradaki adımı (kuru kerpiçlere bakmaz)
func _round_target() -> Interactable:
	var p := _p()
	var tr := _trough()
	match p.inv.kind:
		BrickInventory.Kind.WATER, BrickInventory.Kind.SOIL, BrickInventory.Kind.STRAW:
			return tr
		BrickInventory.Kind.MUD:
			return _mold_state_any([MoldStation.S.EMPTY])
		BrickInventory.Kind.WET:
			return _yard()
	var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
	if m != null:
		return m
	if tr.mud > 0 or tr.can_mix():
		return tr
	if tr.water <= 0:
		return world.get("well")
	if tr.soil <= 0:
		return world.get("soil_pile")
	return world.get("straw_pile")


func _round_desc() -> String:
	var p := _p()
	var tr := _trough()
	var nd := _yard().next_dry_in()
	var wait := (" İlk kerpiçler: %d sn." % int(ceil(nd))) if nd < INF else ""
	match p.inv.kind:
		BrickInventory.Kind.WATER, BrickInventory.Kind.SOIL, BrickInventory.Kind.STRAW:
			return "Tekneye dök." + wait
		BrickInventory.Kind.MUD:
			return "Çamuru kalıba dök." + wait
		BrickInventory.Kind.WET:
			return "Yaş kerpiçleri rafa diz." + wait
	if _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null:
		return "Kalıbı doldur, kaldır." + wait
	if tr.mud > 0:
		return "Tekneden çamur al." + wait
	if tr.can_mix():
		return "Çamuru karıştır." + wait
	if tr.water <= 0:
		return "Kuyudan su çek." + wait
	if tr.soil <= 0:
		return "Bir kova toprak getir." + wait
	return "Bir tutam saman ekle." + wait


## Görev kartındaki tek satırlık yönlendirme
func desc() -> String:
	if not active():
		return ""
	var p := _p()
	var tr := _trough()
	match Game.tutorial_step:
		0:
			return "Kuyuya git ve ‘Su Çek’e dokun."
		1:
			return "Kovadaki suyu tekneye dök."
		2:
			return "Kovayı toprağa döktür." if _carrying(BrickInventory.Kind.SOIL) else "Toprak yığınından kovayla toprak al."
		3:
			return "Samanı tekneye ekle." if _carrying(BrickInventory.Kind.STRAW) else "Saman yığınından bir tutam al."
		4:
			return "1 su + 1 toprak + 1 saman = bir kalıp çamur. ‘Karıştır’a dokun."
		5:
			if _carrying(BrickInventory.Kind.MUD):
				return "Çamuru boş kalıba dök."
			return "Tekneden kovayla çamur al."
		6:
			if _carrying(BrickInventory.Kind.WET):
				return "Yaş kerpiçleri kurutma rafına diz."
			if _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED]) != null:
				return "Kalıbı doldur ve kaldır: 2 kerpiç çıkar."
			return "Kalıptaki yaş kerpiçleri al."
		7:
			return _round_desc()
		8:
			if _carrying(BrickInventory.Kind.DRY):
				return "Evin önündeki teslim alanına götür."
			var nd := _yard().next_dry_in()
			if _yard().dry_count() <= 0 and nd < INF:
				return "Kerpiçler kuruyor (%d sn), az kaldı." % int(ceil(nd))
			return "Kuruyan kerpiçleri raftan topla."
		9:
			return "‘Teslim Et’e dokun: duvara oturan her kerpiç 1 akçe."
		10:
			return "Parlayan ‘Geliştir’e dokun → Üretim → Büyük Tekne: bir karıştırmada 2 kalıplık çamur."
		11:
			return "Yapım zincirini tekrarla, kerpiçleri eve taşı. (%d / 10)" % mini(int(Game.stats.get("bricks_placed", 0)), 10)
		12:
			return "Geliştir → Üretim: büyük tekneyi tek seferde doldurmak için kovanı büyüt."
		13:
			return "Geliştir → Üretim → Büyük Kalıplar."
		14:
			return "Geliştir → Taşıma → El Arabası: tek seferde çok kerpiç."
		15:
			return "Duvarları yükselt. (%d / 40)" % mini(int(Game.stats.get("bricks_placed", 0)), 40)
		16:
			return "Geliştir → İşçiler: bir yardımcı tut."
		17:
			return "Geliştir → İşçiler: ‹ › ile görev seç (su, toprak, kalıp…)."
		18:
			return "Çalışmaya devam et: her iş tecrübe (TP) kazandırır."
	return ""


## Okun ve hedef halkasının gösterdiği istasyon (geliştirme görevlerinde yok)
func target_node() -> Interactable:
	if not active():
		return null
	var p := _p()
	var site := _site()
	match Game.tutorial_step:
		0:
			return _trough() if _carrying(BrickInventory.Kind.WATER) else world.get("well")
		1:
			return _trough() if _carrying(BrickInventory.Kind.WATER) else world.get("well")
		2:
			return _trough() if _carrying(BrickInventory.Kind.SOIL) else world.get("soil_pile")
		3:
			return _trough() if _carrying(BrickInventory.Kind.STRAW) else world.get("straw_pile")
		4:
			return _trough()
		5:
			if _carrying(BrickInventory.Kind.MUD):
				return _mold_state_any([MoldStation.S.EMPTY])
			var m0 := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED])
			return m0 if m0 != null else _trough()
		6:
			if _carrying(BrickInventory.Kind.WET):
				return _yard()
			var m := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED])
			return m if m != null else _yard()
		7:
			return _round_target()
		8, 9:
			if _carrying(BrickInventory.Kind.DRY) or p.cart != null:
				return site.delivery if site != null else null
			return _yard()
		10, 11, 12, 13, 14, 15, 16, 17, 18:
			return _chain_target()
	return null


## Kısa yönlendirme (ekranın üstünde birkaç saniye görünür)
func bubble() -> String:
	if not active():
		return ""
	var p := _p()
	var node := target_node()
	if node != null and p.current_target == node and p.current_action.get("enabled", false) and not p.anim.is_busy():
		return str(p.current_action.get("label", ""))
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
	var placed := int(Game.stats.get("bricks_placed", 0))
	var delivered := (site.delivered[0] + site.delivered[1]) if site != null else 0
	var yard_n := yard.count_state(DryingYard.Slot.DRYING) + yard.count_state(DryingYard.Slot.DRY) + yard.count_state(DryingYard.Slot.RESERVED)
	var molds_busy := _mold_state_any([MoldStation.S.POURED, MoldStation.S.FILLED, MoldStation.S.DEMOLDED]) != null
	var bricks_later := molds_busy or yard_n > 0 or placed > 0 or delivered > 0 or k == BrickInventory.Kind.WET or k == BrickInventory.Kind.DRY
	var mud_later := tr.mud > 0 or k == BrickInventory.Kind.MUD or bricks_later
	var any_skill := 0
	for sd in Game.SKILLS:
		any_skill += Game.skill(sd["id"])
	var made := int(Game.stats.get("bricks_made", 0))
	match s:
		0:
			return k == BrickInventory.Kind.WATER or tr.water > 0 or mud_later
		1:
			return tr.water > 0 or mud_later
		2:
			return tr.soil > 0 or mud_later
		3:
			return tr.straw > 0 or mud_later
		4:
			return mud_later
		5:
			return bricks_later
		6:
			return yard_n > 0 or k == BrickInventory.Kind.DRY or delivered > 0 or placed > 0
		7:
			# ikinci kalıp çıktı (ilk tur 2 kerpiç + ikinci tur) ya da zaten eve taşınmaya başlandı
			return made >= 2 * Game.cavities() or delivered > 0 or placed > 0
		8:
			return delivered > 0 or placed > 0
		9:
			return Game.money >= 1 or placed > 0
		10:
			return Game.skill("tekne") > 0
		11:
			return placed >= 10
		12:
			return Game.skill("kuyu") > 0 or Game.skill("toprak") > 0
		13:
			return Game.skill("coklu_kalip") > 0
		14:
			return Game.skill("el_arabasi") > 0
		15:
			return placed >= 40
		16:
			return Game.workers.size() > 0
		17:
			for w in Game.workers:
				if str((w as Dictionary).get("task", "")) != "":
					return true
			return false
		18:
			return Game.level() >= 3
	return true


func _process(delta: float) -> void:
	if not active() or not world.get("playing"):
		return
	_t += delta
	var s := Game.tutorial_step
	if _t > 0.6 and _done(s):
		var q: Array = QUESTS[s]
		Game.tutorial_step += 1
		_t = 0.0
		if int(q[1]) > 0:
			Game.add_money(int(q[1]))
		if int(q[2]) > 0:
			Game.add_xp(int(q[2]))
		step_completed.emit(s, str(q[0]))
		Sfx.play("task", null, -4.0, 0.0)
		if active():
			_guide()
		else:
			Game.toast.emit("Tüm görevler tamam — artık gerçek bir kerpiç ustasısın!")
		Game.save_game()
	# Yanlış yöne uzun süre gidilirse yardım
	_help_t += delta
	var tg := target()
	if tg != Vector3.INF and _help_t > 8.0:
		_help_t = 0.0
		var d := (world.get("player") as Node3D).global_position.distance_to(tg)
		if d > 30.0:
			Game.toast.emit("Hedef uzakta: yerdeki oku takip et")


## Öğretici oyuncuyu zorlamaz: kamerayı çevirmez, yalnızca yerdeki ok ve ekrandaki işaret yön gösterir
func _guide() -> void:
	pass
