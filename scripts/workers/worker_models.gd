class_name WorkerModels
extends RefCounted
## Satın alınabilir işçi modelleri (Mixamo). Yeni bir karakter eklemek için:
##   1) FBX dosyasını assets/workers/ klasörüne koy (Mixamo iskeleti, "mixamorig" kemik adları)
##   2) Aşağıdaki listeye bir satır ekle: id, görünen ad, fbx yolu, (isteğe bağlı) renk tonu
## Animasyonlar iskelete göre kodla üretildiği için ek animasyon dosyası gerekmez.
## Şimdilik tek model var: ustanın köylü modeli, farklı kıyafet tonuyla (geçici).

const LIST := [
	{"id": "koylu", "name": "Köylü Yardımcı", "fbx": "res://assets/character/peasant.fbx",
		"tint": Color(0.86, 0.93, 1.0), "temp": true},
	{"id": "kalfa", "name": "Kalfa", "fbx": "res://assets/character/peasant.fbx",
		"tint": Color(1.0, 0.9, 0.78), "temp": true},
]


static func find(id: String) -> Dictionary:
	for m in LIST:
		if m["id"] == id:
			return m
	return LIST[0]


static func default_for(slot: int) -> String:
	return str(LIST[slot % LIST.size()]["id"])
