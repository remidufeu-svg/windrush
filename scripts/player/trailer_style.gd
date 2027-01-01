extends RefCounted
## Styles du mode trailer : rider et matériel d'un plan, tout réglable, sans toucher à ce que le joueur a enregistré.
## Un style = {nom, sport, board, sail, boom, m2 (voile), wing_m2 (wing), sections : {section de Custom : {clé : valeur}}}.
## Styles tout faits : data/looks_video.json (même format). Une clé absente prend la couleur d'usine du modèle.
## Sans style, le rider garde le matériel du joueur ; une retouche se pose par-dessus.

const Custom := preload("res://scripts/core/custom.gd")
const RiderLook := preload("res://scripts/player/rider_look.gd")
const SailDesignS := preload("res://scripts/player/sail_design.gd")
const DeckDesign := preload("res://scripts/player/deck_design.gd")
const FoilDesign := preload("res://scripts/player/foil_design.gd")
const WaveBoard := preload("res://scripts/player/wave_board.gd")
const WingRig := preload("res://scripts/player/wing_rig.gd")
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
const CustomDeck := preload("res://scripts/ui/custom_deck.gd")
const CustomFoil := preload("res://scripts/ui/custom_foil.gd")
const CustomWing := preload("res://scripts/ui/custom_wing.gd")
const FILE := "res://data/looks_video.json"

const PLANCHES := [["STARSHIPS", "rocket"], ["SLALOM", "slalom"], ["BERNARD", "bernard"], ["REEF", "wave"]]
const VOILES := [["FREERIDE", "slalom"], ["SLALOM CAM", "rafale"], ["RACE CAM", "race"], ["VAGUE", "wave"], ["FOIL RACE", "foil"]]
const WISHS := [["ALU", "alu"], ["CARBONE", "carbon"], ["PRO", "pro"]]
const WAVE_ROWS := [["PONT", "deck"], ["ACCENT", "accent"], ["TRAITS", "ink"], ["LETTRAGE", "name"], ["CARÈNE", "bottom"],
	["ACCENT DE LA CARÈNE", "bottom_acc"], ["LETTRAGE DE LA CARÈNE", "bottom_name"], ["PADS", "pad"], ["LISERÉS DES PADS", "piping"], ["STRAPS", "strap"]]
## Couleurs de combi, les foncées d'abord : c'est ce qu'on voit sur l'eau.
const COMBIS := ["#101114", "#1b1e22", "#2b2f35", "#3c4047", "#10192c", "#0f2a63", "#1d3a34", "#3a1d22", "#8d8a86", "#d8d9d6", "#f1f1ee",
	"#1f58a8", "#1c6fd8", "#1f7f8a", "#27a6c9", "#0f6e5c", "#4c8238", "#79b83a", "#cfa52a", "#f2c21b", "#c8601f", "#f07a1a", "#a82a2c", "#d42a2a", "#c2266f", "#6a3cc0"]
const AVEC := [["SANS", false], ["AVEC", true]]

static var _base: ConfigFile = null      # réglages du joueur, tant que le mode est ouvert

# --- Ouvrir, habiller, rendre ------------------------------------------------------------------------

static func begin() -> void:
	SailDesignS.player()                  # anciennes sauvegardes converties avant, dans le vrai fichier
	_base = Custom.begin_temp()

static func end(w: Windsurfer) -> void:
	var s := Custom.sections()
	Custom.end_temp()
	_base = null
	SailDesignS.boom_over = ""
	w.gear_over = {}
	for x in Custom.sections():
		if not s.has(x):
			s.append(x)
	for x in s:
		Custom.bus().changed.emit(x)

static func sport_sections(k: String) -> bool:
	return k in ["rider", "sail", "board", "foil", "wing", "wingfoil"] or k.begins_with("sail_") or k.begins_with("boom_") or k.begins_with("deck_")

