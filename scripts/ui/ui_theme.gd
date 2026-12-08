class_name UITheme
extends RefCounted
## Ortak arayüz dili: sıcak koyu ahşap/deri tonları, ince altın kenar, iki yazı tipi
## (başlık: Crimson Text, metin: Fira Sans). Abartılı parlaklık ve doygunluk yok.

const BG := Color(0.11, 0.08, 0.06, 0.93)
const BG_SOLID := Color(0.12, 0.09, 0.065, 0.97)
const BG_SOFT := Color(0.2, 0.15, 0.11, 0.9)
const LINE := Color(0.78, 0.62, 0.38, 0.75)
const LINE_SOFT := Color(0.55, 0.43, 0.28, 0.55)
const GOLD := Color(0.95, 0.78, 0.42)
const TEXT := Color(0.96, 0.92, 0.84)
const TEXT_DIM := Color(0.78, 0.72, 0.62)
const ACCENT := Color(0.72, 0.42, 0.22)
const OK := Color(0.62, 0.82, 0.52)

const INK := Color(0.25, 0.16, 0.08)
const INK_DIM := Color(0.43, 0.31, 0.19)
const INK_OK := Color(0.2, 0.4, 0.15)

static var _theme: Theme
static var _fonts := {}
static var _parch_tex: Texture2D


## Parşömen dokusu (kodla üretilir): lekeli, kenarları kararmış, köşeleri yuvarlak
static func parchment_texture() -> Texture2D:
	if _parch_tex != null:
		return _parch_tex
	var w := 192
	var h := 288
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 17
	n.frequency = 0.025
	n.fractal_octaves = 4
	var n2 := FastNoiseLite.new()
	n2.seed = 5
	n2.frequency = 0.2
	var r := 14.0
	for y in range(h):
		for x in range(w):
			var cx := clampf(float(x), r, float(w - 1) - r)
			var cy := clampf(float(y), r, float(h - 1) - r)
			var cd := Vector2(x - cx, y - cy).length()
			if cd > r:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge := clampf(minf(minf(float(x), float(w - 1 - x)), minf(float(y), float(h - 1 - y))) / 26.0, 0.0, 1.0)
			var v := 0.5 + 0.5 * n.get_noise_2d(x, y)
			var f := 0.5 + 0.5 * n2.get_noise_2d(x, y)
			var c := Color(0.95, 0.89, 0.74).lerp(Color(0.83, 0.72, 0.52), v * 0.75)
			c = c.darkened((1.0 - edge) * 0.32 + f * 0.05)
			c.a = clampf(r - cd + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, c)
	_parch_tex = ImageTexture.create_from_image(img)
	return _parch_tex


static func parchment_box(pad := 14) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = parchment_texture()
	sb.texture_margin_left = 30
	sb.texture_margin_right = 30
	sb.texture_margin_top = 30
	sb.texture_margin_bottom = 30
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


static func font(kind: String) -> Font:
	# Başlıklar: Montserrat · Metin: Inter (ikisi de SIL OFL, Türkçe karakterler tam)
	if _fonts.has(kind):
		return _fonts[kind]
	var spec: Array = {
		"display": ["Montserrat-ExtraBold.ttf", 6],
		"caps": ["Montserrat-Bold.ttf", 2],
		"title": ["Montserrat-Bold.ttf", 0],
		"title_semi": ["Montserrat-SemiBold.ttf", 0],
		"caption": ["Montserrat-Medium.ttf", 1],
		"body": ["Inter-Regular.otf", 0],
		"medium": ["Inter-Medium.otf", 0],
		"semi": ["Inter-SemiBold.otf", 0],
		"bold": ["Inter-Bold.otf", 0],
	}.get(kind, ["Inter-Regular.otf", 0])
	var base: FontFile = load("res://assets/fonts/" + str(spec[0]))
	var f: Font = base
	if int(spec[1]) != 0:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = int(spec[1])
		f = fv
	_fonts[kind] = f
	return f


static func box(bg: Color, border: Color = LINE, radius := 12, bw := 1, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.shadow_color = Color(0, 0, 0, 0.28)
	s.shadow_size = 6
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 21
	t.set_color("font_color", "Label", TEXT)
	# Butonlar
	t.set_stylebox("normal", "Button", box(Color(0.26, 0.18, 0.12, 0.95), LINE, 10, 1, 16))
	t.set_stylebox("hover", "Button", box(Color(0.34, 0.24, 0.15, 0.97), GOLD, 10, 1, 16))
	t.set_stylebox("pressed", "Button", box(Color(0.42, 0.29, 0.17, 1.0), GOLD, 10, 2, 16))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", box(Color(0.17, 0.14, 0.12, 0.85), LINE_SOFT, 10, 1, 16))
	t.set_font("font", "Button", font("semi"))
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 0.96, 0.88))
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.6, 0.55, 0.48))
	# Kaydırıcı / onay kutusu
	t.set_stylebox("slider", "HSlider", box(Color(0.08, 0.06, 0.04, 0.9), LINE_SOFT, 6, 1, 4))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, ACCENT, 6, 0, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, GOLD, 6, 0, 4))
	t.set_stylebox("panel", "PanelContainer", box(BG_SOLID, LINE, 16, 1, 18))
	t.set_stylebox("panel", "Panel", box(BG, LINE, 12, 1, 12))
	# İlerleme çubuğu
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.82, 0.6, 0.3)
	fill.set_corner_radius_all(5)
	var bgp := StyleBoxFlat.new()
	bgp.bg_color = Color(0.06, 0.045, 0.03, 0.85)
	bgp.set_corner_radius_all(5)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_stylebox("background", "ProgressBar", bgp)
	t.set_font_size("font_size", "ProgressBar", 1)
	_theme = t
	return t


static func label(parent: Node, text: String, size := 22, color := TEXT, kind := "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func button(parent: Node, text: String, cb: Callable, min_size := Vector2(260, 62)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.pressed.connect(cb)
	b.pressed.connect(func(): Sfx.play("click", null, -12.0))
	parent.add_child(b)
	return b


static func pips(parent: Node, lv: int, mx: int) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(mx):
		var r := Panel.new()
		r.custom_minimum_size = Vector2(22, 8)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = GOLD if i < lv else Color(0.3, 0.24, 0.18)
		st.set_corner_radius_all(3)
		r.add_theme_stylebox_override("panel", st)
		hb.add_child(r)
	parent.add_child(hb)
	return hb


## Akçe simgesi (kodla çizilen sikke)
static func coin(parent: Node, d := 30.0) -> Control:
	var c := CoinIcon.new()
	c.custom_minimum_size = Vector2(d, d)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


class CoinIcon extends Control:
	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5
		var c := size * 0.5
		draw_circle(c, r, Color(0.55, 0.38, 0.14))
		draw_circle(c, r * 0.86, Color(0.93, 0.74, 0.34))
		draw_circle(c, r * 0.62, Color(0.82, 0.6, 0.24))
		draw_arc(c, r * 0.62, 0, TAU, 24, Color(0.98, 0.86, 0.5), 1.5, true)
		draw_rect(Rect2(c - Vector2(r * 0.16, r * 0.16), Vector2(r * 0.32, r * 0.32)), Color(0.55, 0.38, 0.14))
