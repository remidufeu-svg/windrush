extends VBoxContainer
## Onglet WING de la page RUSHCUSTOM (scripts/ui/custom_page.gd le charge s'il existe) :
## couleurs de la wing SHOTSAIL du mode WINGFOIL (toile, imprimé secondaire, boudins, accent,
## poignées). Chaque choix est sauvé tout de suite (Custom, section "wing", couleurs "#rrggbb") ;
## la wing en jeu suit en direct (wing_mode.gd écoute Custom.bus().changed).
## make_preview() rend l'aperçu 3D que la page place à droite.

const CustomPage := preload("res://scripts/ui/custom_page.gd")
const Custom := preload("res://scripts/core/custom.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const Shop := preload("res://scripts/core/shop.gd")

const ROWS := [["TOILE", "toile"], ["IMPRIMÉ (demi-tons, logo)", "secondaire"], ["BOUDINS", "boudins"],
	["ACCENT (jonc, marquages)", "accent"], ["POIGNÉES", "poignees"]]
## Réglages du mode BASIQUE de la page RUSHCUSTOM (le reste en AVANCÉ).
const BASIC := ["toile", "secondaire", "boudins"]
## Livrée d'origine "FLUX 5.0" et styles prêts à l'emploi : [nom, toile, secondaire, boudins, accent, poignées]
const PRESETS := [
	["Flux", "#f2f4f5", "#3a3f45", "#f2f4f5", "#f26a1b", "#141619"],
	["Nuit", "#141619", "#3a3f45", "#141619", "#f5c518", "#141619"],
	["Lagon", "#f2f4f5", "#0e5e66", "#1fb5b0", "#f26a1b", "#13204a"],
	["Corail", "#f2665a", "#f2f4f5", "#f2f4f5", "#13204a", "#3a3f45"],
	["Racing", "#1f5fd1", "#f2f4f5", "#13204a", "#dfe03a", "#141619"],
]

var _s := 1.0
var _d: Dictionary = {}
var _swatches: Array = []
var _preview: _WingPreview


func build(s: float) -> void:
	for c in get_children():
		c.queue_free()
	_s = s
	_swatches.clear()
	add_theme_constant_override("separation", roundi(_p(10)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", roundi(_p(8)))
	scroll.add_child(rows)
	for row: Array in ROWS:
		var cap := _caps(str(row[0]))
		rows.add_child(cap)
		var sw = CustomPage._Swatches.new()
		sw.key = str(row[1])
		if not BASIC.has(sw.key):
			CustomPage.adv(cap)
			CustomPage.adv(sw)
		sw.sc = _s
		sw.picked.connect(func(k: String, val: String) -> void:
			UI_SFX.play("click")
			_set_key(k, val))
		rows.add_child(sw)
		_swatches.append(sw)
	add_child(_caps("STYLES"))
	var pr := HFlowContainer.new()
	pr.add_theme_constant_override("h_separation", roundi(_p(6)))
	pr.add_theme_constant_override("v_separation", roundi(_p(6)))
	add_child(pr)
	for i in PRESETS.size():
		var k := i
		var pb := _small(pr, str(PRESETS[i][0]), func() -> void: _set_preset(k))
		Shop.lock_style_button(pb, _preset_dict(k))
	_small(pr, "Réinitialiser", func() -> void: _set_preset(0))
	refresh()
	SetupPanel.upper_buttons(self)


func refresh() -> void:
	_d = Custom.section("wing")
	if _d.is_empty():
		_d = _preset_dict(0)
	_sync()


## Aperçu 3D de la wing, placé par la page dans la moitié droite.
func make_preview() -> Control:
	_preview = _WingPreview.new()
	return _preview


func _p(v: float) -> float:
	return v * _s


func _preset_dict(i: int) -> Dictionary:
	var pr: Array = PRESETS[i]
	var out := {}
	for j in ROWS.size():
		out[ROWS[j][1]] = pr[j + 1]
	return out


func _set_preset(i: int) -> void:
	UI_SFX.play("click")
	_d = _preset_dict(i)
	Custom.set_many("wing", _d)
	_sync()


func _set_key(key: String, val: Variant) -> void:
	_d[key] = val
	Custom.set_many("wing", _d)
	_sync()


func _sync() -> void:
	for sw in _swatches:
		sw.value = str(_d.get(sw.key, ""))
		sw.queue_redraw()
	if _preview != null:
		_preview.rebuild()


func _caps(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "CapsLabel"
	return l


func _small(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _p(38))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


# =====================================================================================
## Aperçu : la wing seule dans son propre monde, rotation lente ; glisser pour tourner autour.
class _WingPreview extends SubViewportContainer:
	var _vp: SubViewport
	var _pivot: Node3D
	var _wing: Node3D
	var _cam: Camera3D
	var _yaw := 2.4
	var _drag := false
	var _idle := 0.0
	var _dirty := true
	var _warm_t := 0.0
	var _warm_f := 0
	var _warm_done := false

	func _ready() -> void:
		stretch = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		_vp = SubViewport.new()
		_vp.own_world_3d = true
		_vp.transparent_bg = true
		_vp.msaa_3d = Viewport.MSAA_4X
		add_child(_vp)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		var sky := Sky.new()
		var ps := ProceduralSkyMaterial.new()
		ps.sky_top_color = Color(0.22, 0.45, 0.82)
		ps.sky_horizon_color = Color(0.7, 0.8, 0.9)
		ps.ground_bottom_color = Color(0.1, 0.25, 0.35)
		ps.ground_horizon_color = Color(0.6, 0.72, 0.82)
		sky.sky_material = ps
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		_vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, -35, 0)
		sun.light_energy = 1.3
		_vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, 150, 0)
		fill.light_energy = 0.5
		_vp.add_child(fill)
		_pivot = Node3D.new()
		_vp.add_child(_pivot)
		_cam = Camera3D.new()
		_cam.fov = 34.0
		_vp.add_child(_cam)
		_cam.current = true
		_cam.position = Vector3(0.0, 1.4, 6.2)
		_cam.look_at(Vector3(0.0, 0.2, 0.0), Vector3.UP)
		rebuild()

	func rebuild() -> void:
		# la wing existe déjà : on recolore en place (pas de reconstruction de 0,5 s à chaque couleur)
		if _wing != null and not _dirty:
			_recolor()
		else:
			_dirty = true

	## Pose la palette sauvée sur les matériaux de la wing déjà construite.
	func _recolor() -> void:
		var wr = preload("res://scripts/player/wing_rig.gd")
		var pal: Dictionary = wr.DEFAULT_PALETTE.duplicate()
		pal.merge(wr.saved_palette(), true)
		for n in _wing.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if str(mi.name) == "Canopy":
				for i in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(i) as ShaderMaterial
					if m != null:
						m.set_shader_parameter("col_base", pal.toile)
						_pal_params(m, pal)
			elif mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				sm.set_shader_parameter("col_base", pal.boudins)
				_pal_params(sm, pal)
			elif str(mi.name) == "Handle" and mi.material_override is StandardMaterial3D:
				(mi.material_override as StandardMaterial3D).albedo_color = pal.poignees

	func _pal_params(m: ShaderMaterial, pal: Dictionary) -> void:
		m.set_shader_parameter("col_toile", pal.toile)
		m.set_shader_parameter("col_second", pal.secondaire)
		m.set_shader_parameter("col_accent", pal.accent)

	func _build_now() -> void:
		_dirty = false
		if _pivot == null:
			return
		if _wing != null:
			_wing.queue_free()
		var wr = preload("res://scripts/player/wing_rig.gd")
		_wing = wr.build(5.0, wr.saved_palette())
		# toile face à la caméra, bord d'attaque en haut, centrée
		_wing.basis = Basis(Vector3.RIGHT, -1.2)
		_pivot.add_child(_wing)
		# centre de la boîte englobante sur l'axe de rotation, caméra reculée pour toute la voile
		var bb := _bounds(_wing, Transform3D.IDENTITY)
		_wing.position = -bb.get_center()
		var r := bb.size.length() * 0.5
		var dist := r / sin(deg_to_rad(_cam.fov * 0.5)) * 0.84
		_cam.position = Vector3(0.0, dist * 0.22, dist)
		_cam.look_at(Vector3.ZERO, Vector3.UP)

	func _bounds(n: Node3D, xf: Transform3D) -> AABB:
		var t := xf * n.transform
		var out := AABB()
		var got := false
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			out = t * (n as MeshInstance3D).get_aabb()
			got = true
		for c in n.get_children():
			if c is Node3D:
				var sub := _bounds(c as Node3D, t)
				if sub.size != Vector3.ZERO:
					out = sub if not got else out.merge(sub)
					got = true
		return out

	func _process(dt: float) -> void:
		if _pivot == null:
			return
		if not is_visible_in_tree():
			# préchauffage caché (remi 20 déc. : 2-3 s de latence en ouvrant WING) : construit la wing puis
			# la fait dessiner 3 images pour compiler les shaders, avant qu'on clique sur l'onglet
			if not _warm_done:
				_warm_t += dt
				if _warm_t > 1.2 and _warm_f == 0:
					if _dirty:
						_build_now()
					_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
					_warm_f = 1
				elif _warm_f > 0:
					_warm_f += 1
					if _warm_f > 4:
						_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
						_warm_done = true
			return
		if _dirty:
			_build_now()
		_idle += dt
		if not _drag and _idle > 2.0:
			_yaw += dt * 0.3
		_pivot.rotation.y = _yaw

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_drag = (e as InputEventMouseButton).pressed
			_idle = 0.0
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			_yaw += (e as InputEventMouseMotion).relative.x * 0.008
			_idle = 0.0
			accept_event()
