extends CanvasLayer
## Debug de l'accueil (remi 18 déc.) : sur l'accueil, Ctrl+H ou Réglages > En jeu > Debug de
## l'accueil ouvre un panneau qui règle la scène en direct :
##  - CAMÉRA  : position, visée, focale, roulis, balancement des pages 1 (accueil) et 2 (menus),
##              travelling, profondeur de champ, grain / vignette / halo (comme le mode photo) ;
##  - CIEL    : heure, soleil, nuages, ciel sombre, pluie, brume, lumière, exposition, luminosité,
##              contraste, saturation, lumière d'appoint ;
##  - MER ET BORD : mer, houle, clapot, et les détails du bord de l'eau (algues, traces d'écume,
##              laisse de mer, galets, bois flotté, petits cailloux, lande, arbres), avec un
##              préréglage BORD ÉPURÉ ;
##  - PERSO   : le planchiste point par point (bassin, buste, tête, épaules, coudes, mains,
##              doigts, genoux, pieds, position et échelle d'ensemble) ;
##  - MATÉRIEL : position et rotation de la planche et de la voile.
## Tout est enregistré (user://home_debug.json) et réappliqué à chaque retour sur l'accueil ;
## EXPORTER écrit un texte lisible (data/home_debug_export.txt) et le copie dans le presse-papiers,
## pour figer les valeurs dans le code. Tab masque / montre le panneau, Échap ferme.
## Inactif il ne coûte rien. Script sans class_name : preload dans main.gd.

signal closed

const SAVE_PATH := "user://home_debug.json"
const EXPORT_PATH := "res://data/home_debug_export.txt"
const FILM_SHADER := preload("res://shaders/photo_film.gdshader")
const PANEL_W := 500.0
const BLUE := Color(0.08, 0.47, 1.0)

const TABS := [["cam", "CAMÉRA"], ["sky", "CIEL"], ["sea", "MER ET BORD"], ["rider", "PERSO"], ["gear", "MATÉRIEL"]]
const SELECT_TABS := ["rider", "gear"]   # onglets où l'on choisit un point à la fois

var main                       # main.gd (accès dynamique)
var active := false
var S := {}                    # valeurs courantes (clé -> float ou bool)
var P: Array = []              # table des paramètres
var _by_key := {}
var _vec_names: Array = []     # noms des retouches Vector3 (clé sans ":i")
var _has_saved := false
var _tab := "cam"
var _grp := {"rider": "Perso entier", "gear": "Planche"}
var _orig := {}                # état d'origine capturé au démarrage de l'accueil
var _swell_applied := [-1.0, -1.0, true]

var _root: Control
var _panel: PanelContainer
var _list: VBoxContainer
var _tab_btns := {}
var _grp_box: HFlowContainer
var _rows := {}
var _toast: Label
var _toast_t := 0.0
var _save_t := -1.0
var _film_layer: CanvasLayer
var _film: ColorRect
var _film_mat: ShaderMaterial


func _init() -> void:
	layer = 21
	visible = false
	set_process(false)
	_build_table()
	for p: Dictionary in P:
		if p.has("k"):
			S[p["k"]] = p["def"]
	_load()


# ----------------------------------------------------------------------------------------
# Table des paramètres
# ----------------------------------------------------------------------------------------

func _f(tab: String, grp: String, key: String, label: String, mn: float, mx: float, step: float, d: float, sc: float = 1.0) -> void:
	var p := {"tab": tab, "grp": grp, "k": key, "label": label, "min": mn, "max": mx, "step": step, "def": d, "bool": false, "sc": sc}
	P.append(p)
	_by_key[key] = p

func _b(tab: String, grp: String, key: String, label: String, d: bool) -> void:
	var p := {"tab": tab, "grp": grp, "k": key, "label": label, "def": d, "bool": true, "sc": 1.0}
	P.append(p)
	_by_key[key] = p

func _btn(tab: String, grp: String, label: String, act: String) -> void:
	P.append({"tab": tab, "grp": grp, "btn": label, "act": act})

## Trois curseurs (x, y, z) pour une retouche Vector3 nommée `vec`. Un libellé vide saute l'axe.
func _v3(tab: String, grp: String, vec: String, labels: Array, mn: float, mx: float, step: float, sc: float = 1.0, defs: Array = [0.0, 0.0, 0.0]) -> void:
	if not _vec_names.has(vec):
		_vec_names.append(vec)
	for i in 3:
		if str(labels[i]) == "":
			continue
		_f(tab, grp, "%s:%d" % [vec, i], str(labels[i]), mn, mx, step, float(defs[i]), sc)

