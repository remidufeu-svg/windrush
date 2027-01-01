extends Control
## Fiche produit de la SURF SHOP (remi 18 déc.) : popup plein écran sur la boutique.
## Vue 3D du matos qui tourne (glisser pour tourner, molette pour zoomer), description, fiche technique,
## jauges VIT / PLAN / VIR / SAUT, roue de performance selon le vent, bouton ÉQUIPER / ACHETER.
## Ouverture animée (panneau, texte, jauges, roue). Données : scripts/core/shop.gd + INFO ci-dessous.
## Sert aussi à l'atelier de CUSTOM (rack_workshop.gd) : open(id, opts) montre alors l'objet du joueur (son décor, sa
## taille) et ajoute le bouton CUSTOMISER.
## Pas de class_name.

signal closed
signal customize

const StudioLight := preload("res://scripts/ui/studio_light.gd")
const PadUi := preload("res://scripts/ui/pad_ui.gd")
const Shop := preload("res://scripts/core/shop.gd")
const Wallet := preload("res://scripts/core/wallet.gd")
const ShopStyle := preload("res://scripts/ui/shop_style.gd")
const UI_SFX := preload("res://scripts/audio/ui_sfx.gd")
const GearS := preload("res://scripts/player/gear.gd")
const SailRigS := preload("res://scripts/player/sail_rig.gd")
const SailDesignS := preload("res://scripts/player/sail_design.gd")
const ShopArt := preload("res://scripts/ui/shop_art.gd")
const ShopModels := preload("res://scripts/ui/shop_models.gd")

const DW := 1920.0
const DH := 1080.0
const VIEW := Rect2(30.0, 20.0, 1000.0, 1040.0)     # vue 3D : toute la moitié gauche de l'écran
const COL2 := 1090.0                                 # colonne de texte (droite)
const COLW := 730.0
const CLOSE_R := Rect2(1790.0, 44.0, 76.0, 76.0)
const BTN_Y := 972.0
## Objet au repos : trois quarts face, léger balancement. Jamais un tour complet, qui le montrait par la tranche.
const REST_YAW := 0.42
const SWAY := 0.3
const INTRO := 1.0                                   # durée du tour d'ouverture (s)
static var _warmed := false
const SECTORS := 10
const KTS0 := 6.0
const KTS_STEP := 4.0

## Par objet : texte de présentation, plage de vent [planer, idéal mini, idéal maxi, limite], et pour une
## voile : lattes, cams, tailles, aperçu (m², style). Planches : les cotes viennent de Gear.board_specs.
## Plages de vent indicatives (nœuds), à ajuster avec les mesures du jeu.
const INFO := {
	"board_rocket": {"story": "La planche qui pardonne tout. Large, volumineuse, elle déjauge tôt et reste stable quand le clapot se lève. Parfaite pour apprendre à envoyer, puis pour s'amuser sans se poser de questions.",
		"model": "rocket", "wind": [12.0, 15.0, 26.0, 36.0]},
	"board_slalom": {"story": "Une fusée taillée pour la ligne droite. Le nez se lève, la carène file sur le clapot, et il faut la guider d'une main ferme dans les virements. Ce n'est pas la plus facile, c'est la plus rapide.",
		"model": "slalom", "wind": [15.0, 19.0, 32.0, 40.0]},
	"board_bernard": {"story": "La planche des finales. Carbone apparent, rails tranchants, une carène qui ne touche presque plus l'eau : elle accélère encore quand les autres plafonnent. Elle ne pardonne rien dans les empannages, et elle se mérite.",
		"model": "bernard", "wind": [16.0, 20.0, 34.0, 42.0]},
	"board_wave": {"story": "Courte, vive, nerveuse. Elle pivote sur place, enchaîne les bottoms et les tops sur la face des vagues, et se réceptionne comme un chat. À l'aise dès que ça déferle.",
		"model": "wave", "wind": [14.0, 17.0, 28.0, 38.0]},
	"board_foil": {"story": "Dès 8 nœuds, la coque quitte l'eau et le monde devient silencieux. On vole au-dessus du clapot, la vitesse monte sans effort. Exigeante au décollage, magique en vol.",
		"model": "foil", "wind": [8.0, 10.0, 22.0, 30.0]},
	"sail_freeride": {"story": "Puissante dès les premiers nœuds, douce dans les rafales. Un profil généreux et facile à régler, pour des sessions longues et sereines.",
		"sail_model": "slalom", "area": 6.0, "preset": 0, "wind": [12.0, 15.0, 25.0, 35.0],
		"rows": [["LATTES", "5"], ["CAMS", "0"], ["TAILLES", "5,3 - 8,4 M²"]]},
	"sail_slalom": {"story": "Sept lattes, trois cams, un profil fixe et tendu comme une aile. Elle transforme chaque rafale en vitesse pure. Elle demande un bon gréement, elle le rend en pointe.",
		"sail_model": "rafale", "area": 7.0, "preset": 2, "wind": [15.0, 19.0, 30.0, 38.0],
		"rows": [["LATTES", "7"], ["CAMS", "3"], ["TAILLES", "5,8 - 8,4 M²"]]},
	"sail_foil": {"story": "Conçue pour voler. Wishbone court pour que la bordure reste loin de l'eau, profil stable et trois cams : elle décolle plus tôt, pompe plus fort et garde l'aile calme en vol. Un peu moins de puissance au planing classique.",
		"sail_model": "foil", "area": 5.8, "preset": 1, "wind": [8.0, 11.0, 24.0, 32.0],
		"rows": [["LATTES", "6"], ["CAMS", "3"], ["TAILLES", "4,5 - 7,8 M²"]]},
	"sail_wave": {"story": "Trois lattes, pas de cambers, une chute qui s'ouvre dans les rafales. Légère au bout des bras, elle pivote dans les surfs et pardonne les réceptions. Faite pour les vagues, pas pour la pointe.",
		"sail_model": "wave", "area": 4.7, "preset": 0, "wind": [16.0, 20.0, 35.0, 45.0],
		"rows": [["LATTES", "3"], ["CAMS", "0"], ["TAILLES", "3,3 - 5,8 M²"]]},
	"sail_race": {"story": "La voile des podiums. Quatre cams, un profil qui ne bouge pas d'un millimètre et une réserve de vitesse que peu savent exploiter.",
		"sail_model": "race", "area": 7.5, "preset": 4, "wind": [16.0, 20.0, 32.0, 40.0],
		"rows": [["LATTES", "7"], ["CAMS", "4"], ["TAILLES", "5,8 - 8,4 M²"]]},
}