## Pose un style sur le rider : couleurs, puis modèles et tailles.
static func wear(w: Windsurfer, look: Dictionary) -> void:
	var avant := Custom.sections()
	Custom.reset_temp(_base)
	if look.has("nom"):                     # style complet : rien ne reste des couleurs du joueur
		for s in Custom.sections():
			if sport_sections(s):
				Custom.erase_temp(s)
	for s in look.get("sections", {}):
		Custom.merge_temp(s, look.sections[s])
	SailDesignS.boom_over = str(look.get("boom", ""))
	if w.is_wing():
		if look.has("wing_m2"):
			w.wing_ctl.set("m2", float(look.wing_m2))
		w.apply_gear()
	else:
		var o := {}
		if look.has("board") or look.has("sail") or look.has("m2"):
			for k in ["jibe_edge", "jibe_open", "jibe_rig", "jibe_flip", "jibe_exit"]:
				o[k] = Settings.get(k)
			var bd := str(look.get("board", Settings.board_model))
			var sl := str(look.get("sail", Settings.sail_model))
			o["board_model"] = bd
			o["board_l"] = Settings.board_l if bd == Settings.board_model else 0.0
			o["sail_model"] = sl
			o["sail_m2"] = SailSizes.clamp_to(sl, float(look.get("m2", Settings.sail_m2)))
		w.gear_over = o
		w.apply_gear()
	for s in avant + Custom.sections():
		if sport_sections(s):
			Custom.bus().changed.emit(s)
	if not w.is_wing():
		w.rig.set_design(SailDesignS.player(str(w._gs("sail_model"))), true)

# --- Styles tout faits --------------------------------------------------------------------------------

