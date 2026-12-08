extends Node3D
## BrickForge ana dünyası: tüm sistemleri kurar ve birbirine bağlar.

const PLAYER_SPAWN := Vector3(0.5, 0, 8.5)
const MOLD_BASE := Vector3(-3.6, 0, -0.5)
const MOLD_STEP := 1.8
const MAX_MOLDS := 4
## Oynanış alanı (usta bu dikdörtgenin dışına çıkamaz)
const BOUNDS := Rect2(-15.5, -19.0, 30.0, 31.5)
var bounds := BOUNDS

var builder: WorldBuilder
var player: PlayerController
var ui: UIManager
var mud_pit: MixTrough            # karıştırma teknesi (çardağın altında)
var stone_pile: MudPit
var well: Well
var soil_pile: ResourcePile
var straw_pile: ResourcePile
var bucket_hook: BucketHook
var store: BrickStore
var machines: AutoMachines
var workers: Array = []
var _ready_done := false
var molds: Array = []
var yard: DryingYard
var cart: Wheelbarrow
var sites: Array = []
var automation: AutomationSystem
var allow_save_in_test := false
var objective_target := Vector3.ZERO
var _objective := ""
var _autosave := 0.0
var _obstacles: Array = []
var _confetti: CPUParticles3D
var _ring: MeshInstance3D
var _guide: Node3D
var _reward_cool := 0.0
var guide_target := Vector3.INF     # ekrandaki hedef işareti için (gizliyse INF)
var pergola: Pergola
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
	machines = AutoMachines.new()
	machines.world = self
	machines.trough = mud_pit
	machines.well = well
	machines.soil_pile = soil_pile
	add_child(machines)
	_build_confetti()
	if not wdata.is_empty():
		_deserialize(wdata)
	ui = UIManager.new()
	ui.world = self
	ui.player = player
	add_child(ui)
	_apply_upgrades()
	_sync_workers(wdata.get("workers", []))
	_ready_done = true
	bucket_hook.refresh()
	Game.upgrades_changed.connect(_apply_upgrades)
	Game.project_completed.connect(_on_project_completed)
	Game.brick_rewarded.connect(_on_brick_rewarded)
	for s2 in sites:
		(s2 as ConstructionSite).stage_reached.connect(_on_stage_reached)
	_update_zones()
	apply_settings()
	tutorial = Tutorial.new()
	tutorial.world = self
	add_child(tutorial)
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
	mud_pit = MixTrough.new()
	mud_pit.name = "MixTrough"
	mud_pit.position = Vector3(-7.2, 0, 2.4)
	add_child(mud_pit)
	pergola = Pergola.new()
	pergola.name = "Pergola"
	pergola.position = mud_pit.position
	add_child(pergola)
	well = Well.new()
	well.name = "Well"
	well.position = Vector3(-11.5, 0, 2.0)
	add_child(well)
	soil_pile = ResourcePile.new()
	soil_pile.res = ResourcePile.Res.SOIL
	soil_pile.name = "SoilPile"
	soil_pile.position = Vector3(-7.2, 0, 7.0)
	add_child(soil_pile)
	straw_pile = ResourcePile.new()
	straw_pile.res = ResourcePile.Res.STRAW
	straw_pile.name = "StrawPile"
	straw_pile.position = Vector3(-10.6, 0, -0.9)
	add_child(straw_pile)
	bucket_hook = BucketHook.new()
	bucket_hook.name = "BucketHook"
	bucket_hook.position = Vector3(-12.9, 0, 3.7)
	add_child(bucket_hook)
	store = BrickStore.new()
	store.name = "BrickStore"
	store.position = Vector3(3.2, 0, -1.3)
	add_child(store)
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


## Toprak çalışma alanları (çimen bu alanlarda yok) — x, z, yarıçap, güç
func _update_zones() -> void:
	var zones: Array = [
		Vector4(-8.6, 2.4, 5.0, 1.0),     # tekne + kuyu
		Vector4(-11.6, 1.6, 3.0, 1.0),
		Vector4(-7.2, 6.6, 2.6, 0.9),     # toprak yığını
		Vector4(-3.6, 2.8, 4.2, 1.0),     # kalıplar
		Vector4(3.2, 2.2, 4.6, 1.0),      # kurutma
		Vector4(4.4, -1.0, 3.2, 0.95),    # depo + hat sehpası
		Vector4(0.6, 7.6, 2.6, 0.8),      # giriş
	]
	for s in sites:
		var st := s as ConstructionSite
		var r := maxf(st.bp.size.x, st.bp.size.z) * 0.5 + 3.6
		zones.append(Vector4(st.position.x, st.position.z, r, 0.95))
		zones.append(Vector4(st.position.x, st.position.z + st.bp.size.z * 0.5 + 2.0, 2.6, 1.0))
	if Game.conveyor_level() > 0:
		zones.append(Vector4(6.6, -4.0, 2.2, 0.7))
	builder.set_zones(zones)
	_obstacles = [[mud_pit.global_position, 1.8], [well.global_position, 1.3]]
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
	stone_pile.set_active(need_stone)
	automation.refresh(Game.conveyor_level(), site)
	_update_zones()
	if _ready_done:
		_sync_workers([])