const POS := ["Gauche - droite de l'écran (X)", "Bas - haut (Y)", "Vers la caméra (Z)"]
const ROT := ["Tangage (X)", "Lacet (Y)", "Roulis (Z)"]

func _build_table() -> void:
	# --- CAMÉRA ---
	var g := "PAGE 1 : ACCUEIL"
	_f("cam", g, "cam_x", "Position X (droite +)", -6.0, 8.0, 0.01, 1.0)
	_f("cam", g, "cam_y", "Position Y (hauteur)", 0.2, 6.0, 0.01, 1.85)
	_f("cam", g, "cam_z", "Position Z (recul)", 1.0, 16.0, 0.01, 6.6)
	_f("cam", g, "look_x", "Vise X", -5.0, 5.0, 0.01, 0.45)
	_f("cam", g, "look_y", "Vise Y", -1.0, 4.0, 0.01, 0.62)
	_f("cam", g, "look_z", "Vise Z", -8.0, 6.0, 0.01, -0.7)
	_f("cam", g, "fov", "Champ de vision (deg)", 15.0, 90.0, 0.5, 40.0)
	_f("cam", g, "roll", "Roulis de la caméra (deg)", -25.0, 25.0, 0.1, 0.0)
	_f("cam", g, "sway", "Balancement lent (x)", 0.0, 4.0, 0.05, 1.0)
	g = "PAGE 2 : MENUS (travelling)"
	_f("cam", g, "page_k", "Aperçu : 0 = page 1, 1 = page 2", 0.0, 1.0, 0.01, 0.0)
	_f("cam", g, "pv_x", "Pivot X", -4.0, 4.0, 0.01, 0.6)
	_f("cam", g, "pv_z", "Pivot Z", -4.0, 4.0, 0.01, -0.3)
	_f("cam", g, "b_turn", "Rotation autour du pivot (rad)", -3.2, 3.2, 0.01, 1.05)
	_f("cam", g, "b_dist", "Distance (x)", 0.3, 3.5, 0.01, 1.3)
	_f("cam", g, "b_h", "Hauteur", 0.3, 8.0, 0.01, 2.5)
	_f("cam", g, "bl_x", "Vise X", -8.0, 8.0, 0.01, -0.6)
	_f("cam", g, "bl_y", "Vise Y", -2.0, 5.0, 0.01, 0.9)
	_f("cam", g, "bl_z", "Vise Z", -12.0, 6.0, 0.01, -3.6)
	_f("cam", g, "travel", "Durée du travelling (s)", 0.2, 8.0, 0.1, 1.8)
	g = "PROFONDEUR DE CHAMP"
	_b("cam", g, "dof_on", "Flou du fond", true)
	_f("cam", g, "dof_far", "Début du flou lointain (m)", 1.0, 80.0, 0.5, 12.0)
	_f("cam", g, "dof_trans", "Transition (m)", 1.0, 150.0, 0.5, 26.0)
	_f("cam", g, "dof_amt", "Force du flou", 0.0, 0.3, 0.005, 0.05)
	_b("cam", g, "dofn_on", "Flou de l'avant-plan", false)
	_f("cam", g, "dofn_d", "Fin du flou proche (m)", 0.1, 10.0, 0.05, 1.5)
	_f("cam", g, "dofn_t", "Transition proche (m)", 0.1, 10.0, 0.05, 1.0)
	g = "FILM (comme le mode photo)"
	_f("cam", g, "grain", "Grain", 0.0, 1.0, 0.01, 0.0)
	_f("cam", g, "vig", "Vignettage", 0.0, 1.0, 0.01, 0.0)
	_f("cam", g, "halo", "Halo des hautes lumières", 0.0, 1.0, 0.01, 0.0)
	_f("cam", g, "softhi", "Hautes lumières adoucies", 0.0, 1.0, 0.01, 0.0)
	_f("cam", g, "f_sat", "Saturation du film", 0.0, 2.0, 0.01, 1.0)
	_f("cam", g, "f_con", "Contraste du film", 0.5, 1.6, 0.01, 1.0)
	# --- CIEL ---
	g = "HEURE ET SOLEIL"
	_b("sky", g, "tod_on", "Heure continue (sinon ciel de l'accueil)", false)
	_f("sky", g, "tod", "Heure (h)", 5.5, 21.5, 0.05, 16.0)
	_b("sky", g, "sun_man", "Soleil réglé à la main (sinon celui de l'heure)", true)
	_f("sky", g, "sun_el", "Hauteur du soleil (deg)", -6.0, 75.0, 0.5, 5.5)
	_f("sky", g, "sun_side", "Soleil : écart à droite du cadre (deg)", -120.0, 120.0, 1.0, 8.0)
	g = "MÉTÉO"
	_f("sky", g, "cover", "Nuages", 0.0, 1.0, 0.01, 0.32)
	_f("sky", g, "dark", "Ciel sombre (gros temps)", 0.0, 1.0, 0.01, 0.04)
	_f("sky", g, "rain", "Pluie (ciel)", 0.0, 1.0, 0.01, 0.0)
	_f("sky", g, "mist", "Brume", 0.0, 1.0, 0.01, 0.0)
	g = "LUMIÈRE"
	_f("sky", g, "sun_k", "Énergie du soleil (x)", 0.0, 3.0, 0.01, 1.0)
	_f("sky", g, "amb_k", "Lumière d'ambiance (x)", 0.0, 3.0, 0.01, 1.0)
	_f("sky", g, "fill", "Lumière d'appoint (décor et perso)", 0.0, 2.0, 0.01, 0.6)
	_f("sky", g, "glow_k", "Lueur / glow (x)", 0.0, 3.0, 0.01, 1.0)
	g = "IMAGE"
	_f("sky", g, "exp_k", "Exposition (x)", 0.2, 3.0, 0.01, 1.0)
	_f("sky", g, "bright_k", "Luminosité (x)", 0.5, 1.6, 0.01, 1.0)
	_f("sky", g, "contrast_k", "Contraste (x)", 0.5, 1.6, 0.01, 1.0)
	_f("sky", g, "sat_k", "Saturation de l'image (x)", 0.0, 2.0, 0.01, 1.0)
	_f("sky", g, "decor_sat", "Saturation du décor", 0.0, 1.5, 0.01, 0.88)
	_b("sky", g, "auto_exp", "Exposition automatique", true)
	# --- MER ET BORD ---
	g = "MER"
	_b("sea", g, "sea_tint", "Mer bleue de l'accueil", true)
	_f("sea", g, "swell", "Houle", 0.0, 3.0, 0.01, 0.35)
	_f("sea", g, "chop", "Clapot", 0.0, 2.0, 0.01, 0.5)
	_b("sea", g, "shore_on", "Vagues de bord", true)
	g = "BORD DE L'EAU : SOL"
	_btn("sea", g, "BORD ÉPURÉ (peu de détails)", "preset_shore")
	_f("sea", g, "g_alg", "Algues de l'estran", 0.0, 1.0, 0.01, 1.0)
	_f("sea", g, "g_trace", "Traces d'écume sur le sable", 0.0, 1.0, 0.01, 1.0)
	_f("sea", g, "g_wrack", "Laisse de mer", 0.0, 1.0, 0.01, 1.0)
	_f("sea", g, "g_peb", "Galets et coquilles du sol", 0.0, 1.0, 0.01, 1.0)
	_f("sea", g, "g_foam", "Mousse du ressac", 0.0, 1.0, 0.01, 1.0)
	g = "BORD DE L'EAU : OBJETS"
	_f("sea", g, "dens_shore", "Densité galets, algues, bois, cailloux", 0.0, 1.0, 0.01, 1.0)
	_b("sea", g, "d_galets", "Galets", true)
	_b("sea", g, "d_algues", "Algues posées", true)
	_b("sea", g, "d_bois", "Bois flotté", true)
	_b("sea", g, "d_scan", "Petits cailloux", true)
	_b("sea", g, "d_blocs", "Gros rochers", true)
	_f("sea", g, "dens_lande", "Densité de la lande", 0.0, 1.0, 0.01, 1.0)
	_b("sea", g, "d_lande", "Touffes de lande", true)
	_b("sea", g, "d_veg", "Arbres et buissons", true)
	_b("sea", g, "d_fg", "Herbes et buissons de premier plan", true)
	# --- PERSO ---
	g = "Perso entier"
	_v3("rider", g, "ch_p", POS, -100.0, 100.0, 0.5, 0.01)
	_v3("rider", g, "ch_yaw", ["Lacet (deg)", "", ""], -180.0, 180.0, 1.0)
	_v3("rider", g, "ch_scale", ["Échelle", "", ""], 0.6, 1.4, 0.01, 1.0, [1.0, 0.0, 0.0])
	_b("rider", g, "idle", "Idle animé (respiration, appuis, regard)", true)
	g = "Bassin"
	_v3("rider", g, "pelvis_p", POS, -30.0, 30.0, 0.5, 0.01)
	_v3("rider", g, "pelvis_r", ROT, -45.0, 45.0, 0.5)
	g = "Buste"
	_v3("rider", g, "chest_r", ROT, -45.0, 45.0, 0.5)
	g = "Tête"
	_v3("rider", g, "head_r", ROT, -60.0, 60.0, 0.5)
	g = "Épaule G (droite de l'écran)"
	_v3("rider", g, "shoulder_l", ["Abaissement (deg)", "", ""], -40.0, 40.0, 0.5)
	g = "Épaule D"
	_v3("rider", g, "shoulder_r", ["Abaissement (deg)", "", ""], -40.0, 40.0, 0.5)
	g = "Coude G"
	_v3("rider", g, "elbow_l", ["Direction X", "Direction Y", "Direction Z"], -1.5, 1.5, 0.01)
	g = "Coude D"
	_v3("rider", g, "elbow_r", ["Direction X", "Direction Y", "Direction Z"], -1.5, 1.5, 0.01)
	g = "Main G"
	_v3("rider", g, "hand_l_p", POS, -40.0, 40.0, 0.5, 0.01)
	_v3("rider", g, "hand_l_r", ["Rotation de la paume (deg)", "Doigts : courbure (deg)", ""], -90.0, 90.0, 0.5)
	g = "Main D"
	_v3("rider", g, "hand_r_p", POS, -40.0, 40.0, 0.5, 0.01)
	_v3("rider", g, "hand_r_r", ["Rotation de la paume (deg)", "Doigts : courbure (deg)", ""], -90.0, 90.0, 0.5)
	g = "Genou G"
	_v3("rider", g, "knee_l", ["Direction X", "Direction Y", "Direction Z"], -1.5, 1.5, 0.01)
	g = "Genou D"
	_v3("rider", g, "knee_r", ["Direction X", "Direction Y", "Direction Z"], -1.5, 1.5, 0.01)
	g = "Pied G"
	_v3("rider", g, "foot_l_p", POS, -40.0, 40.0, 0.5, 0.01)
	_v3("rider", g, "foot_l_r", ["Pointe haut / bas (deg)", "Lacet (deg)", ""], -60.0, 60.0, 0.5)
	g = "Pied D"
	_v3("rider", g, "foot_r_p", POS, -40.0, 40.0, 0.5, 0.01)
	_v3("rider", g, "foot_r_r", ["Pointe haut / bas (deg)", "Lacet (deg)", ""], -60.0, 60.0, 0.5)
	# --- MATÉRIEL ---
	g = "Planche"
	_v3("gear", g, "board_p", POS, -150.0, 150.0, 0.5, 0.01)
	_v3("gear", g, "board_r", ROT, -180.0, 180.0, 0.5)
	_b("gear", g, "board_vis", "Planche visible", true)
	g = "Voile"
	_v3("gear", g, "rig_p", POS, -150.0, 150.0, 0.5, 0.01)
	_v3("gear", g, "rig_r", ROT, -180.0, 180.0, 0.5)
	_b("gear", g, "rig_follow", "La voile suit la planche", true)
	_b("gear", g, "rig_vis", "Voile visible", true)


