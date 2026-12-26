extends Control
## Studio photo du matériel (remi 20 déc.) : un cyclo bleu, n'importe quelle planche, voile, wing,
## aileron ou foil en combinaison, lumière de studio réglable, caméra libre (orbite, zoom, focale),
## export PNG haute résolution (fond bleu ou transparent) pour les photos produit.
## Le matériel affiché est indépendant de l'inventaire : tout le catalogue est disponible.
## Pas de class_name : const PhotoStudio := preload("res://scripts/ui/photo_studio.gd").

signal closed

const WingRig := preload("res://scripts/player/wing_rig.gd")
const BackArrow := preload("res://scripts/ui/back_arrow.gd")
const CUSTOM_FILE := "user://studio_photo.cfg"

# --- Catalogue -------------------------------------------------------------------------------
const BOARDS := [["none", "AUCUNE"], ["slalom", "SLALOM"], ["bernard", "BERNARD"], ["rocket", "STARSHIPS"],
		["wave", "WAVE"], ["foil", "FOIL"], ["wingfoil", "SKYWING"]]
const SAILS := [["none", "AUCUNE"], ["slalom", "FREERIDE"], ["race", "RACE"], ["rafale", "SLALOM CAM"],
		["foil", "FOIL RACE"], ["wave", "WAVE"], ["wing", "WING"]]
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const SAIL_SIZES := [3.3, 4.0, 4.7, 5.3, 5.8, 6.3, 6.8, 7.3, 7.8, 8.4]
const WING_SIZES := [3.0, 4.0, 5.0, 6.0, 7.0]
const FIN_SIZES := [36.0, 40.0, 44.0, 48.0]
const BG := [
	["bleu", "BLEU", Color(0.04, 0.22, 0.62)],
	["nuit", "BLEU NUIT", Color(0.025, 0.07, 0.17)],
	["ciel", "CIEL", Color(0.42, 0.66, 0.93)],
	["blanc", "BLANC", Color(0.72, 0.73, 0.75)],
	["gris", "GRIS", Color(0.26, 0.28, 0.31)],
	["noir", "NOIR", Color(0.015, 0.016, 0.02)],
]
## yaw (deg, 0 = depuis la poupe), pitch (deg), part de l'objet cadré (1 = tout)
const VIEWS := [
	["tq_av", "3/4 AVANT", 215.0, 20.0],
	["tq_ar", "3/4 ARRIÈRE", 35.0, 20.0],
	["profil", "PROFIL", 90.0, 4.0],
	["face", "FACE", 180.0, 6.0],
	["dessus", "DESSUS", 90.0, 80.0],
	["bas", "CONTRE-PLONGÉE", 205.0, -12.0],
]
const LIGHTS := [
	["studio", "STUDIO"], ["doux", "DOUX"], ["contre", "CONTRE-JOUR"], ["drama", "DRAMATIQUE"],
]
const FORMATS := [
	["16_9", "1920 x 1080", Vector2i(1920, 1080)],
	["4k", "3840 x 2160", Vector2i(3840, 2160)],
	["carre", "2048 x 2048", Vector2i(2048, 2048)],
	["portrait", "1600 x 2000", Vector2i(1600, 2000)],
	["tiktok", "1080 x 1920", Vector2i(1080, 1920)],
]

# --- État ------------------------------------------------------------------------------------
var st := {
	"board": "slalom", "vol": 0.0, "fin": 44.0, "wing_cm2": 1750.0, "sail": "slalom", "sail_m2": 7.8,
	"sheet": 0.32, "roll": 0.0, "view": "tq_av", "light": "studio", "bg": "bleu", "fmt": "16_9",
	"transparent": false, "mm": 45.0, "yaw": 215.0, "pitch": 20.0, "dist": 6.0, "tx": 0.0, "ty": 0.8,
	"tz": 0.0, "shadow": true, "floor_refl": 0.0,
}

