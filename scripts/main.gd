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
var workers: Array = []
var automation: AutomationSystem
var marker: Node3D
var allow_save_in_test := false
var objective_target := Vector3.ZERO
var _objective := ""
var _autosave := 0.0
var _obstacles: Array = []
var _confetti: CPUParticles3D


func _ready() -> void:
	Game.world = self
	builder = WorldBuilder.new()
	builder.build(self)
	_build_stations()
	var save := {}
	if not Game.autotest or FileAccess.file_exists("user://autotest_phase2"):
		save = Game.read_save()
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
	_update_zones()
	if Game.loaded_from_save:
		Game.toast.emit("Kayıt yüklendi — kaldığın yerden devam")
	else:
		Game.toast.emit("Hoş geldin usta! Çamur haznesinden çamur alarak başla.")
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
	cm.top_radius = 0.28
	cm.bottom_radius = 0.0
	cm.height = 0.5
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
	_sync_workers()
	automation.refresh(Game.conveyor_level(), site)
	_update_zones()


func _sync_workers() -> void:
	var want := {Worker.Role.CARRIER: int(Game.upgrades["carriers"]), Worker.Role.MAKER: int(Game.upgrades["makers"])}
	for role in want.keys():
		var have := 0
		for w in workers:
			if (w as Worker).role == role:
				have += 1
		while have < int(want[role]):
			spawn_worker(role, Vector3(-1.0 + have * 0.8, 0, 7.0 + (1.2 if role == Worker.Role.MAKER else 0.0)))
			have += 1


func spawn_worker(role: int, at: Vector3) -> Worker:
	var w := Worker.new()
	w.role = role
	w.world = self
	w.name = "Worker%d" % workers.size()
	add_child(w)
	w.global_position = at
	workers.append(w)
	return w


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
	for w in workers:
		var wk := w as Worker
		if not wk.is_busy() and wk.cart == null:
			wk.start_action("celebrate", 1.0, noop)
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
	var show_panel := func(): ui.show_completed(title, reward, xp_gain, next_title)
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
					t = "Malzeme tamam — ustalar tuğlaları yerine diziyor"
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
	_compute_objective()
	if objective_target != Vector3.INF:
		var d := Vector2(player.global_position.x - objective_target.x, player.global_position.z - objective_target.z).length()
		marker.visible = d > 2.6
		marker.global_position = objective_target + Vector3(0, 2.7 + sin(Time.get_ticks_msec() * 0.004) * 0.18, 0)
		marker.rotation.y += delta * 2.0
	else:
		marker.visible = false
	_autosave += delta
	if _autosave > 15.0:
		_autosave = 0.0
		Game.save_game()


# ------------------------------------------------------------------ kayıt
func serialize() -> Dictionary:
	var ms := []
	for m in molds:
		ms.append((m as MoldStation).serialize())
	var piles := []
	for n in get_tree().get_nodes_in_group("interactables"):
		if n is BrickPile:
			piles.append((n as BrickPile).serialize())
	var ws := []
	for w in workers:
		ws.append((w as Worker).serialize())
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
		"workers": ws,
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
	for wd in d.get("workers", []):
		var w := spawn_worker(int(wd.get("role", 0)), Vector3(float(wd.get("x", 0.0)), 0, float(wd.get("z", 7.0))))
		var wk := int(wd.get("k", 0))
		var wn := int(wd.get("n", 0))
		if wk != BrickInventory.Kind.NONE and wn > 0:
			w.inv.set_load(wk, wn)


func reset_game() -> void:
	Game.reset_save()
	Game.reset_state()
	get_tree().reload_current_scene()
