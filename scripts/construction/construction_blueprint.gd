class_name ConstructionBlueprint
extends RefCounted
## Oyunun tek hedefi: dört duvarlı, kapılı ve pencereli kerpiç ev.
## Oyuncu şekli tasarlamaz: her tuğlanın koordinatı, sırası (alttan üste, sıra sıra,
## evin çevresinde dolaşarak) ve türü burada tanımlıdır.
## Birim = 0.25 m (tuğla eni). Tuğla: 2 birim boy, 1 birim en, 0.2 m yükseklik.
## Kapı/pencere kenarlarında, gerçek duvarcılıktaki gibi yarım tuğla kullanılır;
## böylece açıklıkların kenarları düz ve dik çıkar.

const U := 0.25
const H := 0.2
const PROJECT_COUNT := 1

## Sıra aralıklarına göre inşaat evreleri (HUD'da gösterilir)
const STAGES := [
	[0, "Temel sıraları"],
	[3, "Duvarlar yükseliyor"],
	[5, "Pencere sıraları"],
	[10, "Lentolar ve üst sıralar"],
	[13, "Çatı hizası"],
]

var id := 0
var title := ""
var desc := ""
var plot := Vector3.ZERO
var reward := 0
var xp := 0
var rows := 0
var items: Array = []      # [row, seq, Transform3D, mat, half]
var bricks: Array[Transform3D] = []
var mats := PackedByteArray()   # 0 = kerpiç, 1 = taş
var halves := PackedByteArray() # 1 = yarım tuğla
var row_of := PackedInt32Array()
var row_start := PackedInt32Array()   # her sıranın plan sırasındaki ilk tuğlası
var size := Vector3.ZERO   # dış ölçüler (m) ve duvar yüksekliği
var wx_u := 0              # dış en (birim)
var wz_u := 0              # dış derinlik (birim)
var openings: Array = []   # [duvar, başlangıç, bitiş, sıra_başlangıç, sıra_bitiş]
var scaffold := true
var roof := true
var _seq := 0


func brick_count() -> int:
	return bricks.size()


func count_mat(m: int) -> int:
	var c := 0
	for v in mats:
		if v == m:
			c += 1
	return c


func stage_index(row: int) -> int:
	var s := 0
	for i in range(STAGES.size()):
		if row >= int(STAGES[i][0]):
			s = i
	return s


static func stage_name(i: int) -> String:
	return str(STAGES[clampi(i, 0, STAGES.size() - 1)][1])


func _add(ux: float, uz: float, row: int, along_x: bool, mat := 0, half := false) -> void:
	var t := Transform3D()
	var l := 0.5 if half else 1.0
	if along_x:
		t.origin = Vector3((ux + l) * U, (row + 0.5) * H, (uz + 0.5) * U)
	else:
		t.basis = Basis(Vector3.UP, PI * 0.5)
		t.origin = Vector3((ux + 0.5) * U, (row + 0.5) * H, (uz + l) * U)
	if half:
		t.basis = t.basis * Basis.from_scale(Vector3(0.5, 1.0, 1.0))
	items.append([row, _seq, t, mat, 1 if half else 0])
	_seq += 1


static func _blocked(ops: Array, wall: String, a: int, b: int, row: int) -> bool:
	for o in ops:
		if o[0] != wall:
			continue
		if row < int(o[3]) or row >= int(o[4]):
			continue
		if a < int(o[2]) and b > int(o[1]):
			return true
	return false


## Duvar boyunca a..a+2 aralığına bir tuğla: açıklığa yarısı denk gelirse yarım tuğla
func _brick(wall: String, a: int, row: int, along_x: bool, ux: int, uz: int, mat: int) -> void:
	var lb := _blocked(openings, wall, a, a + 1, row)
	var rb := _blocked(openings, wall, a + 1, a + 2, row)
	if not lb and not rb:
		_add(ux, uz, row, along_x, mat)
	elif not lb:
		_add(ux, uz, row, along_x, mat, true)
	elif not rb:
		if along_x:
			_add(ux + 1, uz, row, along_x, mat, true)
		else:
			_add(ux, uz + 1, row, along_x, mat, true)


## Dikdörtgen duvarlar (tek tuğla kalınlık, köşeler sıra sıra geçmeli).
func rect_walls(x0: int, z0: int, wx: int, wz: int, row0: int, row1: int, mat := 0) -> void:
	for r in range(row0, row1):
		var even := (r % 2) == 0
		# ön (+z) ve arka (−z) duvarlar x boyunca
		var xs := x0 if even else x0 + 1
		var xe := x0 + wx if even else x0 + wx - 1
		var x := xs
		while x + 2 <= xe:
			_brick("front", x - x0, r, true, x, z0 + wz - 1, mat)
			_brick("back", x - x0, r, true, x, z0, mat)
			x += 2
		# yan duvarlar z boyunca
		var zs := z0 + 1 if even else z0
		var ze := z0 + wz - 1 if even else z0 + wz
		var z := zs
		while z + 2 <= ze:
			_brick("left", z - z0, r, false, x0, z, mat)
			_brick("right", z - z0, r, false, x0 + wx - 1, z, mat)
			z += 2


