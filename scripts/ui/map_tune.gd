extends CanvasLayer
## Réglage des matériaux de la map (remi 19 déc.) : Ctrl+M en jeu, ou Réglages > Debug > Réglage des
## matériaux. Le jeu se met en pause, une caméra libre (clic droit maintenu + ZQSD) permet d'aller voir la côte
## de près, et le panneau règle EN DIRECT les matériaux de la map en cours à trois niveaux :
##  - GLOBAL    : luminosité, contraste, saturation, teinte, chaleur, rugosité, reflets de TOUTE la map ;
##  - un onglet par famille (SOL ET FALAISES, ROCHERS, ARBRES, PLANTES, BÂTI) : mêmes réglages pour la famille ;
##  - chaque matériau (une ligne dépliable) : mêmes réglages + tous ses paramètres propres (couleur du sable,
##    du sable mouillé, des galets, de la lande, du granit, du lichen, teinte de chaque arbre et de chaque plante...).
## Les réglages s'empilent (global x famille x matériau). Tout est enregistré (user://map_tune.json) et
## réappliqué au lancement du jeu ; EXPORTER écrit un texte (data/map_tune_export.txt + presse-papiers) avec
## les valeurs à figer dans les .tres. Les shaders de la map lisent les uniforms tune_* (shaders/map_tune.gdshaderinc),
## sans effet tant qu'ils restent à leur valeur neutre. Inactif, ce script ne coûte rien.
## Les réglages sont propres à CHAQUE map (25 déc., remi : sable rose en Bretagne) : ceux de Port Gwen étaient
## réappliqués partout. Un ancien fichier sans la clé "maps" ne contient que des réglages de Port Gwen.
## Script sans class_name : preload dans main.gd.

signal closed

const SAVE_PATH := "user://map_tune.json"
const LEGACY_MAP := "porz_gwenn"   # seule map réglable à l'époque du fichier commun
const EXPORT_PATH := "res://data/map_tune_export.txt"
const PANEL_W := 540.0
const BLUE := Color(0.08, 0.47, 1.0)

const TABS := [["glob", "GLOBAL"], ["sol", "SOL"], ["roc", "ROCHERS"], ["arb", "ARBRES"], ["pla", "PLANTES"], ["bat", "BÂTI"]]
const CAT_TITLES := {"glob": "TOUTE LA MAP", "sol": "TOUT LE SOL ET LES FALAISES", "roc": "TOUS LES ROCHERS",
	"arb": "TOUS LES ARBRES", "pla": "TOUTES LES PLANTES", "bat": "TOUT LE BÂTI ET LE RESTE"}

const GRADE_DEF := {"gain": 1.0, "con": 1.0, "sat": 1.0, "hue": 0.0, "warm": 0.0, "rough": 0.0, "spec": 1.0}
const GRADE_ROWS := [
	["gain", "Luminosité (x)", 0.2, 3.0, 0.01],
	["con", "Contraste (x)", 0.4, 2.0, 0.01],
	["sat", "Saturation (x)", 0.0, 2.5, 0.01],
	["hue", "Teinte (degrés)", -180.0, 180.0, 1.0],
	["warm", "Chaleur (froid - chaud)", -0.5, 0.5, 0.01],
	["rough", "Rugosité (+ / -)", -0.6, 0.6, 0.01],
	["spec", "Reflets (x)", 0.0, 4.0, 0.01],
]
## Uniforms posés par le code du jeu : pas de curseur (ils seraient écrasés).
const SKIP := ["time_s", "caustics_on", "sun_dir", "deep_cut", "splat_rect", "sea_level", "shore_fx"]
const SPECIES := ["Sapin", "Chêne", "Cyprès de Lambert", "Pin maritime", "Ajonc", "Ronce", "Buisson", "Oyat", "Feuillus massifs"]
const SPECIES_CAT := ["arb", "arb", "arb", "arb", "pla", "pla", "pla", "pla", "arb"]
const PART_NAMES := {"ecorce": "écorce", "feuillage": "feuillage", "lierre": "lierre"}
const STD_PARAMS := [["roughness", "Rugosité", 0.0, 1.0, 0.01], ["metallic", "Métal", 0.0, 1.0, 0.01],
	["metallic_specular", "Reflet de base", 0.0, 1.0, 0.01], ["normal_scale", "Relief (normal map)", 0.0, 4.0, 0.01]]