var _s := 1.0
var _vp: SubViewport
var _cont: SubViewportContainer
var _cam: Camera3D
var _env: Environment
var _world_env: WorldEnvironment
var _rig_l: Node3D                 # lumières, tournent avec la caméra (photographe)
var _key: DirectionalLight3D
var _fill: DirectionalLight3D
var _rim: DirectionalLight3D
var _cyclo: MeshInstance3D
var _cyclo_mat: StandardMaterial3D
var _obj: Node3D                   # tout le matériel (inclinable)
var _hull: Node3D
var _board: Node3D
var _rig: SailRig
var _wing: Node3D
var _floor_y := 0.0
## Panneau placé pour que la flèche et le titre tombent au même endroit que sur les autres pages.
const PANEL_W := 440.0
const PANEL_PAD := 18.0
const HEAD_H := 64.0
const PANEL_X := BackArrow.MARGIN - PANEL_PAD
const PANEL_Y := BackArrow.POS.y + BackArrow.BOX.y * 0.5 - HEAD_H * 0.5 - PANEL_PAD
var _panel: PanelContainer
var _pad: Control
var _toast: Label
var _toast_t := 0.0
var _opt_groups := {}              # id -> {btns: Array, vals: Array}
var _vol_box: HFlowContainer
var _fin_box: HFlowContainer
var _sail_box: HFlowContainer
var _build_pending := true
var _orbit := false
var _pan := false
var _fit_pending := true
var _saved_shape := ["slalom", 0.0]
var _opened := false


func build(s: float) -> void:
	_s = s
	theme = UITheme.make(s)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_state()
	_cont = SubViewportContainer.new()
	_cont.stretch = true
	_cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.transparent_bg = false
	_vp.use_debanding = true
	_cont.add_child(_vp)
	_build_world()
	_pad = Control.new()
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	_pad.gui_input.connect(_on_pad_input)
	add_child(_pad)
	_build_panel()
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", int(26 * s))
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_toast.add_theme_constant_override("shadow_offset_x", 2)
	_toast.add_theme_constant_override("shadow_offset_y", 2)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_bottom = -_p(36)
	_toast.offset_top = -_p(80)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	add_child(_toast)
	visible = false


func _p(v: float) -> float:
	return v * _s


## Ouverture : on repart du matériel du joueur la première fois seulement.
func open() -> void:
	_saved_shape = [str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0))]
	_opened = true
	visible = true
	if size.x < 10.0 or size.y < 10.0:
		size = get_viewport_rect().size
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rebuild_gear()
	_apply_all()
	_fit_pending = true


func close() -> void:
	if not _opened:
		return
	_opened = false
	_save_state()
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# la forme active de Gear sert à placer le rider : on remet celle du joueur
	Gear.use_shape(str(_saved_shape[0]), float(_saved_shape[1]))
	closed.emit()


# --- Monde 3D --------------------------------------------------------------------------------

func _build_world() -> void:
	_world_env = WorldEnvironment.new()
	_env = Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	# ciel de studio : boîte à lumière claire en haut, sol sombre (reflets de la carbone et du vernis)
	ps.sky_top_color = Color(0.92, 0.95, 1.0)
	ps.sky_horizon_color = Color(0.78, 0.82, 0.9)
	ps.ground_horizon_color = Color(0.5, 0.55, 0.62)
	ps.ground_bottom_color = Color(0.12, 0.14, 0.18)
	ps.sky_energy_multiplier = 1.0
	sky.sky_material = ps
	_env.background_mode = Environment.BG_COLOR
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.0
	_env.ssao_enabled = true
	_env.ssao_radius = 0.6
	_env.ssao_intensity = 1.4
	_env.glow_enabled = true
	_env.glow_intensity = 0.25
	_env.glow_hdr_threshold = 1.2
	_world_env.environment = _env
	_vp.add_child(_world_env)

	_rig_l = Node3D.new()
	_vp.add_child(_rig_l)
	_key = DirectionalLight3D.new()
	_key.shadow_enabled = true
	_key.light_angular_distance = 2.2
	_key.shadow_blur = 2.0
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_key.directional_shadow_max_distance = 60.0
	_rig_l.add_child(_key)
	_fill = DirectionalLight3D.new()
	_rig_l.add_child(_fill)
	_rim = DirectionalLight3D.new()
	_rig_l.add_child(_rim)

	# cyclo : sol plat qui se relève en mur tout autour, d'un seul tenant (aucune couture)
	_cyclo = MeshInstance3D.new()
	_cyclo.mesh = _cyclo_mesh(9.0, 5.0, 11.0)
	_cyclo_mat = StandardMaterial3D.new()
	_cyclo_mat.vertex_color_use_as_albedo = true
	_cyclo_mat.roughness = 1.0
	_cyclo_mat.metallic_specular = 0.0
	_cyclo_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_cyclo.material_override = _cyclo_mat
	_cyclo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vp.add_child(_cyclo)

	_obj = Node3D.new()
	_vp.add_child(_obj)
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 80.0
	_vp.add_child(_cam)
	_cam.current = true