## Retouche Vector3 `name` lue dans S (unités du jeu : mètres, degrés).
func _vec(vn: String) -> Vector3:
	var out := Vector3.ZERO
	for i in 3:
		var k := "%s:%d" % [vn, i]
		if _by_key.has(k):
			out[i] = float(S[k]) * float(_by_key[k]["sc"])
	return out

func _vec_default(vn: String) -> Vector3:
	var out := Vector3.ZERO
	for i in 3:
		var k := "%s:%d" % [vn, i]
		if _by_key.has(k):
			out[i] = float(_by_key[k]["def"]) * float(_by_key[k]["sc"])
	return out

func _changed(key: String) -> bool:
	var p: Dictionary = _by_key[key]
	if p["bool"]:
		return bool(S[key]) != bool(p["def"])
	return absf(float(S[key]) - float(p["def"])) > 0.00001


# ----------------------------------------------------------------------------------------
# Ouverture, fermeture, entrées
# ----------------------------------------------------------------------------------------

func open() -> void:
	if active or main == null or main.get("home") == null:
		return
	active = true
	visible = true
	_capture_orig()
	if _root == null:
		_build_ui()
	_panel.visible = true
	main.menu.hide_all()
	main.home_dbg_k = float(S["page_k"])
	_apply_all()
	_rebuild()
	set_process(true)