## Valeurs d'origine des matériaux, gardées pour toute la session (clé = chemin du matériau).
static var _orig_store := {}

var main                       # main.gd (accès dynamique)
var active := false
var _map := ""                 # map dont les réglages sont chargés
var G := {}                    # réglages globaux (clés de GRADE_DEF modifiées seulement)
var C := {}                    # famille -> réglages
var M := {}                    # clé matériau -> {"g": réglages, "p": {paramètre: valeur}}
var _ents: Array = []          # entrées de matériaux (dictionnaires)
var _by_id := {}
var _tab := "glob"
var _open := {}                # clé -> déplié
var _fly := true
var _look := false
var _yaw := 0.0
var _pitch := 0.0
var _speed := 6.0
var _cam0 := Transform3D.IDENTITY
var _save_t := -1.0
var _toast_t := 0.0

var _root: Control
var _panel: PanelContainer
var _list: VBoxContainer
var _tab_btns := {}
var _toast: Label
var _info: Label


func _init() -> void:
	layer = 21
	visible = false
	set_process(false)
	_load()


# ----------------------------------------------------------------------------------------
# Inventaire des matériaux de la map
# ----------------------------------------------------------------------------------------

func _scan() -> void:
	_ents.clear()
	_by_id.clear()
	if main == null or main.get("terrain") == null:
		return
	var terrain: Node = main.get("terrain")
	var pairs: Array = []
	var root: Node = terrain.get("porz_scene")
	if root != null and is_instance_valid(root):
		_collect(root, "", pairs)
	# couches de décor retirées de la scène par le streaming : toujours des matériaux de la map
	var stream: Node = terrain.get_node_or_null("PorzStream")
	if stream != null:
		for it in stream.get("_items"):
			var n: Node = it[0]
			if is_instance_valid(n) and not n.is_inside_tree():
				pairs.append([n, str((it[1] as Node).name)])
	var tmat: Material = terrain.get("material")
	if tmat != null:
		_reg(tmat, "Relief")
	for pr in pairs:
		for m: Material in _node_mats(pr[0]):
			_reg(m, str(pr[1]))
	_ents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["label"]) < str(b["label"]))

func _collect(n: Node, grp: String, out: Array) -> void:
	for c in n.get_children():
		var g := grp if grp != "" else str(c.name)
		if c is GeometryInstance3D:
			out.append([c, g])
		if c.get_child_count() > 0:
			_collect(c, g, out)

func _node_mats(n: Node) -> Array:
	var out: Array = []
	var gi := n as GeometryInstance3D
	if gi == null:
		return out
	if gi.material_override != null:
		out.append(gi.material_override)
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = (n as MeshInstance3D).mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				var mt: Material = (n as MeshInstance3D).get_surface_override_material(i)
				if mt == null:
					mt = mesh.surface_get_material(i)
				if mt != null:
					out.append(mt)
	elif n is MultiMeshInstance3D:
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		if mm != null:
			mesh = mm.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				var mt2: Material = mesh.surface_get_material(i)
				if mt2 != null:
					out.append(mt2)
	return out

func _reg(m: Material, grp: String) -> void:
	var id := m.get_instance_id()
	if _by_id.has(id):
		(_by_id[id]["groups"] as Dictionary)[grp] = true
		return
	if not (m is ShaderMaterial or m is BaseMaterial3D):
		return
	var e := _make_entry(m, grp)
	_by_id[id] = e
	_ents.append(e)

func _make_entry(m: Material, grp: String) -> Dictionary:
	var key := m.resource_path
	var persist := key.begins_with("res://") and not ("::" in key)
	if not persist:
		key = "emb:%s:%d" % [grp, _ents.size()]
	var e := {"mat": m, "key": key, "groups": {grp: true}, "persist": persist, "params": [], "orig": {},
		"has_tune": false, "std": m is BaseMaterial3D}
	var ci := _classify(m, key, grp)
	e["cat"] = ci[0]
	e["label"] = ci[1]
	var stored: Dictionary = _orig_store.get(key, {})
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if sm.shader != null:
			for u in sm.shader.get_shader_uniform_list():
				var nm := str(u["name"])
				if nm.begins_with("tune_"):
					e["has_tune"] = true
					continue
				if nm in SKIP:
					continue
				var p := _param_of(u, sm, stored)
				if not p.is_empty():
					(e["params"] as Array).append(p)
					(e["orig"] as Dictionary)[nm] = p["def"]
	elif m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		var ac: Color = stored.get("albedo_color", b.albedo_color)
		(e["params"] as Array).append({"name": "albedo_color", "kind": "color", "vec3": false, "def": ac})
		(e["orig"] as Dictionary)["albedo_color"] = ac
		for sp in STD_PARAMS:
			var nm2: String = sp[0]
			var dv: float = float(stored.get(nm2, b.get(nm2)))
			(e["params"] as Array).append({"name": nm2, "kind": "float", "min": sp[2], "max": sp[3], "step": sp[4], "def": dv, "label": sp[1]})
			(e["orig"] as Dictionary)[nm2] = dv
	_orig_store[key] = (e["orig"] as Dictionary).duplicate()
	return e