# ------------------------------------------------------------------ işçiler
## Satın alınan işçileri dünyada karakter olarak var eder (kayıttan konumlarıyla)
func _sync_workers(saved: Array) -> void:
	while workers.size() < Game.workers.size():
		var i := workers.size()
		var w := Worker.new()
		w.name = "Isci%d" % i
		w.index = i
		w.world = self
		add_child(w)
		var pos := Vector3(-1.5 + i * 0.9, 0, 6.8)
		if i < saved.size() and saved[i] is Dictionary:
			pos = Vector3(float(saved[i].get("x", pos.x)), 0, float(saved[i].get("z", pos.z)))
		elif saved.is_empty() and playing:
			# yeni tutulan işçi kuzeyden yürüyerek gelir
			pos = Vector3(-1.5 + i * 0.9, 0, 11.5)
			Game.toast.emit("%s işe başladı — Geliştirmeler › İşçiler'den görev ver" % str(Game.workers[i]["name"]))
		w.global_position = pos
		workers.append(w)


# ------------------------------------------------------------------ proje akışı
func _on_site_completed(site: ConstructionSite) -> void:
	Game.current_project = site.index + 1
	Game.complete_project(site.index, site.bp.reward, site.bp.xp)


## Evre bonusu: her evre bir kez (kayıtta tutulur), ekranda evre başlığı
const STAGE_BONUS := [0, 10, 15, 20, 25]
var stage_bonus: Array = STAGE_BONUS


func _on_stage_reached(site: ConstructionSite, st: int) -> void:
	if not playing:
		return
	var bonus := 0
	if st > int(Game.stats.get("stage_bonus", 0)) and st < STAGE_BONUS.size():
		Game.stats["stage_bonus"] = st
		bonus = STAGE_BONUS[st]
		Game.add_money(bonus)
	ui.show_stage_banner(ConstructionBlueprint.stage_name(st), st, bonus)
	Sfx.play("task", null, -6.0, 0.0)


## Ev bitti: çatı ve kapı kurulur, kamera evin çevresinde ağır bir tur atar,
## ardından sonuç kartı.
var _finale_t := -1.0


func _on_project_completed(index: int, reward: int, xp_gain: int) -> void:
	var site: ConstructionSite = sites[index] if index < sites.size() else null
	Sfx.play("complete", null, -2.0, 0.0)
	_apply_upgrades()
	Game.save_game()
	if site == null:
		return
	var noop := func(): pass
	if not player.is_busy() and player.cart == null:
		player.face_point(site.global_position)
		player.start_action("celebrate", 1.0, noop)
	var conf := func():
		_confetti.global_position = site.global_position + Vector3(0, site.bp.size.y + 0.8, 0)
		_confetti.restart()
	get_tree().create_timer(2.3).timeout.connect(conf)
	_finale_t = 0.0
	ui.set_hud_visible(false)
	ui.show_letterbox(true, "KERPİÇ EV TAMAMLANDI")
	player.input_enabled = false
	if menu_cam == null:
		menu_cam = Camera3D.new()
		menu_cam.fov = 50.0
		add_child(menu_cam)
	menu_cam.make_current()
	var finish := func():
		_finale_t = -1.0
		ui.show_letterbox(false, "")
		player.camera.make_current()
		player.input_enabled = true
		ui.set_hud_visible(true)
		ui.show_completed(site.bp.title, reward, xp_gain, "", site.total())
	get_tree().create_timer(7.0).timeout.connect(finish)


func _update_finale(delta: float) -> void:
	_finale_t += delta
	var site: ConstructionSite = sites[0]
	var c := site.global_position + Vector3(0, 1.3, 0)
	var a := 0.35 + _finale_t * 0.16
	var r := 9.5 - _finale_t * 0.25
	var cp := c + Vector3(sin(a) * r, 2.4 + _finale_t * 0.12, cos(a) * r)
	menu_cam.global_position = cp
	menu_cam.look_at(c, Vector3.UP)


# ------------------------------------------------------------------ hedef rehberi
func objective_text() -> String:
	return _objective