var _id := ""
var _t := 0.0
var _closing := false
var _ct := 0.0
var _armed := false
var _msg := ""
var _msg_t := 0.0
var _hover := ""                  # "primary" | "close" | ""
var _btn_primary := Rect2()
var _btn_custom := Rect2()        # CUSTOMISER (atelier), vide sinon
var _opts: Dictionary = {}        # voir open()
var _sc := 1.0
var _off := Vector2.ZERO
var _view: SubViewportContainer
var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _cam_dist := 5.0
var _zoom := 1.0
var _drag := false
var _t_view := 0.0
var _idle := 0.0
var _rig: Node3D
var _is_sail := false
var _built := false
var _view_pending := false
var tex: Texture2D                # image de la carte, posée par la page avant open() : affichée tout de suite, puis remplacée par la 3D
var _orient := Basis.IDENTITY     # orientation libre de l'objet (tous les axes)
var _free := false                # le joueur a tourné l'objet : on garde son orientation
var _drag_btn := 0
var _glow: GradientTexture2D
var _bt := -1.0                   # temps depuis un achat (< 0 : aucun)
var _spent := 0
var _parts: Array = []            # éclats : {p, v, rot, w, c, life}


## opts (atelier de CUSTOM) : mine = objet du joueur, vol = volume (L), area = surface (m²), custom = bouton CUSTOMISER,
## equip = Callable appelé à la place de Shop.equip, worn = toujours montré comme équipé.
func open(id: String, opts: Dictionary = {}) -> void:
	_id = id
	_opts = opts
	_hover = ""
	_drag = false
	_free = false
	_t = 0.0
	_closing = false
	_ct = 0.0
	_armed = false
	_bt = -1.0
	_parts.clear()
	_msg = ""
	_zoom = 1.0
	_idle = 0.0
	_orient = Basis.IDENTITY
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	# la vue 3D se construit après la première image : la fiche s'affiche tout de suite
	_free_view()
	_view_pending = true
	var cols: Array = ShopStyle.CARD_BLUE
	var g := Gradient.new()
	var c: Color = (cols[0] as Color).lightened(0.3)
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(c.r, c.g, c.b, 0.55), Color(c.r, c.g, c.b, 0.2), Color(c.r, c.g, c.b, 0.0)])
	_glow = GradientTexture2D.new()
	_glow.gradient = g
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 256
	_glow.height = 256
	set_process(true)
	set_process_input(true)
	grab_focus()
	var sb := Shop.bus()
	if not sb.changed.is_connected(_on_changed):
		sb.changed.connect(_on_changed)
	queue_redraw()


func _on_changed() -> void:
	queue_redraw()


# --- Manette (pad_ui.gd) ---

func _enter_tree() -> void:
	PadUi.scope(self, 40)
	add_to_group("pad_spin")


func pad_active() -> bool:
	return is_visible_in_tree() and _id != "" and not _closing


func pad_first() -> Control:
	return self


func pad_focus_rect() -> Rect2:
	return get_global_transform() * _pr(_btn_primary) if _btn_primary.size.x > 0.0 else Rect2()


func pad_shape(g: float) -> PackedVector2Array:
	var r := pad_focus_rect().grow(g)
	return ShopStyle.para(r, r.size.y * ShopStyle.SKEW)


func pad_badges() -> Array:
	var l: Array = [["b:1", get_global_transform() * _pr(CLOSE_R)]]
	if _btn_custom.size.x > 0.0:
		l.append(["b:2", get_global_transform() * _pr(_btn_custom)])
	return l


func pad_press(b: int) -> bool:
	if b != JOY_BUTTON_X or _btn_custom.size.x <= 0.0:
		return false
	UI_SFX.play("click")
	_finish_close()
	customize.emit()
	return true


func pad_hints() -> Array:
	return [["b:0", "Valider"], ["b:1", "Fermer"], ["stick_r", "Tourner l'objet"]]


func pad_spin(dx: float) -> void:
	_free = true
	_orient = (Basis(Vector3.UP, dx) * _orient).orthonormalized()
	_idle = 0.0


## La fiche cache tout ce qu'il y a derrière : fond opaque, ouverture finie, fermeture pas commencée.
func covers() -> bool:
	return visible and _t > 0.3 and not _closing


func close() -> void:
	if _closing:
		return
	_closing = true
	_ct = 0.0
	UI_SFX.play("back")


func _finish_close() -> void:
	visible = false
	set_process(false)
	_free_view()
	closed.emit()


# --- 3D ------------------------------------------------------------------------

## Infos d'un objet : table INFO pour les modèles 3D, déduites de l'objet (taille, volume) pour les autres.
## Plages de vent indicatives : une grande surface plane tôt et supporte moins de vent.
static func _join(a: Array) -> String:
	var parts: PackedStringArray = []
	for x in a:
		parts.append(str(int(float(x))))
	return " / ".join(parts)