## Surface de révolution : plateau plat (rayon flat), congé (rayon curve), mur droit (hauteur wall).
func _cyclo_mesh(flat: float, curve: float, wall: float) -> ArrayMesh:
	var prof: Array = []   # [r, y]
	prof.append(Vector2(0.0, 0.0))
	prof.append(Vector2(flat, 0.0))
	var n := 14
	for i in range(1, n + 1):
		var a := float(i) / n * PI * 0.5
		prof.append(Vector2(flat + sin(a) * curve, curve - cos(a) * curve))
	prof.append(Vector2(flat + curve, curve + wall))
	var seg := 72
	var st_ := SurfaceTool.new()
	st_.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in prof.size() - 1:
		var p0: Vector2 = prof[j]
		var p1: Vector2 = prof[j + 1]
		for i in seg:
			var a0 := TAU * float(i) / seg
			var a1 := TAU * float(i + 1) / seg
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v01 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v10 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			for tri in [[v00, v10, v01], [v01, v10, v11]]:
				var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				# normale vers l'intérieur de la cuvette (là où est la caméra)
				var mid: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				var inward := Vector3(-mid.x, curve * 0.0 + 1.0, -mid.z)
				if nrm.dot(inward) < 0.0 and mid.y < curve:
					nrm = -nrm
				elif mid.y >= curve and nrm.dot(Vector3(-mid.x, 0.0, -mid.z)) < 0.0:
					nrm = -nrm
				for v in tri:
					# pool de lumière : clair au centre, plus sombre vers le mur
					var rr := Vector2(v.x, v.z).length() / (flat + curve)
					var k := clampf(1.0 - pow(clampf(rr - 0.25, 0.0, 1.0), 1.6) * 0.75, 0.2, 1.0)
					st_.set_color(Color(k, k, k))
					st_.set_normal(nrm)
					st_.add_vertex(v)
	return st_.commit()


# --- Matériel --------------------------------------------------------------------------------

func _rebuild_gear() -> void:
	_build_pending = false
	for c in _obj.get_children():
		c.queue_free()
	_hull = Node3D.new()
	_hull.name = "Hull"
	_obj.add_child(_hull)
	_board = null
	_rig = null
	_wing = null
	var bm := str(st.board)
	var sm := str(st.sail)
	if bm != "none":
		var vol := Gear.snap_volume(bm, float(st.vol))
		var cm2 := float(st.wing_cm2)
		_board = Gear.build_board(Color(1.0, 0.42, 0.18), float(st.fin), bm, vol, cm2)
		_hull.add_child(_board)
		Gear.set_mast_foot(_board, float(UITheme.sget("mast_foot", 0.5)))
	if sm == "wing":
		_wing = WingRig.build(float(st.sail_m2) if float(st.sail_m2) <= 7.0 else 5.0, WingRig.saved_palette())
		_obj.add_child(_wing)
	elif sm != "none":
		_rig = SailRig.new()
		_hull.add_child(_rig)
		_rig.configure(float(st.sail_m2), float(UITheme.sget("outhaul", 0.5)), sm, float(UITheme.sget("boom_h", 0.5)))
		_rig.position = Gear.MAST_TRACK_BACK.lerp(Gear.MAST_TRACK_FRONT, float(UITheme.sget("mast_foot", 0.5)))
	_pose_sail()
	_place_on_floor()


func _pose_sail() -> void:
	if _rig != null:
		_rig.rotation = Vector3.ZERO
		_rig.set_state(1.0, float(st.sheet), 0.2, 0.55, 0.0, 0.0)
	if _wing != null:
		var hb := Vector3(0.0, 1.15, -0.3)
		if _board == null:
			hb = Vector3(0.0, 1.3, 0.0)
		_wing.position = hb
		_wing.rotation = Vector3(deg_to_rad(-16.0), deg_to_rad(90.0 + float(st.sheet) * 40.0), 0.0)


