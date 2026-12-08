extends Node3D
## BrickForge ana dünyası: tüm sistemleri kurar ve birbirine bağlar.

const PLAYER_SPAWN := Vector3(0.5, 0, 8.5)
const MOLD_BASE := Vector3(-3.6, 0, -0.5)
const MOLD_STEP := 1.8
const MAX_MOLDS := 4

var builder: WorldBuilder
var player: PlayerController
var ui: UIManager
var mud_pit: MudPit
var stone_pile: MudPit
var molds: Array = []
var yard: DryingYard
var cart: Wheelbarrow
var sites: Array = []
var automation: AutomationSystem
var marker: Node3D
var allow_save_in_test := false
var objective_target := Vector3.ZERO
var _objective := ""
var _autosave := 0.0
var _obstacles: Array = []
var _confetti: CPUParticles3D
var _ring: MeshInstance3D
var _guide: Node3D
var _rewards: Array[Label3D] = []
var _reward_i := 0
var _reward_cool := 0.0
var _idle_t := 0.0
var state := "menu"          # menu / play
var playing := false
var tutorial: Tutorial
var menu: MainMenu
var menu_cam: Camera3D
var _menu_t := 0.0
var sun: DirectionalLight3D
var menu_scene: MenuMudScene
var _resume_pos := Vector3.ZERO
var _resume_yaw := 0.0
var _resume_cart := false


func _ready() -> void:
	Game.world = self
	builder = WorldBuilder.new()
	builder.build(self)
	_build_stations()
	var save := {}
	if not Game.autotest or FileAccess.file_exists("user://autotest_phase2"):
		save = Game.read_save()
	sun = builder.root.get_node("Sun") as DirectionalLight3D
	var wdata := Game.apply_save(save)
	_build_sites()
	player = PlayerController.new()
	player.name = "Player"
	player.world = self
	add_child(player)
	player.global_position = PLAYER_SPAWN
	player.snap_camera()
	automation = AutomationSystem.new()
	automation.world = self
	add_child(automation)
	_build_marker()
	_build_confetti()
	if not wdata.is_empty():
		_deserialize(wdata)
	ui = UIManager.new()
	ui.world = self
	ui.player = player
	add_child(ui)
	_apply_upgrades()
	Game.upgrades_changed.connect(_apply_upgrades)
	Game.project_completed.connect(_on_project_completed)
	Game.brick_rewarded.connect(_on_brick_rewarded)
	_update_zones()
	apply_settings()
	tutorial = Tutorial.new()
	tutorial.world = self
	add_child(tutorial)
	_build_reward_labels()
	_build_guide_arrow()
	# Başlangıç durumu: ana menü / yeni oyun sinematiği / doğrudan devam
	var mode := Game.launch_mode
	Game.launch_mode = ""
	if mode == "new":
		_begin_fresh()
	elif mode == "continue":
		start_play()
	else:
		open_menu()
	if Game.autotest:
		var t: Node = load("res://scripts/test/autotest.gd").new()
		t.set("world", self)
		add_child(t)


# ------------------------------------------------------------------ kurulum
func _build_stations() -> void:
	mud_pit = MudPit.new()
	mud_pit.name = "MudPit"
	mud_pit.position = Vector3(-7.2, 0, 2.4)
	add_child(mud_pit)
	stone_pile = MudPit.new()
	stone_pile.stone = true
	stone_pile.name = "StonePile"
	stone_pile.position = Vector3(-7.6, 0, -3.8)
	add_child(stone_pile)
	for i in range(MAX_MOLDS):
		var m := MoldStation.new()
		m.name = "Mold%d" % i
		m.index = i
		m.cavities = Game.cavities()
		m.position = MOLD_BASE + Vector3(0, 0, MOLD_STEP * i)
		m.rotation.y = PI * 0.5
		add_child(m)
		molds.append(m)
	yard = DryingYard.new()
	yard.name = "DryingYard"
	yard.position = Vector3(3.2, 0, 2.2)
	add_child(yard)
	cart = Wheelbarrow.new()
	cart.name = "Wheelbarrow"
	cart.position = Vector3(1.2, 0, 6.2)
	cart.rotation.y = -0.4
	add_child(cart)