static func ready_made() -> Dictionary:
	if not FileAccess.file_exists(FILE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var out := {}
	if d is Dictionary:
		for id in d:
			if d[id] is Dictionary and d[id].has("nom") and d[id].get("sections") is Dictionary:
				out[id] = tidy(d[id])
	return out

## JSON rend 2.0 pour 2 : motifs, films et numéros redeviennent des entiers.
static func tidy(look: Dictionary) -> Dictionary:
	var l := look.duplicate(true)
	for s in l.get("sections", {}):
		for k in l.sections[s]:
			var v = l.sections[s][k]
			if v is float and v == floorf(v) and k != "build_k" and not str(k).begins_with("f_"):
				l.sections[s][k] = int(v)
	return l

## Un style réaliste au hasard : combi plutôt foncée, planche, voile et tenue choisies sans rapport entre elles.
static func au_hasard(sport: String, graine: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	var rider := RiderLook.ai_look(r.randi())
	rider.erase("cap")
	var l := {"nom": "Style au hasard", "sport": sport, "sections": {"rider": rider}}
	if sport == "wingfoil":
		var p: Array = CustomWing.PRESETS[r.randi() % CustomWing.PRESETS.size()]
		l["wing_m2"] = 5.0
		l.sections["wing"] = {"toile": p[1], "secondaire": p[2], "boudins": p[3], "accent": p[4], "poignees": p[5]}
		l.sections["wingfoil"] = FoilDesign.preset("wingfoil", r.randi() % FoilDesign.PRESETS.size())
		return l
	var foil := sport == "windfoil"
	l["board"] = "foil" if foil else ["rocket", "slalom", "bernard"][r.randi() % 3]
	l["sail"] = "foil" if foil else ["slalom", "rafale", "race"][r.randi() % 3]
	l["boom"] = ["alu", "carbon", "pro"][r.randi() % 3]
	l["m2"] = 6.0 if foil else 7.0
	l.sections["sail_" + str(l.sail)] = SailDesignS.random_ai(r)
	if foil:
		l.sections["foil"] = FoilDesign.preset("foil", r.randi() % FoilDesign.PRESETS.size())
	else:
		l.sections["deck_" + str(l.board)] = DeckDesign.preset(l.board, 0 if r.randf() < 0.5 else r.randi() % DeckDesign.PRESETS.size())
	return l

# --- Réglages -----------------------------------------------------------------------------------------

static func groupes(sport: String) -> Array:
	var g := [["rider", "RIDER"], ["combi", "COMBI"], ["casque", "CASQUE, GILET"], ["acc", "LUNETTES"], ["planche", "PLANCHE"]]
	return g + ([["wing", "WING"]] if sport == "wingfoil" else [["voile", "VOILE"], ["wish", "WISHBONE"]])

static func _c(t: String, s: String, k: String, pal: Array, x := {}) -> Dictionary:
	var d := {"t": t, "s": s, "k": k, "type": "col", "pal": pal}
	d.merge(x)
	return d

static func _o(t: String, s: String, k: String, opts: Array) -> Dictionary:
	return {"t": t, "s": s, "k": k, "type": "choix", "opts": opts}

static func _noms(l: Array) -> Array:
	return range(l.size()).map(func(i: int) -> Array: return [str(l[i]).to_upper(), i])

static func _ids(l: Array) -> Array:
	return l.map(func(e: Dictionary) -> Array: return [e.label, e.id])

## Lignes d'un groupe : section de Custom, clé, et de quoi choisir. Section "" = modèle ou taille du style.
static func champs(g: String, sport: String, w: Windsurfer) -> Array:
	var R := "rider"
	var hx: Array = SailDesignS.PALETTE.map(func(e: Array) -> String: return e[1])
	var hh: Array = hx.map(func(e: String) -> String: return "#" + e)
	match g:
		"rider":
			return [_o("TÊTE", R, "head", _ids(RiderLook.HEADS)), _o("CARRURE", R, "build", _ids(RiderLook.RiderBuild.BUILDS)),
				_c("PEAU", R, "skin", RiderLook.SKINS.slice(1)), _c("CHEVEUX", R, "hair", RiderLook.HAIRS.slice(1)), _c("BARBE", R, "beard", RiderLook.HAIRS.slice(1))]
		"combi":
			return [_c("HAUT", R, "top", COMBIS), _c("BAS", R, "bottom", COMBIS),
				_o("MOTIF DU HAUT", R, "top_pat", _noms(RiderLook.TOP_PATTERNS)), _c("COULEUR DU MOTIF", R, "top_pat_col", COMBIS),
				_o("MOTIF DES JAMBES", R, "leg_pat", _noms(RiderLook.LEG_PATTERNS)), _c("COULEUR DU MOTIF", R, "leg_pat_col", COMBIS),
				_o("MARQUE", R, "brand", _ids(RiderLook.BRANDS))]
		"casque":
			return [_o("CASQUE", R, "helmet", AVEC), _c("COULEUR", R, "helmet_col", COMBIS),
				_o("FINITION", R, "helmet_finish", _ids(RiderLook.ImpactHelmet.FINISHES)), _o("MOTIF", R, "helmet_pat", _noms(RiderLook.ImpactHelmet.PATTERNS)),
				_c("COULEUR DU MOTIF", R, "helmet_col2", COMBIS), _o("OREILLETTES", R, "helmet_ears", AVEC), _c("SANGLES", R, "helmet_strap", RiderLook.ImpactHelmet.STRAPS),
				_o("LOGO DU CASQUE", R, "helmet_logo", AVEC),
				_o("GILET", R, "vest", AVEC), _c("COULEUR", R, "vest_col", COMBIS), _o("MOTIF", R, "vest_pat", _noms(RiderLook.ImpactVest.PATTERNS)),
				_c("COULEUR DU MOTIF", R, "vest_col2", COMBIS), _o("SANGLES DU GILET", R, "vest_straps", AVEC), _o("LOGO DU GILET", R, "vest_logo", AVEC)]
		"acc":
			return [_o("LUNETTES", R, "glasses", AVEC), _o("MONTURE", R, "glasses_frame", _ids(RiderLook.RiderAcc.FRAMES)),
				_o("VERRES", R, "glasses_lens", _ids(RiderLook.RiderAcc.LENSES)),
				_o("CASQUETTE", R, "cap", AVEC), _c("COULEUR DE LA CASQUETTE", R, "cap_col", RiderLook.RiderAcc.CAP_COLS), _c("COULEUR DU FILET", R, "cap_mesh", RiderLook.RiderAcc.CAP_MESH)]
		"planche":
			if sport != "windsurf":
				var s := "foil" if sport == "windfoil" else "wingfoil"
				return CustomFoil.ROWS[s].map(func(e: Array) -> Dictionary: return _c(e[0], s, e[1], hx, {"carbone": e[2]}))
			var m := str(w._gs("board_model"))
			var out := [_o("MODÈLE", "", "board", PLANCHES)]
			if m == "wave":
				for e in WAVE_ROWS:
					out.append(_c(e[0], "board", "wave_" + str(e[1]), hh))
			elif CustomDeck.DECK_ROWS.has(m):
				for e in CustomDeck.DECK_ROWS[m] + CustomDeck.BOTTOM_ROWS + CustomDeck.PAD_ROWS:
					out.append(_c(e[0], "deck_" + m, e[1], hx))
			return out
		"voile":
			var m := str(w._gs("sail_model"))
			var s := "sail_" + m
			var r: Array = SailSizes.RANGE.get(m, [4.0, 9.0])
			var out := [_o("MODÈLE", "", "sail", VOILES), {"t": "TAILLE", "s": "", "k": "m2", "type": "num", "de": r[0], "a": r[1], "pas": 0.1, "u": " m²"}]
			if m != "wave":      # son tissu est peint : ces couleurs n'y paraissent pas
				out += [_o("MOTIF", s, "pattern", _noms(SailDesignS.PATTERNS)), _c("COULEUR PRINCIPALE", s, "main", hx), _c("COULEUR SECONDAIRE", s, "sec", hx),
					_c("ACCENT", s, "acc", hx), _c("FOURREAU", s, "sleeve", hx), _o("FENÊTRE", s, "film", _noms(SailDesignS.FILMS)),
					_o("TEINTE DE LA FENÊTRE", s, "film_tint", _noms(SailDesignS.FILM_TINTS)), _o("LETTRAGE", s, "ink", _noms(SailDesignS.INKS)),
					_o("FINITION", s, "finish", _noms(SailDesignS.FINISHES))]
			return out + [_c("MÂT", s, "mast", hx, {"carbone": true}), _o("NUMÉRO", s, "num_on", AVEC), _o("PAYS", s, "country", SailDesignS.COUNTRIES.map(func(e: String) -> Array: return [e, e])),
				{"t": "NUMÉRO DE VOILE", "s": s, "k": "number", "type": "num", "de": 1, "a": 999, "pas": 1, "u": ""}]
		"wish":
			var s := "boom_" + SailDesignS.boom_id()
			return [_o("MODÈLE", "", "boom", WISHS), _c("TUBE", s, "boom", hx, {"carbone": true}), _c("POIGNÉES", s, "boom_grip", hx), _c("MARQUAGES", s, "boom_print", hx)]
		"wing":
			return [{"t": "TAILLE", "s": "", "k": "wing_m2", "type": "num", "de": 3.0, "a": 7.0, "pas": 0.5, "u": " m²"}] \
				+ CustomWing.ROWS.map(func(e: Array) -> Dictionary: return _c(e[0], "wing", e[1], hh))
	return []

## Valeur portée en ce moment par le rider.
static func valeur(f: Dictionary, w: Windsurfer) -> Variant:
	var s := str(f.s)
	var k := str(f.k)
	if s == "":
		match k:
			"board": return str(w._gs("board_model"))
			"sail": return str(w._gs("sail_model"))
			"boom": return SailDesignS.boom_id()
			"wing_m2": return float(w.wing_ctl.get("m2")) if w.is_wing() else 5.0
		return float(w.area)
	if s == "rider":
		return RiderLook.player_look().get(k)
	if s.begins_with("deck_"):
		return DeckDesign.player(s.substr(5)).get(k)
	if s.begins_with("sail_") or s.begins_with("boom_"):
		return SailDesignS.player(str(w._gs("sail_model"))).get(k)
	if s in ["foil", "wingfoil"]:
		return FoilDesign.player(s).get(k)
	if s == "board":
		return "#" + WaveBoard.color(k.substr(5)).to_html(false)
	return Custom.get_v("wing", k, "#" + (WingRig.DEFAULT_PALETTE[k] as Color).to_html(false))

## Style parti du matériel du joueur : toutes les valeurs portées y sont recopiées, il ne dépend plus de lui.
static func complete(l: Dictionary, w: Windsurfer) -> void:
	for g in groupes(l.sport):
		for f: Dictionary in champs(g[0], l.sport, w):
			if f.type != "col" or str(valeur(f, w)) != "":
				regle(l, f, valeur(f, w))
	if l.sport != "wingfoil":
		l["board"] = str(w._gs("board_model"))

## Change une valeur du style. Couleur : même écriture que les autres de la ligne, avec ou sans #.
static func regle(look: Dictionary, f: Dictionary, v: Variant) -> void:
	if f.type == "col" and v is Color:
		v = ("#" if str(f.pal[0]).begins_with("#") else "") + (v as Color).to_html(false)
	if str(f.s) == "":
		look[f.k] = v
		return
	if not look.has("sections"):
		look["sections"] = {}
	if not look.sections.has(f.s):
		look.sections[f.s] = {}
	look.sections[f.s][f.k] = v
