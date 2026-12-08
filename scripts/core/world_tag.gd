class_name WorldTag
extends Node3D
## Dünyadaki bir noktaya bağlı etiket. Kendisi bir şey çizmez; arayüz (UIManager)
## bu noktayı ekrana yansıtıp net, okunaklı bir 2D etiket olarak gösterir.
## Uzaklıkla yumuşakça kaybolur, HUD panellerinin altına girmez.

var text := ""
var kind := "station"      # station: istasyon adı · info: sayaç/durum
var max_dist := 17.0


func _enter_tree() -> void:
	add_to_group("world_tags")