func _build_sites() -> void:
	for c in sites:
		(c as Node).queue_free()
	sites.clear()
	var last := mini(Game.current_project, ConstructionBlueprint.PROJECT_COUNT - 1)
	for i in range(last + 1):
		_add_site(i, i < Game.current_project)


func _add_site(i: int, done: bool) -> ConstructionSite:
	var s := ConstructionSite.new()
	s.name = "Site%d" % i
	s.setup(i, done)
	add_child(s)
	s.active = not s.complete
	s.completed.connect(_on_site_completed)
	sites.append(s)
	return s


func _build_marker() -> void:
	marker = Node3D.new()
	marker.name = "ObjectiveMarker"
	add_child(marker)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.0
	cm.height = 0.32
	cm.radial_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.78, 0.25)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.1)
	m.emission_energy_multiplier = 0.8
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(mi)


func _build_confetti() -> void:
	_confetti = CPUParticles3D.new()
	_confetti.emitting = false
	_confetti.one_shot = true
	_confetti.amount = 90
	_confetti.lifetime = 2.6
	_confetti.explosiveness = 0.9
	_confetti.direction = Vector3(0, 1, 0)
	_confetti.spread = 50.0
	_confetti.initial_velocity_min = 5.0
	_confetti.initial_velocity_max = 9.0
	_confetti.gravity = Vector3(0, -6.0, 0)
	_confetti.angular_velocity_min = -360.0
	_confetti.angular_velocity_max = 360.0
	var qm := BoxMesh.new()
	qm.size = Vector3(0.12, 0.02, 0.08)
	_confetti.mesh = qm
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.8, 0.3))
	g.set_color(1, Color(0.9, 0.3, 0.25))
	g.add_point(0.5, Color(0.3, 0.7, 0.9))
	_confetti.color_initial_ramp = g
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_confetti.material_override = cmat
	add_child(_confetti)


func _update_zones() -> void:
	var zones: Array = [Vector4(0.0, 2.5, 14.0, 1.0)]
	for s in sites:
		var st := s as ConstructionSite
		var r := maxf(st.bp.size.x, st.bp.size.z) * 0.5 + 4.0
		zones.append(Vector4(st.position.x, st.position.z, r, 0.9))
		var mid := (Vector3(0, 0, 2.5) + st.position) * 0.5
		zones.append(Vector4(mid.x, mid.z, 3.5, 0.55))
	builder.set_zones(zones)
	_obstacles = [[mud_pit.global_position, 1.8], [Vector3(-11.5, 0, 2.0), 1.3]]
	if stone_pile.visible:
		_obstacles.append([stone_pile.global_position, 1.3])
	for s in sites:
		var st2 := s as ConstructionSite
		_obstacles.append([st2.global_position, minf(st2.bp.size.x, st2.bp.size.z) * 0.5 + 0.6])


func obstacles() -> Array:
	return _obstacles


func active_site() -> ConstructionSite:
	if sites.is_empty():
		return null
	var s: ConstructionSite = sites[sites.size() - 1]
	if s.complete:
		return null
	return s


# ------------------------------------------------------------------ yükseltmeler
func _apply_upgrades() -> void:
	for i in range(molds.size()):
		var m: MoldStation = molds[i]
		var show := i < Game.mold_count()
		if show and not m.visible:
			m.visible = true
			m.add_to_group("interactables")
		elif not show:
			m.visible = false
			m.remove_from_group("interactables")
		if m.state == MoldStation.S.EMPTY:
			m.set_cavities(Game.cavities())
	var site := active_site()
	var need_stone := site != null and site.bp.count_mat(1) > 0
	stone_pile.set_active(need_stone or Game.level() >= 7)
	automation.refresh(Game.conveyor_level(), site)
	_update_zones()


# ------------------------------------------------------------------ proje akışı
func _on_site_completed(site: ConstructionSite) -> void:
	Game.current_project = site.index + 1
	Game.complete_project(site.index, site.bp.reward, site.bp.xp)


