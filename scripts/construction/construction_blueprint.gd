class_name ConstructionBlueprint
extends RefCounted
## Önceden tasarlanmış inşaat planı. Oyuncu şekli tasarlamaz: her tuğlanın
## koordinatı, sırası (alttan üste, sıra sıra) ve malzemesi burada tanımlıdır.
## Birim = 0.25 m (tuğla eni). Tuğla: 2 birim boy, 1 birim en, 0.2 m yükseklik.

const U := 0.25
const H := 0.2

var id := 0
var title := ""
var desc := ""
var plot := Vector3.ZERO
var reward := 0
var xp := 0
var rows := 0
var items: Array = []      # [row, seq, Transform3D, mat]
var bricks: Array[Transform3D] = []
var mats := PackedByteArray()   # 0 = kerpiç, 1 = taş
var row_of := PackedInt32Array()
var size := Vector3.ZERO   # ayak izi (m) ve yükseklik
var min_corner := Vector3.ZERO
var scaffold := true
var roof := false
var _seq := 0


func brick_count() -> int:
	return bricks.size()


func count_mat(m: int) -> int:
	var c := 0
	for v in mats:
		if v == m:
			c += 1
	return c


func _add(ux: float, uz: float, row: int, along_x: bool, mat := 0) -> void:
	var t := Transform3D()
	if along_x:
		t.origin = Vector3((ux + 1.0) * U, (row + 0.5) * H, (uz + 0.5) * U)
	else:
		t.basis = Basis(Vector3.UP, PI * 0.5)
		t.origin = Vector3((ux + 0.5) * U, (row + 0.5) * H, (uz + 1.0) * U)
	items.append([row, _seq, t, mat])
	_seq += 1


static func _blocked(openings: Array, wall: String, a: int, b: int, row: int) -> bool:
	for o in openings:
		if o[0] != wall:
			continue
		if row < int(o[3]) or row >= int(o[4]):
			continue
		if a < int(o[2]) and b > int(o[1]):
			return true
	return false


## Dikdörtgen duvarlar (tek kat kalınlık, köşeler sırayla geçmeli).
## openings: [duvar("front","back","left","right"), başlangıç, bitiş, sıra_başlangıç, sıra_bitiş]
func rect_walls(x0: int, z0: int, wx: int, wz: int, row0: int, row1: int, openings := [], merlon_top := false, mat := 0) -> void:
	for r in range(row0, row1):
		var top := merlon_top and r == row1 - 1
		var even := (r % 2) == 0
		# ön (z0) ve arka (z0+wz-1) duvarlar x boyunca
		var xs := x0 if even else x0 + 1
		var xe := x0 + wx if even else x0 + wx - 1
		var k := 0
		var x := xs
		while x + 2 <= xe:
			if not (top and k % 2 == 1):
				if not _blocked(openings, "front", x - x0, x - x0 + 2, r):
					_add(x, z0 + wz - 1, r, true, mat)
				if not _blocked(openings, "back", x - x0, x - x0 + 2, r):
					_add(x, z0, r, true, mat)
			x += 2
			k += 1
		# yan duvarlar z boyunca
		var zs := z0 + 1 if even else z0
		var ze := z0 + wz - 1 if even else z0 + wz
		k = 0
		var z := zs
		while z + 2 <= ze:
			if not (top and k % 2 == 1):
				if not _blocked(openings, "left", z - z0, z - z0 + 2, r):
					_add(x0, z, r, false, mat)
				if not _blocked(openings, "right", z - z0, z - z0 + 2, r):
					_add(x0 + wx - 1, z, r, false, mat)
			z += 2
			k += 1


## Düz duvar x boyunca; thick 1 veya 2 birim.
func line_wall(x0: int, z0: int, length: int, row0: int, row1: int, thick := 1, openings := [], merlon_top := false, mat := 0) -> void:
	for r in range(row0, row1):
		var top := merlon_top and r == row1 - 1
		var even := (r % 2) == 0
		var xs := x0 if even else x0 + 1
		var k := 0
		var x := xs
		while x + 2 <= x0 + length:
			if not (top and k % 2 == 1) and not _blocked(openings, "front", x - x0, x - x0 + 2, r):
				for tz in range(thick):
					_add(x, z0 + tz, r, true, mat)
			x += 2
			k += 1
		if not even and thick == 2 and not top:
			if not _blocked(openings, "front", 0, 1, r):
				_add(x0, z0, r, false, mat)
			if not _blocked(openings, "front", length - 1, length, r):
				_add(x0 + length - 1, z0, r, false, mat)


## Dolu katman (zemin / platform). Sıralar arasında yön değişir (geçmeli).
func solid(x0: int, z0: int, wx: int, wz: int, r: int, mat := 0) -> void:
	if r % 2 == 0:
		for z in range(z0, z0 + wz):
			var x := x0
			while x + 2 <= x0 + wx:
				_add(x, z, r, true, mat)
				x += 2
	else:
		for x in range(x0, x0 + wx):
			var z := z0
			while z + 2 <= z0 + wz:
				_add(x, z, r, false, mat)
				z += 2


## 2x2 birimlik sütun
func pillar(x0: int, z0: int, row0: int, row1: int, mat := 0) -> void:
	for r in range(row0, row1):
		if r % 2 == 0:
			_add(x0, z0, r, true, mat)
			_add(x0, z0 + 1, r, true, mat)
		else:
			_add(x0, z0, r, false, mat)
			_add(x0 + 1, z0, r, false, mat)