static func _info_of(id: String) -> Dictionary:
	if INFO.has(id):
		return INFO[id]
	var it: Dictionary = Shop.item(id)
	var kind := str(it.get("kind", ""))
	var k := 0.5
	var k2 := 0.5
	var out := {"story": str(it.get("desc", ""))}
	match kind:
		"front":
			var lo := float(it.area)
			var hi := float(it.area)
			for x in it.get("sizes", [it.area]):
				lo = minf(lo, float(x))
				hi = maxf(hi, float(x))
			k = clampf((hi - 1100.0) / 1300.0, 0.0, 1.0)
			k2 = clampf((lo - 1100.0) / 1300.0, 0.0, 1.0)
			out["rows"] = [["SURFACES", _join(it.get("sizes", [it.area])) + " CM²"]]
		"wing":
			var lo2 := float(it.area)
			var hi2 := float(it.area)
			for x in it.get("sizes", [it.area]):
				lo2 = minf(lo2, float(x))
				hi2 = maxf(hi2, float(x))
			k = clampf((hi2 - 3.0) / 4.0, 0.0, 1.0)
			k2 = clampf((lo2 - 3.0) / 4.0, 0.0, 1.0)
			out["rows"] = [["SURFACES", _join(it.get("sizes", [it.area])) + " M²"]]
		"wboard":
			k = 0.5
			k2 = 0.5
			out["model"] = "wingfoil"
			out["vol"] = float(it.vol)
			out["rows"] = [["VOLUMES", _join(it.get("sizes", [it.vol])) + " L"]]
		"boom":
			out["nowheel"] = true
			var bid := str(it.set.boom_model)
			out["rows"] = [["MATIÈRE", "ALUMINIUM" if bid == "alu" else "CARBONE"],
				["BORDURE", "RÉGLABLE EN NAVIGATION" if bid == "pro" else "RÉGLÉE À TERRE"]]
			return out
		"fin":
			out["nowheel"] = true
			out["rows"] = [["TAILLES", _join(it.sizes) + " CM"]]
			return out
		_:
			out["nowheel"] = true
			if kind == "helmet" or kind == "vest":   # casquette et lunettes : aucun effet en jeu
				out["rows"] = [["EFFET", "-25 % FINS PERDUS"]]
			return out
	# grande surface = plane tôt ; petite surface = supporte plus de vent (plage couvrant toutes les tailles du modèle)
	var plane := 14.0 - 6.5 * k
	var ideal_hi := 34.0 - 14.0 * k2
	out["wind"] = [plane, plane + 3.0, ideal_hi, ideal_hi + 8.0]
	return out


## Infos de l'objet ouvert, avec la taille du joueur quand la fiche vient de l'atelier.
func _info() -> Dictionary:
	var info: Dictionary = _info_of(_id)
	if _opts.is_empty():
		return info
	info = info.duplicate(true)
	if _opts.has("vol"):
		info["vol"] = float(_opts.vol)
	if _opts.has("area"):
		info["area"] = float(_opts.area)
		info["mine_rows"] = [["SURFACE", "%s M²" % UITheme.fr(float(_opts.area))]]
	return info


func _free_view() -> void:
	if _view != null:
		_view.queue_free()
	_view = null
	_vp = null
	_pivot = null
	_cam = null
	_rig = null


## Monde 3D de l'aperçu : lumière neutre, la même que TON MATÉRIEL et CUSTOM.
func _stage(vp: SubViewport) -> void:
	StudioLight.add(vp, Vector3(-38, -35, 0))


## Construit l'objet de l'item : planche (Gear.build_board) ou voile (SailRig).
func _build_item(id: String, holder: Node3D, info: Dictionary) -> Node3D:
	var it: Dictionary = Shop.item(id)
	if ShopModels.is_model(it):
		return ShopModels.build(it, holder, bool(_opts.get("mine", false)), float(_opts.get("size", 0.0)))
	if str(it.cat) == "sail":
		var rig: Node3D = SailRigS.new()
		holder.add_child(rig)
		var mine := bool(_opts.get("mine", false))   # atelier : la voile garde le décor du joueur
		if not mine:
			rig.set("follow_player", false)
		rig.call("configure", float(info.get("area", 6.5)), 0.5, str(info.get("sail_model", "slalom")), 0.5)
		if not mine:
			rig.call("set_design", SailDesignS.preset(int(info.get("preset", 0))), false)
		StudioLight.sail(rig as SailRig)
		rig.rotation_degrees = Vector3(0, -90, 0)
		rig.call("set_state", 1.0, 0.25, 0.6, 0.3, 0.0, 0.0)
		return rig
	var model := str(info.get("model", "slalom"))
	var vol: float = float(info.get("vol", GearS.default_volume(model)))
	var accent: Color = (ShopStyle.BOARD_ACCENT.get(id, ShopStyle.CARD_BLUE[0]) as Color).lightened(0.25)
	var node: Node3D = GearS.build_board(accent, 44.0, model, vol)
	holder.add_child(node)
	# la forme active de Gear sert à placer le rider : on remet celle du joueur
	GearS.use_shape(str(UITheme.sget("board_model", "slalom")), float(UITheme.sget("board_l", 0.0)))
	return node


func _make_view() -> void:
	_view_pending = false
	_free_view()
	var it: Dictionary = Shop.item(_id)
	_is_sail = str(it.cat) == "sail"
	if ShopArt.has_art(it) and not ShopModels.is_model(it):
		return        # repli : visuel dessiné si pas de modèle 3D
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	StudioLight.quality(_vp)
	_view.add_child(_vp)
	_stage(_vp)
	var info := _info()
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	var holder := Node3D.new()
	_pivot.add_child(holder)
	_rig = _build_item(_id, holder, info) if _is_sail else null
	if ShopModels.is_model(it):
		_build_item(_id, holder, info)
		# modèles du jeu : légère inclinaison pour voir le dessus (aile de foil, wing), casque et gilet de face
		var kind := str(it.get("kind", ""))
		if kind == "front":
			holder.basis = Basis.from_euler(Vector3(deg_to_rad(40.0), 0.0, 0.0))
		elif kind == "wing":
			holder.basis = Basis.from_euler(Vector3(deg_to_rad(30.0), 0.0, 0.0))
		elif kind == "helmet":
			holder.basis = Basis.from_euler(Vector3(deg_to_rad(10.0), 0.0, 0.0))
	elif not _is_sail:
		_build_item(_id, holder, info)
		# planche : l'axe le plus long à la verticale, nez en haut
		var b0 := _bounds(holder, Transform3D.IDENTITY, AABB(), false)
		var sz := b0.size
		if sz.x >= sz.z and sz.x >= sz.y:
			holder.basis = Basis(Vector3.BACK, deg_to_rad(90.0))
		elif sz.z >= sz.x and sz.z >= sz.y:
			holder.basis = Basis(Vector3.RIGHT, deg_to_rad(-90.0))
		# nez en haut, pont vers la caméra (on voyait la carène)
		holder.basis = Basis(Vector3.UP, PI) * Basis(Vector3.BACK, PI) * holder.basis
	var box := _bounds(holder, Transform3D.IDENTITY, AABB(), false)
	holder.position = -box.get_center()
	var rad := maxf(box.size.length() * 0.5, 0.05)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam_dist = rad / sin(deg_to_rad(_cam.fov * 0.5)) * 0.97
	_cam.current = true
	_place_cam()
	_view.modulate.a = 0.0
	_t_view = _t