func close() -> void:
	if not active:
		return
	active = false
	visible = false
	set_process(false)
	main.home_dbg_k = -1.0
	_flush_save()
	main.menu.show_main()
	closed.emit()

func _input(e: InputEvent) -> void:
	if not active or not (e is InputEventKey):
		return
	var ke := e as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif ke.physical_keycode == KEY_TAB:
		_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	if _save_t >= 0.0:
		_save_t -= dt
		if _save_t < 0.0:
			_flush_save()
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0 and _toast != null:
			_toast.text = ""

## Appelé par main à chaque démarrage de la scène de l'accueil (après la mise en place du ciel).
func on_menu_start() -> void:
	_capture_orig()
	if _has_saved:
		_apply_all()

## Appelé par main quand on quitte l'accueil (avant que le ciel et la mer soient rendus).
func on_menu_stop() -> void:
	if active:
		active = false
		visible = false
		set_process(false)
		main.home_dbg_k = -1.0
	_flush_save()
	if main.sky != null:
		if _orig.has("mist") and not is_equal_approx(main.sky.mist, float(_orig["mist"])):
			main.sky.set_mist(float(_orig["mist"]))
		if main.sky.cam_attr != null:
			main.sky.cam_attr.dof_blur_near_enabled = false
			if _orig.has("auto_exp"):
				main.sky.cam_attr.auto_exposure_enabled = bool(_orig["auto_exp"])
	if _film != null:
		_film.visible = false