func _compute_objective() -> void:
	var site := active_site()
	var t := ""
	var target := Vector3.INF
	var inv := player.inv
	if site == null:
		_objective = "Kerpiç ev tamamlandı! Ellerine sağlık, usta."
		objective_target = Vector3.INF
		return
	if player.cart != null:
		if player.cart.load_count <= 0:
			t = "El arabasını kurutma alanına götür ve kuru kerpiç yükle"
			target = yard.global_position
		else:
			t = "Arabayı evin önündeki teslim alanına götür ve boşalt"
			target = site.delivery.global_position
	else:
		match inv.kind:
			BrickInventory.Kind.MUD:
				t = "Çamuru boş bir kalıba dök"
				target = _first_mold(MoldStation.S.EMPTY)
			BrickInventory.Kind.SOIL, BrickInventory.Kind.WATER, BrickInventory.Kind.STRAW:
				t = "%s karıştırma teknesine ekle" % BrickInventory.kind_name(inv.kind).capitalize()
				target = mud_pit.global_position
			BrickInventory.Kind.WET:
				t = "Yaş kerpiçleri kurutma alanına diz"
				target = yard.global_position
			BrickInventory.Kind.DRY:
				t = "Kuru kerpiçleri evin önündeki teslim alanına götür"
				target = site.delivery.global_position
			BrickInventory.Kind.STONE:
				t = "Taşları teslim alanına götür"
				target = site.delivery.global_position
			_:
				var pm := _first_mold(MoldStation.S.POURED)
				var fm := _first_mold(MoldStation.S.FILLED)
				var dm := _first_mold(MoldStation.S.DEMOLDED)
				if not Game.has_bucket:
					t = "Kuyunun yanındaki kovayı al"
					target = bucket_hook.global_position
				elif pm != Vector3.INF:
					t = "Kalıbı doldur: çamuru bastırıp düzle"
					target = pm
				elif fm != Vector3.INF:
					t = "Kalıbı kaldır, yaş kerpiçler ortaya çıksın"
					target = fm
				elif dm != Vector3.INF:
					t = "Yaş kerpiçleri kalıptan al"
					target = dm
				elif yard.dry_count() > 0 and site.remaining_need(0) > 0:
					t = "Kuruyan kerpiçleri topla"
					target = yard.global_position
				elif store.count > 0 and site.remaining_need(0) > 0:
					t = "Depodaki kerpiçleri inşaata taşı"
					target = store.global_position
				elif site.remaining_need(0) <= 0:
					t = "Kerpiç tamam — duvarlara diziliyor"
					target = site.global_position
				elif mud_pit.mud > 0 and _first_mold(MoldStation.S.EMPTY) != Vector3.INF:
					t = "Tekneden kovayla çamur al"
					target = mud_pit.global_position
				elif mud_pit.can_mix():
					t = "Teknedeki çamuru karıştır"
					target = mud_pit.global_position
				elif mud_pit.soil <= 0 or (mud_pit.soil <= mud_pit.water and mud_pit.soil <= mud_pit.straw):
					t = "Toprak yığınından kovayla toprak al"
					target = soil_pile.global_position
				elif mud_pit.water <= 0 or mud_pit.water <= mud_pit.straw:
					t = "Kuyudan su çek"
					target = well.global_position
				else:
					t = "Saman al ve tekneye ekle"
					target = straw_pile.global_position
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
		_update_menu_camera()
		_hide_guides()
		return
	if _finale_t >= 0.0:
		_update_finale(delta)
		_hide_guides()
		return
	if not playing:
		_hide_guides()
		return
	Game.stats["play_time"] = float(Game.stats.get("play_time", 0.0)) + delta
	_reward_cool -= delta
	_compute_objective()
	var tgt := objective_target
	var tut_active := tutorial.active()
	var node: Interactable = null
	if tut_active:
		tgt = tutorial.target()
		node = tutorial.target_node()
	# Eğitim bittikten sonra rehber yalnızca oyuncu bir süre işlem yapmazsa çıkar
	if player.velocity.length() > 0.3 or player.is_busy():
		_idle_t = 0.0
	else:
		_idle_t += delta
	var show := tgt != Vector3.INF and (tut_active or _idle_t > 14.0)
	if show and not ui.is_modal_open():
		var d := Vector2(player.global_position.x - tgt.x, player.global_position.z - tgt.z).length()
		var arrived := d < 2.6 or (node != null and node.in_range(player.global_position))
		guide_target = tgt if not arrived else Vector3.INF
		_ring.visible = tut_active and not arrived
		_ring.global_position = Vector3(tgt.x, 0.035, tgt.z)
		_update_guide(delta, tgt, not arrived and not player.anim.is_busy())
	else:
		_hide_guides()
	_autosave += delta
	if _autosave > 15.0:
		_autosave = 0.0
		Game.save_game()


func _hide_guides() -> void:
	guide_target = Vector3.INF
	if _ring != null:
		_ring.visible = false
	if _guide != null:
		_guide.visible = false