## Boîte englobante des maillages sous n (dans le repère du parent de n).
func _bounds(n: Node, xf: Transform3D, acc: AABB, has: bool) -> AABB:
	var cur := xf
	if n is Node3D:
		cur = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		var b: AABB = cur * (n as MeshInstance3D).get_aabb()
		if has:
			acc = acc.merge(b)
		else:
			acc = b
			has = true
	for c in n.get_children():
		var sub := _bounds(c, cur, acc, has)
		if sub.size != Vector3.ZERO or sub.position != Vector3.ZERO:
			acc = sub
			has = true
	return acc


func _place_cam() -> void:
	if _cam == null:
		return
	_cam.look_at_from_position(Vector3(0.0, 0.0, 1.0) * _cam_dist * _zoom, Vector3.ZERO)


## Préchauffage par petites étapes (un modèle à la fois, appelé par la page quand elle est inactive) :
## compile les shaders et charge les maillages pour que les fiches s'ouvrent vite, sans geler la page.
## Renvoie true quand tout est fait.
var _pw_c: SubViewportContainer
var _pw_vp: SubViewport
var _pw_list: Array = []
var _pw_i := 0
var _pw_cur: Node3D
var _pw_done := false


func prewarm_step(host: Node) -> bool:
	if _pw_done:
		return true
	if _pw_vp == null:
		_pw_c = SubViewportContainer.new()
		_pw_c.stretch = true
		_pw_c.size = Vector2(64, 64)
		_pw_c.modulate.a = 0.02
		_pw_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(_pw_c)
		_pw_vp = SubViewport.new()
		_pw_vp.own_world_3d = true
		_pw_vp.transparent_bg = true
		_pw_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_pw_c.add_child(_pw_vp)
		_stage(_pw_vp)
		var cam := Camera3D.new()
		_pw_vp.add_child(cam)
		cam.look_at_from_position(Vector3(0, 0, 6), Vector3.ZERO)
		cam.current = true
		var seen := {}
		for it in Shop.ITEMS:
			var info: Dictionary = _info_of(str(it.id))
			var key := str(info.get("model", info.get("sail_model", "")))
			if key == "" and ShopModels.is_model(it):
				key = "m_" + str(it.kind)
			if key == "" or seen.has(key):
				continue
			seen[key] = true
			_pw_list.append(str(it.id))
	if _pw_cur != null:
		_pw_cur.queue_free()
		_pw_cur = null
	if _pw_i >= _pw_list.size():
		_pw_c.queue_free()
		_pw_done = true
		return true
	_pw_cur = Node3D.new()
	_pw_vp.add_child(_pw_cur)
	_build_item(str(_pw_list[_pw_i]), _pw_cur, _info_of(str(_pw_list[_pw_i])))
	_pw_i += 1
	return false


