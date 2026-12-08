extends Node
## Autoload "Sfx": tüm sesler kodla sentezlenir (dış ses dosyası/servis yok).

const RATE := 22050
var streams := {}
var pool: Array[AudioStreamPlayer3D] = []
var pool2d: Array[AudioStreamPlayer] = []
var ambient: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var muted := false


func _ready() -> void:
	_rng.seed = 7
	if DisplayServer.get_name() == "headless":
		muted = true
	streams["squelch"] = _make(0.42, _squelch)
	streams["pour"] = _make(0.9, _pour)
	streams["wood"] = _make(0.28, _wood)
	streams["pop"] = _make(0.22, _pop)
	streams["brick_down"] = _make(0.2, _brick_down)
	streams["brick_place"] = _make(0.18, _brick_place)
	streams["clack"] = _make(0.14, _clack)
	streams["step"] = _make(0.09, _step)
	streams["coin"] = _make(0.4, _coin)
	streams["complete"] = _make(1.6, _complete)
	streams["click"] = _make(0.05, _click)
	streams["machine"] = _make(1.0, _machine, true)
	streams["wind"] = _make(3.0, _wind, true)
	streams["splat"] = _make(0.3, _splat)
	streams["cart"] = _make(0.6, _cart, true)
	streams["tick"] = _make(0.12, _tick)
	streams["task"] = _make(0.9, _task)
	streams["bucket"] = _make(0.35, _bucket)
	streams["water_draw"] = _make(1.9, _water_draw)
	streams["soil"] = _make(0.4, _soil)
	streams["straw"] = _make(0.45, _straw)
	streams["mix_done"] = _make(0.5, _mix_done)
	streams["roller"] = _make(2.0, _roller, true)
	streams["creak"] = _make(2.4, _creak, true)
	streams["buy"] = _make(0.55, _buy)
	streams["birds"] = _make(7.0, _birds, true)
	for i in range(10):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 45.0
		add_child(p)
		pool.append(p)
	for i in range(4):
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		pool2d.append(p2)
	ambient = AudioStreamPlayer.new()
	ambient.stream = streams["wind"]
	ambient.volume_db = -22.0
	add_child(ambient)
	ambient2 = AudioStreamPlayer.new()
	ambient2.stream = streams["birds"]
	ambient2.volume_db = -24.0
	add_child(ambient2)
	if not muted:
		ambient.play()
		ambient2.play()


var ambient2: AudioStreamPlayer


func play(id: String, pos = null, vol := 0.0, pitch_var := 0.08) -> void:
	if muted or not streams.has(id):
		return
	var pitch := 1.0 + _rng.randf_range(-pitch_var, pitch_var)
	if pos is Vector3:
		for p in pool:
			if not p.playing:
				p.stream = streams[id]
				p.global_position = pos
				p.volume_db = vol
				p.pitch_scale = pitch
				p.play()
				return
	else:
		for p in pool2d:
			if not p.playing:
				p.stream = streams[id]
				p.volume_db = vol
				p.pitch_scale = pitch
				p.play()
				return


func _make(seconds: float, gen: Callable, loop := false) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / RATE
		var v: float = gen.call(t, seconds)
		if loop:
			# uçları yumuşak bağla
			var fade := minf(1.0, minf(t, seconds - t) / 0.05)
			v *= lerpf(0.6, 1.0, fade)
		var s := clampi(int(clampf(v, -1.0, 1.0) * 32000.0), -32768, 32767)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = maxi(1, n - 4)
	return w


# ---- gürültü yardımcıları (deterministik)
var _lp := 0.0
var _lp2 := 0.0
func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _lowpass(x: float, a: float) -> float:
	_lp += (x - _lp) * a
	return _lp


func _lowpass2(x: float, a: float) -> float:
	_lp2 += (x - _lp2) * a
	return _lp2


func _squelch(t: float, d: float) -> float:
	var env := exp(-t * 7.0) * minf(1.0, t * 60.0)
	var f := 180.0 - t * 220.0
	var wob := sin(TAU * 13.0 * t) * 0.5 + 0.5
	return (_lowpass(_noise(), 0.08) * 1.8 + sin(TAU * f * t) * 0.35 * wob) * env * 0.9


func _pour(t: float, d: float) -> float:
	var env := minf(1.0, t * 8.0) * minf(1.0, (d - t) * 4.0)
	var bub := sin(TAU * (90.0 + 40.0 * sin(t * 23.0)) * t) * 0.25
	return (_lowpass(_noise(), 0.12) * 1.3 + bub) * env * 0.6


func _wood(t: float, d: float) -> float:
	var env := exp(-t * 22.0)
	return (sin(TAU * 140.0 * t) * 0.7 + sin(TAU * 310.0 * t) * 0.3 + _lowpass(_noise(), 0.4) * 0.5 * exp(-t * 60.0)) * env


func _pop(t: float, d: float) -> float:
	var env := exp(-t * 18.0)
	return (sin(TAU * (240.0 - t * 400.0) * t) * 0.6 + _lowpass(_noise(), 0.2) * 0.6) * env


func _brick_down(t: float, d: float) -> float:
	var env := exp(-t * 30.0)
	return (sin(TAU * 95.0 * t) * 0.8 + _lowpass(_noise(), 0.35) * 0.7) * env


func _brick_place(t: float, d: float) -> float:
	var env := exp(-t * 34.0)
	return (sin(TAU * 180.0 * t) * 0.4 + sin(TAU * 420.0 * t) * 0.2 + _lowpass(_noise(), 0.6) * 0.6) * env


func _clack(t: float, d: float) -> float:
	var env := exp(-t * 55.0)
	return (sin(TAU * 900.0 * t) * 0.3 + _lowpass2(_noise(), 0.7) * 0.8) * env