func _on_project_completed(index: int, reward: int, xp_gain: int) -> void:
	var site: ConstructionSite = sites[index] if index < sites.size() else null
	Sfx.play("complete", null, -2.0, 0.0)
	if site != null:
		_confetti.global_position = site.global_position + Vector3(0, site.bp.size.y + 0.5, 0)
		_confetti.restart()
	var noop := func(): pass
	if not player.is_busy() and player.cart == null:
		player.face_point(site.global_position if site != null else player.global_position)
		player.start_action("celebrate", 1.0, noop)
	var next_title := ""
	if Game.current_project < ConstructionBlueprint.PROJECT_COUNT:
		var ns := _add_site(Game.current_project, false)
		next_title = ns.bp.title
		var tw := ns.create_tween()
		ns.scale = Vector3(1, 0.01, 1)
		tw.tween_interval(1.0)
		tw.tween_property(ns, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK)
	_apply_upgrades()
	var title := site.bp.title if site != null else ""
	var bricks := site.total() if site != null else 0
	var show_panel := func(): ui.show_completed(title, reward, xp_gain, next_title, bricks)
	get_tree().create_timer(2.2).timeout.connect(show_panel)
	Game.save_game()


# ------------------------------------------------------------------ hedef rehberi
func objective_text() -> String:
	return _objective


func _compute_objective() -> void:
	var site := active_site()
	var t := ""
	var target := Vector3.INF
	var inv := player.inv
	if site == null:
		_objective = "Tüm projeler tamamlandı! Usta, şantiye senin."
		objective_target = Vector3.INF
		return
	if player.cart != null:
		if player.cart.load_count <= 0:
			t = "El arabasını kurutma alanına götür ve kuru tuğla yükle"
			target = yard.global_position
		else:
			t = "Arabayı şantiyedeki TESLİM alanına götür ve boşalt"
			target = site.delivery.global_position
	elif site.waiting_mat == 1 and site.stock[1] <= 0 and site.remaining_need(1) > 0 and inv.kind != BrickInventory.Kind.STONE:
		t = "Bu sıra taş istiyor: Taş Ocağı'ndan taş al, şantiyeye teslim et"
		target = stone_pile.global_position
	else:
		match inv.kind:
			BrickInventory.Kind.MUD:
				t = "Çamuru bir ahşap kalıba dök"
				target = _first_mold(MoldStation.S.EMPTY)
			BrickInventory.Kind.WET:
				t = "Yaş tuğlaları kurutma alanına diz"
				target = yard.global_position
			BrickInventory.Kind.DRY:
				t = "Kuru tuğlaları şantiyedeki TESLİM alanına götür"
				target = site.delivery.global_position
			BrickInventory.Kind.STONE:
				t = "Taşları şantiyeye teslim et"
				target = site.delivery.global_position
			_:
				var pm := _first_mold(MoldStation.S.POURED)
				var fm := _first_mold(MoldStation.S.FILLED)
				var dm := _first_mold(MoldStation.S.DEMOLDED)
				if pm != Vector3.INF:
					t = "Kalıbı doldur: çamuru bastırıp düzle"
					target = pm
				elif fm != Vector3.INF:
					t = "Kalıbı kaldır, yaş tuğlalar ortaya çıksın"
					target = fm
				elif dm != Vector3.INF:
					t = "Yaş tuğlaları kalıptan al"
					target = dm
				elif yard.dry_count() > 0 and site.remaining_need(0) > 0:
					t = "Kuruyan tuğlaları topla"
					target = yard.global_position
				elif site.remaining_need(0) <= 0 and site.remaining_need(1) <= 0:
					t = "Malzeme tamam — tuğlalar plandaki yerlerine diziliyor"
					target = site.global_position
				else:
					t = "Çamur haznesinden çamur al"
					target = mud_pit.global_position
					var n := yard.next_dry_in()
					if n < INF and yard.free_slots() <= 0:
						t = "Kurutma alanı dolu — tuğlaların kurumasını bekle (%d sn)" % int(ceil(n))
						target = yard.global_position
	_objective = t
	objective_target = target


func _first_mold(st: int) -> Vector3:
	for m in molds:
		var ms := m as MoldStation
		if ms.visible and ms.state == st and (ms.reserved_by == null or ms.reserved_by == player):
			return ms.global_position
	return Vector3.INF