func _param_of(u: Dictionary, sm: ShaderMaterial, stored: Dictionary) -> Dictionary:
	var nm := str(u["name"])
	var t: int = int(u["type"])
	var cur = sm.get_shader_parameter(nm)
	if cur == null:
		cur = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), nm)
	if stored.has(nm):
		cur = stored[nm]
	if t == TYPE_COLOR or (t == TYPE_VECTOR3 and nm == "tone"):
		var c := Color(1, 1, 1, 1)
		if cur is Color:
			c = cur
		elif cur is Vector3:
			c = Color(cur.x, cur.y, cur.z, 1.0)
		elif cur is Vector4:
			c = Color(cur.x, cur.y, cur.z, cur.w)
		return {"name": nm, "kind": "color", "vec3": t == TYPE_VECTOR3, "def": c}
	if t == TYPE_BOOL:
		return {"name": nm, "kind": "bool", "def": bool(cur) if cur != null else false}
	if t == TYPE_FLOAT:
		var v: float = float(cur) if cur != null else 0.0
		var mn := 0.0
		var mx := 1.0
		if int(u["hint"]) == PROPERTY_HINT_RANGE:
			var hs := str(u["hint_string"]).split(",")
			if hs.size() >= 2:
				mn = float(hs[0])
				mx = float(hs[1])
		else:
			if v < 0.0:
				mn = v * 3.0
				mx = absf(v) * 3.0
			else:
				mx = maxf(v * 3.0, 1.0)
		mn = minf(mn, v)
		mx = maxf(mx, v)
		var rg := mx - mn
		var st := 0.001 if rg < 2.0 else (0.01 if rg < 40.0 else 0.1)
		return {"name": nm, "kind": "float", "min": mn, "max": mx, "step": st, "def": v, "label": nm}
	return {}

func _classify(m: Material, key: String, grp: String) -> Array:
	var base := key.get_file().get_basename()
	if base.begins_with("arbre_"):
		var p := base.split("_")
		var n := clampi(int(p[1]), 0, SPECIES.size() - 1)
		var part: String = p[2] if p.size() > 2 else ""
		return [SPECIES_CAT[n], "%s : %s" % [SPECIES[n], PART_NAMES.get(part, part)]]
	if base == "branchage":
		return ["pla", "Branchages (bois flotté)"]
	if base.begins_with("scan_"):
		return ["roc", "Scan de rocher : " + base.substr(5)]
	if base == "porz_terrain":
		return ["sol", "Terrain : sable, galets, lande, falaises"]
	if base == "porz_rock":
		return ["roc", "Granit lisse (blocs)"]
	if base == "porz_veg":
		return ["pla", "Végétation low poly (ancienne)"]
	var nm := base
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		nm = (m as ShaderMaterial).shader.resource_path.get_file().get_basename()
	elif not persistable(key):
		nm = m.get_class()
	if nm == "":
		nm = m.get_class()
	var cat := "bat"
	match grp:
		"Relief":
			cat = "sol"
		"Rochers", "Chaos":
			cat = "roc"
		"Pins", "Feuillus", "Masses":
			cat = "arb"
		"Ajoncs", "Oyats", "Branchages":
			cat = "pla"
	return [cat, "%s (%s)" % [nm, grp]]

static func persistable(key: String) -> bool:
	return key.begins_with("res://")


# ----------------------------------------------------------------------------------------
# Application des réglages
# ----------------------------------------------------------------------------------------

func _gd(d: Dictionary) -> Dictionary:
	var out := GRADE_DEF.duplicate()
	for k in d:
		out[k] = d[k]
	return out