## Le matériel repose sur le sol du cyclo par son point le plus bas.
func _place_on_floor() -> void:
	_obj.rotation = Vector3(0.0, 0.0, deg_to_rad(float(st.roll)))
	_obj.position = Vector3.ZERO
	var out: Array = []
	_bounds(_obj, Transform3D.IDENTITY, out)
	if out.is_empty():
		_floor_y = 0.0
		return
	var bb: AABB = out[0]
	_obj.position.y = -bb.position.y + 0.01
	_floor_y = 0.0


static func _bounds(n: Node3D, xf: Transform3D, out: Array) -> void:
	var t := xf * n.transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and n.visible:
		var bb: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if out.is_empty():
			out.append(bb)
		else:
			out[0] = (out[0] as AABB).merge(bb)
	for c in n.get_children():
		if c is Node3D:
			_bounds(c as Node3D, t, out)


## Cadre l'objet : centre et distance pour tenir dans l'image à la focale courante.
func _fit_camera() -> void:
	_fit_pending = false
	var out: Array = []
	_bounds(_obj, Transform3D.IDENTITY, out)
	if out.is_empty():
		return
	var bb: AABB = (out[0] as AABB)
	var c := bb.get_center()
	st.tx = c.x
	st.ty = c.y
	st.tz = c.z
	var vfov := deg_to_rad(_cam.fov)
	var aspect := maxf(_free_aspect(), 0.5)
	var th := tan(vfov * 0.5) * 0.9
	var tw := th * aspect
	var yaw := deg_to_rad(float(st.yaw))
	var pit := deg_to_rad(clampf(float(st.pitch), -40.0, 88.0))
	var dir := Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit))
	var fwd := -dir
	var rt := fwd.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT
	var up := rt.cross(fwd).normalized()
	var need := 0.5
	for i in 8:
		var cn := bb.position + Vector3(bb.size.x * float(i & 1), bb.size.y * float((i >> 1) & 1), bb.size.z * float((i >> 2) & 1))
		var rel := cn - c
		need = maxf(need, absf(rel.dot(rt)) / tw - rel.dot(fwd))
		need = maxf(need, absf(rel.dot(up)) / th - rel.dot(fwd))
	st.dist = need
	_apply_cam()


# --- Caméra et lumière ---------------------------------------------------------------------

func _mm_fov(mm: float) -> float:
	# plein format : hauteur de capteur 24 mm (champ vertical)
	return rad_to_deg(2.0 * atan(12.0 / mm))


## Zone libre à droite du panneau (le sujet y est centré à l'aperçu).
func _free_aspect() -> float:
	var w := size.x - _p(PANEL_X + PANEL_W)
	return maxf(w, 100.0) / maxf(size.y, 1.0)


func _apply_cam() -> void:
	_cam.fov = _mm_fov(float(st.mm))
	var yaw := deg_to_rad(float(st.yaw))
	var pit := deg_to_rad(clampf(float(st.pitch), -40.0, 88.0))
	var tgt := Vector3(float(st.tx), float(st.ty), float(st.tz))
	var d := maxf(float(st.dist), 0.5)
	var dir := Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit))
	_cam.position = tgt + dir * d
	_cam.look_at(tgt, Vector3.UP if absf(st.pitch) < 85.0 else Vector3.FORWARD)
	# l'aperçu décale le cadre pour centrer le sujet dans la zone libre (pas à l'export)
	var shift := _p(PANEL_X + PANEL_W) * 0.5 / maxf(size.y, 1.0)
	var vh := 2.0 * d * tan(deg_to_rad(_cam.fov) * 0.5)
	_cam.h_offset = -shift * vh if _panel != null and _panel.visible else 0.0
	_rig_l.rotation.y = yaw