func _process(delta: float) -> void:
	if state == "menu":
		_menu_t += delta
		# usta ile hazne arası; yavaş, dar bir yay çizen sinematik kamera
		var c := (player.global_position * 0.62 + mud_pit.global_position * 0.38) + Vector3(0, 0.75, 0)
		var a := 0.55 + sin(_menu_t * 0.11) * 0.32
		var cam_pos := c + Vector3(sin(a) * 4.6, 1.55 + sin(_menu_t * 0.17) * 0.12, cos(a) * 4.6)
		menu_cam.global_position = cam_pos
		var f := (c - cam_pos).normalized()
		var right := f.cross(Vector3.UP).normalized()
		menu_cam.look_at(c - right * 1.35, Vector3.UP)
		marker.visible = false
		_ring.visible = false
		return
	if not playing:
		marker.visible = false
		_ring.visible = false
		if _guide != null:
			_guide.visible = false
		return
	_reward_cool -= delta
	_update_guide(delta)
	_compute_objective()
	var tgt := objective_target
	var tut_active := tutorial.active()
	if tut_active:
		tgt = tutorial.target()
	# Eğitim bittikten sonra işaret yalnızca oyuncu bir süre işlem yapmazsa çıkar
	if player.velocity.length() > 0.3 or player.is_busy():
		_idle_t = 0.0
	else:
		_idle_t += delta
	var show := tgt != Vector3.INF and (tut_active or _idle_t > 14.0)
	if show:
		var d := Vector2(player.global_position.x - tgt.x, player.global_position.z - tgt.z).length()
		marker.visible = d > 2.6
		marker.global_position = tgt + Vector3(0, 2.7 + sin(Time.get_ticks_msec() * 0.004) * 0.18, 0)
		marker.rotation.y += delta * 2.0
		_ring.visible = tut_active
		_ring.global_position = Vector3(tgt.x, 0.03, tgt.z)
		var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.006)
		_ring.scale = Vector3(pulse, 1.0, pulse)
	else:
		marker.visible = false
		_ring.visible = false
	_autosave += delta
	if _autosave > 15.0:
		_autosave = 0.0
		Game.save_game()


# ------------------------------------------------------------------ durumlar
func open_menu() -> void:
	state = "menu"
	playing = false
	player.input_enabled = false
	_resume_pos = player.global_position
	_resume_yaw = player.facing_yaw
	_resume_cart = player.cart != null
	if player.cart != null:
		player.cart.detach()
	if menu_scene == null:
		menu_scene = MenuMudScene.new()
		menu_scene.world = self
		add_child(menu_scene)
	menu_scene.start()
	if menu_cam == null:
		menu_cam = Camera3D.new()
		menu_cam.fov = 50.0
		menu_cam.cull_mask = 1
		add_child(menu_cam)
	menu_cam.make_current()
	ui.set_hud_visible(false)
	if menu == null:
		menu = MainMenu.new()
		menu.world = self
		add_child(menu)
	menu.show_menu()


func start_new_game() -> void:
	if Game.has_save() or Game.loaded_from_save or Game.current_project > 0:
		Game.reset_save()
		Game.reset_state()
		Game.launch_mode = "new"
		get_tree().reload_current_scene()
		return
	Game.reset_state()
	_begin_fresh()


func continue_game() -> void:
	_leave_menu_scene()
	player.global_position = _resume_pos
	player.facing_yaw = _resume_yaw
	player.rotation.y = _resume_yaw
	if _resume_cart and Game.has_cart():
		cart.global_position = _resume_pos + Vector3(0, 0, -1.3)
		cart.attach(player)
	start_play()


func _leave_menu_scene() -> void:
	if menu_scene != null:
		menu_scene.stop()


## Yeni oyun: hikâye sahnesi yok, usta başlangıç noktasında doğrudan işe başlar
func _begin_fresh() -> void:
	_leave_menu_scene()
	player.inv.clear()
	player.global_position = PLAYER_SPAWN
	player.facing_yaw = 0.6
	player.rotation.y = player.facing_yaw
	player.cam_yaw = 0.6
	start_play()