func _mat_state(key: String) -> Dictionary:
	if not M.has(key):
		M[key] = {"g": {}, "p": {}}
	return M[key]

func _combined(e: Dictionary) -> Dictionary:
	var g := _gd(G)
	var c := _gd(C.get(e["cat"], {}))
	var m := _gd((M[e["key"]]["g"] as Dictionary) if M.has(e["key"]) else {})
	return {
		"gain": g["gain"] * c["gain"] * m["gain"], "con": g["con"] * c["con"] * m["con"],
		"sat": g["sat"] * c["sat"] * m["sat"], "hue": g["hue"] + c["hue"] + m["hue"],
		"warm": g["warm"] + c["warm"] + m["warm"], "rough": g["rough"] + c["rough"] + m["rough"],
		"spec": g["spec"] * c["spec"] * m["spec"]}

## Même calcul que tune_col() dans shaders/map_tune.gdshaderinc (pour les matériaux sans uniforms tune_*).
static func _grade_col(c: Color, g: Dictionary) -> Color:
	var r: float = c.r * g["gain"]
	var gr: float = c.g * g["gain"]
	var b: float = c.b * g["gain"]
	var k: float = g["con"]
	r = maxf((r - 0.2) * k + 0.2, 0.0)
	gr = maxf((gr - 0.2) * k + 0.2, 0.0)
	b = maxf((b - 0.2) * k + 0.2, 0.0)
	var l := r * 0.299 + gr * 0.587 + b * 0.114
	var s: float = g["sat"]
	r = lerpf(l, r, s)
	gr = lerpf(l, gr, s)
	b = lerpf(l, b, s)
	var hue: float = g["hue"]
	if hue != 0.0:
		var a := deg_to_rad(hue)
		var cs := cos(a)
		var sn := sin(a)
		var v := Vector3(r, gr, b)
		var ax := Vector3(1, 1, 1).normalized()
		v = v * cs + ax.cross(v) * sn + ax * ax.dot(v) * (1.0 - cs)
		r = v.x
		gr = v.y
		b = v.z
	var w: float = g["warm"]
	return Color(r * (1.0 + w), gr, b * (1.0 - w), c.a)

func _out(p: Dictionary, c: Color):
	if bool(p.get("vec3", false)):
		return Vector3(c.r, c.g, c.b)
	return c

func _apply(e: Dictionary, full := false) -> void:
	var g := _combined(e)
	var m: Material = e["mat"]
	if not is_instance_valid(m):
		return
	var ov: Dictionary = (M[e["key"]]["p"] as Dictionary) if M.has(e["key"]) else {}
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		if e["has_tune"]:
			sm.set_shader_parameter("tune_gain", g["gain"])
			sm.set_shader_parameter("tune_con", g["con"])
			sm.set_shader_parameter("tune_sat", g["sat"])
			sm.set_shader_parameter("tune_hue", g["hue"])
			sm.set_shader_parameter("tune_warm", g["warm"])
			sm.set_shader_parameter("tune_rough", g["rough"])
			sm.set_shader_parameter("tune_spec", g["spec"])
		for p: Dictionary in e["params"]:
			var nm: String = p["name"]
			var base = ov.get(nm, p["def"])
			if p["kind"] == "color":
				if e["has_tune"]:
					if ov.has(nm) or full:
						sm.set_shader_parameter(nm, _out(p, base))
				else:
					sm.set_shader_parameter(nm, _out(p, _grade_col(base, g)))
			elif ov.has(nm) or full:
				sm.set_shader_parameter(nm, base)
	elif m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		var ac: Color = ov.get("albedo_color", e["orig"]["albedo_color"])
		b.albedo_color = _grade_col(ac, g)
		b.roughness = clampf(float(ov.get("roughness", e["orig"]["roughness"])) + float(g["rough"]), 0.0, 1.0)
		b.metallic = float(ov.get("metallic", e["orig"]["metallic"]))
		b.metallic_specular = clampf(float(ov.get("metallic_specular", e["orig"]["metallic_specular"])) * float(g["spec"]), 0.0, 1.0)
		b.normal_scale = float(ov.get("normal_scale", e["orig"]["normal_scale"]))

func _apply_scope(scope: String) -> void:
	for e: Dictionary in _ents:
		if scope == "" or e["cat"] == scope:
			_apply(e)