func _capture_orig() -> void:
	var sky = main.sky
	if sky == null:
		return
	_orig["mist"] = sky.mist
	if sky.cam_attr != null:
		_orig["auto_exp"] = sky.cam_attr.auto_exposure_enabled


# ----------------------------------------------------------------------------------------
# Application de toutes les valeurs
# ----------------------------------------------------------------------------------------

func _apply_all() -> void:
	if main == null or main.get("home") == null:
		return
	_apply_cam()
	_apply_sky()
	_apply_sea()
	_apply_rider()
	_apply_gear()

func _apply_tab(tab: String) -> void:
	match tab:
		"cam": _apply_cam()
		"sky": _apply_sky()
		"sea": _apply_sea()
		"rider": _apply_rider()
		"gear": _apply_gear()

func _apply_cam() -> void:
	var home = main.home
	home.cam_pos = Vector3(S["cam_x"], S["cam_y"], S["cam_z"])
	home.cam_look = Vector3(S["look_x"], S["look_y"], S["look_z"])
	home.cam_fov = float(S["fov"])
	home.cam_roll = float(S["roll"])
	home.cam_sway = float(S["sway"])
	home.cam_travel_s = float(S["travel"])
	home.pivot = Vector3(S["pv_x"], 0.0, S["pv_z"])
	home.cam_b_turn = float(S["b_turn"])
	home.cam_b_dist = float(S["b_dist"])
	home.cam_b_h = float(S["b_h"])
	home.cam_b_look = Vector3(S["bl_x"], S["bl_y"], S["bl_z"])
	if active:
		main.home_dbg_k = float(S["page_k"])
	var ca = main.sky.cam_attr if main.sky != null else null
	if ca != null:
		ca.dof_blur_far_enabled = bool(S["dof_on"])
		ca.dof_blur_far_distance = float(S["dof_far"])
		ca.dof_blur_far_transition = float(S["dof_trans"])
		ca.dof_blur_amount = float(S["dof_amt"])
		ca.dof_blur_near_enabled = bool(S["dofn_on"])
		ca.dof_blur_near_distance = float(S["dofn_d"])
		ca.dof_blur_near_transition = float(S["dofn_t"])
	_apply_film()

func _apply_film() -> void:
	var on := _changed("grain") or _changed("vig") or _changed("halo") or _changed("softhi") or _changed("f_sat") or _changed("f_con")
	if not on:
		if _film != null:
			_film.visible = false
		return
	if _film == null:
		_film_layer = CanvasLayer.new()
		_film_layer.layer = 1   # sous l'interface (calque 2), au-dessus du post-traitement
		main.add_child(_film_layer)
		_film = ColorRect.new()
		_film.name = "HomeFilm"
		_film.set_anchors_preset(Control.PRESET_FULL_RECT)
		_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_film_mat = ShaderMaterial.new()
		_film_mat.shader = FILM_SHADER
		_film.material = _film_mat
		_film_layer.add_child(_film)
	_film.visible = true
	var m := _film_mat
	m.set_shader_parameter("grain", float(S["grain"]))
	m.set_shader_parameter("vig", float(S["vig"]))
	m.set_shader_parameter("halation", float(S["halo"]))
	m.set_shader_parameter("soft_hi", float(S["softhi"]))
	m.set_shader_parameter("sat", float(S["f_sat"]))
	m.set_shader_parameter("contrast", float(S["f_con"]))
	var vs := get_viewport().get_visible_rect().size
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))