func start_play() -> void:
	state = "play"
	playing = true
	if menu != null:
		menu.hide_menu()
	player.input_enabled = true
	player.camera.make_current()
	player.snap_camera()
	ui.set_hud_visible(true)
	tutorial.begin()
	if not tutorial.active():
		Game.toast.emit("Kaldığın yerden devam — %s" % (active_site().bp.title if active_site() != null else "serbest çalışma"))
	Game.save_game()


func return_to_menu() -> void:
	Game.save_game()
	Game.launch_mode = ""
	get_tree().reload_current_scene()


func apply_settings() -> void:
	if sun != null:
		sun.shadow_enabled = bool(Game.settings.get("shadows", true))


# ------------------------------------------------------------------ akçe efektleri
## Yeni başlayanlar için yön işareti: ustanın önünde, hedefe doğru sırayla
## parlayan üç ince ok başı (navigasyon izi). Sade, küçük, oyunu kapatmaz.
var _chev_mats: Array[StandardMaterial3D] = []
var _chevs: Array[Node3D] = []
var _guide_dir := Vector3.ZERO


func _chevron_mesh(scale_: float) -> ArrayMesh:
	# ok başı (V): dış kenar + kalınlık
	var A := Vector2(-0.2, 0.07) * scale_
	var B := Vector2(0, -0.13) * scale_
	var C := Vector2(0.2, 0.07) * scale_
	var D := Vector2(0.2, 0.14) * scale_
	var E := Vector2(0, -0.06) * scale_
	var F := Vector2(-0.2, 0.14) * scale_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in [[A, B, E], [A, E, F], [B, C, D], [B, D, E]]:
		for v in tri:
			var w: Vector2 = v
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(w.x, 0, w.y))
	return st.commit()


func _build_guide_arrow() -> void:
	_guide = Node3D.new()
	_guide.name = "GuideArrow"
	add_child(_guide)
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_color = Color(0.16, 0.08, 0.02, 0.5)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_mat.no_depth_test = true
	shadow_mat.render_priority = 10
	var fg := _chevron_mesh(1.3)
	var bg := _chevron_mesh(1.55)
	for i in range(3):
		var n := Node3D.new()
		n.position = Vector3(0, 0, -0.4 * i)
		_guide.add_child(n)
		var sh := MeshInstance3D.new()
		sh.mesh = bg
		sh.material_override = shadow_mat
		sh.position = Vector3(0, 0.03, 0.015)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(sh)
		var mi := MeshInstance3D.new()
		mi.mesh = fg
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.98, 0.7, 0.22, 0.95)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = true
		m.render_priority = 11
		mi.material_override = m
		mi.position = Vector3(0, 0.045, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		_chev_mats.append(m)
		_chevs.append(n)
	_guide.visible = false


func _update_guide(delta: float) -> void:
	var node: Interactable = tutorial.target_node() if tutorial.active() else null
	if node == null or player.anim.is_busy() or ui.is_modal_open():
		_guide.visible = false
		return
	var tp := node.global_position
	var d := Vector3(tp.x - player.global_position.x, 0, tp.z - player.global_position.z)
	if d.length() < 2.6 or node.in_range(player.global_position):
		_guide.visible = false
		return
	var dir := d.normalized()
	_guide_dir = _guide_dir.slerp(dir, 1.0 - exp(-12.0 * delta)) if _guide_dir.length() > 0.5 else dir
	var f := _guide_dir.normalized()
	_guide.visible = true
	var pos := player.global_position + f * 1.4 + Vector3(0, 0.22, 0)
	# Ok başları hedefi gösterir; yüzleri kameraya dönük kalır (her açıdan okunur)
	var cam := get_viewport().get_camera_3d()
	var n := Vector3.UP
	if cam != null:
		var to_cam := cam.global_position - pos
		n = to_cam - f * to_cam.dot(f)
		if n.length() < 0.01:
			n = Vector3.UP
		n = n.normalized()
	var x := n.cross(-f).normalized()
	_guide.global_transform = Transform3D(Basis(x, n, -f), pos)
	# ileri doğru akan parıltı
	var t := Time.get_ticks_msec() * 0.001
	for i in range(_chev_mats.size()):
		var ph := fposmod(t * 1.6 - i * 0.28, 1.0)
		var glow := pow(maxf(0.0, sin(ph * PI)), 2.0)
		_chev_mats[i].albedo_color = Color(0.98, 0.66 + 0.2 * glow, 0.2 + 0.3 * glow, 0.6 + 0.4 * glow)
		_chevs[i].scale = Vector3.ONE * (0.92 + 0.12 * glow)


func _build_reward_labels() -> void:
	for i in range(10):
		var l := Label3D.new()
		l.text = "+1"
		l.font_size = 56
		l.pixel_size = 0.005
		l.modulate = Color(1.0, 0.84, 0.38)
		l.outline_size = 10
		l.outline_modulate = Color(0.2, 0.12, 0.04, 0.9)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.visible = false
		var f: Font = UITheme.font("title")
		if f != null:
			l.font = f
		add_child(l)
		_rewards.append(l)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.05
	tm.rings = 32
	tm.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(1.0, 0.8, 0.35, 0.7)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.material_override = rm
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func _on_brick_rewarded(pos: Vector3) -> void:
	if not playing or pos == Vector3.ZERO:
		return
	ui.pulse_money()
	if _reward_cool > 0.0:
		return
	_reward_cool = 0.07
	var l := _rewards[_reward_i % _rewards.size()]
	_reward_i += 1
	l.visible = true
	l.global_position = pos + Vector3(0, 0.25, 0)
	l.modulate.a = 1.0
	l.scale = Vector3.ONE * 0.6
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(l, "global_position", pos + Vector3(0, 1.1, 0), 0.9).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.35)
	var hide := func(): l.visible = false
	tw.tween_callback(hide)
	Sfx.play("tick", pos, -10.0, 0.15)