func _apply_light() -> void:
	var id := str(st.light)
	_key.shadow_enabled = bool(st.shadow)
	_key.light_color = Color(1.0, 0.97, 0.93)
	_fill.shadow_enabled = false
	_rim.shadow_enabled = false
	var amb := 0.4
	match id:
		"doux":
			# grande source douce : peu d'ombre, beaucoup de remplissage
			_key.rotation_degrees = Vector3(-62.0, -20.0, 0.0)
			_key.light_energy = 1.0
			_key.light_angular_distance = 6.0
			_fill.rotation_degrees = Vector3(-18.0, 55.0, 0.0)
			_fill.light_energy = 0.7
			_rim.rotation_degrees = Vector3(-24.0, 190.0, 0.0)
			_rim.light_energy = 0.6
			amb = 0.7
		"contre":
			_key.rotation_degrees = Vector3(-26.0, 160.0, 0.0)
			_key.light_energy = 2.4
			_key.light_color = Color(1.0, 0.93, 0.82)
			_key.light_angular_distance = 3.0
			_fill.rotation_degrees = Vector3(-15.0, -25.0, 0.0)
			_fill.light_energy = 0.55
			_rim.rotation_degrees = Vector3(-40.0, 205.0, 0.0)
			_rim.light_energy = 0.9
			amb = 0.35
		"drama":
			_key.rotation_degrees = Vector3(-28.0, -78.0, 0.0)
			_key.light_energy = 2.6
			_key.light_angular_distance = 1.2
			_fill.rotation_degrees = Vector3(-10.0, 120.0, 0.0)
			_fill.light_energy = 0.12
			_rim.rotation_degrees = Vector3(-30.0, 215.0, 0.0)
			_rim.light_energy = 1.2
			_rim.light_color = Color(0.75, 0.88, 1.0)
			amb = 0.22
		_:
			_key.rotation_degrees = Vector3(-50.0, -38.0, 0.0)
			_key.light_energy = 1.7
			_key.light_angular_distance = 2.4
			_fill.rotation_degrees = Vector3(-20.0, 48.0, 0.0)
			_fill.light_energy = 0.5
			_rim.rotation_degrees = Vector3(-28.0, 200.0, 0.0)
			_rim.light_energy = 0.75
			amb = 0.4
	if id != "drama":
		_rim.light_color = Color(1, 1, 1)
	_env.ambient_light_energy = amb
	_key.shadow_blur = 1.0 + _key.light_angular_distance * 0.3


func _apply_bg() -> void:
	var col := Color(0.07, 0.3, 0.74)
	for b in BG:
		if b[0] == st.bg:
			col = b[2]
	_cyclo_mat.albedo_color = col
	_env.background_color = col * 0.45
	_cyclo.visible = not bool(st.transparent)
	_vp.transparent_bg = bool(st.transparent)
	_env.background_mode = Environment.BG_CLEAR_COLOR if bool(st.transparent) else Environment.BG_COLOR


func _apply_all() -> void:
	_apply_light()
	_apply_bg()
	_place_on_floor()
	_apply_cam()