func _is_identity() -> bool:
	if not G.is_empty() or not C.is_empty():
		return false
	for k in M:
		var st: Dictionary = M[k]
		if not (st["g"] as Dictionary).is_empty() or not (st["p"] as Dictionary).is_empty():
			return false
	return true

## Au lancement du jeu (appelé par main après la construction du relief) : réapplique les réglages enregistrés.
func apply_saved() -> void:
	if _map != _map_key():
		_load()
	if _is_identity():
		return
	_scan()
	for e: Dictionary in _ents:
		_apply(e, true)


# ----------------------------------------------------------------------------------------
# Ouverture, fermeture, caméra libre
# ----------------------------------------------------------------------------------------

func open() -> void:
	if active:
		return
	if _root == null:
		_build_ui()
	active = true
	visible = true
	_scan()
	var cam: Camera3D = main.get("camera")
	_cam0 = cam.global_transform
	var eu := _cam0.basis.get_euler()
	_pitch = eu.x
	_yaw = eu.y
	_panel.visible = true
	_select_tab(_tab)
	set_process(true)
	_say("%d matériaux trouvés. Clic droit maintenu + ZQSD : caméra libre." % _ents.size())

func close() -> void:
	if not active:
		return
	active = false
	visible = false
	_look = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(false)
	var cam: Camera3D = main.get("camera")
	if cam != null:
		cam.global_transform = _cam0
	if _save_t >= 0.0:
		_flush_save()
	closed.emit()

func _over_panel() -> bool:
	return _panel != null and _panel.visible and _panel.get_global_rect().has_point(get_viewport().get_mouse_position())

func _input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var ke := e as InputEventKey
		if ke.physical_keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif ke.physical_keycode == KEY_TAB:
			_panel.visible = not _panel.visible
			get_viewport().set_input_as_handled()
		return
	if not _fly:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and not _over_panel():
				_look = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif not mb.pressed and _look:
				_look = false
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif mb.pressed and not _over_panel():
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_speed = minf(_speed * 1.2, 400.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_speed = maxf(_speed / 1.2, 0.3)
	elif e is InputEventMouseMotion and _look:
		var mm := e as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.003
		_pitch = clampf(_pitch - mm.relative.y * 0.003, -1.5, 1.5)

func _process(dt: float) -> void:
	if _save_t >= 0.0:
		_save_t -= dt
		if _save_t < 0.0:
			_flush_save()
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0 and _toast != null:
			_toast.text = ""
	if not active or not _fly:
		return
	var cam: Camera3D = main.get("camera")
	if cam == null:
		return
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	var foc := get_viewport().gui_get_focus_owner()
	var typing := foc is LineEdit
	var d := Vector3.ZERO
	if not typing:
		if Input.is_physical_key_pressed(KEY_W):
			d -= b.z
		if Input.is_physical_key_pressed(KEY_S):
			d += b.z
		if Input.is_physical_key_pressed(KEY_A):
			d -= b.x
		if Input.is_physical_key_pressed(KEY_D):
			d += b.x
		if Input.is_physical_key_pressed(KEY_R):
			d += Vector3.UP
		if Input.is_physical_key_pressed(KEY_F):
			d -= Vector3.UP
	var sp := _speed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var pos := cam.global_position + d.normalized() * sp * dt
	cam.global_transform = Transform3D(b, pos)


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
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.9)
	sb.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var title := Label.new()
	title.text = "%s : %s" % [tr("RÉGLAGE DES MATÉRIAUX"), Terrain.map_name()]
	title.add_theme_font_size_override("font_size", 22)
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Clic droit maintenu + ZQSD : bouger     R / F : monter / descendre     Maj : vite     Molette : vitesse\nTab : masquer le panneau     Échap ou Ctrl+M : fermer"
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.add_theme_font_size_override("font_size", 12)
	v.add_child(hint)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	v.add_child(nav)
	var cb := CheckButton.new()
	cb.text = "CAMÉRA LIBRE"
	cb.button_pressed = _fly
	cb.toggled.connect(func(on: bool) -> void:
		_fly = on
		if not on:
			_look = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			(main.get("camera") as Camera3D).global_transform = _cam0)
	nav.add_child(cb)
	nav.add_child(_mk_btn("RETOUR À LA CAMÉRA DU JEU", func() -> void:
		var cam: Camera3D = main.get("camera")
		cam.global_transform = _cam0
		var eu := _cam0.basis.get_euler()
		_pitch = eu.x
		_yaw = eu.y))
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
	_info = Label.new()
	_info.modulate = Color(1, 1, 1, 0.6)
	_info.add_theme_font_size_override("font_size", 12)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_info)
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
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