func finalize() -> void:
	var cx := wx_u * U * 0.5
	var cz := wz_u * U * 0.5
	# her sırada usta evin çevresinde dolaşır: ön-sol köşeden başlayıp sırayla
	var hx := cx
	var hz := cz
	var a0 := atan2(hx, hz)
	var keyed: Array = []
	for it in items:
		var t: Transform3D = it[2]
		var lx := t.origin.x - cx
		var lz := t.origin.z - cz
		var ang := fposmod(a0 - atan2(-lx, lz), TAU)
		keyed.append([int(it[0]), ang, it])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	rows = 0
	row_start = PackedInt32Array()
	for k in keyed:
		var it: Array = k[2]
		var t: Transform3D = it[2]
		t.origin -= Vector3(cx, 0.0, cz)
		var r := int(it[0])
		while row_start.size() <= r:
			row_start.append(bricks.size())
		bricks.append(t)
		mats.append(int(it[3]))
		halves.append(int(it[4]))
		row_of.append(r)
		rows = maxi(rows, r + 1)
	row_start.append(bricks.size())
	size = Vector3(wx_u * U, rows * H, wz_u * U)
	items.clear()


## Açıklığın merkezi ve genişliği (yapı yerel uzayında): [merkez, uzunluk, x_boyunca_mı]
func opening_geom(o: Array) -> Array:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var mid := (float(o[1]) + float(o[2])) * 0.5 * U
	var w := (float(o[2]) - float(o[1])) * U
	match str(o[0]):
		"front":
			return [Vector3(-hx + mid, 0, hz - U * 0.5), w, true]
		"back":
			return [Vector3(-hx + mid, 0, -hz + U * 0.5), w, true]
		"left":
			return [Vector3(-hx + U * 0.5, 0, -hz + mid), w, false]
		_:
			return [Vector3(hx - U * 0.5, 0, -hz + mid), w, false]


## Çarpışma için duvar parçaları (kapı boşlukları hariç): [merkez, boyut_x, boyut_z]
func wall_segments() -> Array:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var out: Array = []
	var walls := {
		"front": [Vector3(0, 0, hz - U * 0.5), true, wx_u],
		"back": [Vector3(0, 0, -hz + U * 0.5), true, wx_u],
		"left": [Vector3(-hx + U * 0.5, 0, 0), false, wz_u],
		"right": [Vector3(hx - U * 0.5, 0, 0), false, wz_u],
	}
	for wn in walls.keys():
		var w: Array = walls[wn]
		var n: int = w[2]
		# zeminden başlayan açıklıklar (kapılar) duvarı böler
		var cuts: Array = []
		for o in openings:
			if str(o[0]) == wn and int(o[3]) == 0:
				cuts.append([int(o[1]), int(o[2])])
		cuts.sort_custom(func(a, b): return a[0] < b[0])
		var a := 0
		var segs: Array = []
		for c in cuts:
			if c[0] > a:
				segs.append([a, c[0]])
			a = maxi(a, c[1])
		if a < n:
			segs.append([a, n])
		for s in segs:
			var mid := (float(s[0]) + float(s[1])) * 0.5 * U
			var ln := (float(s[1]) - float(s[0])) * U
			var c3: Vector3 = w[0]
			if w[1]:
				out.append([Vector3(-hx + mid, 0, c3.z), ln, U])
			else:
				out.append([Vector3(c3.x, 0, -hz + mid), U, ln])
	return out


static func make(_i: int = 0) -> ConstructionBlueprint:
	var b := ConstructionBlueprint.new()
	b.id = 0
	b.title = "Kerpiç Ev"
	b.desc = "Dört duvarlı, geniş kapılı ve sekiz pencereli büyük kerpiç ev."
	b.plot = Vector3(0, 0, -12.6)
	# eskisinin iki katı: 8.5 × 6.5 m taban, 3 m duvar (≈ 2 kat kerpiç)
	b.wx_u = 34
	b.wz_u = 26
	b.openings = [
		["front", 15, 19, 0, 11],   # kapı
		["front", 4, 8, 5, 9],      # ön pencereler
		["front", 26, 30, 5, 9],
		["back", 6, 10, 5, 9],
		["back", 24, 28, 5, 9],
		["left", 5, 9, 5, 9],
		["left", 17, 21, 5, 9],
		["right", 5, 9, 5, 9],
		["right", 17, 21, 5, 9],
	]
	b.rect_walls(0, 0, b.wx_u, b.wz_u, 0, 15)
	b.finalize()
	var n := b.brick_count()
	# Tamamlama bonusu: tuğla başına kazanılan 1 akçenin üstüne eklenir
	b.reward = int(150 + n * 0.25)
	b.xp = n + 120
	return b