func _step(t: float, d: float) -> float:
	return _lowpass(_noise(), 0.25) * exp(-t * 45.0) * 0.6


func _coin(t: float, d: float) -> float:
	var f := 1320.0 if t < 0.08 else 1760.0
	return sin(TAU * f * t) * exp(-t * 9.0) * 0.45


func _complete(t: float, d: float) -> float:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var v := 0.0
	for i in range(4):
		var st := i * 0.16
		if t >= st:
			var tt := t - st
			v += (sin(TAU * notes[i] * tt) + 0.3 * sin(TAU * notes[i] * 2.0 * tt)) * exp(-tt * 2.6) * 0.22
	return v


func _click(t: float, d: float) -> float:
	return sin(TAU * 1200.0 * t) * exp(-t * 120.0) * 0.4


func _machine(t: float, d: float) -> float:
	var hum := sin(TAU * 55.0 * t) * 0.25 + sin(TAU * 110.0 * t) * 0.1
	var tick := 0.4 * exp(-fmod(t, 0.25) * 40.0) * _noise()
	return (hum + tick) * 0.5


func _wind(t: float, d: float) -> float:
	var g := 0.5 + 0.5 * sin(TAU * t / d)
	return _lowpass(_noise(), 0.02 + 0.02 * g) * (0.6 + 0.4 * g) * 2.0


func _splat(t: float, d: float) -> float:
	return _lowpass(_noise(), 0.15) * exp(-t * 14.0) * 1.5


func _tick(t: float, d: float) -> float:
	return (sin(TAU * 2093.0 * t) * 0.5 + sin(TAU * 3136.0 * t) * 0.25) * exp(-t * 38.0) * 0.35


func _task(t: float, d: float) -> float:
	var v := 0.0
	var notes := [392.0, 523.25, 659.25]
	for i in range(3):
		var st := i * 0.11
		if t >= st:
			var tt := t - st
			v += sin(TAU * notes[i] * tt) * exp(-tt * 4.0) * 0.2
	return v


func _cart(t: float, d: float) -> float:
	var squeak := sin(TAU * (700.0 + 80.0 * sin(TAU * 1.67 * t)) * t) * 0.05 * (0.5 + 0.5 * sin(TAU * 1.67 * t))
	return _lowpass(_noise(), 0.1) * 0.35 + squeak


# ---- Orta Çağ üretim sesleri
func _bucket(t: float, d: float) -> float:
	# ahşap kova + demir sap tıkırtısı
	var env := exp(-t * 16.0)
	return (sin(TAU * 210.0 * t) * 0.5 + sin(TAU * 1340.0 * t) * 0.12 * exp(-t * 30.0) + _lowpass(_noise(), 0.3) * 0.4) * env


func _water_draw(t: float, d: float) -> float:
	# ipin gıcırtısı + kovadan dökülen su
	var creak := sin(TAU * (380.0 + 60.0 * sin(TAU * 2.2 * t)) * t) * 0.07 * (0.5 + 0.5 * sin(TAU * 2.2 * t))
	var drip := _lowpass2(_noise(), 0.12) * 0.5 * smoothstep(1.2, 1.6, t) * minf(1.0, (d - t) * 4.0)
	return creak * minf(1.0, t * 6.0) + drip


func _soil(t: float, d: float) -> float:
	var env := minf(1.0, t * 30.0) * exp(-t * 7.0)
	return _lowpass(_noise(), 0.22) * env * 1.3


func _straw(t: float, d: float) -> float:
	var env := minf(1.0, t * 20.0) * exp(-t * 6.0)
	var crackle := _noise() * (1.0 if fmod(t * 70.0, 1.0) < 0.3 else 0.25)
	return crackle * env * 0.35


func _mix_done(t: float, d: float) -> float:
	var env := exp(-t * 6.0) * minf(1.0, t * 40.0)
	return (_lowpass(_noise(), 0.07) * 1.6 + sin(TAU * 120.0 * t) * 0.2) * env


func _roller(t: float, d: float) -> float:
	# dönen kütüklerin hafif uğultusu ve tık tık geçişleri
	var rumble := _lowpass(_noise(), 0.03) * 0.8
	var knock := 0.35 * exp(-fmod(t, 0.34) * 30.0) * _lowpass2(_noise(), 0.5)
	return (rumble + knock) * 0.55


func _creak(t: float, d: float) -> float:
	var ph := fmod(t, 1.2) / 1.2
	var squeak := sin(TAU * (300.0 + 120.0 * ph) * t) * 0.06 * smoothstep(0.0, 0.2, ph) * (1.0 - smoothstep(0.35, 0.6, ph))
	return squeak + _lowpass(_noise(), 0.02) * 0.35


func _buy(t: float, d: float) -> float:
	var v := 0.0
	var notes := [1046.5, 1318.5, 1568.0]
	for i in range(3):
		var st := i * 0.07
		if t >= st:
			var tt := t - st
			v += sin(TAU * notes[i] * tt) * exp(-tt * 9.0) * 0.18
	return v + sin(TAU * 1760.0 * t) * exp(-t * 14.0) * 0.08


func _birds(t: float, d: float) -> float:
	# seyrek kuş cıvıltıları (ortam)
	var v := 0.0
	var calls := [0.6, 0.78, 2.3, 2.42, 2.54, 4.1, 5.5, 5.62]
	for c in calls:
		var tt: float = t - c
		if tt >= 0.0 and tt < 0.12:
			var f := 2600.0 + 900.0 * sin(tt * 90.0) + 300.0 * float(int(c * 10.0) % 3)
			v += sin(TAU * f * tt) * sin(PI * tt / 0.12) * 0.12
	return v