static func _ease(t: float, t0: float, dur: float) -> float:
	var x := clampf((t - t0) / dur, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_idle += dt
	if _view_pending and _t > 0.3:
		_make_view()
	if _bt >= 0.0:
		_bt += dt
		for pt in _parts:
			var vel: Vector2 = pt["v"]
			vel.y += 1500.0 * dt
			pt["p"] = (pt["p"] as Vector2) + vel * dt
			pt["v"] = vel * (1.0 - 1.4 * dt)
			pt["rot"] = float(pt["rot"]) + float(pt["vr"]) * dt
			pt["life"] = float(pt["life"]) - dt
		if _bt > 2.6:
			_bt = -1.0
			_parts.clear()
	if _closing:
		_ct += dt
		if _ct >= 0.18:
			_finish_close()
			return
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg = ""
	# un tour à l'arrivée de la vue 3D, qui se pose en trois quarts face, puis un léger balancement
	if not _free:
		var tv := (_t - _t_view) if _view != null else 0.0
		var yaw := REST_YAW - TAU * (1.0 - _ease(tv, 0.0, INTRO))
		yaw += SWAY * sin(maxf(tv - INTRO, 0.0) * 0.7)
		_orient = Basis(Vector3.UP, yaw)
	if _pivot != null:
		var sc3 := 1.0
		if _bt >= 0.0 and _bt < 0.9:
			sc3 = 1.0 + 0.28 * sin(_bt / 0.9 * PI) * exp(-_bt * 2.0) * 2.2
		_pivot.transform = Transform3D(_orient * Basis.from_scale(Vector3.ONE * sc3), Vector3.ZERO)
		if _is_sail and _rig != null:
			_rig.call("set_state", 1.0, 0.25, 0.6, 0.3, 0.0, dt)
	_layout_view()
	queue_redraw()


func _layout_view() -> void:
	if _view == null:
		return
	var a := _ease(_t - _t_view, 0.0, 0.4) * (1.0 - clampf(_ct / 0.18, 0.0, 1.0))
	_view.modulate.a = a
	var r := Rect2(_off + VIEW.position * _sc, VIEW.size * _sc)
	_view.position = r.position
	_view.size = r.size


func _to_design(p: Vector2) -> Vector2:
	return (p - _off) / _sc


## Échap ferme la fiche tout de suite (avant que le menu ne revienne en arrière).
func _input(e: InputEvent) -> void:
	if not visible or _id == "":
		return
	var esc := e.is_action_pressed("ui_cancel") or (InputMap.has_action("pause") and e.is_action_pressed("pause"))
	if esc and not e.is_echo():
		close()
		get_viewport().set_input_as_handled()


func _gui_input(e: InputEvent) -> void:
	if _closing:
		accept_event()
		return
	if e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		var d := _to_design(m.position)
		var h := ""
		if _btn_primary.has_point(d):
			h = "primary"
		elif _btn_custom.has_point(d):
			h = "custom"
		elif CLOSE_R.has_point(d):
			h = "close"
		_hover = h
		if _drag:
			_idle = 0.0
			_free = true
			if _drag_btn == MOUSE_BUTTON_RIGHT:
				_orient = (Basis(Vector3.BACK, -m.relative.x * 0.01) * _orient).orthonormalized()
			else:
				_orient = (Basis(Vector3.UP, m.relative.x * 0.01) * Basis(Vector3.RIGHT, m.relative.y * 0.01) * _orient).orthonormalized()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		var d2 := _to_design(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = clampf(_zoom * 0.92, 0.5, 1.4)
			_place_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = clampf(_zoom * 1.08, 0.5, 1.4)
			_place_cam()
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_LEFT and _btn_primary.has_point(d2):
					_primary()
				elif mb.button_index == MOUSE_BUTTON_LEFT and _btn_custom.has_point(d2):
					UI_SFX.play("click")
					_finish_close()
					customize.emit()
				elif mb.button_index == MOUSE_BUTTON_LEFT and CLOSE_R.has_point(d2):
					close()
				elif d2.x < COL2 - 40.0:
					_drag = true
					_drag_btn = mb.button_index
					_idle = 0.0
			elif mb.button_index == _drag_btn:
				_drag = false
	elif e.is_action_pressed("ui_accept"):
		_primary()
	elif e.is_action_pressed("ui_left"):
		_free = true
		_orient = (Basis(Vector3.UP, -0.4) * _orient).orthonormalized()
		_idle = 0.0
	elif e.is_action_pressed("ui_right"):
		_free = true
		_orient = (Basis(Vector3.UP, 0.4) * _orient).orthonormalized()
		_idle = 0.0
	elif e.is_action_pressed("ui_up"):
		_free = true
		_orient = (Basis(Vector3.RIGHT, -0.4) * _orient).orthonormalized()
		_idle = 0.0
	elif e.is_action_pressed("ui_down"):
		_free = true
		_orient = (Basis(Vector3.RIGHT, 0.4) * _orient).orthonormalized()
		_idle = 0.0
	accept_event()


func _worn() -> bool:
	return bool(_opts.get("worn", false)) or Shop.equipped(_id)


func _primary() -> void:
	var st: String = Shop.status(_id)
	match st:
		"owned":
			if not _worn():
				if _opts.has("equip"):
					(_opts.equip as Callable).call()
				else:
					Shop.equip(_id)
				_toast("ÉQUIPÉ")
				UI_SFX.play("click")
		"buyable":
			if _armed:
				_armed = false
				var price := int(Shop.item(_id).price)
				if Shop.buy(_id):
					Shop.equip(_id)
					_celebrate(price)
			else:
				_armed = true
				UI_SFX.play("click")
				get_tree().create_timer(3.0).timeout.connect(func() -> void: _armed = false)
		"need_fins":
			var miss: int = int(Shop.item(_id).price) - Wallet.get_balance()
			_toast(tr("IL MANQUE %s FINS") % ShopStyle.fmt(miss))
		_:
			_toast(tr("NIVEAU %d REQUIS") % int(Shop.item(_id).level))


## Achat réussi : flash, onde de choc, éclats, tampon ACQUIS, objet qui gonfle, FINS qui partent, vibration.
func _celebrate(price: int) -> void:
	_bt = 0.0
	_spent = price
	_msg = ""
	_parts.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var cols: Array = ShopStyle.CARD_BLUE
	var base: Color = cols[0]
	for i in 70:
		var a := rng.randf() * TAU
		var sp := rng.randf_range(260.0, 980.0)
		var c := Color.WHITE if rng.randf() < 0.45 else (ShopStyle.BLUE.lerp(Color.WHITE, rng.randf() * 0.5) if rng.randf() < 0.6 else base.lightened(0.5))
		_parts.append({"p": VIEW.get_center() + Vector2(0.0, -10.0), "v": Vector2(cos(a), sin(a) * 0.8 - 0.35) * sp,
			"rot": rng.randf() * TAU, "vr": rng.randf_range(-9.0, 9.0), "w": rng.randf_range(9.0, 22.0), "c": c,
			"life": rng.randf_range(0.9, 1.7)})
	UI_SFX.play("confirm", 0.0)
	get_tree().create_timer(0.12).timeout.connect(func() -> void: UI_SFX.play("notify", 3.0))
	get_tree().create_timer(0.3).timeout.connect(func() -> void: UI_SFX.play("open", 5.0))
	const Pad := preload("res://scripts/core/pad.gd")
	if Pad.on:
		Pad.rumble(Pad.dev, 0.5, 0.8, 0.35)
	_idle = 0.0


func _toast(t: String) -> void:
	_msg = t
	_msg_t = 2.0


# --- Dessin --------------------------------------------------------------------

func _pt(v: Vector2) -> Vector2:
	return _off + v * _sc


func _pr(r: Rect2) -> Rect2:
	return Rect2(_pt(r.position), r.size * _sc)


func _txt(f: Font, pos: Vector2, s: String, size: float, color: Color, align: int = -1) -> float:
	return UITheme.text_mid(self, f, _pt(pos), s, maxi(int(round(size * _sc)), 6), color, align)


func _wrap(f: Font, size: int, text: String, width: float) -> Array:
	var lines: Array = []
	var cur := ""
	for w in text.split(" "):
		var test := w if cur == "" else cur + " " + w
		if f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and cur != "":
			lines.append(cur)
			cur = w
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	return lines


## Performance relative (0 à 1) à un vent donné, d'après la plage [planer, idéal mini, idéal maxi, limite].
static func perf(w: Array, kts: float) -> float:
	var rise := smoothstep(float(w[0]) - 4.0, float(w[1]), kts)
	var fall := 1.0 - smoothstep(float(w[2]), float(w[3]) + 6.0, kts) * 0.9
	return clampf(rise * fall, 0.03, 1.0)


func _draw() -> void:
	if size.y < 50.0 or _id == "":
		return
	# marge tout autour (remi 19 déc. : texte et croix coupés à droite) : le contenu tient toujours en entier
	_sc = minf(size.y / DH, size.x / DW) * 0.95
	_off = Vector2((size.x - DW * _sc) * 0.5, (size.y - DH * _sc) * 0.5)
	var it: Dictionary = Shop.item(_id)
	var info: Dictionary = _info()
	var t := _t
	var out := 1.0 - clampf(_ct / 0.18, 0.0, 1.0) if _closing else 1.0
	var a_bg := clampf(t / 0.2, 0.0, 1.0) * out
	var cols: Array = ShopStyle.CARD_BLUE
	var c1: Color = cols[0]
	var shake := Vector2.ZERO
	if _bt >= 0.0 and _bt < 0.5:
		var sk := (1.0 - _bt / 0.5) * 9.0 * _sc
		shake = Vector2(sin(_bt * 90.0), cos(_bt * 77.0)) * sk
	# plein écran : voile teinté de la couleur de l'objet sur le flou de la scène, plus sombre à droite
	var top := Color(c1.r * 0.35, c1.g * 0.35, c1.b * 0.35, a_bg)
	var bot := Color(0.015, 0.03, 0.07, a_bg)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([top, top, bot, bot]))
	var side := Color(0.01, 0.022, 0.055, 0.5 * a_bg)
	draw_colored_polygon(PackedVector2Array([Vector2(_pt(Vector2(COL2 - 50.0, 0.0)).x, 0.0), Vector2(size.x, 0), size, Vector2(_pt(Vector2(COL2 - 100.0, DH)).x, size.y)]), side)
	draw_set_transform_matrix(Transform2D(0.0, Vector2.ONE, 0.0, shake))
	self_modulate.a = out
	# lueur douce et progressive derrière l'objet
	var vr := _pr(VIEW)
	var ge := _ease(t, 0.05, 0.6)
	if _glow != null:
		var gs := vr.size.y * 1.0 * lerpf(0.7, 1.0, ge)
		draw_texture_rect(_glow, Rect2(vr.get_center() - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(1, 1, 1, ge))
	if tex != null:
		var pa := _ease(t, 0.0, 0.25) * (1.0 - (_view.modulate.a if _view != null else 0.0))
		if pa > 0.0:
			var sc_t := minf(700.0 / tex.get_width(), 900.0 / tex.get_height())
			var tsz := Vector2(tex.get_width(), tex.get_height()) * sc_t
			var tr_c := VIEW.get_center() + Vector2(0.0, -10.0)
			draw_texture_rect(tex, _pr(Rect2(tr_c - tsz * 0.5, tsz)), false, Color(1, 1, 1, pa))
	if ShopArt.has_art(it) and not ShopModels.is_model(it):
		var ae := _ease(t, 0.1, 0.5)
		ShopArt.draw(self, it, VIEW.get_center() + Vector2(0.0, -10.0), 560.0 * lerpf(0.85, 1.0, ae),
			Transform2D(0.0, Vector2(_sc, _sc), 0.0, _off), Shop.status(_id) == "need_level")
	var f_num := UITheme.font_num()
	var f_bold := UITheme.font_bold()
	var f_title := UITheme.font_title(1)
	var x0 := COL2
	# famille + niveau
	var e1 := _ease(t, 0.10, 0.3)
	var fam := str(it.family).to_upper()
	if e1 > 0.0:
		var tag_w := f_num.get_string_size(fam, HORIZONTAL_ALIGNMENT_LEFT, -1, int(24.0 * _sc)).x / _sc + 48.0
		var tag := Rect2(x0 + (1.0 - e1) * -40.0, 118.0, tag_w, 42.0)
		ShopStyle.draw_slant(self, _pr(tag), Color.WHITE)
		UITheme.text_mid(self, f_num, _pr(tag).get_center(), fam, int(24.0 * _sc), Color(0.04, 0.07, 0.12), 0)
		_txt(f_num, Vector2(x0 + tag_w + 28.0, 140.0), tr("NIV. %d") % int(it.level), 26.0, Color(1, 1, 1, 0.75 * e1))
	# nom
	var e2 := _ease(t, 0.16, 0.35)
	_txt_a(f_title, Vector2(x0 + (1.0 - e2) * 60.0, 232.0), tr(str(it.name)), 92.0, e2)
	# description
	var story := tr(str(info.get("story", it.desc)))
	var lines := _wrap(f_bold, int(28.0 * _sc), story, COLW * _sc)
	for i in mini(lines.size(), 4):
		var ei := _ease(t, 0.26 + 0.07 * float(i), 0.35)
		_txt(f_bold, Vector2(x0 + (1.0 - ei) * 30.0, 316.0 + 38.0 * float(i)), str(lines[i]), 28.0, Color(1, 1, 1, 0.84 * ei))
	# fiche technique
	var rows := _spec_rows(it, info)
	var ry := 500.0
	for i in rows.size():
		var col := i % 2
		var rw := i / 2
		var ei2 := _ease(t, 0.5 + 0.05 * float(i), 0.3)
		var rx := x0 + float(col) * 380.0
		var yy := ry + float(rw) * 62.0
		_txt(f_num, Vector2(rx, yy), str(rows[i][0]), 18.0, Color(0.62, 0.7, 0.82, ei2))
		_txt(f_num, Vector2(rx, yy + 28.0), str(rows[i][1]), 31.0, Color(1, 1, 1, ei2))
		draw_rect(_pr(Rect2(rx, yy + 49.0, 350.0 * ei2, 1.5)), Color(1, 1, 1, 0.16))
	# roue de performance au vent
	if not bool(info.get("nowheel", false)):
		_draw_wheel(Vector2(x0 + 112.0, 818.0), 90.0, info)
	# jauges
	var stats: Array = it.stats
	var labels := ["VITESSE", "PLANING", "VIRAGE", "SAUT"]
	var bx := x0 + 270.0
	var has_stats := int(stats[0]) + int(stats[1]) + int(stats[2]) + int(stats[3]) > 0
	for j in (4 if has_stats else 0):
		var yy2 := 762.0 + float(j) * 46.0
		var eb := _ease(t, 0.7 + 0.08 * float(j), 0.5)
		_txt(f_num, Vector2(bx, yy2), labels[j], 21.0, Color(0.78, 0.84, 0.92, eb))
		draw_rect(_pr(Rect2(bx + 130.0, yy2 - 4.0, 250.0, 8.0)), Color(1, 1, 1, 0.14))
		draw_rect(_pr(Rect2(bx + 130.0, yy2 - 4.0, 250.0 * float(stats[j]) / 10.0 * eb, 8.0)), Color.WHITE)
		_txt(f_num, Vector2(bx + 410.0, yy2), str(int(stats[j])), 24.0, Color(1, 1, 1, eb))
	_draw_buttons(it, t)
	if _bt >= 0.0:
		_draw_buy_fx()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	self_modulate.a = 1.0
	# flash blanc plein écran
	if _bt >= 0.0 and _bt < 0.4:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.93, 1.0, 0.75 * pow(1.0 - _bt / 0.4, 2.0)))
	if _msg != "":
		var a := clampf(_msg_t / 0.4, 0.0, 1.0)
		var w := f_num.get_string_size(_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30.0 * _sc)).x / _sc + 80.0
		var mr := Rect2(DW * 0.5 - w * 0.5, 1000.0, w, 56.0)
		ShopStyle.draw_slant(self, _pr(mr), Color(0.04, 0.07, 0.12, 0.95 * a), Color(1, 1, 1, 0.8 * a))
		UITheme.text_mid(self, f_num, _pr(mr).get_center(), _msg, int(30.0 * _sc), Color(1, 1, 1, a), 0)