# --- Panneau ---------------------------------------------------------------------------------

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_bottom = 1.0
	_panel.offset_left = _p(PANEL_X)
	_panel.offset_top = _p(PANEL_Y)
	_panel.offset_bottom = -_p(24)
	_panel.offset_right = _p(PANEL_X + PANEL_W)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.06, 0.11, 0.80)
	sb.border_color = UITheme.LINE
	sb.set_border_width_all(1)
	sb.set_content_margin_all(_p(PANEL_PAD))
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", roundi(_p(10)))
	_panel.add_child(outer)
	var title := Label.new()
	title.text = "STUDIO PHOTO"
	title.add_theme_font_override("font", UITheme.font_title())
	title.add_theme_font_size_override("font_size", UITheme.px(BackArrow.TITLE_PX, _s))
	title.add_theme_color_override("font_color", Color.WHITE)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(_p(BackArrow.GAP)))
	head.custom_minimum_size.y = _p(HEAD_H)
	outer.add_child(head)
	var back := BackArrow.new()
	back.sc = _s
	back.pressed.connect(close)
	head.add_child(back)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", roundi(_p(8)))
	sc.add_child(box)

	_section(box, "PLANCHE")
	_opt(box, "board", BOARDS, str(st.board), func(v: String) -> void:
		st.board = v
		st.vol = 0.0
		_refresh_sizes()
		_rebuild_gear()
		_fit_pending = true)
	_vol_box = _flow(box)
	_fin_box = _flow(box)
	_section(box, "VOILE / WING")
	_opt(box, "sail", SAILS, str(st.sail), func(v: String) -> void:
		st.sail = v
		if v == "wing" and not WING_SIZES.has(float(st.sail_m2)):
			st.sail_m2 = 5.0
		elif v != "wing":
			st.sail_m2 = SailSizes.nearest(v, float(st.sail_m2), SAIL_SIZES)
		_refresh_sizes()
		_rebuild_gear()
		_fit_pending = true)
	_sail_box = _flow(box)
	_slider(box, "BORDÉE", 0.0, 0.9, 0.01, float(st.sheet), func(v: float) -> void:
		st.sheet = v
		_pose_sail()
		_place_on_floor())
	_slider(box, "INCLINAISON", -35.0, 35.0, 1.0, float(st.roll), func(v: float) -> void:
		st.roll = v
		_place_on_floor())
	_refresh_sizes()

	_section(box, "VUE")
	_opt(box, "view", VIEWS.map(func(v: Array) -> Array: return [v[0], v[1]]), str(st.view), func(v: String) -> void:
		for w in VIEWS:
			if w[0] == v:
				st.view = v
				st.yaw = float(w[2])
				st.pitch = float(w[3])
		_fit_pending = true)
	_slider(box, "FOCALE (mm)", 24.0, 135.0, 1.0, float(st.mm), func(v: float) -> void:
		st.mm = v
		_fit_pending = true)
	var hint := Label.new()
	hint.text = "Clic gauche : orbite   Molette : zoom   Clic milieu : déplacer"
	hint.add_theme_font_size_override("font_size", int(_p(15)))
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	_section(box, "LUMIÈRE")
	_opt(box, "light", LIGHTS, str(st.light), func(v: String) -> void:
		st.light = v
		_apply_light())
	_check(box, "OMBRES PORTÉES", bool(st.shadow), func(on: bool) -> void:
		st.shadow = on
		_apply_light())

	_section(box, "FOND")
	_opt(box, "bg", BG.map(func(b: Array) -> Array: return [b[0], b[1]]), str(st.bg), func(v: String) -> void:
		st.bg = v
		_apply_bg())
	_check(box, "FOND TRANSPARENT (export)", bool(st.transparent), func(on: bool) -> void:
		st.transparent = on
		_apply_bg())

	_section(box, "FORMAT")
	_opt(box, "fmt", FORMATS.map(func(f: Array) -> Array: return [f[0], f[1]]), str(st.fmt), func(v: String) -> void:
		st.fmt = v)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(_p(10)))
	outer.add_child(row)
	var fit := Button.new()
	fit.text = "CADRER"
	fit.theme_type_variation = "BigButton"
	fit.custom_minimum_size = Vector2(_p(130), _p(52))
	fit.pressed.connect(func() -> void: _fit_pending = true)
	row.add_child(fit)
	var shot := Button.new()
	shot.text = "PHOTO"
	shot.theme_type_variation = "BigButton"
	shot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shot.custom_minimum_size = Vector2(_p(130), _p(52))
	shot.pressed.connect(take_photo)
	row.add_child(shot)


func _section(box: Control, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", int(_p(22)))
	l.modulate = Color(0.55, 0.78, 1.0)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, _p(4))
	box.add_child(sp)
	box.add_child(l)