func _select_tab(t: String) -> void:
	_tab = t
	_rebuild()

func _rebuild() -> void:
	for tid in _tab_btns:
		(_tab_btns[tid] as Button).set_pressed_no_signal(tid == _tab)
	for c in _list.get_children():
		c.queue_free()
	if _tab == "glob":
		_info.text = "Réglages qui s'ajoutent à ceux des familles et des matériaux. Les valeurs neutres ne changent rien."
		_head(CAT_TITLES["glob"])
		_grade_rows(_list, G, "")
		var n_cat := {}
		for e: Dictionary in _ents:
			n_cat[e["cat"]] = int(n_cat.get(e["cat"], 0)) + 1
		var t := Label.new()
		t.text = "Matériaux : " + ", ".join(TABS.slice(1).map(func(x: Array) -> String: return "%s %d" % [x[1], int(n_cat.get(x[0], 0))]))
		t.modulate = Color(1, 1, 1, 0.6)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(t)
		return
	_info.text = "Réglage de la famille, puis chaque matériau (cliquer sur son nom pour le déplier)."
	_head(CAT_TITLES[_tab])
	if not C.has(_tab):
		C[_tab] = {}
	_grade_rows(_list, C[_tab], _tab)
	_head("MATÉRIAUX")
	var any := false
	for e: Dictionary in _ents:
		if e["cat"] == _tab:
			any = true
			_entry_ui(e)
	if not any:
		var l := Label.new()
		l.text = "Aucun matériau de cette famille dans la scène."
		_list.add_child(l)