# ------------------------------------------------------------------ kayıt
func serialize() -> Dictionary:
	var ms := []
	for m in molds:
		ms.append((m as MoldStation).serialize())
	var piles := []
	for n in get_tree().get_nodes_in_group("interactables"):
		if n is BrickPile:
			piles.append((n as BrickPile).serialize())
	var site := active_site()
	return {
		"player": {"x": player.global_position.x, "z": player.global_position.z, "ry": player.facing_yaw,
			"k": player.inv.kind, "n": player.inv.count, "cart": player.cart != null,
			"cy": player.cam_yaw, "cd": player.cam_dist},
		"molds": ms,
		"yard": yard.serialize(),
		"cart": cart.serialize(),
		"site": site.serialize() if site != null else {},
		"piles": piles,
	}


func _deserialize(d: Dictionary) -> void:
	var elapsed := float(d.get("_elapsed", 0.0))
	var ms: Array = d.get("molds", [])
	for i in range(mini(ms.size(), molds.size())):
		(molds[i] as MoldStation).deserialize(ms[i])
	yard.deserialize(d.get("yard", {}), elapsed)
	cart.deserialize(d.get("cart", {}))
	var sd: Dictionary = d.get("site", {})
	var site := active_site()
	if site != null and not sd.is_empty() and int(sd.get("index", -1)) == site.index:
		site.deserialize(sd)
	for p in d.get("piles", []):
		var pile := BrickPile.new()
		pile.setup(int(p["k"]), int(p["n"]))
		add_child(pile)
		pile.global_position = Vector3(float(p["x"]), 0, float(p["z"]))
	var pd: Dictionary = d.get("player", {})
	if not pd.is_empty():
		player.global_position = Vector3(float(pd.get("x", PLAYER_SPAWN.x)), 0.0, float(pd.get("z", PLAYER_SPAWN.z)))
		player.facing_yaw = float(pd.get("ry", 0.0))
		player.rotation.y = player.facing_yaw
		player.cam_yaw = float(pd.get("cy", player.cam_yaw))
		player.cam_dist = float(pd.get("cd", player.cam_dist))
		var k := int(pd.get("k", 0))
		var n := int(pd.get("n", 0))
		if k != BrickInventory.Kind.NONE and n > 0:
			player.inv.set_load(k, n)
		if bool(pd.get("cart", false)) and Game.has_cart():
			cart.attach(player)
		player.snap_camera()


func reset_game() -> void:
	Game.reset_save()
	Game.reset_state()
	Game.launch_mode = ""
	get_tree().reload_current_scene()