func finalize() -> void:
	items.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for it in items:
		var t: Transform3D = it[2]
		mn = mn.min(t.origin)
		mx = mx.max(t.origin)
	var center := Vector3((mn.x + mx.x) * 0.5, 0.0, (mn.z + mx.z) * 0.5)
	rows = 0
	for it in items:
		var t: Transform3D = it[2]
		t.origin -= center
		bricks.append(t)
		mats.append(int(it[3]))
		row_of.append(int(it[0]))
		rows = maxi(rows, int(it[0]) + 1)
	size = Vector3(mx.x - mn.x + U * 2.0, rows * H, mx.z - mn.z + U * 2.0)
	items.clear()


static func make(i: int) -> ConstructionBlueprint:
	var b := ConstructionBlueprint.new()
	b.id = i
	match i:
		0:
			b.title = "Kerpiç Duvar"
			b.desc = "Bahçe sınırı için alçak bir kerpiç duvar."
			b.plot = Vector3(0, 0, -13)
			b.line_wall(0, 0, 16, 0, 5)
			b.scaffold = false
		1:
			b.title = "Küçük Kerpiç Ev"
			b.desc = "Kapısı ve pencereleri olan tek odalı ev."
			b.plot = Vector3(-12, 0, -15)
			b.rect_walls(0, 0, 12, 10, 0, 8, [["front", 5, 7, 0, 6], ["left", 4, 6, 3, 6], ["right", 4, 6, 3, 6], ["back", 4, 8, 4, 6]])
			b.roof = true
		2:
			b.title = "Büyük Depo"
			b.desc = "Geniş kapılı, yüksek pencereli malzeme deposu."
			b.plot = Vector3(13, 0, -17)
			b.rect_walls(0, 0, 18, 12, 0, 11, [["front", 6, 12, 0, 8], ["left", 4, 8, 6, 9], ["right", 4, 8, 6, 9], ["back", 2, 4, 7, 9], ["back", 14, 16, 7, 9]])
			b.roof = true
		3:
			b.title = "Savunma Duvarı"
			b.desc = "Mazgallı, çift sıra kalın savunma duvarı."
			b.plot = Vector3(0, 0, -27)
			b.line_wall(0, 0, 44, 0, 9, 2, [], true)
		4:
			b.title = "Gözetleme Kulesi"
			b.desc = "Pencereli ve mazgallı, yüksek kare kule."
			b.plot = Vector3(-17, 0, -30)
			b.rect_walls(0, 0, 10, 10, 0, 22, [["front", 4, 6, 0, 6], ["left", 4, 6, 12, 15], ["right", 4, 6, 12, 15], ["back", 4, 6, 12, 15], ["front", 4, 6, 15, 18]], true)
		5:
			b.title = "Büyük Tapınak"
			b.desc = "Basamaklı platform, sütun sırası ve arka duvar."
			b.plot = Vector3(17, 0, -32)
			for r in range(0, 2):
				b.solid(0, 0, 22, 14, r)
			for r in range(2, 4):
				b.solid(2, 2, 18, 10, r)
			for cx in [3, 7, 11, 15]:
				b.pillar(cx, 9, 4, 15)
			b.rect_walls(2, 2, 18, 6, 4, 15, [["front", 0, 18, 4, 15]])
			b.line_wall(2, 9, 18, 15, 16, 2)
		6:
			b.title = "Taş Temelli Konak"
			b.desc = "Alt sıraları taş, üstü kerpiç iki malzemeli yapı."
			b.plot = Vector3(-15, 0, -44)
			b.rect_walls(0, 0, 16, 12, 0, 4, [["front", 7, 9, 0, 4]], false, 1)
			b.rect_walls(0, 0, 16, 12, 4, 13, [["front", 7, 9, 4, 7], ["left", 4, 8, 7, 10], ["right", 4, 8, 7, 10], ["back", 3, 5, 7, 10], ["back", 11, 13, 7, 10]])
			b.roof = true
		7:
			b.title = "Büyük Anıt"
			b.desc = "Platform üzerinde yükselen sivri dikili taş."
			b.plot = Vector3(0, 0, -42)
			for r in range(0, 2):
				b.solid(0, 0, 12, 12, r, 1)
			for r in range(2, 5):
				b.solid(2, 2, 8, 8, r)
			for r in range(5, 22):
				b.solid(4, 4, 4, 4, r)
			for r in range(22, 24):
				b.solid(5, 5, 2, 2, r)
		8:
			b.title = "Basamaklı Piramit"
			b.desc = "Katman katman daralan büyük piramit."
			b.plot = Vector3(17, 0, -49)
			b.scaffold = false
			var base := 24
			for r in range(12):
				var s := base - r * 2
				var o := r
				if s <= 6:
					b.solid(o, o, s, s, r)
				else:
					b.rect_walls(o, o, s, s, r, r + 1)
					b.rect_walls(o + 1, o + 1, s - 2, s - 2, r, r + 1)
		9:
			b.title = "Şehir Kapısı"
			b.desc = "İki kule ve kemerli geçitten oluşan büyük kapı."
			b.plot = Vector3(0, 0, -58)
			b.rect_walls(0, 0, 8, 8, 0, 20, [["front", 3, 5, 12, 14], ["left", 3, 5, 12, 14]], true, 0)
			b.rect_walls(24, 0, 8, 8, 0, 20, [["front", 3, 5, 12, 14], ["right", 3, 5, 12, 14]], true, 0)
			b.line_wall(8, 3, 16, 0, 15, 2, [["front", 4, 12, 0, 10]], true)
	b.finalize()
	var n := b.brick_count()
	# Tamamlama bonusu: tuğla başına kazanılan 1 akçenin üstüne eklenir
	b.reward = int(10 + n * 0.25 + i * 5)
	b.xp = n + 50 * (i + 1)
	return b


const PROJECT_COUNT := 10