func _txt_a(f: Font, pos: Vector2, s: String, size: float, a: float) -> void:
	UITheme.text_mid(self, f, _pt(pos), s, maxi(int(round(size * _sc)), 6), Color(1, 1, 1, a), -1)


func _spec_rows(it: Dictionary, info: Dictionary) -> Array:
	var w: Array = info.get("wind", [12.0, 15.0, 25.0, 35.0])
	var rows: Array = []
	rows.append(["FAMILLE", str(it.family).to_upper()])
	for r in info.get("mine_rows", []):
		rows.append(r)
	if str(it.cat) == "board":
		var sp: Dictionary = GearS.board_specs(str(info.get("model", "slalom")), float(info.get("vol", -1.0)))
		if info.has("rows"):
			for r in info.rows:
				rows.append(r)
		else:
			rows.append(["VOLUME", "%d L" % int(sp.volume_l)])
			rows.append(["LONGUEUR", "%d CM" % int(sp.length_cm)])
			rows.append(["LARGEUR", "%d CM" % int(sp.width_cm)])
	else:
		for r in info.get("rows", []):
			rows.append(r)
	if not info.has("nowheel"):
		rows.append(["PLANE DÈS", "%d NDS" % int(w[0])])
		rows.append(["VENT IDÉAL", "%d - %d NDS" % [int(w[1]), int(w[2])]])
	if info.has("mine_rows"):
		rows.remove_at(0)   # la famille est déjà dans l'étiquette au-dessus du nom
	return rows.slice(0, 6)