func _apply_sky() -> void:
	var sky = main.sky
	var home = main.home
	if sky == null:
		return
	var d := {}
	var tod_on := bool(S["tod_on"])
	if tod_on:
		d["tod"] = float(S["tod"])
	if (not tod_on) or bool(S["sun_man"]):
		var sea_d: Vector3 = home.global_transform.basis * Vector3(0.0, 0.0, -1.0)
		d["az"] = rad_to_deg(atan2(sea_d.x, sea_d.z)) - float(S["sun_side"])
		d["el"] = float(S["sun_el"])
	for k: String in ["cover", "dark", "rain", "sun_k", "amb_k", "glow_k", "exp_k", "bright_k", "contrast_k", "sat_k"]:
		if _changed(k):
			d[k] = float(S[k])
	sky.set_menu_debug(d)
	if not is_equal_approx(sky.mist, float(S["mist"])):
		sky.set_mist(float(S["mist"]))
	if home._fill != null:
		home._fill.light_energy = float(S["fill"])
	if home.coast != null:
		home.coast.set_saturation(float(S["decor_sat"]))
	if sky.cam_attr != null and _orig.has("auto_exp"):
		sky.cam_attr.auto_exposure_enabled = bool(S["auto_exp"]) and bool(_orig["auto_exp"])

func _apply_sea() -> void:
	var m = main
	if m.ocean != null:
		m.ocean.set_menu_tint(bool(S["sea_tint"]))
	var sw := float(S["swell"])
	var ch := float(S["chop"])
	var sh := bool(S["shore_on"])
	if m.waves != null and (not is_equal_approx(sw, _swell_applied[0]) or not is_equal_approx(ch, _swell_applied[1]) or sh != _swell_applied[2]):
		_swell_applied = [sw, ch, sh]
		m.waves.swell_boost = sw
		m.waves.chop = ch
		m.waves.shore_on = sh
		m.waves.rebuild(Settings.wind_to_dir(), Settings.wind_ms(), Settings.swell_m)
		if m.ocean != null:
			m.ocean.update_waves()
	var coast = m.home.coast
	if coast == null:
		return
	# sol : shader
	var mat := coast.get("_mat_ground") as ShaderMaterial
	if mat != null:
		for k: String in ["g_alg", "g_trace", "g_wrack", "g_peb", "g_foam"]:
			mat.set_shader_parameter(k, float(S[k]))
	# objets
	var ds := float(S["dens_shore"])
	var dl := float(S["dens_lande"])
	_set_mm(coast.get_node_or_null("Galets"), bool(S["d_galets"]), ds)
	_set_mm(coast.get_node_or_null("Lande"), bool(S["d_lande"]), dl)
	var alg: Node = coast.get_node_or_null("Algues")
	if alg != null:
		for c in alg.get_children():
			_set_mm(c, bool(S["d_algues"]), ds)
	var bois: Node = coast.get_node_or_null("BoisFlotte")
	if bois != null:
		for c in bois.get_children():
			_set_mm(c, bool(S["d_bois"]), ds)
	for c in coast.find_children("Scan_*", "MultiMeshInstance3D", true, false):
		_set_mm(c, bool(S["d_scan"]), ds)
	var blocs: Node = coast.get_node_or_null("Blocs")
	if blocs != null:
		for c in blocs.get_children():
			if not str(c.name).begins_with("Scan_"):
				(c as Node3D).visible = bool(S["d_blocs"])
	var veg: Node = coast.get_node_or_null("Vegetation")
	if veg != null:
		for c in veg.get_children():
			(c as Node3D).visible = bool(S["d_fg"]) if str(c.name).begins_with("fg_") else bool(S["d_veg"])

func _set_mm(n: Node, on: bool, dens: float) -> void:
	var mi := n as MultiMeshInstance3D
	if mi == null or mi.multimesh == null:
		return
	mi.visible = on
	mi.multimesh.visible_instance_count = -1 if dens >= 0.999 else int(round(float(mi.multimesh.instance_count) * dens))

func _apply_rider() -> void:
	var home = main.home
	var d := {}
	for vn: String in _vec_names:
		if not _by_key.has(vn + ":0"):
			continue
		var tab: String = _by_key[vn + ":0"]["tab"]
		if tab != "rider":
			continue
		var v := _vec(vn)
		if not v.is_equal_approx(_vec_default(vn)):
			d[vn] = v
	home.dbg = d
	home.dbg_idle = bool(S["idle"])
	home.apply_char_dbg()

func _apply_gear() -> void:
	var home = main.home
	var g := {}
	for vn: String in ["board_p", "board_r", "rig_p", "rig_r"]:
		g[vn] = _vec(vn)
	for k: String in ["rig_follow", "board_vis", "rig_vis"]:
		g[k] = bool(S[k])
	home.dbg_gear = g
	home.apply_gear_dbg()