func _flow(box: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", roundi(_p(6)))
	f.add_theme_constant_override("v_separation", roundi(_p(6)))
	box.add_child(f)
	return f


## Choix unique : rangée de boutons à bascule.
func _opt(box: Control, id: String, items: Array, cur: String, cb: Callable) -> void:
	var f := _flow(box)
	var grp := ButtonGroup.new()
	var btns: Array = []
	for it in items:
		var b := Button.new()
		b.text = str(it[1])
		b.toggle_mode = true
		b.button_group = grp
		b.custom_minimum_size = Vector2(0, _p(38))
		b.set_pressed_no_signal(str(it[0]) == cur)
		var v := str(it[0])
		b.pressed.connect(func() -> void: cb.call(v))
		f.add_child(b)
		btns.append(b)
	_opt_groups[id] = {"btns": btns, "vals": items.map(func(it: Array) -> String: return str(it[0]))}


func _set_opt(id: String, v: String) -> void:
	var g: Dictionary = _opt_groups.get(id, {})
	if g.is_empty():
		return
	for i in (g.vals as Array).size():
		(g.btns[i] as Button).set_pressed_no_signal(g.vals[i] == v)


func _check(box: Control, txt: String, on: bool, cb: Callable) -> void:
	var c := CheckButton.new()
	c.text = txt
	c.button_pressed = on
	c.toggled.connect(func(v: bool) -> void: cb.call(v))
	box.add_child(c)


func _slider(box: Control, txt: String, lo: float, hi: float, step: float, v: float, cb: Callable) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = txt
	l.custom_minimum_size = Vector2(_p(150), 0)
	l.add_theme_font_size_override("font_size", int(_p(18)))
	h.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0, _p(28))
	sl.value_changed.connect(func(x: float) -> void: cb.call(x))
	h.add_child(sl)
	box.add_child(h)


## Volumes, aileron ou aile, tailles de voile : selon la planche et la voile choisies.
func _refresh_sizes() -> void:
	for f in [_vol_box, _fin_box, _sail_box]:
		for c in (f as Control).get_children():
			c.queue_free()
	var bm := str(st.board)
	if bm != "none":
		var vols: Array = Gear.BOARD_VOLUMES.get(bm, [])
		if float(st.vol) <= 0.0:
			st.vol = Gear.default_volume(bm)
		for v in vols:
			_size_btn(_vol_box, "%d L" % roundi(float(v)), absf(float(v) - float(st.vol)) < 0.5, func() -> void:
				st.vol = float(v)
				_rebuild_gear()
				_fit_pending = true)
		if bm == "foil" or bm == "wingfoil":
			var sizes: Array = Gear.FOIL_SIZES if bm == "foil" else Gear.WFOIL_SIZES
			if not sizes.has(float(st.wing_cm2)):
				st.wing_cm2 = float(sizes[2])
			for w in sizes:
				_size_btn(_fin_box, "%d cm²" % roundi(float(w)), absf(float(w) - float(st.wing_cm2)) < 1.0, func() -> void:
					st.wing_cm2 = float(w)
					_rebuild_gear()
					_fit_pending = true)
		else:
			for fcm in FIN_SIZES:
				_size_btn(_fin_box, "%d cm" % roundi(float(fcm)), absf(float(fcm) - float(st.fin)) < 0.5, func() -> void:
					st.fin = float(fcm)
					_rebuild_gear()
					_fit_pending = true)
	var sm := str(st.sail)
	if sm != "none":
		for a in (WING_SIZES if sm == "wing" else SAIL_SIZES.filter(func(x: float) -> bool: return SailSizes.fits(sm, x))):
			_size_btn(_sail_box, "%s m²" % UITheme.fr(float(a)), absf(float(a) - float(st.sail_m2)) < 0.05, func() -> void:
				st.sail_m2 = float(a)
				_rebuild_gear()
				_fit_pending = true)


func _size_btn(parent: Control, txt: String, on: bool, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, _p(34))
	b.set_pressed_no_signal(on)
	var grp: ButtonGroup = parent.get_meta("grp") if parent.has_meta("grp") else null
	if grp == null:
		grp = ButtonGroup.new()
		parent.set_meta("grp", grp)
	b.button_group = grp
	b.pressed.connect(func() -> void:
		cb.call()
		_refresh_sizes())
	parent.add_child(b)


# --- Entrées --------------------------------------------------------------------------------

func _on_pad_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_pan = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			st.dist = maxf(0.6, float(st.dist) * 0.92)
			_apply_cam()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			st.dist = minf(40.0, float(st.dist) * 1.09)
			_apply_cam()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _orbit:
			st.yaw = fposmod(float(st.yaw) - mm.relative.x * 0.35, 360.0)
			st.pitch = clampf(float(st.pitch) + mm.relative.y * 0.3, -30.0, 88.0)
			_apply_cam()
		elif _pan:
			var k := float(st.dist) * 0.0016
			var rt := _cam.global_transform.basis.x
			var up := _cam.global_transform.basis.y
			var d := (-rt * mm.relative.x + up * mm.relative.y) * k
			st.tx = float(st.tx) + d.x
			st.ty = float(st.ty) + d.y
			st.tz = float(st.tz) + d.z
			_apply_cam()


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
			KEY_ENTER, KEY_KP_ENTER:
				take_photo()
				get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not visible:
		return
	if _fit_pending and size.x > 10.0:
		_fit_camera()
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t / 0.6, 0.0, 1.0) if _toast_t < 0.6 else 1.0


