class_name Vis
extends RefCounted
## Ortak görsel kaynaklar: prosedürel dokular, malzemeler, pahlı (bevel) tuğla mesh'i.

const U := 0.25          # inşaat birimi (tuğla genişliği)
const BRICK_L := 0.5
const BRICK_W := 0.25
const BRICK_H := 0.2
const GAP := 0.018       # harç derzi

static var _cache := {}


static func noise_tex(seed_: int, freq: float, size: int = 256, octaves: int = 4) -> Texture2D:
	var key := "noise_%d_%s_%d_%d" % [seed_, str(freq), size, octaves]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var img: Image = n.get_seamless_image(size, size)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func mat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := "mat_%s_%s_%s" % [color.to_html(), str(rough), str(metal)]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_cache[key] = m
	return m


static func _shader_mat(key: String, code: String, params: Dictionary) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in params.keys():
		m.set_shader_parameter(k, params[k])
	_cache[key] = m
	return m


# ------------------------------------------------------------------ tuğla
const BRICK_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform vec3 dry_color : source_color = vec3(0.76, 0.60, 0.42);
uniform vec3 wet_color : source_color = vec3(0.31, 0.21, 0.14);
uniform float dryness = 1.0;
uniform bool use_instance = false;
uniform float stone = 0.0;
varying float v_dry;
varying vec3 v_tint;
varying vec3 v_lp;
void vertex() {
	v_dry = use_instance ? INSTANCE_CUSTOM.x : dryness;
	v_tint = COLOR.rgb;
	v_lp = VERTEX;
}
void fragment() {
	vec2 uv = UV;
	float n1 = texture(noise_a, uv * 0.8).r;
	float n2 = texture(noise_b, uv * 3.1 + vec2(0.37, 0.11)).r;
	float n3 = texture(noise_a, uv * 9.0 + vec2(0.7, 0.2)).r;
	float d = smoothstep(0.0, 1.0, v_dry);
	// kenarlar önce kurur
	float edge = clamp((abs(v_lp.x) / 0.25 + abs(v_lp.z) / 0.125) * 0.5, 0.0, 1.0);
	d = clamp(d + (edge - 0.5) * 0.35 * (1.0 - abs(d * 2.0 - 1.0)), 0.0, 1.0);
	vec3 dc = dry_color * (0.82 + 0.32 * n1) * (0.92 + 0.12 * n3) * v_tint;
	float straw = smoothstep(0.78, 0.86, n2) * (1.0 - stone);
	dc = mix(dc, dc * 1.28 + vec3(0.06, 0.05, 0.0), straw * 0.6);
	vec3 wc = wet_color * (0.85 + 0.25 * n2);
	vec3 sc = vec3(0.56, 0.54, 0.50) * (0.75 + 0.4 * n1) * (0.9 + 0.15 * n3) * v_tint;
	vec3 c = mix(wc, dc, d);
	c = mix(c, sc, stone);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.28, 0.93, d), 0.8, stone);
	SPECULAR = mix(0.65, 0.3, d);
	NORMAL_MAP = normalize(vec3((n3 - 0.5) * 0.6, (n2 - 0.5) * 0.6, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;
}
"""


static func brick_material(instanced: bool, dryness := 1.0, stone := false) -> ShaderMaterial:
	var key := "brick_%s_%s_%s" % [str(instanced), str(dryness), str(stone)]
	return _shader_mat(key, BRICK_SHADER, {
		"noise_a": noise_tex(11, 0.02),
		"noise_b": noise_tex(23, 0.05),
		"dryness": dryness,
		"use_instance": instanced,
		"stone": 1.0 if stone else 0.0,
	})


static func brick_material_unique(dryness: float) -> ShaderMaterial:
	var m: ShaderMaterial = brick_material(false, 1.0).duplicate()
	m.set_shader_parameter("dryness", dryness)
	return m


const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform float row_y0 = 0.0;
uniform float row_y1 = 0.2;
uniform float base_alpha = 0.10;
uniform vec4 tint : source_color = vec4(0.95, 0.85, 0.55, 1.0);
varying float wy;
void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	float inrow = step(row_y0 - 0.01, wy) * step(wy, row_y1 + 0.01);
	float pulse = 0.5 + 0.5 * sin(TIME * 4.0);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.95, 0.7), inrow * 0.5);
	ALPHA = base_alpha + inrow * (0.22 + 0.16 * pulse);
}
"""


static func ghost_material() -> ShaderMaterial:
	var m: ShaderMaterial = _shader_mat("ghost", GHOST_SHADER, {}).duplicate()
	return m


## Pahlı kutu: her eksende [-h, -h+r, h-r, h] ızgarası; köşeler küre üzerine itilir.
static func beveled_box(size: Vector3, r: float) -> ArrayMesh:
	var key := "bbox_%s_%s" % [str(size), str(r)]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.9)
	var inner := h - Vector3(r, r, r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 6 yüz: (normal ekseni, u ekseni, v ekseni)
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var ua: Vector3 = f[1]
		var va: Vector3 = f[2]
		var hn := absf(h.dot(n))
		var hu := absf(h.dot(ua))
		var hv := absf(h.dot(va))
		var us := [-hu, -hu + r, hu - r, hu]
		var vs := [-hv, -hv + r, hv - r, hv]
		var grid := []
		for j in range(4):
			var row := []
			for i in range(4):
				var p: Vector3 = n * hn + ua * float(us[i]) + va * float(vs[j])
				var c := Vector3(clampf(p.x, -inner.x, inner.x), clampf(p.y, -inner.y, inner.y), clampf(p.z, -inner.z, inner.z))
				var d := p - c
				var nn := n
				var pos := p
				if d.length() > 0.00001:
					nn = d.normalized()
					pos = c + nn * r
				var uv := Vector2(pos.dot(ua) / BRICK_L + 0.5, pos.dot(va) / BRICK_L + 0.5) + Vector2(n.x * 0.31 + n.z * 0.17, n.y * 0.23)
				row.append([pos, nn, uv])
			grid.append(row)
		for j in range(3):
			for i in range(3):
				var a: Array = grid[j][i]
				var b: Array = grid[j][i + 1]
				var c2: Array = grid[j + 1][i + 1]
				var d2: Array = grid[j + 1][i]
				for v in [a, c2, b, a, d2, c2]:
					st.set_normal(v[1])
					st.set_uv(v[2])
					st.add_vertex(v[0])
	st.index()
	st.generate_tangents()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


static func brick_mesh() -> ArrayMesh:
	return beveled_box(Vector3(BRICK_L - GAP, BRICK_H - GAP, BRICK_W - GAP), 0.022)


# ------------------------------------------------------------------ ahşap / çamur / zemin
const WOOD_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec3 c1 : source_color = vec3(0.48, 0.37, 0.26);
uniform vec3 c2 : source_color = vec3(0.25, 0.18, 0.12);
uniform float grain_scale = 1.0;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = abs(NORMAL); }
void fragment() {
	// en uzun eksen boyunca damar
	vec2 uv;
	if (ln.x > 0.5) uv = vec2(lp.z * 9.0, lp.y * 0.6);
	else if (ln.y > 0.5) uv = vec2(lp.z * 9.0, lp.x * 0.6);
	else uv = vec2(lp.y * 9.0, lp.x * 0.6);
	uv *= grain_scale;
	float g = texture(noise_a, vec2(uv.x * 0.12, uv.y * 0.04)).r;
	float rings = sin(g * 40.0) * 0.5 + 0.5;
	float n = texture(noise_a, uv * 0.3).r;
	vec3 c = mix(c2, c1, rings * 0.7 + n * 0.3);
	// yıpranmış, güneşte grileşmiş ahşap; ince çatlak çizgileri
	float wn = texture(noise_a, uv * 0.07 + 3.1).r;
	c = mix(c, vec3(dot(c, vec3(0.33))) * vec3(1.05, 1.0, 0.92), smoothstep(0.45, 0.8, wn) * 0.35);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
"""


static func wood_material(light := false) -> ShaderMaterial:
	var key := "wood_%s" % str(light)
	var p := {"noise_a": noise_tex(5, 0.03)}
	if light:
		p["c1"] = Color(0.57, 0.46, 0.33)
		p["c2"] = Color(0.39, 0.3, 0.2)
	return _shader_mat(key, WOOD_SHADER, p)


const MUD_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform vec3 c1 : source_color = vec3(0.30, 0.20, 0.13);
uniform vec3 c2 : source_color = vec3(0.20, 0.13, 0.08);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float n = texture(noise_a, p * 0.35 + vec2(TIME * 0.004, 0.0)).r;
	float m = texture(noise_b, p * 1.4).r;
	ALBEDO = mix(c2, c1, n) * (0.85 + 0.3 * m);
	ROUGHNESS = 0.18 + 0.35 * m;
	SPECULAR = 0.7;
	NORMAL_MAP = normalize(vec3((n - 0.5) * 1.2, (m - 0.5) * 1.2, 1.0)) * 0.5 + 0.5;
}
"""


static func mud_material() -> ShaderMaterial:
	return _shader_mat("mud", MUD_SHADER, {"noise_a": noise_tex(3, 0.02), "noise_b": noise_tex(8, 0.06)})


const GROUND_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform vec3 grass1 : source_color = vec3(0.3, 0.37, 0.17);
uniform vec3 grass2 : source_color = vec3(0.2, 0.27, 0.11);
uniform vec3 dryg : source_color = vec3(0.5, 0.45, 0.26);
uniform vec3 dirt : source_color = vec3(0.43, 0.34, 0.24);
uniform vec4 zones[24];
uniform int zone_count = 0;
uniform vec4 paths[16];
uniform int path_count = 0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float seg_d(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a; vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}
void fragment() {
	vec2 p = wp.xz;
	float n1 = texture(noise_a, p * 0.012).r;
	float n2 = texture(noise_b, p * 0.09).r;
	float n3 = texture(noise_a, p * 0.9).r;
	float n4 = texture(noise_b, p * 3.1).r;
	vec3 g = mix(grass1, grass2, smoothstep(0.3, 0.75, n1));
	g = mix(g, dryg, smoothstep(0.58, 0.85, n2) * 0.6);
	g = mix(g, g * vec3(0.78, 0.82, 0.7), smoothstep(0.55, 0.75, n1) * 0.4);
	g *= 0.86 + 0.22 * n3;
	// ince çimen dokusu
	g *= 0.9 + 0.16 * smoothstep(0.35, 0.65, n4);
	float work = 0.0;
	for (int i = 0; i < 24; i++) {
		if (i >= zone_count) break;
		vec4 z = zones[i];
		float d = length(p - z.xy) / z.z;
		work = max(work, (1.0 - smoothstep(0.55, 1.0 + n2 * 0.35, d)) * z.w);
	}
	for (int j = 0; j < 16; j++) {
		if (j >= path_count) break;
		vec4 s = paths[j];
		float d2 = seg_d(p, s.xy, s.zw);
		work = max(work, 1.0 - smoothstep(0.7, 1.35 + n2 * 0.5, d2));
	}
	vec3 dc = dirt * (0.82 + 0.3 * n3);
	// nemli koyu lekeler, tozlu açık bölgeler, çakıl taşları
	dc = mix(dc, dc * vec3(0.7, 0.66, 0.62), smoothstep(0.55, 0.8, n2) * 0.55);
	dc = mix(dc, dc * vec3(1.18, 1.14, 1.08), smoothstep(0.6, 0.85, texture(noise_a, p * 0.05).r) * 0.5);
	float peb = smoothstep(0.8, 0.84, n4) * work;
	dc = mix(dc, dc * 0.68, peb);
	float stone = smoothstep(0.86, 0.9, texture(noise_b, p * 1.7).r);
	dc = mix(dc, vec3(0.6, 0.57, 0.52) * (0.8 + 0.3 * n3), stone * 0.75);
	// çimenden toprağa geçiş: kenarda seyrek, kuru otlar
	g = mix(g, dryg * 0.85, smoothstep(0.15, 0.6, work) * 0.5);
	vec3 c = mix(g, dc, work);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	NORMAL_MAP = normalize(vec3((n3 - 0.5) * 0.7, (n4 - 0.5) * 0.7, 1.0)) * 0.5 + 0.5;
}
"""


## Çimen öbekleri: çapraz dikdörtgenler, ucu sivrilen yapraklar (alfa kesimi), rüzgârda salınım
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec3 base_c : source_color = vec3(0.17, 0.23, 0.09);
uniform vec3 tip_c : source_color = vec3(0.48, 0.52, 0.26);
varying float h;
varying vec3 tint;
void vertex() {
	h = 1.0 - UV.y;
	tint = COLOR.rgb;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.6 + w.x * 0.35 + w.z * 0.27) * 0.06 + sin(TIME * 3.1 + w.x) * 0.015;
	VERTEX.x += sway * h * h;
	VERTEX.z += sway * 0.6 * h * h;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
float hash(float x) { return fract(sin(x * 91.17) * 43758.5); }
void fragment() {
	float x = UV.x * 7.0;
	float id = floor(x);
	float f = fract(x) - 0.5;
	float top = 0.55 + 0.45 * hash(id + COLOR.r * 13.0);
	float w = (1.0 - h / top) * 0.45;
	if (h > top || abs(f) > w) { discard; }
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = mix(base_c, tip_c, h / top) * tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
"""


static func grass_material() -> ShaderMaterial:
	return _shader_mat("grass", GRASS_SHADER, {})


## Uzak kale için taş örgü (dünya koordinatında sıralı bloklar)
const STONE_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec3 c1 : source_color = vec3(0.66, 0.63, 0.57);
uniform vec3 c2 : source_color = vec3(0.5, 0.48, 0.44);
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz)); }
void fragment() {
	vec2 uv = wn.x > 0.5 ? wp.zy : (wn.z > 0.5 ? wp.xy : wp.xz);
	uv *= vec2(1.2, 2.0);
	float row = floor(uv.y);
	uv.x += mod(row, 2.0) * 0.5;
	vec2 f = fract(uv);
	float mortar = smoothstep(0.0, 0.05, f.x) * smoothstep(1.0, 0.95, f.x) * smoothstep(0.0, 0.08, f.y) * smoothstep(1.0, 0.92, f.y);
	float n = texture(noise_a, floor(uv) * 0.13).r;
	float n2 = texture(noise_a, wp.xz * 0.05 + wp.y * 0.02).r;
	vec3 c = mix(c2, c1, n) * (0.85 + 0.2 * n2);
	ALBEDO = mix(c * 0.6, c, mortar);
	ROUGHNESS = 0.95;
}
"""


static func stone_wall_material() -> ShaderMaterial:
	return _shader_mat("stone_wall", STONE_SHADER, {"noise_a": noise_tex(41, 0.05)})


## Doğal, yıpranmış tarla taşı (kuyu vb.)
static func field_stone_material() -> ShaderMaterial:
	return _shader_mat("stone_field", STONE_SHADER, {"noise_a": noise_tex(43, 0.05), "c1": Color(0.47, 0.44, 0.39), "c2": Color(0.34, 0.32, 0.29)})


static func ground_material() -> ShaderMaterial:
	return _shader_mat("ground", GROUND_SHADER, {"noise_a": noise_tex(1, 0.01, 512), "noise_b": noise_tex(2, 0.04, 256)})


const BELT_SHADER := """
shader_type spatial;
uniform float speed = 1.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float s = fract(lp.z * 4.0 + TIME * speed * 4.0);
	float ridge = smoothstep(0.0, 0.12, s) * (1.0 - smoothstep(0.12, 0.24, s));
	ALBEDO = vec3(0.16, 0.14, 0.12) + ridge * 0.08;
	ROUGHNESS = 0.7;
}
"""


static func belt_material() -> ShaderMaterial:
	return _shader_mat("belt", BELT_SHADER, {})


static func straw_material() -> StandardMaterial3D:
	if _cache.has("straw"):
		return _cache["straw"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.74, 0.46)
	m.albedo_texture = noise_tex(31, 0.08, 128, 2)
	m.uv1_scale = Vector3(1.0, 6.0, 1.0)
	m.roughness = 1.0
	_cache["straw"] = m
	return m


# ------------------------------------------------------------------ kısayollar
static func box(parent: Node, size: Vector3, pos: Vector3, material: Material, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func cyl(parent: Node, r_top: float, r_bot: float, h: float, pos: Vector3, material: Material, rot := Vector3.ZERO, seg := 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func sphere(parent: Node, r: float, pos: Vector3, material: Material, scale := Vector3.ONE, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(4, seg / 2)
	mi.mesh = sm
	mi.material_override = material
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi)
	return mi


## İstasyon etiketi: dünyada bir noktaya bağlı, arayüz katmanında net 2D olarak çizilir
## (3D yazı yerine). kind: "station" (istasyon adı) / "info" (sayaç, durum)
static func label(parent: Node, text: String, pos: Vector3, kind := "station", max_dist := 17.0) -> WorldTag:
	var l := WorldTag.new()
	l.text = text
	l.position = pos
	l.kind = kind
	l.max_dist = max_dist
	parent.add_child(l)
	return l


# ------------------------------------------------------------------ saydamlaşan çatılar
## Oyuncu altına girince kamerayı kapatmasın diye noktalı (dither) saydamlaşan malzeme.
## Gölge için ayrı, saydamlaşmayan kopya kullanılır.
const FADE_SHADER := """
shader_type spatial;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec3 c1 : source_color = vec3(0.47, 0.33, 0.20);
uniform vec3 c2 : source_color = vec3(0.30, 0.20, 0.12);
uniform float mode = 0.0;
uniform float fade = 0.0;
varying vec3 lp;
varying vec3 ln;
varying vec3 wp;
void vertex() { lp = VERTEX; ln = abs(NORMAL); wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float bayer(vec2 p) {
	p = mod(floor(p), 4.0);
	vec2 l = mod(p, 2.0);
	vec2 h = floor(p / 2.0);
	float b1 = 2.0 * l.x + 3.0 * l.y - 4.0 * l.x * l.y;
	float b2 = 2.0 * h.x + 3.0 * h.y - 4.0 * h.x * h.y;
	return (4.0 * b1 + b2 + 0.5) / 16.0;
}
void fragment() {
	if (fade > 0.001 && bayer(FRAGCOORD.xy) < fade) { discard; }
	vec3 c;
	if (mode < 0.5) {
		vec2 uv;
		if (ln.x > 0.5) uv = vec2(lp.z * 9.0, lp.y * 0.6);
		else if (ln.y > 0.5) uv = vec2(lp.z * 9.0, lp.x * 0.6);
		else uv = vec2(lp.y * 9.0, lp.x * 0.6);
		float g = texture(noise_a, vec2(uv.x * 0.12, uv.y * 0.04)).r;
		float rings = sin(g * 40.0) * 0.5 + 0.5;
		float n = texture(noise_a, uv * 0.3).r;
		c = mix(c2, c1, rings * 0.7 + n * 0.3);
	} else if (mode < 1.5) {
		float s = texture(noise_a, vec2(wp.x * 0.5, wp.z * 7.0)).r;
		float st = smoothstep(0.35, 0.65, fract(wp.x * 9.0 + s * 2.0));
		c = mix(c2, c1, s * 0.7 + st * 0.3);
	} else {
		float n = texture(noise_a, wp.xz * 0.45 + vec2(wp.y * 0.3)).r;
		float m = texture(noise_a, wp.xz * 2.3 + vec2(0.3, 0.7)).r;
		c = mix(c2, c1, n) * (0.92 + 0.12 * m);
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""


static func fade_material(kind: String) -> ShaderMaterial:
	var sh: Shader
	if _cache.has("fade_shader"):
		sh = _cache["fade_shader"]
	else:
		sh = Shader.new()
		sh.code = FADE_SHADER
		_cache["fade_shader"] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_a", noise_tex(5, 0.03))
	match kind:
		"wood":
			m.set_shader_parameter("mode", 0.0)
		"wood_light":
			m.set_shader_parameter("mode", 0.0)
			m.set_shader_parameter("c1", Color(0.62, 0.48, 0.32))
			m.set_shader_parameter("c2", Color(0.44, 0.32, 0.20))
		"straw":
			m.set_shader_parameter("mode", 1.0)
			m.set_shader_parameter("c1", Color(0.86, 0.73, 0.46))
			m.set_shader_parameter("c2", Color(0.6, 0.48, 0.28))
		_:
			m.set_shader_parameter("mode", 2.0)
			m.set_shader_parameter("c1", Color(0.72, 0.57, 0.41))
			m.set_shader_parameter("c2", Color(0.58, 0.44, 0.31))
	return m


# ------------------------------------------------------------------ yön halkası
## Ustanın ayaklarının çevresinde yere çizilen ince halka + hedefi gösteren ok başı.
## Kenarlar ekran çözünürlüğünden bağımsız yumuşatılır (her yakınlıkta keskin).
const COMPASS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 fill : source_color = vec4(1.0, 0.83, 0.4, 1.0);
uniform vec4 edge : source_color = vec4(0.16, 0.09, 0.03, 0.6);
uniform float alpha = 1.0;
uniform float arrow = 1.0;
float cross2(vec2 a, vec2 b) { return a.x * b.y - a.y * b.x; }
float sd_tri(vec2 p, vec2 p0, vec2 p1, vec2 p2) {
	vec2 e0 = p1 - p0; vec2 e1 = p2 - p1; vec2 e2 = p0 - p2;
	vec2 v0 = p - p0; vec2 v1 = p - p1; vec2 v2 = p - p2;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(pq0, pq0), s * cross2(v0, e0)), vec2(dot(pq1, pq1), s * cross2(v1, e1))), vec2(dot(pq2, pq2), s * cross2(v2, e2)));
	return -sqrt(d.x) * sign(d.y);
}
void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	q.y = -q.y;
	float aa = max(fwidth(q.x), fwidth(q.y)) * 1.1;
	float r = length(q);
	float pulse = 0.5 + 0.5 * sin(TIME * 3.4);
	// ince halka; hedef tarafında daha belirgin
	float ring_d = abs(r - 0.5) - 0.014;
	float side = smoothstep(-0.35, 0.9, q.y / max(r, 0.0001));
	float ring = (1.0 - smoothstep(-aa, aa, ring_d)) * (0.28 + 0.5 * side);
	float ring_edge = (1.0 - smoothstep(-aa, aa, ring_d - 0.018)) * (0.18 + 0.3 * side);
	// çentikli ok başı (halkanın önünde, hafifçe ileri itilen nabız)
	float o = 0.025 * pulse;
	float tri = sd_tri(q, vec2(0.0, 0.98 + o), vec2(-0.21, 0.66 + o), vec2(0.21, 0.66 + o));
	float notch = sd_tri(q, vec2(-0.3, 0.6 + o), vec2(0.0, 0.775 + o), vec2(0.3, 0.6 + o));
	float ad = max(tri, -notch);
	float a_fill = (1.0 - smoothstep(-aa, aa, ad)) * arrow;
	float a_edge = (1.0 - smoothstep(-aa, aa, ad - 0.03)) * arrow;
	vec3 col = mix(edge.rgb, fill.rgb, clamp(a_fill + ring, 0.0, 1.0));
	col = mix(col, vec3(1.0, 0.95, 0.8), a_fill * 0.25 * pulse);
	float a = max(max(a_fill, a_edge * edge.a), max(ring * fill.a, ring_edge * edge.a));
	ALBEDO = col;
	ALPHA = a * alpha;
}
"""

## Hedefte yere çizilen, dışa doğru yayılan yumuşak halka
const TARGET_RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 fill : source_color = vec4(1.0, 0.83, 0.4, 1.0);
void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float aa = fwidth(r) * 1.2;
	float base = (1.0 - smoothstep(-aa, aa, abs(r - 0.72) - 0.02)) * 0.75;
	float t = fract(TIME * 0.6);
	float wave = (1.0 - smoothstep(-aa, aa, abs(r - mix(0.3, 0.95, t)) - 0.012)) * (1.0 - t) * 0.6;
	float glow = smoothstep(0.75, 0.3, r) * 0.08;
	ALBEDO = fill.rgb;
	ALPHA = max(max(base, wave), glow);
}
"""