## Menü kamerası: çardağın altında çamur karan ustayı, çardağın kirişleri kadrajın
## üstünü çerçeveleyecek şekilde alçaktan, ağır bir yayla çeker.
func _update_menu_camera() -> void:
	var pp := mud_pit.global_position
	var c := (player.global_position * 0.6 + pp * 0.4) + Vector3(0, 0.95, 0)
	var a := 0.62 + sin(_menu_t * 0.1) * 0.26
	var r := 5.6 + sin(_menu_t * 0.13) * 0.25
	var cam_pos := c + Vector3(sin(a) * r, 0.75 + sin(_menu_t * 0.17) * 0.08, cos(a) * r)
	menu_cam.global_position = cam_pos
	var f := (c - cam_pos).normalized()
	var right := f.cross(Vector3.UP).normalized()
	menu_cam.look_at(c - right * 1.45 + Vector3(0, 0.35, 0), Vector3.UP)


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
		var asite := active_site()
		if asite != null:
			Game.toast.emit("Kaldığın yerden devam — %s · %%%d" % [asite.bp.title, int(asite.progress() * 100.0)])
		else:
			Game.toast.emit("Kerpiç evin tamamlandı — serbest çalışma")
	Game.save_game()


func return_to_menu() -> void:
	Game.save_game()
	Game.launch_mode = ""
	get_tree().reload_current_scene()


func apply_settings() -> void:
	if sun != null:
		sun.shadow_enabled = bool(Game.settings.get("shadows", true))


# ------------------------------------------------------------------ yön rehberi
## Yeni başlayanlar için: ustanın ayaklarının çevresinde yere çizilmiş ince bir halka
## ve hedefi gösteren tek, keskin ok başı. Hedefte yumuşak yayılan bir halka; ekranda
## da mesafeyi yazan küçük hedef işareti (arayüz çizer).
var _guide_dir := Vector3.ZERO
var _guide_mat: ShaderMaterial
var _guide_a := 0.0


func _build_guide_arrow() -> void:
	_guide = MeshInstance3D.new()
	_guide.name = "GuideCompass"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.5, 2.5)
	(_guide as MeshInstance3D).mesh = pm
	_guide_mat = Vis.compass_material()
	(_guide as MeshInstance3D).material_override = _guide_mat
	(_guide as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_guide)
	_guide.visible = false
	_ring = MeshInstance3D.new()
	var rp := PlaneMesh.new()
	rp.size = Vector2(2.6, 2.6)
	_ring.mesh = rp
	_ring.material_override = Vis.target_ring_material()
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func _update_guide(delta: float, tp: Vector3, want: bool) -> void:
	var d := Vector3(tp.x - player.global_position.x, 0, tp.z - player.global_position.z)
	if d.length() < 0.01:
		want = false
	_guide_a = move_toward(_guide_a, 1.0 if want else 0.0, delta * 4.0)
	if _guide_a <= 0.001:
		_guide.visible = false
		return
	if want:
		var dir := d.normalized()
		_guide_dir = _guide_dir.slerp(dir, 1.0 - exp(-10.0 * delta)) if _guide_dir.length() > 0.5 else dir
	var f := _guide_dir.normalized() if _guide_dir.length() > 0.01 else Vector3.FORWARD
	_guide.visible = true
	var x := Vector3.UP.cross(-f).normalized()
	var pos := Vector3(player.global_position.x, 0.04, player.global_position.z)
	_guide.global_transform = Transform3D(Basis(x, Vector3.UP, -f), pos)
	_guide_mat.set_shader_parameter("alpha", _guide_a)


func guide_direction() -> Vector3:
	return _guide_dir


func _on_brick_rewarded(pos: Vector3) -> void:
	if not playing or pos == Vector3.ZERO:
		return
	ui.pulse_money()
	if _reward_cool > 0.0:
		return
	_reward_cool = 0.07
	ui.popup_reward(pos + Vector3(0, 0.25, 0))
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
			"cy": player.cam_yaw, "cd2": player.cam_dist},
		"molds": ms,
		"yard": yard.serialize(),
		"cart": cart.serialize(),
		"site": site.serialize() if site != null else {},
		"piles": piles,
		"trough": mud_pit.serialize(),
		"store": store.serialize(),
		"line": automation.serialize(),
		"workers": _workers_pos(),
	}


func _workers_pos() -> Array:
	var out: Array = []
	for w in workers:
		var wk := w as Worker
		out.append({"x": wk.global_position.x, "z": wk.global_position.z})
	return out


func _deserialize(d: Dictionary) -> void:
	var elapsed := float(d.get("_elapsed", 0.0))
	mud_pit.deserialize(d.get("trough", {}))
	store.deserialize(d.get("store", {}))
	automation.call_deferred("deserialize", d.get("line", {}))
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
		player.cam_dist = float(pd.get("cd2", player.cam_dist))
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