func _draw_wheel(c: Vector2, r: float, info: Dictionary) -> void:
	var w: Array = info.get("wind", [12.0, 15.0, 25.0, 35.0])
	var r0 := r * 0.34
	var f_num := UITheme.font_num()
	var best := -1
	var best_v := -1.0
	for i in SECTORS:
		var v := perf(w, KTS0 + KTS_STEP * float(i))
		if v > best_v:
			best_v = v
			best = i
	var gap := deg_to_rad(3.0)
	var span := TAU / float(SECTORS)
	for i in SECTORS:
		var a0 := -PI * 0.5 + span * float(i) + gap * 0.5
		var a1 := -PI * 0.5 + span * float(i + 1) - gap * 0.5
		var v := perf(w, KTS0 + KTS_STEP * float(i))
		var e := _ease(_t, 0.55 + 0.06 * float(i), 0.5)
		# fond du secteur
		_wedge(c, r0, r, a0, a1, Color(1, 1, 1, 0.09 * e))
		var rr := r0 + (r - r0) * v * e
		var col := Color(0.2, 0.55, 1.0).lerp(Color.WHITE, v * v)
		if i == best:
			col = Color.WHITE
		_wedge(c, r0, rr, a0, a1, Color(col.r, col.g, col.b, e))
		# repère de vent
		var am := (a0 + a1) * 0.5
		var lp := c + Vector2(cos(am), sin(am)) * (r + 17.0)
		UITheme.text_mid(self, f_num, _pt(lp), str(int(KTS0 + KTS_STEP * float(i))), maxi(int(14.0 * _sc), 6), Color(0.78, 0.84, 0.92, 0.85 * e), 0)
	# centre : meilleur vent
	var kb := int(KTS0 + KTS_STEP * float(best))
	UITheme.text_mid(self, f_num, _pt(c + Vector2(0, -6)), str(kb), maxi(int(30.0 * _sc), 6), Color.WHITE, 0)
	UITheme.text_mid(self, f_num, _pt(c + Vector2(0, 16)), "NDS", maxi(int(13.0 * _sc), 6), Color(0.78, 0.84, 0.92), 0)


func _wedge(c: Vector2, r0: float, r1: float, a0: float, a1: float, col: Color) -> void:
	if r1 <= r0 + 0.5 or col.a <= 0.0:
		return
	var pts := PackedVector2Array()
	var n := 6
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / float(n))
		pts.append(_pt(c + Vector2(cos(a), sin(a)) * r1))
	for i in n + 1:
		var a2 := lerpf(a1, a0, float(i) / float(n))
		pts.append(_pt(c + Vector2(cos(a2), sin(a2)) * r0))
	draw_colored_polygon(pts, col)