func _head(text: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size.y = 6
	_list.add_child(sp)
	var h := Label.new()
	h.text = text
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", BLUE.lightened(0.35))
	_list.add_child(h)

func _entry_ui(e: Dictionary) -> void:
	var key: String = e["key"]
	var opened: bool = bool(_open.get(key, false))
	var grp_txt := ", ".join((e["groups"] as Dictionary).keys())
	var b := Button.new()
	b.text = "%s %s" % ["v" if opened else ">", e["label"]]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = "%s\nUtilisé par : %s" % [key, grp_txt]
	if _is_modified(e):
		b.add_theme_color_override("font_color", BLUE.lightened(0.5))
	b.pressed.connect(func() -> void:
		_open[key] = not bool(_open.get(key, false))
		_rebuild())
	_list.add_child(b)
	if not opened:
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_child(box)
	_list.add_child(mg)
	var info := Label.new()
	info.text = "Utilisé par : %s%s" % [grp_txt, "" if e["persist"] else "   (matériau intégré : non enregistré)"]
	info.modulate = Color(1, 1, 1, 0.55)
	info.add_theme_font_size_override("font_size", 12)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	if not e["has_tune"] and e["mat"] is ShaderMaterial:
		var w := Label.new()
		w.text = "Ce shader n'a pas encore de réglages tune_* : luminosité, teinte... agissent sur ses couleurs seulement."
		w.modulate = Color(1, 0.8, 0.5, 0.8)
		w.add_theme_font_size_override("font_size", 12)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(w)
	var st := _mat_state(key)
	var sub := Label.new()
	sub.text = "Réglage de ce matériau"
	sub.add_theme_color_override("font_color", BLUE.lightened(0.35))
	box.add_child(sub)
	_grade_rows(box, st["g"], key)
	var sub2 := Label.new()
	sub2.text = "Paramètres"
	sub2.add_theme_color_override("font_color", BLUE.lightened(0.35))
	box.add_child(sub2)
	for p: Dictionary in e["params"]:
		_param_row(box, e, p)
	box.add_child(_mk_btn("RÉINITIALISER CE MATÉRIAU", func() -> void:
		M.erase(key)
		_apply(e, true)
		_save_t = 0.6
		_rebuild()))

func _is_modified(e: Dictionary) -> bool:
	if not M.has(e["key"]):
		return false
	var st: Dictionary = M[e["key"]]
	return not (st["g"] as Dictionary).is_empty() or not (st["p"] as Dictionary).is_empty()

## scope : "" = global, "sol".. = famille, sinon clé de matériau
func _grade_rows(parent: Control, d: Dictionary, scope: String) -> void:
	for r in GRADE_ROWS:
		var k: String = r[0]
		var cur: float = float(d.get(k, GRADE_DEF[k]))
		_slider_row(parent, str(r[1]), float(r[2]), float(r[3]), float(r[4]), cur, func(x: float) -> void:
			if is_equal_approx(x, float(GRADE_DEF[k])):
				d.erase(k)
			else:
				d[k] = x
			_after_grade(scope)
			_save_t = 0.6)

func _after_grade(scope: String) -> void:
	if scope == "":
		_apply_scope("")
	elif _by_cat(scope):
		_apply_scope(scope)
	else:
		for e: Dictionary in _ents:
			if e["key"] == scope:
				_apply(e)

func _by_cat(s: String) -> bool:
	for t in TABS:
		if t[0] == s:
			return true
	return false

func _param_row(parent: Control, e: Dictionary, p: Dictionary) -> void:
	var key: String = e["key"]
	var nm: String = p["name"]
	var st := _mat_state(key)
	var ov: Dictionary = st["p"]
	var kind: String = p["kind"]
	if kind == "color":
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = nm
		l.custom_minimum_size.x = 170
		h.add_child(l)
		var cp := ColorPickerButton.new()
		cp.edit_alpha = false
		cp.custom_minimum_size = Vector2(120, 26)
		var c0: Color = ov.get(nm, p["def"])
		cp.color = c0
		cp.color_changed.connect(func(c: Color) -> void:
			c.a = (p["def"] as Color).a
			ov[nm] = c
			_apply(e)
			_save_t = 0.6)
		h.add_child(cp)
		h.add_child(_mk_btn("origine", func() -> void:
			ov.erase(nm)
			cp.color = p["def"]
			_apply(e, true)
			_save_t = 0.6))
		parent.add_child(h)
	elif kind == "bool":
		var cb := CheckBox.new()
		cb.text = nm
		cb.button_pressed = bool(ov.get(nm, p["def"]))
		cb.toggled.connect(func(on: bool) -> void:
			ov[nm] = on
			_apply(e)
			_save_t = 0.6)
		parent.add_child(cb)
	else:
		var lab: String = str(p.get("label", nm))
		_slider_row(parent, lab, float(p["min"]), float(p["max"]), float(p["step"]), float(ov.get(nm, p["def"])), func(x: float) -> void:
			if is_equal_approx(x, float(p["def"])):
				ov.erase(nm)
				_apply(e, true)
			else:
				ov[nm] = x
				_apply(e)
			_save_t = 0.6)

func _slider_row(parent: Control, label: String, mn: float, mx: float, step: float, val: float, cb: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 170
	l.clip_text = true
	l.tooltip_text = label
	h.add_child(l)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = step
	sl.value = val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size.x = 110
	h.add_child(sl)
	var sp := SpinBox.new()
	sp.min_value = mn
	sp.max_value = mx
	sp.step = step
	sp.value = val
	sp.custom_minimum_size.x = 92
	h.add_child(sp)
	sl.value_changed.connect(func(x: float) -> void:
		sp.set_value_no_signal(x)
		cb.call(x))
	sp.value_changed.connect(func(x: float) -> void:
		sl.set_value_no_signal(x)
		cb.call(x))
	parent.add_child(h)

func _reset(tab: String) -> void:
	if tab == "":
		G.clear()
		C.clear()
		M.clear()
	elif tab == "glob":
		G.clear()
	else:
		C.erase(tab)
		for e: Dictionary in _ents:
			if e["cat"] == tab:
				M.erase(e["key"])
	for e: Dictionary in _ents:
		_apply(e, true)
	_save_t = 0.2
	_rebuild()
	_say("Valeurs d'origine rétablies")

func _say(t: String) -> void:
	if _toast != null:
		_toast.text = t
		_toast_t = 5.0


# ----------------------------------------------------------------------------------------
# Sauvegarde et export
# ----------------------------------------------------------------------------------------

static func _enc(v):
	if v is Color:
		return [v.r, v.g, v.b, v.a]
	return v

static func _dec(v):
	if v is Array and (v as Array).size() == 4:
		return Color(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	return v

static func _map_key() -> String:
	if Terrain.map_id == "":
		Terrain.load_choice()
	return Terrain.map_id

## Fichier de réglages : map -> {"G", "C", "M"}. L'ancien format (un seul réglage) devient celui de Port Gwen.
static func _read_maps() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary):
		return {}
	if data.get("maps") is Dictionary:
		return data["maps"]
	return {LEGACY_MAP: data}

func _load() -> void:
	G.clear()
	C.clear()
	M.clear()
	_map = _map_key()
	var data = _read_maps().get(_map, {})
	if not (data is Dictionary):
		return
	for k in data.get("G", {}):
		G[k] = float(data["G"][k])
	for cat in data.get("C", {}):
		C[cat] = {}
		for k in data["C"][cat]:
			C[cat][k] = float(data["C"][cat][k])
	for key in data.get("M", {}):
		var src: Dictionary = data["M"][key]
		var st := {"g": {}, "p": {}}
		for k in src.get("g", {}):
			st["g"][k] = float(src["g"][k])
		for k in src.get("p", {}):
			st["p"][k] = _dec(src["p"][k])
		M[key] = st

func _flush_save() -> void:
	_save_t = -1.0
	var out := {"G": G, "C": {}, "M": {}}
	for cat in C:
		if not (C[cat] as Dictionary).is_empty():
			out["C"][cat] = C[cat]
	for key in M:
		if not str(key).begins_with("res://"):
			continue
		var st: Dictionary = M[key]
		if (st["g"] as Dictionary).is_empty() and (st["p"] as Dictionary).is_empty():
			continue
		var pe := {}
		for k in st["p"]:
			pe[k] = _enc(st["p"][k])
		out["M"][key] = {"g": st["g"], "p": pe}
	var maps := _read_maps()   # les réglages des autres maps sont gardés
	maps[_map] = out
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"maps": maps}, "\t"))

