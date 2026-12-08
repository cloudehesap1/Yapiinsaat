class_name CharacterAnimationController
extends Node
## Tek merkezi animasyon denetleyicisi.
## - Hareket hızını, taşınan yükü ve etkileşim türünü izler, uygun klibi seçer.
## - Klipler arası geçişleri yumuşak karışımla (blend) yapar.
## - Etkileşim (aksiyon) animasyonları çalışırken hareket animasyonlarını kilitler,
##   yanlış zamanda başlamalarını engeller.
## - Aksiyonun "işlem anı" (commit) vardır: oyun etkisi yalnızca o anda uygulanır.
##   Oyuncu o andan önce hareket ederse aksiyon güvenle iptal edilir, etkisi olmaz.

signal action_finished(anim_name: String, completed: bool)

enum Carry { NONE, LOAD, CART }

var rig: CharacterRig
var ap: AnimationPlayer
var lib: AnimLibrary

# Girdi durumu (sahibi her karede doldurur)
var speed := 0.0            # yatay hız (m/s)
var forward_speed := 0.0    # bakış yönündeki hız (geri gitmede negatif)
var sprinting := false
var carry: int = Carry.NONE
var turning := 0.0          # -1 sol, +1 sağ, 0 yok (yerinde dönüş)

var state := "idle"          # şu an oynayan klip
var locomotion := "idle"
var action := ""             # aktif aksiyon ("" = yok)
var action_time := 0.0
var action_len := 0.0
var action_commit := 0.0
var action_committed := false
var action_cb: Callable
var action_events: Array = []   # [[zaman, Callable, tetiklendi?], ...]
var action_speed := 1.0
var _transition := ""        # start_walk / stop_walk geçici klibi
var _transition_left := 0.0
var _prev_moving := false
var history: Array[String] = []   # test için oynatılan klip geçmişi

const WALK_MAX := 2.2
const RUN_MAX := 4.4

# (önceki, sonraki) -> karışım süresi
const BLEND := {
	"idle>walk": 0.25, "walk>idle": 0.3, "walk>run": 0.3, "run>walk": 0.3, "run>idle": 0.35,
	"run>sprint": 0.25, "sprint>run": 0.3, "idle>pick_up": 0.2, "pick_up>carry_idle": 0.2,
	"pick_up>carry_walk": 0.25, "carry_idle>carry_walk": 0.25, "carry_walk>carry_idle": 0.3,
	"carry_walk>put_down": 0.2, "carry_walk>place_brick": 0.2, "pour_mud>idle": 0.3,
	"start_walk>walk": 0.18, "stop_walk>idle": 0.25,
}


func setup(r: CharacterRig) -> void:
	rig = r
	ap = r.anim_player
	lib = r.lib


func is_busy() -> bool:
	return action != ""


func _blend_for(a: String, b: String) -> float:
	var k := a + ">" + b
	if BLEND.has(k):
		return BLEND[k]
	if b in AnimLibrary.ONE_SHOTS:
		return 0.18
	return 0.22


func _play(n: String, speed_scale := 1.0) -> void:
	if ap == null:
		return
	if state != n:
		ap.play(n, _blend_for(state, n))
		state = n
		history.append(n)
		if history.size() > 400:
			history.remove_at(0)
	ap.speed_scale = speed_scale


## Aksiyon başlat. commit: işlem anı (sn). on_commit: o anda çağrılır.
## events: [[zaman, Callable], ...] görsel olaylar (ör. çamur aktarma)
func play_action(n: String, commit: float, on_commit: Callable, events: Array = [], speed_mult := 1.0) -> bool:
	if ap == null or not ap.has_animation(n):
		# Animasyon yoksa da oyun mantığı bozulmasın
		if on_commit.is_valid():
			on_commit.call()
		return true
	if action != "":
		return false
	action = n
	action_time = 0.0
	action_len = ap.get_animation(n).length
	action_commit = minf(commit, action_len)
	action_committed = false
	action_cb = on_commit
	action_events = []
	for e in events:
		action_events.append([e[0], e[1], false])
	_transition = ""
	action_speed = maxf(0.1, speed_mult)
	_play(n, action_speed)
	return true


## Hareket ile kesme. İşlem anı geçmediyse etkisiz iptal, geçtiyse kalan kısmı keser.
func interrupt() -> void:
	if action == "":
		return
	var n := action
	var done := action_committed
	action = ""
	action_events = []
	action_finished.emit(n, done)


func _process(delta: float) -> void:
	if ap == null:
		return
	if action != "":
		action_time += delta * action_speed
		for e in action_events:
			if not e[2] and action_time >= e[0]:
				e[2] = true
				var cb: Callable = e[1]
				if cb.is_valid():
					cb.call()
		if not action_committed and action_time >= action_commit:
			action_committed = true
			if action_cb.is_valid():
				action_cb.call()
		if action_time >= action_len - 0.06:
			var n := action
			action = ""
			action_finished.emit(n, true)
		else:
			return
	_update_locomotion(delta)


func _update_locomotion(delta: float) -> void:
	var moving := speed > 0.15
	var target := "idle"
	var ss := 1.0
	var ws := rig.world_scale if rig != null else 1.0
	match carry:
		Carry.CART:
			if moving:
				target = "push_cart" if forward_speed >= -0.05 else "pull_cart"
			else:
				target = "cart_idle"
		Carry.LOAD:
			if moving:
				target = "carry_walk" if speed < 2.2 else "carry_run"
			else:
				target = "carry_idle"
		_:
			if moving:
				if sprinting and speed > 3.6:
					target = "sprint"
				elif speed > WALK_MAX:
					target = "run"
				else:
					target = "walk"
			elif turning != 0.0:
				target = "turn_left" if turning < 0.0 else "turn_right"
			else:
				target = "idle"
	# Hız senkronu: basan ayağın kayma hızı = gerçek hız (ayak kayması yok)
	if lib != null and lib.ground_speed.has(target):
		var gs: float = float(lib.ground_speed[target]) * ws
		if gs > 0.001:
			ss = clampf(speed / gs, 0.35, 2.8)
			# gerçek (Mixamo) koşu kliplerinde adım temposu doğal kalsın
			if target in lib.imported:
				ss = clampf(ss, 0.7, 1.55)
	# Yürümeye başlama / durma geçiş klipleri (yalnız yüksüz)
	if carry == Carry.NONE:
		if moving and not _prev_moving and state == "idle":
			_transition = "start_walk"
			_transition_left = 0.3
		elif not moving and _prev_moving and (state == "walk" or state == "run" or state == "sprint"):
			_transition = "stop_walk"
			_transition_left = 0.38
	else:
		_transition = ""
	_prev_moving = moving
	if _transition != "":
		_transition_left -= delta
		var still_valid := (_transition == "start_walk" and moving) or (_transition == "stop_walk" and not moving)
		if _transition_left > 0.0 and still_valid:
			_play(_transition, 1.0)
			return
		_transition = ""
	locomotion = target
	_play(target, ss)