# ----------------------------------------------------------------------------------------
# Interface
# ----------------------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 15
	_root.theme = th
	add_child(_root)
	_panel = PanelContainer.new()
	_panel.anchor_bottom = 1.0
	_panel.offset_right = PANEL_W
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.88)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var title := Label.new()
	title.text = "DEBUG ACCUEIL"
	title.add_theme_font_size_override("font_size", 22)
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Tab : masquer / afficher     Échap : fermer     Ctrl+H : ouvrir / fermer"
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.add_theme_font_size_override("font_size", 12)
	v.add_child(hint)
	# aperçu des pages
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	v.add_child(nav)
	nav.add_child(_mk_btn("VOIR PAGE 1", func() -> void: _set_page(0.0)))
	nav.add_child(_mk_btn("VOIR PAGE 2", func() -> void: _set_page(1.0)))
	# onglets
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	v.add_child(tabs)
	for t in TABS:
		var b := Button.new()
		b.text = str(t[1])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = t[0]
		b.pressed.connect(func() -> void: _select_tab(tid))
		tabs.add_child(b)
		_tab_btns[tid] = b
	_grp_box = HFlowContainer.new()
	_grp_box.add_theme_constant_override("h_separation", 4)
	_grp_box.add_theme_constant_override("v_separation", 4)
	v.add_child(_grp_box)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	sc.add_child(_list)
	_toast = Label.new()
	_toast.modulate = Color(0.5, 0.8, 1.0)
	v.add_child(_toast)
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("h_separation", 6)
	foot.add_theme_constant_override("v_separation", 6)
	v.add_child(foot)
	foot.add_child(_mk_btn("EXPORTER", _export))
	foot.add_child(_mk_btn("RÉINITIALISER L'ONGLET", func() -> void: _reset(_tab)))
	foot.add_child(_mk_btn("TOUT RÉINITIALISER", func() -> void: _reset("")))
	foot.add_child(_mk_btn("FERMER", close))

func _mk_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b

func _set_page(k: float) -> void:
	S["page_k"] = k
	_save_t = 0.6
	if active:
		main.home_dbg_k = k
	if _rows.has("page_k"):
		_sync_row("page_k")

func _select_tab(t: String) -> void:
	_tab = t
	_rebuild()

func _rebuild() -> void:
	for tid in _tab_btns:
		(_tab_btns[tid] as Button).set_pressed_no_signal(tid == _tab)
	# sélecteur de point (PERSO, MATÉRIEL)
	for c in _grp_box.get_children():
		c.queue_free()
	var is_sel := SELECT_TABS.has(_tab)
	_grp_box.visible = is_sel
	if is_sel:
		var seen: Array = []
		for p: Dictionary in P:
			if p["tab"] == _tab and not seen.has(p["grp"]):
				seen.append(p["grp"])
		if not seen.has(_grp[_tab]):
			_grp[_tab] = seen[0]
		for gname: String in seen:
			var b := Button.new()
			b.text = gname
			b.toggle_mode = true
			b.button_pressed = gname == _grp[_tab]
			b.add_theme_font_size_override("font_size", 13)
			b.pressed.connect(func() -> void:
				_grp[_tab] = gname
				_rebuild())
			_grp_box.add_child(b)
	for c in _list.get_children():
		c.queue_free()
	_rows.clear()
	var last := ""
	for p: Dictionary in P:
		if p["tab"] != _tab:
			continue
		if is_sel and p["grp"] != _grp[_tab]:
			continue
		if not is_sel and p["grp"] != last:
			last = p["grp"]
			var h := Label.new()
			h.text = last
			h.add_theme_font_size_override("font_size", 17)
			h.add_theme_color_override("font_color", BLUE.lightened(0.35))
			var sp := Control.new()
			sp.custom_minimum_size.y = 6
			_list.add_child(sp)
			_list.add_child(h)
		_add_row(p)

func _add_row(p: Dictionary) -> void:
	if p.has("btn"):
		var act: String = p["act"]
		_list.add_child(_mk_btn(str(p["btn"]), func() -> void: _action(act)))
		return
	var key: String = p["k"]
	if p["bool"]:
		var cb := CheckBox.new()
		cb.text = str(p["label"])
		cb.button_pressed = bool(S[key])
		cb.toggled.connect(func(on: bool) -> void: _put(key, on))
		_list.add_child(cb)
		_rows[key] = {"check": cb}
		return
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = str(p["label"])
	l.custom_minimum_size.x = 170
	l.clip_text = true
	l.tooltip_text = str(p["label"])
	h.add_child(l)
	var sl := HSlider.new()
	sl.min_value = float(p["min"])
	sl.max_value = float(p["max"])
	sl.step = float(p["step"])
	sl.value = float(S[key])
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size.x = 120
	h.add_child(sl)
	var sp := SpinBox.new()
	sp.min_value = float(p["min"])
	sp.max_value = float(p["max"])
	sp.step = float(p["step"])
	sp.value = float(S[key])
	sp.custom_minimum_size.x = 92
	h.add_child(sp)
	sl.value_changed.connect(func(x: float) -> void: _put(key, x))
	sp.value_changed.connect(func(x: float) -> void: _put(key, x))
	_list.add_child(h)
	_rows[key] = {"slider": sl, "spin": sp}