func _fmt(v) -> String:
	if v is Color:
		return "Color(%.4f, %.4f, %.4f, %.4f)" % [v.r, v.g, v.b, v.a]
	if v is Vector3:
		return "Vector3(%.4f, %.4f, %.4f)" % [v.x, v.y, v.z]
	if v is float:
		return "%.4f" % v
	return str(v)

func _export() -> void:
	var lines: Array[String] = []
	lines.append("RÉGLAGE DES MATÉRIAUX : valeurs effectives des matériaux modifiés (le reste est d'origine)")
	lines.append("Map : %s" % _map)
	lines.append("Global : %s" % JSON.stringify(G))
	for cat in C:
		if not (C[cat] as Dictionary).is_empty():
			lines.append("Famille %s : %s" % [cat, JSON.stringify(C[cat])])
	lines.append("")
	for e: Dictionary in _ents:
		var g := _combined(e)
		var ov: Dictionary = (M[e["key"]]["p"] as Dictionary) if M.has(e["key"]) else {}
		var gmod := false
		for k in GRADE_DEF:
			if not is_equal_approx(float(g[k]), float(GRADE_DEF[k])):
				gmod = true
		if not gmod and ov.is_empty():
			continue
		lines.append("[%s]  %s" % [e["label"], e["key"]])
		var m: Material = e["mat"]
		if m is ShaderMaterial:
			if e["has_tune"]:
				for k in GRADE_DEF:
					if not is_equal_approx(float(g[k]), float(GRADE_DEF[k])):
						lines.append("shader_parameter/tune_%s = %s" % [k, _fmt(float(g[k]))])
			for p: Dictionary in e["params"]:
				var nm: String = p["name"]
				if ov.has(nm):
					lines.append("shader_parameter/%s = %s" % [nm, _fmt(_out(p, ov[nm]) if p["kind"] == "color" else ov[nm])])
				elif p["kind"] == "color" and not e["has_tune"] and gmod:
					lines.append("shader_parameter/%s = %s" % [nm, _fmt(_out(p, _grade_col(p["def"], g)))])
		else:
			var b := m as BaseMaterial3D
			lines.append("albedo_color = %s" % _fmt(b.albedo_color))
			lines.append("roughness = %s" % _fmt(b.roughness))
			lines.append("metallic = %s" % _fmt(b.metallic))
			lines.append("metallic_specular = %s" % _fmt(b.metallic_specular))
			lines.append("normal_scale = %s" % _fmt(b.normal_scale))
		lines.append("")
	var txt := "\n".join(lines)
	DisplayServer.clipboard_set(txt)
	var f := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		_say("Exporté dans data/map_tune_export.txt et copié dans le presse-papiers.")
	else:
		_say("Copié dans le presse-papiers (écriture du fichier impossible).")