func _draw_buttons(it: Dictionary, t: float) -> void:
	var f := UITheme.font_num()
	var e := _ease(t, 0.8, 0.35)
	var st: String = Shop.status(_id)
	_btn_primary = Rect2(COL2 + (1.0 - e) * -30.0, BTN_Y, 520.0, 72.0)
	_btn_custom = Rect2()
	if bool(_opts.get("custom", false)):
		_btn_primary.size.x = 350.0
		_btn_custom = Rect2(_btn_primary.end.x + 14.0, BTN_Y, 350.0, 72.0)
		var cf := Color(1, 1, 1, (0.28 if _hover == "custom" else 0.16) * e)
		ShopStyle.draw_slant(self, _pr(_btn_custom), cf)
		UITheme.text_mid(self, f, _pr(_btn_custom).get_center(), "CUSTOMISER", int(32.0 * _sc), Color(1, 1, 1, e), 0)
	var pr := _pr(_btn_primary)
	var fill := Color.WHITE
	var tc := Color(0.04, 0.07, 0.12)
	var label := ""
	var coin := false
	match st:
		"owned":
			if _worn():
				fill = Color(0.47, 0.9, 0.67, 0.25)
				tc = ShopStyle.OWNED_GREEN
				label = Shop.equipped_text(_id)
			else:
				label = "ÉQUIPER"
		"buyable":
			fill = ShopStyle.BLUE
			tc = Color.WHITE
			label = "CONFIRMER" if _armed else "ACHETER"
			coin = not _armed
		"need_fins":
			fill = Color(0.35, 0.1, 0.1, 0.8)
			tc = Color(1.0, 0.5, 0.45)
			label = tr("IL MANQUE %s FINS") % ShopStyle.fmt(int(it.price) - Wallet.get_balance())
		_:
			fill = Color(0.1, 0.17, 0.28, 0.9)
			tc = Color(0.7, 0.76, 0.86)
			label = tr("NIVEAU %d REQUIS") % int(it.level)
	if _hover == "primary" and st != "need_level":
		fill = fill.lightened(0.12)
	fill.a *= e
	ShopStyle.draw_slant(self, pr, fill)
	var cy := pr.get_center()
	var fs := int(32.0 * _sc)
	if coin:
		var price := ShopStyle.fmt(int(it.price))
		var lw := f.get_string_size(tr(label), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pw := f.get_string_size(price, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var total := lw + pw + 76.0 * _sc
		var sx := cy.x - total * 0.5
		UITheme.text_mid(self, f, Vector2(sx, cy.y), tr(label), fs, Color(tc.r, tc.g, tc.b, e), -1)
		UITheme.text_mid(self, f, Vector2(sx + lw + 30.0 * _sc, cy.y), price, fs, Color(tc.r, tc.g, tc.b, e), -1)
		ShopStyle.draw_coin(self, Vector2(sx + lw + 30.0 * _sc + pw + 26.0 * _sc, cy.y), 12.0 * _sc, Color(1, 1, 1, e))
	else:
		UITheme.text_mid(self, f, cy, tr(label), fs, Color(tc.r, tc.g, tc.b, tc.a * e), 0)
		if st == "need_level":
			ShopStyle.draw_lock(self, Vector2(pr.position.x + 54.0 * _sc, cy.y), 0.52 * _sc, Color(0.7, 0.76, 0.86, e))
	# fermer : carré penché en haut à droite, croix épaisse (même esprit que le cadenas)
	var cr := _pr(CLOSE_R)
	var hot := _hover == "close"
	var cc := cr.get_center()
	var s := cr.size.y * 0.24
	var th := cr.size.y * 0.085
	var xc := Color(0.45, 0.72, 1.0, e) if hot else Color(1, 1, 1, e)
	var k := 0.24
	for sg in [-1.0, 1.0]:
		var d := Vector2(1.0, sg).normalized()
		var n := Vector2(-d.y, d.x) * th
		var p0 := cc - d * s * 1.6
		var p1 := cc + d * s * 1.6
		draw_colored_polygon(PackedVector2Array([p0 + n, p1 + n, p1 - n, p0 - n]), xc)


func _draw_buy_fx() -> void:
	var c := VIEW.get_center() + Vector2(0.0, -10.0)
	# ondes de choc bleues
	for i in 3:
		var e := (_bt - 0.07 * float(i)) / 0.9
		if e > 0.0 and e < 1.0:
			var rr := (60.0 + 560.0 * (1.0 - pow(1.0 - e, 3.0))) * _sc
			draw_arc(_pt(c), rr, 0.0, TAU, 72, Color(0.35, 0.65, 1.0, 0.85 * (1.0 - e)), maxf(2.0, (14.0 - 10.0 * e) * _sc), true)
	# éclats
	for pt in _parts:
		if float(pt["life"]) <= 0.0:
			continue
		var a := clampf(float(pt["life"]) / 0.5, 0.0, 1.0)
		var col: Color = pt["c"]
		col.a *= a
		var w: float = pt["w"]
		var rot: float = pt["rot"]
		var cp := _pt(pt["p"])
		var pts := PackedVector2Array([Vector2(-w, -w * 0.32), Vector2(w, -w * 0.32), Vector2(w * 0.8, w * 0.32), Vector2(-w * 1.2, w * 0.32)])
		for j in pts.size():
			pts[j] = cp + pts[j].rotated(rot) * _sc
		draw_colored_polygon(pts, col)
	# tampon ACQUIS : tombe en grand, claque, tremble un peu puis reste
	if _bt > 0.2:
		var e2 := clampf((_bt - 0.2) / 0.18, 0.0, 1.0)
		var s := lerpf(2.6, 1.0, e2 * e2) + 0.04 * sin(_bt * 40.0) * exp(-(_bt - 0.38) * 7.0) * float(_bt > 0.38)
		var f := UITheme.font_title(2)
		var label := tr("ACQUIS")
		var sz := int(110.0 * _sc * s)
		var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var cc := _pt(Vector2(VIEW.get_center().x, VIEW.end.y - 130.0))
		var ph := 130.0 * _sc * s
		var rect := Rect2(cc - Vector2((tw + 80.0 * _sc * s) * 0.5, ph * 0.5), Vector2(tw + 80.0 * _sc * s, ph))
		var a2 := e2 * (1.0 - clampf((_bt - 2.0) / 0.5, 0.0, 1.0))
		var rc := rect.get_center()
		draw_set_transform_matrix(Transform2D(deg_to_rad(-7.0), Vector2.ONE, 0.0, rc - Vector2(rc).rotated(deg_to_rad(-7.0))))
		ShopStyle.draw_slant(self, rect, Color(1, 1, 1, a2))
		UITheme.text_mid(self, f, rect.get_center(), label, sz, Color(0.04, 0.07, 0.12, a2), 0)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	# FINS dépensés : le montant monte et s'efface au-dessus du bouton
	if _spent > 0 and _bt < 1.6:
		var e3 := _bt / 1.6
		var yy := BTN_Y - 12.0 - 44.0 * (1.0 - pow(1.0 - e3, 2.0))
		var a3 := 1.0 - clampf((e3 - 0.55) / 0.45, 0.0, 1.0)
		var f2 := UITheme.font_num()
		var txt := "-" + ShopStyle.fmt(_spent)
		var w2 := f2.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(40.0 * _sc)).x
		UITheme.text_mid(self, f2, _pt(Vector2(COL2 + 330.0, yy)), txt, int(40.0 * _sc), Color(1.0, 0.55, 0.5, a3), -1)
		ShopStyle.draw_coin(self, _pt(Vector2(COL2 + 330.0, yy)) + Vector2(w2 + 24.0 * _sc, 0.0), 12.0 * _sc, Color(1, 0.55, 0.5, a3))