static func compass_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = COMPASS_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 2
	return m


static func target_ring_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = TARGET_RING_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 1
	return m


static func static_box(parent: Node, size: Vector3, pos: Vector3, rot_y := 0.0) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


## Su: kayan iki dalga katmanı, kıyıdan bakınca gökyüzü yansıması (fresnel), parlak benekler.
## flow > 0 ise UV.y boyunca akar (oluk, şelale, kovadan dökülen su). Halka dalga: rip_c / rip_t.
const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform vec3 deep_c : source_color = vec3(0.06, 0.15, 0.17);
uniform vec3 shallow_c : source_color = vec3(0.2, 0.34, 0.33);
uniform vec3 sky_c : source_color = vec3(0.5, 0.6, 0.66);
uniform vec3 foam_c : source_color = vec3(0.86, 0.9, 0.9);
uniform float alpha = 0.8;
uniform float flow = 0.0;
uniform float wscale = 1.0;
uniform float foam = 0.0;
uniform vec2 rip_c = vec2(0.0);
uniform float rip_t = 99.0;
varying vec3 wp;
varying vec3 lp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = VERTEX;
}
float hh(vec2 p) { return texture(noise_a, p).r; }
void fragment() {
	float t = TIME;
	vec2 uv;
	vec2 d1;
	vec2 d2;
	if (flow > 0.0) {
		uv = UV * vec2(1.0, 3.0);
		d1 = vec2(0.0, -t * flow);
		d2 = vec2(0.31, -t * flow * 1.43);
	} else {
		uv = wp.xz * wscale;
		d1 = vec2(t * 0.021, t * 0.013);
		d2 = vec2(-t * 0.017, t * 0.026);
	}
	float e = 0.008;
	vec2 a1 = uv * 0.35 + d1;
	vec2 a2 = uv * 0.7 + d2;
	float hx = (hh(a1 + vec2(e, 0.0)) - hh(a1 - vec2(e, 0.0))) + 0.6 * (hh(a2 + vec2(e, 0.0)) - hh(a2 - vec2(e, 0.0)));
	float hz = (hh(a1 + vec2(0.0, e)) - hh(a1 - vec2(0.0, e))) + 0.6 * (hh(a2 + vec2(0.0, e)) - hh(a2 - vec2(0.0, e)));
	vec2 n2 = vec2(hx, hz) * (flow > 0.0 ? 4.0 : 0.9);
	// dökülen suyun yaydığı halkalar
	float rd = length(lp.xz - rip_c);
	float front = rip_t * 0.55;
	float ring = sin(rd * 46.0 - rip_t * 16.0) * exp(-rip_t * 2.4) * (1.0 - smoothstep(front - 0.02, front + 0.06, rd));
	n2 += (lp.xz - rip_c) / max(rd, 0.001) * ring * 0.9;
	NORMAL_MAP = vec3(clamp(n2 * 0.5 + 0.5, 0.0, 1.0), 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 col = mix(shallow_c, deep_c, 0.45 + 0.15 * hh(uv * 0.15 + d1 * 0.3));
	col = mix(col, sky_c, fr * 0.45);
	float fm = 0.0;
	if (flow > 0.0) {
		fm = smoothstep(0.58, 0.78, hh(uv * vec2(2.2, 0.45) + d1 * 1.6)) * foam;
	} else {
		fm = abs(ring) * 0.35 * foam;
	}
	col = mix(col, foam_c, clamp(fm, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.05;
	SPECULAR = 0.65;
	ALPHA = clamp(mix(alpha, 1.0, fr * 0.5) + fm * 0.4, 0.0, 1.0);
}
"""


## still: durgun (tekne, kuyu, gölet, kova) · flow: akan su · soil: dökülen toprak
static func water_material(kind := "still") -> ShaderMaterial:
	var p := {"noise_a": noise_tex(77, 0.035, 256, 3)}
	match kind:
		"flow":
			p["flow"] = 1.6
			p["foam"] = 0.8
			p["alpha"] = 0.72
		"soil":
			p["flow"] = 1.3
			p["foam"] = 0.5
			p["alpha"] = 1.0
			p["deep_c"] = Color(0.3, 0.21, 0.13)
			p["shallow_c"] = Color(0.46, 0.34, 0.22)
			p["sky_c"] = Color(0.5, 0.4, 0.3)
			p["foam_c"] = Color(0.56, 0.43, 0.29)
		"pond":
			p["wscale"] = 0.35
			p["alpha"] = 0.88
			p["deep_c"] = Color(0.05, 0.12, 0.12)
		"well":
			p["wscale"] = 1.6
			p["alpha"] = 0.9
			p["foam"] = 0.3
			p["deep_c"] = Color(0.02, 0.06, 0.07)
			p["shallow_c"] = Color(0.06, 0.13, 0.14)
			p["sky_c"] = Color(0.35, 0.42, 0.45)
		"small":
			p["wscale"] = 1.2
			p["foam"] = 0.5
		_:
			p["wscale"] = 0.7
			p["foam"] = 0.6
	return _shader_mat("water_" + kind, WATER_SHADER, p)


## İçi boş taş bilezik (kuyu ağzı): dış duvar, iç duvar ve üst halka ayrı yüzeyler
static func tube(parent: Node, r_in: float, r_out_top: float, r_out_bot: float, h: float, pos: Vector3, outer_m: Material, inner_m: Material, rim_m: Material, seg := 20) -> MeshInstance3D:
	var am := ArrayMesh.new()
	# 0: dış duvar
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(seg):
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p0b := d0 * r_out_bot
		var p1b := d1 * r_out_bot
		var p0t := d0 * r_out_top + Vector3(0, h, 0)
		var p1t := d1 * r_out_top + Vector3(0, h, 0)
		# Godot: ön yüz saat yönünde
		for v in [[p0b, d0, Vector2(float(i) / seg, 1)], [p1t, d1, Vector2(float(i + 1) / seg, 0)], [p0t, d0, Vector2(float(i) / seg, 0)], [p0b, d0, Vector2(float(i) / seg, 1)], [p1b, d1, Vector2(float(i + 1) / seg, 1)], [p1t, d1, Vector2(float(i + 1) / seg, 0)]]:
			st.set_normal(v[1])
			st.set_uv(v[2])
			st.add_vertex(v[0])
	st.set_material(outer_m)
	st.commit(am)
	# 1: iç duvar (normaller içe bakar)
	var si := SurfaceTool.new()
	si.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(seg):
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var q0b := d0 * r_in
		var q1b := d1 * r_in
		var q0t := d0 * r_in + Vector3(0, h, 0)
		var q1t := d1 * r_in + Vector3(0, h, 0)
		for v in [[q0b, -d0], [q0t, -d0], [q1t, -d1], [q0b, -d0], [q1t, -d1], [q1b, -d1]]:
			si.set_normal(v[1])
			si.set_uv(Vector2(0, 0))
			si.add_vertex(v[0])
	si.set_material(inner_m)
	si.commit(am)
	# 2: üst halka
	var sr := SurfaceTool.new()
	sr.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(seg):
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var y := Vector3(0, h, 0)
		for v in [d0 * r_in + y, d0 * (r_out_top + 0.04) + y, d1 * (r_out_top + 0.04) + y, d0 * r_in + y, d1 * (r_out_top + 0.04) + y, d1 * r_in + y]:
			sr.set_normal(Vector3.UP)
			sr.set_uv(Vector2(0, 0))
			sr.add_vertex(v)
	sr.set_material(rim_m)
	sr.commit(am)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.position = pos
	parent.add_child(mi)
	return mi