# --- Photo ----------------------------------------------------------------------------------

## Rend la scène à la taille choisie : le viewport d'aperçu change de taille le temps d'une image.
func render_image(px: Vector2i) -> Image:
	var old_msaa := _vp.msaa_3d
	var old_fov := _cam.fov
	var old_keep := _cam.keep_aspect
	var old_off := _cam.h_offset
	_cam.h_offset = 0.0
	# même cadre que l'aperçu : format plus large = on garde la hauteur ; plus étroit = la largeur
	var asp := float(px.x) / float(px.y)
	var scr := maxf(_free_aspect(), 0.3)
	if asp < scr:
		_cam.keep_aspect = Camera3D.KEEP_WIDTH
		_cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(old_fov) * 0.5) * scr))
	_cont.stretch = false
	_vp.size = px
	_vp.msaa_3d = Viewport.MSAA_8X
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	_cam.fov = old_fov
	_cam.keep_aspect = old_keep
	_cam.h_offset = old_off
	_vp.msaa_3d = old_msaa
	_cont.stretch = true
	return img


func take_photo() -> void:
	var px := Vector2i(1920, 1080)
	for f in FORMATS:
		if f[0] == st.fmt:
			px = f[2]
	_panel.visible = false
	var img := await render_image(px)
	_panel.visible = true
	var path := _save(img)
	_say("Photo enregistrée : " + path if path != "" else "Impossible d'enregistrer la photo")


func _save(img: Image) -> String:
	var nm := "studio_%s_%s_%s.png" % [str(st.board), str(st.sail), Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")]
	var dirs: Array = []
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pics != "":
		dirs.append(pics.path_join("WINDRUSH").path_join("studio"))
	dirs.append(ProjectSettings.globalize_path("user://studio"))
	for dir in dirs:
		if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
			continue
		var p: String = dir.path_join(nm)
		if img.save_png(p) == OK:
			return p
	return ""


func _say(t: String) -> void:
	_toast.text = t
	_toast_t = 4.0
	_toast.modulate.a = 1.0


# --- Mémoire des réglages ------------------------------------------------------------------

func _load_state() -> void:
	var cf := ConfigFile.new()
	if cf.load(CUSTOM_FILE) == OK:
		for k in ["board", "sail", "view", "light", "bg", "fmt"]:
			if cf.has_section_key("studio", k):
				st[k] = str(cf.get_value("studio", k))
		for k in ["vol", "fin", "wing_cm2", "sail_m2", "sheet", "roll", "mm"]:
			if cf.has_section_key("studio", k):
				st[k] = float(cf.get_value("studio", k))
		for k in ["transparent", "shadow"]:
			if cf.has_section_key("studio", k):
				st[k] = bool(cf.get_value("studio", k))
	else:
		# première ouverture : le matériel du joueur
		st.board = str(UITheme.sget("board_model", "slalom"))
		st.vol = float(UITheme.sget("board_l", 0.0))
		st.fin = float(UITheme.sget("fin_cm", 44.0))
		st.sail = str(UITheme.sget("sail_model", "slalom"))
		st.sail_m2 = float(UITheme.sget("sail_m2", 7.8))
		st.wing_cm2 = float(UITheme.sget("foil_cm2", 1750.0))
	for w in VIEWS:
		if w[0] == st.view:
			st.yaw = float(w[2])
			st.pitch = float(w[3])


func _save_state() -> void:
	var cf := ConfigFile.new()
	for k in ["board", "sail", "view", "light", "bg", "fmt", "vol", "fin", "wing_cm2", "sail_m2", "sheet", "roll", "mm", "transparent", "shadow"]:
		cf.set_value("studio", k, st[k])
	cf.save(CUSTOM_FILE)