func _sync_row(key: String) -> void:
	var r: Dictionary = _rows[key]
	if r.has("check"):
		(r["check"] as CheckBox).set_pressed_no_signal(bool(S[key]))
	else:
		(r["slider"] as HSlider).set_value_no_signal(float(S[key]))
		(r["spin"] as SpinBox).set_value_no_signal(float(S[key]))

func _put(key: String, v) -> void:
	var p: Dictionary = _by_key[key]
	S[key] = bool(v) if p["bool"] else float(v)
	if _rows.has(key):
		_sync_row(key)
	_apply_tab(p["tab"])
	_save_t = 0.6

func _action(act: String) -> void:
	match act:
		"preset_shore":
			var vals := {"dens_shore": 0.25, "g_alg": 0.3, "g_trace": 0.35, "g_wrack": 0.25, "g_peb": 0.25, "g_foam": 0.7, "d_bois": false, "d_algues": false, "d_scan": false}
			for k: String in vals:
				S[k] = vals[k]
			_apply_sea()
			_rebuild()
			_save_t = 0.6
			_say("Bord épuré appliqué")

func _reset(tab: String) -> void:
	for p: Dictionary in P:
		if p.has("k") and (tab == "" or p["tab"] == tab):
			S[p["k"]] = p["def"]
	if tab == "":
		_grp = {"rider": "Perso entier", "gear": "Planche"}
	_apply_all()
	if active:
		main.home_dbg_k = float(S["page_k"])
	_rebuild()
	_save_t = 0.2
	_say("Valeurs d'origine rétablies")

func _say(t: String) -> void:
	if _toast != null:
		_toast.text = t
		_toast_t = 4.0


# ----------------------------------------------------------------------------------------
# Sauvegarde et export
# ----------------------------------------------------------------------------------------

func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return
	for k in data:
		if _by_key.has(k):
			var p: Dictionary = _by_key[k]
			S[k] = bool(data[k]) if p["bool"] else float(data[k])
			_has_saved = true

func _flush_save() -> void:
	_save_t = -1.0
	var out := {}
	for p: Dictionary in P:
		if p.has("k") and _changed(p["k"]):
			out[p["k"]] = S[p["k"]]
	_has_saved = not out.is_empty()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))

func _export() -> void:
	var lines: Array[String] = []
	lines.append("DEBUG ACCUEIL : valeurs modifiées (le reste est d'origine)")
	lines.append("")
	var cur_tab := ""
	var vec_done := {}
	for p: Dictionary in P:
		if not p.has("k"):
			continue
		var key: String = p["k"]
		if not _changed(key):
			continue
		if p["tab"] != cur_tab:
			cur_tab = p["tab"]
			lines.append("")
			lines.append("[%s]" % str(cur_tab).to_upper())
		var vn: String = key.split(":")[0]
		if key.contains(":"):
			if vec_done.has(vn):
				continue
			vec_done[vn] = true
			var v := _vec(vn)
			lines.append("%s = Vector3(%s, %s, %s)   # %s" % [vn, _n(v.x), _n(v.y), _n(v.z), str(p["grp"])])
		elif p["bool"]:
			lines.append("%s = %s   # %s" % [key, "true" if bool(S[key]) else "false", str(p["label"])])
		else:
			lines.append("%s = %s   # %s" % [key, _n(float(S[key])), str(p["label"])])
	lines.append("")
	lines.append("Unités : positions en mètres, rotations en degrés (tangage X, lacet Y, roulis Z).")
	lines.append("Page 1 : cam_x/y/z = CAM_POS, look_x/y/z = CAM_LOOK, fov = CAM_FOV (home_scene.gd).")
	lines.append("Page 2 : pv = PIVOT, b_turn = CAM_B_TURN, b_dist = CAM_B_DIST, b_h = CAM_B_H, bl = CAM_B_LOOK, travel = CAM_TRAVEL_S.")
	var txt := "\n".join(lines)
	DisplayServer.clipboard_set(txt)
	var path := EXPORT_PATH
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		path = "user://home_debug_export.txt"
		f = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
	_say("Exporté (presse-papiers + %s)" % path.get_file())

static func _n(x: float) -> String:
	return String.num(x, 4)
