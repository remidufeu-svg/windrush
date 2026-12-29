class_name Gear
extends RefCounted
## Matériel de slalom généré par code (aucun asset) : planche 238 × 75 cm (~100 L, esprit
## Falcon Slalom), aileron Tuttle de 44 cm, quatre straps, pied de mât à cardan, pad EVA.
## Repère planche : origine au centre de la planche, sous la coque. Avant = -Z, tribord = +X.
## Les utilitaires `loft` et `sweep` servent aussi à SailRig et à Rider.

const LENGTH := 2.38
const HALF_L := 1.19
## Le tableau reste à z = TAIL_Z (straps, aileron et pied de mât ne bougent pas) : la planche
## s'allonge vers le nez.
const TAIL_Z := 1.08
const HALF_W := 0.375
const TAIL_HALF_W := 0.135
const FIN_DEPTH := 0.44
## remi 15 déc. : aileron affiché plus petit (44 cm -> 33 cm), physique inchangée.
const FIN_VIS := 0.75

## Pied de mât (dessus du pont, axe du cardan), à 1,30 m du tableau arrière.
const MAST_FOOT := Vector3(0.0, 0.141, -0.135)
## Rail de pied de mât (course de 24 cm) : MAST_FOOT est au milieu.
const MAST_TRACK_BACK := Vector3(0.0, 0.141, -0.015)
const MAST_TRACK_FRONT := Vector3(0.0, 0.141, -0.255)
## Centre des straps tribord, à la surface du pad (bâbord : x opposé).
## Avant à 80 cm du tableau, arrière à 30 cm, collé au rail.
const STRAP_FRONT := Vector3(0.19, 0.141, 0.34)
const STRAP_BACK := Vector3(0.095, 0.101, 0.86)
## Appuis hors straps (allure lente, tribord) : pied avant juste derrière le pied de mât.
const FOOT_FRONT_SLOW := Vector3(0.07, 0.146, 0.04)
const FOOT_BACK_SLOW := Vector3(0.06, 0.131, 0.58)

## Pad EVA (paramètre t de 0 au nez à 1 au tableau, u = |x| / demi-largeur).
const PAD_T0 := 0.50
const PAD_T1 := 0.975
const PAD_U := 0.80
const PAD_H := 0.011
const WING := 0.022     # décrochement de contour de la poupe
const WING_T := 0.885   # position (fraction de longueur) des wings / cut-outs

## Demi-profil de la coque (u = x / demi-largeur, v = hauteur / épaisseur),
## du milieu du pont jusqu'au milieu de la carène en passant par le rail.
## Section de coque : pont bombé qui tombe en courbe vers un rail rond (pas d'arête),
## rail plein et arrondi jusqu'à la carène.
const HULL_PROF := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.995), Vector2(0.4, 0.975), Vector2(0.58, 0.945),
	Vector2(0.72, 0.905), Vector2(0.82, 0.86), Vector2(0.89, 0.80), Vector2(0.94, 0.72),
	Vector2(0.975, 0.62), Vector2(0.995, 0.5), Vector2(1.0, 0.4), Vector2(0.993, 0.29),
	Vector2(0.97, 0.18), Vector2(0.935, 0.09), Vector2(0.88, 0.03), Vector2(0.8, 0.004),
	Vector2(0.6, 0.0), Vector2(0.3, 0.0), Vector2(0.0, 0.0),
]
## Planche de foil : rails carrés et hauts (même nombre de points, le point 11 reste au plus large).
const FOIL_PROF := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.998), Vector2(0.4, 0.99), Vector2(0.6, 0.976),
	Vector2(0.75, 0.957), Vector2(0.85, 0.932), Vector2(0.91, 0.897), Vector2(0.95, 0.848),
	Vector2(0.975, 0.785), Vector2(0.991, 0.7), Vector2(0.999, 0.59), Vector2(1.0, 0.44),
	Vector2(0.996, 0.29), Vector2(0.986, 0.165), Vector2(0.967, 0.075), Vector2(0.935, 0.022),
	Vector2(0.84, 0.002), Vector2(0.45, 0.0), Vector2(0.0, 0.0),
]
## Planche de wingfoil : rails pleins et très ronds sur toute la hauteur, pont bombé
## (même nombre de points, le point 11 reste au plus large).
const WINGB_PROF := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.99), Vector2(0.4, 0.962), Vector2(0.58, 0.918),
	Vector2(0.72, 0.862), Vector2(0.82, 0.798), Vector2(0.89, 0.726), Vector2(0.94, 0.645),
	Vector2(0.972, 0.556), Vector2(0.991, 0.46), Vector2(0.999, 0.365), Vector2(1.0, 0.285),
	Vector2(0.993, 0.198), Vector2(0.975, 0.122), Vector2(0.945, 0.063), Vector2(0.895, 0.024),
	Vector2(0.8, 0.005), Vector2(0.45, 0.0), Vector2(0.0, 0.0),
]
## Planche de vague TRIOTONE (remi 14 déc.) : rails ronds sur toute la hauteur (ellipse du pont
## jusqu'à la carène, pas d'arête). Pont en 1 - 0,2 u² comme deck_y, même nombre de points.
const WAVE_PROF := [
	Vector2(0.0, 1.0), Vector2(0.22, 0.99), Vector2(0.42, 0.965), Vector2(0.58, 0.933),
	Vector2(0.7, 0.902), Vector2(0.852, 0.865), Vector2(0.915, 0.805), Vector2(0.958, 0.713),
	Vector2(0.985, 0.605), Vector2(0.998, 0.501), Vector2(1.0, 0.44), Vector2(0.996, 0.348),
	Vector2(0.973, 0.22), Vector2(0.934, 0.113), Vector2(0.888, 0.044), Vector2(0.835, 0.007),
	Vector2(0.7, 0.0), Vector2(0.35, 0.0), Vector2(0.0, 0.0),
]
const DECK_K := 11  # quads 0..10 : pont + rail jusque sous son point le plus large
const EDGE_K := 99  # plus d'arête vive : tout est lissé

## Modèles de planche (remi 13 déc.) : trois familles, volume au choix.
##  "slalom" = BABOU SLALOM : la plus rapide, rocker plat, rails vifs, nez qui vole, moins maniable.
##  "rocket" = BABOU STARSHIPS : freeride, colle à l'eau, déjauge tôt, tolérante.
##  "wave"   = BABOU REEF : vague, courte et étroite, nez relevé, tourne serré, saute haut.
## La forme modélisée (contour, pads, straps) est la même : longueur, largeur, épaisseur et
## scoop changent avec le modèle et le volume. Le tableau reste à TAIL_Z (straps, aileron et
## pied de mât ne bougent pas).
##  "foil"   = BABOU SKYFISH (remi 14 déc.) : planche de foil courte et large (215 × 84 cm),
##             poupe carrée large et épaisse, 135 ou 145 L, foil carbone sous la coque.
##  "bernard" = BERNARD SLALOM (remi 19 déc.) : slalom de course haut de gamme, contour détouré
##             sur sa photo de référence (238 × 70 cm), livrée peinte, la plus rapide du jeu.
const BOARD_MODELS := ["slalom", "bernard", "rocket", "wave", "foil"]
const BOARD_VOLUMES := {
	"slalom": [92.0, 102.0, 112.0, 122.0, 132.0, 142.0],
	"bernard": [92.0, 102.0, 112.0],
	"rocket": [92.0, 102.0, 112.0, 122.0, 132.0, 142.0],
	"wave": [60.0, 70.0, 80.0, 90.0, 100.0],
	"foil": [135.0, 145.0],
	"wingfoil": [85.0, 105.0, 125.0],
}
const BOARD_VOL_DEFAULT := {"slalom": 102.0, "bernard": 102.0, "rocket": 122.0, "wave": 80.0, "foil": 135.0, "wingfoil": 105.0}

## Foil (remi 14 déc.) : aile avant au choix (cm²), mât carbone, fuselage, stabilisateur.
## Le mât sort de la carène à FOIL_Z (boîtier Deep Tuttle, ~34 cm du tableau).
const FOIL_SIZES := [1250.0, 1450.0, 1750.0, 2000.0]
const FOIL_DEFAULT := 1750.0
const FOIL_TAIL_R := 0.14   # profondeur de l'arrondi de poupe (m)
const FOIL_MAST := 1.0       # longueur du mât sous la carène (m)
const FOIL_Z := 0.74          # sortie du mât dans la carène (repère planche)
const FOIL_FUSE_F := 0.32     # nez du fuselage (z) : l'aile avant est sous les pieds avant
const FOIL_FUSE_B := 1.2      # queue du fuselage (stabilisateur)
const FOIL_AR := 6.2          # allongement de l'aile avant
const FOIL_STAB_CM2 := 230.0
## Wingfoil (remi 14 déc.) : planche BABOU SKYWING (85 / 105 / 125 L, ~156-169 cm), foil
## à mât court, fuselage court et grande aile porteuse. Pas encore jouable (pas de mode wing).
const WFOIL_SIZES := [1100.0, 1500.0, 1900.0, 2400.0]
const WFOIL_DEFAULT := 1900.0
const WFOIL_MAST := 0.95
const WFOIL_Z := 0.6           # platine sur les rails US, ~48 cm du tableau
const WFOIL_AR := 7.0
const WFOIL_TAIL_R := 0.075
## Dimensions au volume de référence (cm) et scoop du nez (hauteur m, longueur en fraction).
## Volume -> longueur ^0,2, largeur ^0,45 (le reste en épaisseur). Valeurs proches des vraies
## planches : slalom 102 L ~ 236 × 70, freeride 122 L ~ 242 × 76, vague 85 L ~ 228 × 58.
const _SHAPES := {
	"slalom": {"ref": 102.0, "len": 2.36, "hw": 0.35, "tw": 0.13, "scoop": 0.075, "scoop_t": 0.25},
	"bernard": {"ref": 102.0, "len": 2.38, "hw": 0.35, "tw": 0.157, "scoop": 0.07, "scoop_t": 0.24},
	"rocket": {"ref": 122.0, "len": 2.42, "hw": 0.38, "tw": 0.15, "scoop": 0.095, "scoop_t": 0.3},
	"wave": {"ref": 85.0, "len": 2.28, "hw": 0.29, "tw": 0.12, "scoop": 0.15, "scoop_t": 0.37},
	"foil": {"ref": 135.0, "len": 2.15, "hw": 0.42, "tw": 0.335, "scoop": 0.055, "scoop_t": 0.2},
	"wingfoil": {"ref": 105.0, "len": 1.63, "hw": 0.33, "tw": 0.235, "scoop": 0.075, "scoop_t": 0.26},
}
const WAVE_GREEN := Color(0.16, 0.6, 0.3)
## Planche de vague = TRIOTONE TRIDENT (marque inventée, remi 14 déc.) : trois straps (deux
## devant, un derrière dans l'axe), thruster, rails ronds, pont fibre. Construite par
## scripts/player/wave_board.gd. Straps réglables dans l'atelier (Custom, section "board") :
## crans de WAVE_STRAP_STEP le long de la planche, WAVE_STRAP_STEP_X en écartement.
const WAVE_TAIL_R := 0.095            # arrondi de la poupe (rounded squash), m
const WAVE_STRAP_FRONT := Vector3(0.115, 0.0, 0.37)
const WAVE_STRAP_BACK := Vector3(0.0, 0.0, 0.8)
const WAVE_STRAP_STEP := 0.03
const WAVE_STRAP_STEP_X := 0.015
const WAVE_STRAP_RANGE := 2           # crans de -2 à +2 (avant/arrière), -1 à +1 en écartement
const _CustomCfg = preload("res://scripts/core/custom.gd")
static var _wave_off := Vector3i.ZERO
static var _wave_off_ok := false
const ROCKET_LENGTH := 2.34
const ROCKET_HALF_W := 0.39
const ROCKET_TAIL_HALF_W := 0.145

static var _carbon_tex: ImageTexture
@warning_ignore("unused_private_class_variable")
static var _pad_tex: ImageTexture

## Forme active (fixée par build_board ; deck_y & co. suivent la dernière planche construite).
static var _rocket := false
static var _bern := false
static var _wave := false
static var _foil := false
static var _wingb := false
static var _vol_cur := 100.0
static var _len := LENGTH
static var _hl := HALF_L
static var _z0 := TAIL_Z - LENGTH
static var _hw := HALF_W
static var _tw := TAIL_HALF_W
static var _thk := 1.0
static var _scoop := 0.085
static var _scoop_t := 0.27
static var _shape_key := ""


## Fiche du modèle, pour l'interface et la physique (multiplicateurs autour de 1).
## plane_on_mult : seuil de vent de déjauge ; speed_mult : vitesse de pointe ;
## drag_mult : traînée planante ; volume_l : flottabilité.
## Comportement par famille (multiplicateurs, lus par Windsurfer.apply_gear) :
##  plane_on_mult seuil de déjauge, speed_mult / drag_mult vitesse de pointe et traînée au planing,
##  turn_mult rayon de virage, jibe_mult rotation du jibe, turn_drag freinage dans les courbes,
##  jump_mult impulsion du saut, lift_mult décollage sur les rampes (nez qui vole), nose_lift
##  assiette cabrée au planing (rad), chop_mult rebonds dans le clapot, grip_mult puissance tenable,
##  wave_mult glisse sur la face des vagues, land_mult tolérance à la réception.
## Sources : rocker plat + rails vifs + aileron long = vite mais moins maniable et nerveux (slalom) ;
## planche large, scoop et vé = colle à l'eau, déjauge tôt, stable (freeride) ; rocker marqué,
## contour courbe, rails fins = tourne serré, passe les vagues, moins vite (vague).
const _BEHAVIOR := {
	"slalom": {"name": "BABOU SLALOM", "family": "Slalom", "plane_on_mult": 1.0, "speed_mult": 1.25,
			"drag_mult": 0.8, "turn_mult": 0.72, "jibe_mult": 0.82, "turn_drag": 1.35, "jump_mult": 0.9,
			"lift_mult": 1.45, "nose_lift": 0.045, "chop_mult": 1.45, "grip_mult": 1.0, "wave_mult": 0.8,
			"land_mult": 0.85},
	# bernard : slalom de course, encore plus vite et plus exigeante que la BABOU SLALOM
	"bernard": {"name": "BERNARD SLALOM", "family": "Slalom", "plane_on_mult": 1.03, "speed_mult": 1.36,
			"drag_mult": 0.72, "turn_mult": 0.66, "jibe_mult": 0.78, "turn_drag": 1.45, "jump_mult": 0.9,
			"lift_mult": 1.5, "nose_lift": 0.05, "chop_mult": 1.5, "grip_mult": 1.0, "wave_mult": 0.75,
			"land_mult": 0.8},
	"rocket": {"name": "BABOU STARSHIPS", "family": "Freeride", "plane_on_mult": 0.86, "speed_mult": 0.97,
			"drag_mult": 1.0, "turn_mult": 1.0, "jibe_mult": 1.08, "turn_drag": 0.9, "jump_mult": 0.95,
			"lift_mult": 0.65, "nose_lift": 0.0, "chop_mult": 0.7, "grip_mult": 1.15, "wave_mult": 1.0,
			"land_mult": 1.15},
	"wave": {"name": "BABOU REEF", "family": "Vague", "plane_on_mult": 0.96, "speed_mult": 0.85,
			"drag_mult": 1.08, "turn_mult": 1.6, "jibe_mult": 1.45, "turn_drag": 0.5, "jump_mult": 1.4,
			"lift_mult": 1.25, "nose_lift": 0.015, "chop_mult": 0.85, "grip_mult": 1.08, "wave_mult": 1.8,
			"land_mult": 1.4},
	# foil : sur la coque, planche large et lourde qui pousse de l'eau (déjauge mal) ;
	# en vol, c'est le foil qui porte (Windsurfer._foil_step) : bien plus rapide, silencieuse
	"foil": {"name": "BABOU SKYFISH", "family": "Foil", "plane_on_mult": 1.25, "speed_mult": 0.9,
			"drag_mult": 1.2, "turn_mult": 0.85, "jibe_mult": 0.92, "turn_drag": 0.7, "jump_mult": 0.35,
			"lift_mult": 0.4, "nose_lift": 0.0, "chop_mult": 0.6, "grip_mult": 1.1, "wave_mult": 0.7,
			"land_mult": 0.8, "foil": true},
	"wingfoil": {"name": "BABOU SKYWING", "family": "Wingfoil", "plane_on_mult": 1.3, "speed_mult": 0.8,
			"drag_mult": 1.3, "turn_mult": 1.3, "jibe_mult": 1.2, "turn_drag": 0.6, "jump_mult": 0.5,
			"lift_mult": 0.4, "nose_lift": 0.0, "chop_mult": 0.7, "grip_mult": 1.0, "wave_mult": 1.2,
			"land_mult": 1.0, "foil": true, "wing": true},
}

static func default_volume(model: String) -> float:
	return float(BOARD_VOL_DEFAULT.get(model, 102.0))

## Volume valable pour le modèle : le plus proche de la liste (sinon celui par défaut).
static func snap_volume(model: String, vol: float) -> float:
	var vs: Array = BOARD_VOLUMES.get(model, BOARD_VOLUMES["slalom"])
	if vol <= 0.0:
		return default_volume(model)
	var best: float = vs[0]
	for v in vs:
		if absf(float(v) - vol) < absf(best - vol):
			best = float(v)
	return best

## Dimensions (m) pour un modèle et un volume : longueur, demi-largeurs, facteur d'épaisseur.
static func _dims(model: String, vol: float) -> Dictionary:
	var sh: Dictionary = _SHAPES.get(model, _SHAPES["slalom"])
	var vr := snap_volume(model, vol) / float(sh.ref)
	var lk := pow(vr, 0.2)
	var wk := pow(vr, 0.45)
	var L := float(sh.len) * lk
	var hw := float(sh.hw) * wk
	# épaisseur : le profil de base fait ~100 L en 238 × 75 ; borné pour que le pied de mât
	# (hauteur fixe) reste posé sur le pont
	var thk := clampf(snap_volume(model, vol) / 100.0 / ((L / LENGTH) * (hw / HALF_W)), 0.92, 1.08)
	if model == "foil" or model == "wingfoil":
		# profil propre au foil (épais, ~135 L au volume de référence) : le reste en épaisseur
		thk = pow(vr, 0.35)
	return {"len": L, "hw": hw, "tw": float(sh.tw) * wk, "thk": thk, "scoop": float(sh.scoop),
			"scoop_t": float(sh.scoop_t)}

static func board_specs(model: String, vol: float = -1.0) -> Dictionary:
	if not _BEHAVIOR.has(model):
		model = "slalom"
	var v := snap_volume(model, vol)
	var d := _dims(model, v)
	var out: Dictionary = (_BEHAVIOR[model] as Dictionary).duplicate()
	out["model"] = model
	out["pro"] = model == "slalom" or model == "bernard"
	out["volume_l"] = v
	out["length_cm"] = roundi(float(d.len) * 100.0)
	out["width_cm"] = roundi(float(d.hw) * 200.0)
	out["volumes"] = BOARD_VOLUMES[model]
	out["foil"] = model == "foil"
	return out

## Aile de foil valable (la plus proche de FOIL_SIZES).
static func snap_wing(cm2: float) -> float:
	if cm2 <= 0.0:
		return FOIL_DEFAULT
	var best: float = FOIL_SIZES[0]
	for v in FOIL_SIZES:
		if absf(float(v) - cm2) < absf(best - cm2):
			best = float(v)
	return best

## Envergure (m) et corde moyenne de l'aile avant pour une surface en cm².
static func wing_dims(cm2: float) -> Vector2:
	var s := snap_wing(cm2) / 10000.0
	var b := sqrt(FOIL_AR * s)
	return Vector2(b, s / b)

## Straps : position du centre (tribord) selon la planche active. Planche de foil : straps
## arrière écartés sur les rails (pieds larges pour piloter l'assiette), comme les vraies.
static func strap_front() -> Vector3:
	if _foil:
		return Vector3(0.2, deck_y(0.2, 0.36) + PAD_H, 0.36)
	if _wave:
		var o := wave_strap_offsets()
		var p := WAVE_STRAP_FRONT + Vector3(o.y * WAVE_STRAP_STEP_X, 0.0, o.x * WAVE_STRAP_STEP)
		return Vector3(p.x, deck_y(p.x, p.z) + PAD_H, p.z)
	return STRAP_FRONT

static func strap_back() -> Vector3:
	if _foil:
		return Vector3(0.235, deck_y(0.235, 0.84) + PAD_H, 0.84)
	if _wave:
		var z := WAVE_STRAP_BACK.z + wave_strap_offsets().z * WAVE_STRAP_STEP
		return Vector3(0.0, deck_y(0.0, z) + PAD_H, z)
	return STRAP_BACK


## Crans des straps de la planche de vague (x = avant le long, y = écartement avant,
## z = arrière le long ; négatif = vers le nez / serré), lus dans Custom ("board").
static func wave_strap_offsets() -> Vector3i:
	if not _wave_off_ok:
		_wave_off_ok = true
		_wave_off = Vector3i(
				clampi(int(_CustomCfg.get_v("board", "wave_front", 0)), -WAVE_STRAP_RANGE, WAVE_STRAP_RANGE),
				clampi(int(_CustomCfg.get_v("board", "wave_width", 0)), -1, 1),
				clampi(int(_CustomCfg.get_v("board", "wave_back", 0)), -WAVE_STRAP_RANGE, WAVE_STRAP_RANGE))
		_CustomCfg.bus().changed.connect(func(sec: String) -> void:
			if sec == "board":
				_wave_off_ok = false
				_shape_key = "")
	return _wave_off


static func _set_model(model: String, vol: float = -1.0) -> void:
	if not _SHAPES.has(model):
		model = "slalom"
	var key := "%s|%s" % [model, snap_volume(model, vol)]
	if model == "wave":
		key += "|%s" % wave_strap_offsets()
	if key == _shape_key:
		return
	_shape_key = key
	_rocket = model == "rocket"
	_bern = model == "bernard"
	_wave = model == "wave"
	_foil = model == "foil"
	_wingb = model == "wingfoil"
	_vol_cur = snap_volume(model, vol)
	var d := _dims(model, vol)
	_len = float(d.len)
	_hl = _len * 0.5
	_z0 = TAIL_Z - _len
	_hw = float(d.hw)
	_tw = float(d.tw)
	_thk = float(d.thk)
	_scoop = float(d.scoop)
	_scoop_t = float(d.scoop_t)

## Forme utilisée par deck_y & co. : chaque planchiste la pose avant de placer son rider
## (les IA n'ont pas toutes la même planche).
static func use_shape(model: String, vol: float) -> void:
	_set_model(model, vol)


# ---------------------------------------------------------------------------
# Forme de la planche
# ---------------------------------------------------------------------------

static func station_t(z: float) -> float:
	return clampf((z - _z0) / _len, 0.0, 1.0)


## Demi-largeur au paramètre t (0 = nez, 1 = tableau).
## Contour de windsurf moderne (pas de paddle) : nez large et rond, maître-bau un peu en avant
## du milieu, arrière qui s'affine en courbe régulière vers une poupe étroite à pans coupés.
static func half_width_t(t: float) -> float:
	var hw := _hw
	var tw := _tw
	if _foil:
		return _foil_half_width(t)
	if _wave:
		return _wave_half_width(t)
	if _wingb:
		return _wingb_half_width(t)
	if _bern:
		return _bern_half_width(t)
	var tm := 0.45
	var w: float
	if t < tm:
		# nez large et franchement arrondi (super-ellipse)
		var q := 1.0 - t / tm
		w = hw * pow(maxf(0.0, 1.0 - pow(q, 2.3)), 1.0 / 2.3)
	else:
		# rails presque parallèles au milieu, puis la poupe se resserre derrière les straps
		var f := clampf((t - 0.6) / 0.4, 0.0, 1.0)
		w = lerpf(hw, tw + WING, pow(f, 1.5))
		# décrochements (wings) sur les côtés de la poupe
		w -= WING * smoothstep(WING_T - 0.006, WING_T + 0.006, t)
	# pans coupés aux coins de la poupe
	if t > 0.982:
		w = minf(w, tw - (t - 0.982) / 0.018 * 0.04)
	return maxf(w, 0.003)


## BERNARD SLALOM : contour détouré sur la photo de référence de remi (19 déc.), demi-largeur /
## maître-bau tous les 1/240 de longueur du nez (t = 0) à la poupe (t = 1). Maître-bau à 46 %.
const BERN_OUTLINE: Array[float] = [
		0.0724, 0.1718, 0.2166, 0.2692, 0.3104, 0.3453, 0.3764, 0.4040, 0.4292, 0.4533, 0.4761, 0.4977,
		0.5177, 0.5368, 0.5548, 0.5718, 0.5882, 0.6044, 0.6198, 0.6346, 0.6486, 0.6616, 0.6742, 0.6866,
		0.6978, 0.7092, 0.7203, 0.7306, 0.7407, 0.7505, 0.7595, 0.7686, 0.7772, 0.7852, 0.7935, 0.8017,
		0.8093, 0.8173, 0.8246, 0.8320, 0.8382, 0.8446, 0.8503, 0.8561, 0.8619, 0.8679, 0.8732, 0.8788,
		0.8840, 0.8889, 0.8938, 0.8986, 0.9035, 0.9083, 0.9119, 0.9167, 0.9209, 0.9244, 0.9289, 0.9327,
		0.9357, 0.9403, 0.9438, 0.9466, 0.9502, 0.9540, 0.9568, 0.9593, 0.9623, 0.9653, 0.9679, 0.9703,
		0.9727, 0.9742, 0.9751, 0.9759, 0.9776, 0.9800, 0.9819, 0.9837, 0.9858, 0.9867, 0.9875, 0.9882,
		0.9900, 0.9919, 0.9937, 0.9955, 0.9972, 0.9973, 0.9975, 0.9978, 0.9982, 0.9987, 0.9992, 0.9996,
		0.9998, 0.9999, 1.0000, 1.0000, 1.0000, 1.0000, 0.9999, 0.9999, 0.9999, 0.9999, 0.9999, 1.0000,
		1.0000, 1.0000, 1.0000, 1.0000, 0.9999, 0.9999, 0.9998, 0.9998, 0.9999, 0.9999, 0.9998, 0.9996,
		0.9993, 0.9988, 0.9984, 0.9980, 0.9977, 0.9975, 0.9974, 0.9957, 0.9939, 0.9921, 0.9901, 0.9882,
		0.9874, 0.9867, 0.9859, 0.9838, 0.9820, 0.9799, 0.9775, 0.9757, 0.9749, 0.9738, 0.9724, 0.9700,
		0.9676, 0.9648, 0.9623, 0.9593, 0.9568, 0.9542, 0.9522, 0.9497, 0.9472, 0.9446, 0.9420, 0.9386,
		0.9355, 0.9329, 0.9302, 0.9260, 0.9229, 0.9201, 0.9169, 0.9129, 0.9100, 0.9070, 0.9026, 0.8990,
		0.8957, 0.8913, 0.8872, 0.8837, 0.8792, 0.8753, 0.8715, 0.8669, 0.8631, 0.8586, 0.8538, 0.8495,
		0.8448, 0.8404, 0.8367, 0.8318, 0.8279, 0.8230, 0.8179, 0.8124, 0.8073, 0.8016, 0.7964, 0.7907,
		0.7854, 0.7797, 0.7744, 0.7683, 0.7627, 0.7562, 0.7503, 0.7440, 0.7383, 0.7318, 0.7260, 0.7188,
		0.7127, 0.7056, 0.6985, 0.6911, 0.6836, 0.6761, 0.6686, 0.6609, 0.6532, 0.6444, 0.6361, 0.6274,
		0.6182, 0.6090, 0.5998, 0.5904, 0.5797, 0.5690, 0.5580, 0.5470, 0.5347, 0.5222, 0.5094, 0.4954,
		0.4805, 0.4652, 0.4489, 0.4312, 0.4120, 0.3907, 0.3677, 0.3416, 0.3110, 0.2743, 0.2260, 0.1852,
		0.0861,
]

static func _bern_half_width(t: float) -> float:
	var n := BERN_OUTLINE.size()
	var f := clampf(t, 0.0, 1.0) * float(n - 1)
	var i := clampi(int(floor(f)), 0, n - 2)
	return maxf(lerpf(BERN_OUTLINE[i], BERN_OUTLINE[i + 1], f - float(i)) * _hw, 0.003)


## Planche de foil : nez court très arrondi, rails parallèles, poupe carrée large aux coins
## arrondis (pas de wings ni de cut-outs).
static func _foil_half_width(t: float) -> float:
	var hw := _hw
	var tw := _tw
	var w: float
	var tm := 0.4
	if t < tm:
		var q := 1.0 - t / tm
		w = hw * pow(maxf(0.0, 1.0 - pow(q, 2.6)), 1.0 / 2.6)
	else:
		var f := clampf((t - 0.55) / 0.45, 0.0, 1.0)
		w = lerpf(hw, tw, pow(f, 1.8))
	# poupe arrondie (remi 14 déc.) : arc en super-ellipse sur les 14 derniers cm,
	# large et presque plate au centre, coins bien ronds
	var d := (1.0 - t) * _len
	if d < FOIL_TAIL_R:
		var k := 1.0 - d / FOIL_TAIL_R
		w = minf(w, tw * pow(maxf(0.0, 1.0 - pow(k, 2.8)), 1.0 / 2.8))
	return maxf(w, 0.003)


## Planche de vague : contour détouré sur la photo de remi (f-wave de référence), nez et
## poupe parfaitement ronds (quarts d'ellipse raccordés en valeur et en pente), rails à peine
## aplatis. Table = demi-largeur / maître-bau tous les 2 % de longueur entre t 0,08 et 0,94.
const WAVE_OUTLINE := [
		0.6135, 0.6695, 0.7187, 0.7618, 0.7994, 0.8323, 0.8609, 0.8857, 0.9072, 0.9258, 0.9416,
		0.9551, 0.9665, 0.9759, 0.9835, 0.9895, 0.9941, 0.9973, 0.9993, 1.0000, 0.9996, 0.9980,
		0.9953, 0.9914, 0.9862, 0.9797, 0.9719, 0.9627, 0.9519, 0.9394, 0.9253, 0.9092, 0.8911,
		0.8708, 0.8482, 0.8230, 0.7950, 0.7640, 0.7296, 0.6914, 0.6490, 0.6020, 0.5499, 0.4921,
]
const WAVE_OUT_T0 := 0.08
const WAVE_OUT_T1 := 0.94
const WAVE_NOSE_E := Vector3(0.79593, 0.22047, 0.63715)   # (demi-axe, rayon en t, départ)
const WAVE_TAIL_E := Vector3(0.60911, 0.14609, 0.58931)

static func _wave_half_width(t: float) -> float:
	var w: float
	if t < WAVE_OUT_T0:
		var s := WAVE_NOSE_E.z + (WAVE_OUT_T0 - t) / WAVE_NOSE_E.y
		w = WAVE_NOSE_E.x * sqrt(maxf(0.0, 1.0 - s * s))
	elif t > WAVE_OUT_T1:
		var s := WAVE_TAIL_E.z + (t - WAVE_OUT_T1) / WAVE_TAIL_E.y
		w = WAVE_TAIL_E.x * sqrt(maxf(0.0, 1.0 - s * s))
	else:
		# Catmull-Rom dans la table (lisse, passe par les points détourés)
		var f := (t - WAVE_OUT_T0) / 0.02
		var n := WAVE_OUTLINE.size()
		var i := clampi(int(floor(f)), 0, n - 2)
		var u := f - float(i)
		var p0: float = WAVE_OUTLINE[maxi(i - 1, 0)]
		var p1: float = WAVE_OUTLINE[i]
		var p2: float = WAVE_OUTLINE[i + 1]
		var p3: float = WAVE_OUTLINE[mini(i + 2, n - 1)]
		w = 0.5 * (2.0 * p1 + (p2 - p0) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * u * u * u)
	return maxf(w * _hw, 0.003)


## Hauteur du dessous : rocker plat, un peu de scoop au nez.
static func bottom_t(t: float) -> float:
	var k := maxf(0.0, (_scoop_t - t) / _scoop_t)
	var b := _scoop * k * k
	if _foil:
		# biseau de dégagement sous la poupe (la carène remonte de 2 cm sur les 12 derniers cm)
		b += 0.02 * pow(smoothstep(1.0 - 0.12 / _len, 1.0, t), 1.6)
	elif _wave:
		# rocker de poupe : la carène remonte de ~1,2 cm sur le dernier tiers (tourne serré)
		b += 0.012 * pow(smoothstep(0.62, 1.0, t), 2.0)
	elif _wingb:
		b += 0.012 * pow(smoothstep(1.0 - 0.08 / _len, 1.0, t), 1.6)
	return b


## Épaisseur au centre : fine au nez, 10,8 cm au pied de mât, 6,6 cm au tableau (≈ 100 L).
static func thick_t(t: float) -> float:
	if _foil:
		# foil : épaisse partout et surtout à l'arrière (poupe de 11 cm, rails carrés)
		var th := (0.05 + 0.075 * smoothstep(0.0, 0.32, t) - 0.012 * smoothstep(0.65, 1.0, t)) * _thk
		# pont qui plonge un peu au ras de la poupe (chanfrein du tableau) et compense le biseau
		th -= 0.008 * smoothstep(1.0 - 0.06 / _len, 1.0, t)
		return th - 0.02 * pow(smoothstep(1.0 - 0.12 / _len, 1.0, t), 1.6)
	if _wingb:
		# wingfoil : très épaisse (15,5 cm sous les pieds à 105 L), pont bombé, tableau de 12 cm
		var tw := (0.07 + 0.085 * smoothstep(0.0, 0.34, t) - 0.03 * smoothstep(0.62, 1.0, t)) * _thk
		return tw - 0.006 * smoothstep(1.0 - 0.04 / _len, 1.0, t) - 0.012 * pow(smoothstep(1.0 - 0.08 / _len, 1.0, t), 1.6)
	if _wave:
		# vague : fine au nez, 11 cm sous les pieds avant, poupe fine (6 cm) qui s'amincit
		# encore dans l'arrondi
		var tw_k := smoothstep(1.0 - WAVE_TAIL_R / _len, 1.0, t)
		return (0.026 + 0.086 * smoothstep(0.0, 0.42, t) - 0.05 * smoothstep(0.55, 1.0, t) - 0.012 * tw_k) * _thk
	# planche plus courte et plus large : un peu plus fine pour garder ~100 L
	# planche plus longue : un peu plus fine pour rester vers 100 L
	# épaissie (aspect réel d'une 100 L : 11 cm sous les pieds avant, rails bien visibles)
	return (0.03 + 0.084 * smoothstep(0.0, 0.4, t) - 0.036 * smoothstep(0.64, 1.0, t)) * _thk


## Hauteur du pont (sans pad) en un point du plan de la planche.
static func deck_y(x: float, z: float) -> float:
	var t := station_t(z)
	var u := clampf(absf(x) / half_width_t(t), 0.0, 0.82)
	return bottom_t(t) + thick_t(t) * (1.0 - 0.2 * u * u)


## Normale du pont (bombé) en un point.
static func deck_normal(x: float, z: float) -> Vector3:
	var e := 0.01
	var dx := (deck_y(x + e, z) - deck_y(x - e, z)) / (2.0 * e)
	var dz := (deck_y(x, z + e) - deck_y(x, z - e)) / (2.0 * e)
	return Vector3(-dx, 1.0, -dz).normalized()


# ---------------------------------------------------------------------------
# Planche complète
# ---------------------------------------------------------------------------

## Planches déjà construites (prototypes hors scène) : on rend une copie, qui partage
## maillages et matériaux. Changer d'aileron ou de modèle devient quasi instantané.
static var _board_protos := {}
## Maillages de chaque prototype, côté processeur : [mesh, tableaux] par surface. Pour changer d'aileron sans
## refaire la planche (relire un maillage sur la carte graphique la ferait attendre).
static var _proto_arr := {}
static var _proto_any := {}      # clé sans l'aileron -> clé d'un prototype déjà construit
static var _rec := []


## Livrées lourdes à lire (image décompressée), faites pendant le chargement si le joueur a la planche.
static func warm() -> void:
	if (load("res://scripts/core/shop.gd") as Script).call("model_owned", "board_model", "bernard"):
		_mat_cached("bern_deck", Color.WHITE)
		_mat_cached("bern_bottom", Color.WHITE)


## Même planche avec un autre aileron : seule cette surface est refaite.
static func _swap_fin(old_key: String, fin_cm: float, model: String, vol: float) -> Node3D:
	var root := (_board_protos[old_key] as Node3D).duplicate() as Node3D
	if model == "foil" or model == "wingfoil":
		return root   # pas d'aileron
	_set_model(model, vol)
	var mi := root.get_node("Hull") as MeshInstance3D
	var old := mi.mesh as ArrayMesh
	var mesh := ArrayMesh.new()
	for a: Array in _proto_arr[old_key]:
		if a[0] != old:
			_rec.append(a)   # pied de mât, partagé
			continue
		var i := mesh.get_surface_count()
		if old.surface_get_name(i) == "fin":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			if _wave:
				(load("res://scripts/player/wave_board.gd") as Script).call("_build_fins", st, fin_cm)
			else:
				_build_fin(st, fin_cm * FIN_VIS)
			_commit(st, mesh, old.surface_get_material(i))
			mesh.surface_set_name(i, "fin")
		else:
			_add_surface(mesh, a[1], old.surface_get_material(i))
	mi.mesh = mesh
	(load("res://scripts/player/deck_design.gd") as Script).call("retrack", old, mesh)
	return root


static func _add_surface(mesh: ArrayMesh, arr: Array, mat: Material) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	_rec.append([mesh, arr])


## custom = false : livrée d'origine (IA, joueurs en ligne, décor), sans les couleurs du joueur.
static func build_board(accent: Color, fin_cm: float = 44.0, model: String = "slalom", vol: float = -1.0, wing_cm2: float = FOIL_DEFAULT, custom: bool = true) -> Node3D:
	var v := snap_volume(model, vol)
	var wg := snap_wing(wing_cm2) if model == "foil" else (snap_wfoil(wing_cm2) if model == "wingfoil" else 0.0)
	var key := "%s|%s|%s|%s|%s" % [accent.to_html(), fin_cm, model, v, wg]
	if model == "wave":
		# straps et couleurs de l'atelier (wave_board.gd)
		key += "|%s|%s" % [wave_strap_offsets(), (load("res://scripts/player/wave_board.gd") as Script).call("signature")]
	var dd: Script = load("res://scripts/player/deck_design.gd")
	custom = custom and bool(dd.call("handles", model))
	if custom:
		key += "|custom"
	if not _board_protos.has(key):
		var any := key.replace("%s|%s|" % [accent.to_html(), fin_cm], accent.to_html() + "|*|")
		_rec = []
		if _proto_any.has(any):
			_board_protos[key] = _swap_fin(_proto_any[any], fin_cm, model, v)
		else:
			_board_protos[key] = _build_board_raw(accent, fin_cm, model, v, wg, custom)
			_proto_any[any] = key
		_proto_arr[key] = _rec
		_rec = []
	var b: Node3D = (_board_protos[key] as Node3D).duplicate()
	_set_model(model, v)
	return b


static func _build_board_raw(accent: Color, fin_cm: float = 44.0, model: String = "slalom", vol: float = -1.0, wing_cm2: float = FOIL_DEFAULT, custom: bool = false) -> Node3D:
	_set_model(model, vol)
	if _foil:
		return _build_foil_board(accent, wing_cm2)
	if _wave:
		var wb: Script = load("res://scripts/player/wave_board.gd")
		return wb.call("build", fin_cm)
	if _wingb:
		return _build_wingfoil_board(wing_cm2)
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()
	if _rocket:
		accent = ROCKET_TURQ
	if _bern:
		accent = BERN_ACCENT
	# planche de vague : maquette sans texture, toute verte (remi 13 déc.)
	var deck_mat: Material
	var bot_mat: Material
	if _bern:
		deck_mat = _mat_cached("bern_deck", Color.WHITE)
		bot_mat = _mat_cached("bern_bottom", Color.WHITE)
	else:
		deck_mat = _mat_cached("rocket_deck", Color.WHITE) if _rocket else _mat_cached("deck", accent)
		bot_mat = _mat_cached("bottom", Color.WHITE)
	if _wave:
		deck_mat = _plain_mat(WAVE_GREEN, 0.45)
		bot_mat = _plain_mat(WAVE_GREEN.darkened(0.18), 0.35)

	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull(st_deck, st_bot)
	_commit(st_deck, mesh, deck_mat)
	_commit(st_bot, mesh, bot_mat)

	# Pads EVA découpés en pans coupés : deux pads avant séparés (un par strap avant),
	# un pad arrière d'une seule pièce qui épouse la poupe. Texture en losanges.
	var front_col := PAD_FRONT_ROCKET if _rocket else PAD_FRONT_SLALOM
	var back_col := PAD_BACK_ROCKET
	if _bern:
		front_col = BERN_PAD
		back_col = BERN_PAD
	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge := SurfaceTool.new()
	st_edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sgn: float in [1.0, -1.0]:
		var fp := PackedVector2Array()
		for q: Vector2 in [Vector2(0.075, 0.16), Vector2(0.2, 0.1), Vector2(0.295, 0.16),
				Vector2(0.285, 0.44), Vector2(0.2, 0.53), Vector2(0.085, 0.47)]:
			fp.append(Vector2(q.x * sgn * _pad_sx(), q.y))
		if _bern:
			fp = _soft_poly(BERN_PAD_FRONT, sgn * _pad_sx(), 0.075)
		# bourrelet d'appui côté rail (talon) et cale de voûte plantaire au centre
		var sg := sgn
		var bump := func(q: Vector2) -> float:
			var rail := smoothstep(0.24, 0.285, q.x * sg) * smoothstep(0.17, 0.26, q.y) * (1.0 - smoothstep(0.38, 0.46, q.y))
			var arch := exp(-pow((q.x * sg - 0.16) / 0.05, 2.0) - pow((q.y - 0.31) / 0.07, 2.0))
			return 0.009 * rail + 0.006 * arch
		_build_pad_poly(st_pad, fp, st_edge, front_col, bump)
	_commit(st_pad, mesh, _mat_cached("pad", front_col))
	var st_pad2 := SurfaceTool.new()
	st_pad2.begin(Mesh.PRIMITIVE_TRIANGLES)
	# kick de poupe : bourrelet relevé sur l'arrière du pad arrière
	var kick := func(q: Vector2) -> float:
		return 0.016 * smoothstep(0.95, 1.01, q.y) + 0.005 * smoothstep(0.17, 0.23, absf(q.x)) * smoothstep(0.66, 0.74, q.y) * (1.0 - smoothstep(0.86, 0.95, q.y))
	# pad arrière d'une pièce, bord avant en V
	var bp := PackedVector2Array([Vector2(-0.2, 0.655), Vector2(-0.07, 0.625),
			Vector2(0.0, 0.69), Vector2(0.07, 0.625), Vector2(0.2, 0.655), Vector2(0.215, 0.76),
			Vector2(0.135, 0.975), Vector2(0.075, 1.03), Vector2(-0.075, 1.03), Vector2(-0.135, 0.975),
			Vector2(-0.215, 0.76)])
	for i in bp.size():
		bp[i].x *= _pad_sx()
	if _bern:
		bp = _soft_poly(BERN_PAD_BACK, _pad_sx(), 0.06)
	_build_pad_poly(st_pad2, bp, st_edge, back_col, kick)
	_commit(st_pad2, mesh, _mat_cached("pad", back_col))
	_commit(st_edge, mesh, _mat_cached("pad_edge", front_col))

	var st_fin := SurfaceTool.new()
	st_fin.begin(Mesh.PRIMITIVE_TRIANGLES)
	# planche de vague : aileron de vague (moitié de la taille choisie, ~20 cm)
	_build_fin(st_fin, fin_cm * (0.5 if _wave else FIN_VIS))
	_commit(st_fin, mesh, carbon_material(5.2, true))
	# nommé : Windsurfer le masque quand il est sous l'eau (sinon trait fin vu à travers la mer)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "fin")

	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	begin_straps(custom)
	_build_hardware(st_hw, accent)
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.6
	add_micro_tri(hw_mat, "grain", 3.0, 30.0, 0.2)
	_commit(st_hw, mesh, hw_mat)
	commit_straps(mesh)
	if custom:
		# couleurs du joueur, suivies en direct ; ordre des surfaces engagées ci-dessus
		var dd: Script = load("res://scripts/player/deck_design.gd")
		var parts := ["deck", "bottom", "pad", "pad2", "pad_edge"]
		for i in parts.size():
			dd.call("track", mesh, i, model, parts[i])
		dd.call("track", mesh, mesh.get_surface_count() - 1, model, "patch")

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)

	# Pied de mât : pièce à part, qui coulisse dans le rail avec le réglage.
	var st_mf := SurfaceTool.new()
	st_mf.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_mast_foot(st_mf)
	var mf_mesh := ArrayMesh.new()
	var mf_mat := StandardMaterial3D.new()
	mf_mat.vertex_color_use_as_albedo = true
	mf_mat.roughness = 0.85
	add_micro_tri(mf_mat, "grain", 3.0, 60.0, 0.25)
	_commit(st_mf, mf_mesh, mf_mat)
	var mf := MeshInstance3D.new()
	mf.name = "MastFoot"
	mf.mesh = mf_mesh
	mf.position = MAST_FOOT
	root.add_child(mf)
	return root


## BERNARD SLALOM (remi 19 déc.) : livrée peinte (tools hors projet : bernard_b/outils/tex_game.py),
## pads aux formes douces (demandé par remi), straps et accents corail.
const BERN_ACCENT := Color(1.0, 0.56, 0.48)
const BERN_PAD := Color(0.105, 0.11, 0.13)
const BERN_TEX := "res://assets/textures/boards/bernard_%s.png"
const BERN_PAD_FRONT: Array[Vector2] = [Vector2(0.095, 0.17), Vector2(0.2, 0.115), Vector2(0.285, 0.17),
		Vector2(0.278, 0.43), Vector2(0.2, 0.505), Vector2(0.1, 0.455)]
const BERN_PAD_BACK: Array[Vector2] = [Vector2(-0.19, 0.665), Vector2(-0.07, 0.64), Vector2(0.0, 0.675),
		Vector2(0.07, 0.64), Vector2(0.19, 0.665), Vector2(0.205, 0.76), Vector2(0.13, 0.955), Vector2(0.07, 1.005),
		Vector2(-0.07, 1.005), Vector2(-0.13, 0.955), Vector2(-0.205, 0.76)]

## Polygone de pad aux coins arrondis : coins rentrants (rayon 2 cm) puis saillants (rayon r),
## puis points espacés d'au moins 1,2 cm (le maillage du pad subdivise chaque triangle).
static func _soft_poly(src: Array, sx: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	# en millimètres : l'arrondi de Geometry2D (Clipper) est trop grossier à l'échelle du mètre
	for q: Vector2 in src:
		p.append(Vector2(q.x * sx, q.y) * 1000.0)
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	for d: float in [20.0, -20.0 - r * 1000.0, r * 1000.0]:
		var got := Geometry2D.offset_polygon(p, d, Geometry2D.JOIN_ROUND)
		var best := PackedVector2Array()
		var best_a := 0.0
		for g: PackedVector2Array in got:
			var a := 0.0
			for i in g.size():
				a += g[i].cross(g[(i + 1) % g.size()])
			if absf(a) > best_a:
				best_a = absf(a)
				best = g
		if best.size() < 3:
			break
		p = best
		if Geometry2D.is_polygon_clockwise(p):
			p.reverse()
	var out := PackedVector2Array()
	for q in p:
		var m := q * 0.001
		if out.is_empty() or (m.distance_to(out[out.size() - 1]) > 0.012 and m.distance_to(out[0]) > 0.012):
			out.append(m)
	return out


## Pont ou carène peints de la BERNARD (texture au repère UV de _hv), vernis brillant.
static func _bern_material(bottom: bool) -> StandardMaterial3D:
	var path := BERN_TEX % ("bottom" if bottom else "deck")
	var img: Image = null
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			img = t.get_image()
	if img == null and FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	var m := StandardMaterial3D.new()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		if not img.has_mipmaps():
			img.generate_mipmaps()
		m.albedo_texture = ImageTexture.create_from_image(img)
	else:
		m.albedo_color = Color(0.06, 0.09, 0.13)
	add_micro_uv2(m, "peel", 0.35)
	m.roughness = 0.3 if bottom else 0.24
	m.metallic_specular = 0.6
	m.clearcoat_enabled = true
	m.clearcoat = 0.75
	m.clearcoat_roughness = 0.1
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Pads resserrés quand la planche est plus étroite que le modèle de base (planche de vague).
static func _pad_sx() -> float:
	return clampf(_hw / HALF_W, 0.72, 1.0)


static func _plain_mat(col: Color, rough: float) -> StandardMaterial3D:
	var key := "plain|%s|%s" % [col.to_html(), rough]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	_mat_cache[key] = m
	return m


## Place le pied de mât dans le rail (0 = tout en arrière, 1 = tout en avant).
static func set_mast_foot(board: Node3D, t: float) -> void:
	if board == null:
		return
	var mf := board.get_node_or_null("MastFoot") as Node3D
	if mf:
		mf.position = MAST_TRACK_BACK.lerp(MAST_TRACK_FRONT, clampf(t, 0.0, 1.0))


## Matieres de detail (21 dec.) : tissu des footstraps (ambientCG Fabric077) et plastique du pied
## de mat (Plastic018B), CC0, 1K, dans assets/textures/gearfx. Teinte neutre : la couleur reste
## celle des sommets. Repli sans texture : grain procedural d'avant.
static var _gx_cache := {}
static var _strap_st: SurfaceTool = null
static var _strap_used := false
static var _strap_st2: SurfaceTool = null   # velcro + patch (2e tissu)
static var _strap_st3: SurfaceTool = null   # patch seul, si sa couleur se règle (DeckDesign)

static func _gx_tex(name: String) -> Texture2D:
	if _gx_cache.has(name):
		return _gx_cache[name]
	var path := "res://assets/textures/gearfx/%s.jpg" % name
	var img: Image = null
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			img = t.get_image()
	if img == null and FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	var out: Texture2D = null
	if img != null:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.generate_mipmaps()
		out = ImageTexture.create_from_image(img)
	_gx_cache[name] = out
	return out


## Ouvre la surface des straps : tout _strap() y ecrit jusqu'a commit_straps().
## split_patch : patch de marque sur sa propre surface (la derniere du maillage).
static func begin_straps(split_patch: bool = false) -> void:
	_strap_st3 = null
	if split_patch:
		_strap_st3 = SurfaceTool.new()
		_strap_st3.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strap_st = SurfaceTool.new()
	_strap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strap_used = false
	_strap_st2 = SurfaceTool.new()
	_strap_st2.begin(Mesh.PRIMITIVE_TRIANGLES)


static func commit_straps(mesh: ArrayMesh) -> void:
	var st := _strap_st
	var st2 := _strap_st2
	var st3 := _strap_st3
	var used := _strap_used
	_strap_st = null
	_strap_st2 = null
	_strap_st3 = null
	_strap_used = false
	if st != null and used:
		_commit(st, mesh, strap_fabric_material(false))
		if st2 != null:
			_commit(st2, mesh, strap_fabric_material(true))
		if st3 != null:
			_commit(st3, mesh, strap_fabric_material(true))


static func strap_fabric_material(velcro: bool = false) -> StandardMaterial3D:
	# 22 dec : deux tissus PBR a grosse echelle. neoprene = crepe ambientCG Fabric085 (relief
	# large), velcro/patch = serge Fabric077 contraste. Teinte neutre : couleur des sommets.
	var pre := "vel" if velcro else "neo"
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	var a := _gx_tex(pre + "_a")
	var n := _gx_tex(pre + "_n")
	var r := _gx_tex(pre + "_r")
	if a == null or n == null or r == null:
		add_micro_tri(m, "grain", 3.0, 30.0, 0.2)
		return m
	m.albedo_texture = a
	m.normal_enabled = true
	m.normal_texture = n
	m.normal_scale = 1.3 if velcro else 1.6
	m.roughness_texture = r
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	var sc := 7.0 if velcro else 4.5
	m.uv1_scale = Vector3(sc, sc, sc)
	m.texture_repeat = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.generate_normals()
	st.index()
	var arr := st.commit_to_arrays()
	if arr[Mesh.ARRAY_VERTEX] != null and not (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		_add_surface(mesh, arr, mat)


static func _stations() -> PackedFloat32Array:
	var ts := PackedFloat32Array()
	var n := 64
	for i in n + 1:
		ts.append(float(i) / float(n))
	for extra: float in [0.004, 0.011, 0.024, 0.975, 0.986, 0.988, 0.995]:
		ts.append(extra)
	if _foil or _wingb:
		# poupe arrondie : stations serrées sur l'arc
		var tr := (FOIL_TAIL_R if _foil else WFOIL_TAIL_R) + 0.02
		for i in range(1, 14):
			var e := 1.0 - pow(float(i) / 14.0, 1.5) * tr / _len
			if not ts.has(e):
				ts.append(e)
	if _bern:
		# nez et coins de poupe arrondis du contour détouré : stations serrées aux deux bouts
		for e: float in [0.002, 0.007, 0.016, 0.033, 0.955, 0.962, 0.969, 0.979, 0.983, 0.991, 0.998]:
			if not ts.has(e):
				ts.append(e)
	if _wave:
		# poupe ronde : stations serrées sur l'arc
		for i in range(1, 12):
			var e := 1.0 - pow(float(i) / 12.0, 1.5) * (WAVE_TAIL_R + 0.02) / _len
			if not ts.has(e):
				ts.append(e)
	ts.sort()
	return ts


static func _mx(v: Vector3, sgn: float) -> Vector3:
	return Vector3(v.x * sgn, v.y, v.z)


static func _hv(st: SurfaceTool, v: Vector3, t: float, w: float) -> void:
	if (_wave or _foil or _wingb or _bern) and t > 0.85:
		# poupe arrondie : largeur de référence fixe, sinon l'arc final compresse toute la
		# largeur de la texture sur quelques mm (mipmap = trait rose au milieu de la poupe)
		w = maxf(w, 0.9 * _tw)
	# t borné : à 0 ou 1 le filtrage en répétition mélange le nez et la poupe
	st.set_uv(Vector2(0.5 + 0.5 * v.x / w, clampf(t, 0.002, 0.998)))
	st.set_uv2(Vector2(v.x, v.z) * 5.0)
	st.add_vertex(v)


static func _build_hull(st_deck: SurfaceTool, st_bot: SurfaceTool) -> void:
	var ts := _stations()
	var prof: Array = FOIL_PROF if _foil else (WINGB_PROF if _wingb else (WAVE_PROF if _wave else HULL_PROF))
	var np := prof.size()
	var rings: Array[PackedVector3Array] = []
	for t in ts:
		var w := half_width_t(t)
		var b := bottom_t(t)
		var th := thick_t(t)
		var z := _z0 + t * _len
		var ring := PackedVector3Array()
		# cut-outs : marche creusée dans la carène, côté rail, derrière les wings
		var cut := 0.0 if _wave or (_foil or _wingb) else 0.014 * smoothstep(WING_T - 0.01, WING_T + 0.004, t)
		# vague : V sous les pieds qui se creuse vers la poupe (centre plus bas que les rails)
		var vee := 0.006 * smoothstep(0.45, 0.85, t) if _wave else 0.0
		for pv: Vector2 in prof:
			var lift := 0.0
			if pv.y < 0.1 and pv.x >= 0.7:
				lift = cut * smoothstep(0.62, 0.72, pv.x)
			if pv.y < 0.02:
				lift -= vee * (1.0 - pv.x)
			ring.append(Vector3(pv.x * w, b + pv.y * th + lift, z))
		rings.append(ring)

	for i in ts.size() - 1:
		var t0 := ts[i]
		var t1 := ts[i + 1]
		var w0 := half_width_t(t0)
		var w1 := half_width_t(t1)
		var _step := absf(w1 - w0) > 0.01
		var ra := rings[i]
		var rb := rings[i + 1]
		for k in np - 1:
			var st := st_deck if k < DECK_K else st_bot
			if k >= EDGE_K:
				st.set_smooth_group(1)
			else:
				st.set_smooth_group(0)
			for sgn: float in [1.0, -1.0]:
				var a := _mx(ra[k], sgn)
				var b := _mx(ra[k + 1], sgn)
				var c := _mx(rb[k], sgn)
				var d := _mx(rb[k + 1], sgn)
				if sgn > 0.0:
					_hv(st, a, t0, w0); _hv(st, b, t0, w0); _hv(st, d, t1, w1)
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, c, t1, w1)
				else:
					_hv(st, a, t0, w0); _hv(st, d, t1, w1); _hv(st, b, t0, w0)
					_hv(st, a, t0, w0); _hv(st, c, t1, w1); _hv(st, d, t1, w1)

	# Tableau arrière (plat) et pointe du nez.
	st_deck.set_smooth_group(-1)
	var last := ts.size() - 1
	var tail := rings[last]
	var wt := half_width_t(1.0)
	var ct := Vector3(0.0, bottom_t(1.0) + thick_t(1.0) * 0.5, _z0 + _len)
	var nose := rings[0]
	var wn := half_width_t(0.0)
	var cn := Vector3(0.0, bottom_t(0.0) + thick_t(0.0) * 0.5, _z0)
	for k in np - 1:
		for sgn: float in [1.0, -1.0]:
			var p0 := _mx(tail[k], sgn)
			var p1 := _mx(tail[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p0, 1.0, wt); _hv(st_deck, p1, 1.0, wt)
			else:
				_hv(st_deck, ct, 1.0, wt); _hv(st_deck, p1, 1.0, wt); _hv(st_deck, p0, 1.0, wt)
			var q0 := _mx(nose[k], sgn)
			var q1 := _mx(nose[k + 1], sgn)
			if sgn > 0.0:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q1, 0.0, wn); _hv(st_deck, q0, 0.0, wn)
			else:
				_hv(st_deck, cn, 0.0, wn); _hv(st_deck, q0, 0.0, wn); _hv(st_deck, q1, 0.0, wn)


## Pad EVA entre les stations t0..t1 et les fractions de demi-largeur u0..u1 (signées).
static func _build_pad(st: SurfaceTool, t0: float, t1: float, u0: float, u1: float) -> void:
	var ua := minf(u0, u1)
	var ub := maxf(u0, u1)
	var ni := maxi(8, int(round((t1 - t0) * 60.0)))
	var nk := maxi(4, int(round((ub - ua) * 9.0)))
	var grid := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in ni + 1:
		var t := lerpf(t0, t1, float(i) / ni)
		var z := _z0 + t * _len
		var w := half_width_t(t)
		for k in nk + 1:
			var x := lerpf(ua, ub, float(k) / nk) * w
			grid.append(Vector3(x, deck_y(x, z) + PAD_H, z))
			uvs.append(Vector2(float(k) / nk, float(i) / ni))
	var row := nk + 1
	st.set_smooth_group(0)
	for i in ni:
		for k in nk:
			var a := i * row + k
			var b := a + 1
			var c := a + row
			var d := c + 1
			for id in [a, b, d, a, d, c]:
				st.set_uv(uvs[id])
				st.add_vertex(grid[id])
	# Bords du pad (6 mm).
	st.set_smooth_group(-1)
	var drop := Vector3(0.0, PAD_H + 0.003, 0.0)
	for i in ni:
		var t_r0 := grid[i * row + nk]
		var t_r1 := grid[(i + 1) * row + nk]
		_wall(st, t_r1, t_r0, drop)
		var t_l0 := grid[i * row]
		var t_l1 := grid[(i + 1) * row]
		_wall(st, t_l0, t_l1, drop)
	for k in nk:
		var f0 := grid[k]
		var f1 := grid[k + 1]
		_wall(st, f1, f0, drop)
		var b0 := grid[ni * row + k]
		var b1 := grid[ni * row + k + 1]
		_wall(st, b0, b1, drop)


## Pad EVA de contour quelconque (polygone en mètres, plan x/z du pont), subdivisé pour
## suivre le bombé du pont : dessus en losanges (bump = relief en plus : bourrelets, kick),
## chanfrein de 9 mm sur tout le tour et chant vertical, sur la surface st_edge (EVA brut).
static func _build_pad_poly(st: SurfaceTool, poly: PackedVector2Array, st_edge: SurfaceTool = null,
		_col: Color = Color.WHITE, bump: Callable = Callable()) -> void:
	var m := poly.size()
	var area := 0.0
	for i in m:
		area += poly[i].cross(poly[(i + 1) % m])
	# contour intérieur (dessus) : décalage de chaque arête vers l'intérieur
	var bev := 0.009
	var inner := PackedVector2Array()
	for i in m:
		var p_prev := poly[(i - 1 + m) % m]
		var p := poly[i]
		var p_next := poly[(i + 1) % m]
		var d0 := (p - p_prev).normalized()
		var d1 := (p_next - p).normalized()
		var n0 := Vector2(-d0.y, d0.x) * signf(area)
		var n1 := Vector2(-d1.y, d1.x) * signf(area)
		var bis := (n0 + n1).normalized()
		inner.append(p + bis * bev / maxf(bis.dot(n0), 0.3))
	var top_h := func(q: Vector2) -> float:
		return PAD_H + (float(bump.call(q)) if bump.is_valid() else 0.0)
	var lift := func(q: Vector2) -> Vector3:
		return Vector3(q.x, deck_y(q.x, q.y) + float(top_h.call(q)), q.y)
	var idx := Geometry2D.triangulate_polygon(inner)
	st.set_smooth_group(0)
	for i in range(0, idx.size(), 3):
		var a := inner[idx[i]]
		var b := inner[idx[i + 1]]
		var c := inner[idx[i + 2]]
		# triangles orientés vers le haut
		if (b - a).cross(c - a) < 0.0:
			var tmp := b
			b = c
			c = tmp
		var n := 9
		# hauteurs calculées une fois par point de la grille (chacun sert à six triangles)
		var g: Array = []
		for r in n + 1:
			var row: Array = []
			for k in n + 1 - r:
				var q := a + (b - a) * (float(r) / n) + (c - a) * (float(k) / n)
				row.append([Vector2(q.x * 5.5, q.y * 6.3), lift.call(q)])   # UV en mètres : losanges réguliers partout
			g.append(row)
		for r in n:
			for k in n - r:
				_pad_tri(st, g[r][k], g[r + 1][k], g[r][k + 1])
				if k < n - r - 1:
					_pad_tri(st, g[r + 1][k], g[r + 1][k + 1], g[r][k + 1])
	st.set_smooth_group(-1)
	var es := st_edge if st_edge != null else st
	if st_edge != null:
		es.set_smooth_group(-1)
	for i in m:
		var o0 := poly[i]
		var o1 := poly[(i + 1) % m]
		var i0 := inner[i]
		var i1 := inner[(i + 1) % m]
		var segs := 8
		var ti1 := Vector3.ZERO
		var to1 := Vector3.ZERO
		var b1 := Vector3.ZERO
		for j in segs + 1:
			var ti0 := ti1
			var to0 := to1
			var b0 := b1
			var f1 := float(j) / segs
			ti1 = lift.call(i0.lerp(i1, f1))
			var qo1 := o0.lerp(o1, f1)
			var dy := deck_y(qo1.x, qo1.y)
			to1 = Vector3(qo1.x, dy + 0.4 * float(top_h.call(qo1)), qo1.y)
			b1 = Vector3(to1.x, dy - 0.003, to1.z)
			if j == 0:
				continue
			# chanfrein (incliné) puis chant vertical
			es.set_uv(Vector2(0.0, 0.0))
			if area > 0.0:
				_quad(es, ti0, ti1, to1, to0)
				_quad(es, to0, to1, b1, b0)
			else:
				_quad(es, ti1, ti0, to0, to1)
				_quad(es, to1, to0, b0, b1)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


## Points : [uv, position].
static func _pad_tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	for p: Array in [a, b, c]:
		st.set_uv(p[0])
		st.add_vertex(p[1])


## Mur vertical sous l'arête p (gauche vue de l'extérieur) -> q (droite).
static func _wall(st: SurfaceTool, p: Vector3, q: Vector3, drop: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p)
	st.add_vertex(q)
	st.add_vertex(q - drop)
	st.add_vertex(p)
	st.add_vertex(q - drop)
	st.add_vertex(p - drop)


## Aileron Tuttle de slalom : 44 cm, corde 15,5 cm en pied, flèche marquée, profil fin.
## La taille (36 à 48 cm) met à l'échelle profondeur, cordes et flèche ; le pied reste dans le boîtier.
static func _build_fin(st: SurfaceTool, fin_cm: float) -> void:
	var depth := clampf(fin_cm, 20.0, 70.0) / 100.0
	var k := depth / FIN_DEPTH
	var kc := pow(k, 0.75)
	var fx := [0.0, 0.015, 0.05, 0.12, 0.25, 0.42, 0.6, 0.78, 0.92, 1.0]
	var rings: Array[PackedVector3Array] = []
	var n := 16
	for si in n + 1:
		var s := float(si) / n
		var y := 0.004 - depth * s
		var base_c := (0.155 - 0.09 * s) * kc
		var chord := maxf(base_c * sqrt(maxf(0.0, 1.0 - pow(s, 6.0))), 0.003)
		var le := 1.01 - 0.155 * kc + 0.215 * k * pow(s, 1.15) + (base_c - chord) * 0.35
		var tc := lerpf(0.095, 0.07, s)
		var ring := PackedVector3Array()
		for x: float in fx:
			ring.append(Vector3(_naca(x, tc) * chord, y, le + x * chord))
		for j in range(fx.size() - 2, 0, -1):
			var x: float = fx[j]
			ring.append(Vector3(-_naca(x, tc) * chord, y, le + x * chord))
		rings.append(ring)
	st.set_smooth_group(0)
	ring_strip(st, rings, true, true)


## Aileron seul, à sa vraie taille (SURF SHOP, MY RACK).
static func fin_mesh(fin_cm: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_fin(st, fin_cm)
	var mesh := ArrayMesh.new()
	_commit(st, mesh, carbon_material(5.2, true))
	return mesh


static func _naca(x: float, tc: float) -> float:
	return 5.0 * tc * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1036 * x * x * x * x)


## Pied de mât : embase, cardan caoutchouc, tête (repère local, origine = centre de l'embase).
static func _build_mast_foot(st: SurfaceTool) -> void:
	# Base caoutchouc noire ovale vissée dans le rail : dessus bombé avec 4 nervures en croix,
	# lèvre fine en bas, puits central d'où sort la partie basse du joint.
	var rubber := Color(0.055, 0.055, 0.06)
	var lip := Color(0.018, 0.018, 0.02)
	var RX := 0.066
	var RZ := 0.074
	var NA := 72
	var NR := 20
	st.set_smooth_group(0)
	var grid: Array[PackedVector3Array] = []
	for i in NR + 1:
		var r := lerpf(0.26, 1.0, float(i) / float(NR))
		var row := PackedVector3Array()
		for j in NA + 1:
			var a := TAU * float(j % NA) / float(NA)
			row.append(Vector3(cos(a) * RX * r, _mf_h(r, a), sin(a) * RZ * r))
		grid.append(row)
	for i in NR:
		for j in NA:
			var c: Color = rubber
			st.set_color(c)
			_tri(st, grid[i + 1][j], grid[i + 1][j + 1], grid[i][j])
			_tri(st, grid[i][j], grid[i + 1][j + 1], grid[i][j + 1])
	# flanc, lèvre et dessous
	var rim := grid[NR]
	var walls: Array[PackedVector3Array] = [rim]
	for yk: float in [0.0045, 0.0035, 0.0]:
		var row := PackedVector3Array()
		var g := 1.0 if yk > 0.004 else 1.015
		for j in NA + 1:
			var a := TAU * float(j % NA) / float(NA)
			row.append(Vector3(cos(a) * RX * g, yk, sin(a) * RZ * g))
		walls.append(row)
	for k in walls.size() - 1:
		st.set_color(rubber if k == 0 else lip)
		for j in NA:
			_tri(st, walls[k + 1][j], walls[k + 1][j + 1], walls[k][j])
			_tri(st, walls[k][j], walls[k + 1][j + 1], walls[k][j + 1])
	var bot := walls[walls.size() - 1]
	for j in NA:
		_tri(st, Vector3.ZERO, bot[j + 1], bot[j])
	# puits : collerette intérieure qui descend autour du joint
	var inner := grid[0]
	var well := PackedVector3Array()
	for j in NA + 1:
		var a := TAU * float(j % NA) / float(NA)
		well.append(Vector3(cos(a) * 0.0195, 0.009, sin(a) * 0.0195))
	st.set_color(Color(0.02, 0.02, 0.022))
	for j in NA:
		_tri(st, inner[j + 1], inner[j], well[j])
		_tri(st, inner[j + 1], well[j], well[j + 1])
	# partie basse du joint (fixe sur la base) avec sa vis inox
	var xf := Transform3D()
	var joint := Color(0.045, 0.045, 0.05)
	loft(st, [Vector4(0.008, 0.0175, 0.0175, 0.0), Vector4(0.03, 0.0175, 0.0175, 0.0),
			Vector4(0.034, 0.0165, 0.0165, 0.0), Vector4(0.036, 0.013, 0.013, 0.0)], 24, xf,
			func(_y: float, _a: float) -> Color: return joint, Callable(), true)
	_mf_screw(st, Vector3(0.0, 0.021, 0.0), 0.0175, PI * 0.25)


## Hauteur du dessus de la base (r normalisé 0.26..1, angle a).
static func _mf_h(r: float, a: float) -> float:
	var dome := lerpf(0.019, 0.0068, pow(smoothstep(0.26, 1.0, r), 0.8))
	dome -= 0.0035 * exp(-pow((r - 0.64) / 0.14, 2.0))       # creux entre les nervures
	var arm := pow(0.5 + 0.5 * cos(4.0 * (a - PI * 0.25)), 7.0)
	var reach := smoothstep(0.3, 0.42, r) * (1.0 - smoothstep(0.82, 0.95, r))
	var rimb := 0.0014 * smoothstep(0.9, 0.97, r) * (1.0 - smoothstep(0.985, 1.0, r))
	return dome + 0.011 * arm * reach + rimb


## Vis inox à six pans creux, posée sur le flanc d'un cylindre de rayon rad, à l'angle a.
static func _mf_screw(st: SurfaceTool, c: Vector3, rad: float, a: float) -> void:
	var out := Vector3(cos(a), 0.0, sin(a))
	var bz := out.cross(Vector3.UP).normalized()
	var xf := Transform3D(Basis(bz, out, Vector3.UP), c + out * (rad - 0.001))
	var steel := Color(0.62, 0.63, 0.66)
	loft(st, [Vector4(0.0, 0.0042, 0.0042, 0.0), Vector4(0.0016, 0.0042, 0.0042, 0.0),
			Vector4(0.0022, 0.0034, 0.0034, 0.0)], 14, xf,
			func(_y: float, _ang: float) -> Color: return steel, Callable(), false)
	loft(st, [Vector4(0.0022, 0.0034, 0.0034, 0.0), Vector4(0.0022, 0.0019, 0.0019, 0.0),
			Vector4(0.0008, 0.0019, 0.0019, 0.0)], 6, xf,
			func(_y: float, _ang: float) -> Color: return Color(0.05, 0.05, 0.055), Callable(), true)


## Partie haute du joint (suit le gréement) : cône noir, vis, petite drisse blanche,
## rondelle inox sous la rallonge. Surface 0 caoutchouc/plastique, surface 1 inox.
static func build_foot_joint() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var xf := Transform3D()
	var joint := Color(0.045, 0.045, 0.05)
	# col souple entre les deux parties
	loft(st, [Vector4(0.033, 0.0125, 0.0125, 0.0), Vector4(0.038, 0.0128, 0.0128, 0.0)], 20, xf,
			func(_y: float, _a: float) -> Color: return Color(0.02, 0.02, 0.022), Callable(), false)
	# cône qui s'évase jusqu'à la rondelle
	var rings := []
	for i in 9:
		var t := float(i) / 8.0
		var y := lerpf(0.037, 0.064, t)
		var r := lerpf(0.0155, 0.0235, pow(t, 1.3))
		if i == 0:
			r = 0.014
		rings.append(Vector4(y, r, r, 0.0))
	loft(st, rings, 24, xf, func(_y: float, _a: float) -> Color: return joint, Callable(), true)
	# drisse blanche : petite boucle passée entre les deux parties
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	var a0 := -PI * 0.35
	for i in 17:
		var t := float(i) / 16.0
		var ang := a0 + 0.9 * (t - 0.5)
		var bulge := sin(t * PI)
		var rr := 0.0165 + 0.009 * bulge
		path.append(Vector3(cos(ang) * rr, 0.036 - 0.012 * bulge + 0.006 * (t - 0.5), sin(ang) * rr))
		radii.append(Vector2(0.0016, 0.0016))
	sweep(st, path, radii, Vector3.UP, 6, xf, func(_i: int, _a: float) -> Color: return Color(0.86, 0.86, 0.82), true)
	_mf_screw(st, Vector3(0.0, 0.049, 0.0), 0.019, PI * 0.25)
	st.generate_normals()
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.55
	st.set_material(mat)
	st.commit(mesh)
	# rondelle inox (le pin est caché dans la rallonge)
	var sm := SurfaceTool.new()
	sm.begin(Mesh.PRIMITIVE_TRIANGLES)
	sm.set_smooth_group(0)
	loft(sm, [Vector4(0.0636, 0.0238, 0.0238, 0.0), Vector4(0.0686, 0.0242, 0.0242, 0.0),
			Vector4(0.0702, 0.0232, 0.0232, 0.0)], 32, xf,
			func(_y: float, _a: float) -> Color: return Color(0.78, 0.79, 0.8), Callable(), true)
	sm.generate_normals()
	sm.index()
	sm.set_material(metal_material())
	sm.commit(mesh)
	return mesh


static var _metal_mat: StandardMaterial3D


static func metal_material() -> StandardMaterial3D:
	if _metal_mat == null:
		_metal_mat = StandardMaterial3D.new()
		_metal_mat.vertex_color_use_as_albedo = true
		_metal_mat.metallic = 1.0
		_metal_mat.roughness = 0.3
	return _metal_mat


static func _build_hardware(st: SurfaceTool, accent: Color) -> void:
	var _black := Color(0.035, 0.035, 0.04)
	var _grey := Color(0.5, 0.52, 0.55)
	# Rail de pied de mât (encastré).
	st.set_smooth_group(-1)
	st.set_color(Color(0.03, 0.03, 0.035))
	var y0 := deck_y(0.0, -0.16) + 0.0015
	var z_f := MAST_TRACK_FRONT.z - 0.03
	var z_b := MAST_TRACK_BACK.z + 0.03
	var p00 := Vector3(-0.011, y0, z_f)
	var p01 := Vector3(0.011, y0, z_f)
	var p10 := Vector3(-0.011, y0, z_b)
	var p11 := Vector3(0.011, y0, z_b)
	st.add_vertex(p00); st.add_vertex(p01); st.add_vertex(p11)
	st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p10)


	# Straps : deux devant, deux derrière près des rails.
	for sgn: float in [1.0, -1.0]:
		var fpos := _mx(strap_front(), sgn)
		# straps orientés vers l'extérieur : avant en V de part et d'autre de l'axe
		# (bout extérieur vers le nez), arrière presque dans l'axe, pied tourné vers le rail
		_strap(st, fpos, Vector3(0.62 * sgn, 0.0, -0.78), accent)
		var bpos := _mx(strap_back(), sgn)
		# foil : straps arrière sur les rails, en travers (pied tourné vers le nez)
		_strap(st, bpos, _strap_back_span(sgn), accent)




static func _strap(st: SurfaceTool, center: Vector3, span: Vector3, accent: Color) -> void:
	if _strap_st != null:
		st = _strap_st
		_strap_used = true
	var n := deck_normal(center.x, center.z)
	var x := (span - n * span.dot(n)).normalized()
	var z := x.cross(n)
	var xf := Transform3D(Basis(x, n, z), Vector3(center.x, deck_y(center.x, center.z) + PAD_H - 0.002, center.z))
	st.set_smooth_group(0)
	var neo := Color(0.075, 0.075, 0.082)    # neoprene noir charbon, le grain ressort par le relief
	var velcro := Color(0.03, 0.03, 0.034)   # velcro plus noir encore
	var seam := Color(0.36, 0.36, 0.39)
	# Sangle large (5,6 cm) : embouts plats vissés sur le pad, arche basse où passe le pied,
	# rembourrage néoprène bombé, bande velcro cousue par-dessus, patch de marque au sommet.
	var body := func(u: float) -> Array:   # [y, demi-largeur, épaisseur dessus, dessous]
		var au := absf(u)
		var pad := smoothstep(0.075, 0.045, au)
		return [_strap_h(u), 0.028 - 0.002 * (1.0 - pad), 0.004 + 0.012 * pad, 0.0025]
	_strap_layer(st, xf, -0.105, 0.105, 30, body, func(_u: float, _a: float) -> Color: return neo)
	if _strap_st2 != null:
		st = _strap_st2   # velcro et patch : 2e surface
	var vel := func(u: float) -> Array:
		var b: Array = body.call(u)
		return [float(b[0]) + float(b[2]) - 0.0015, 0.019, 0.0028, 0.001]
	_strap_layer(st, xf, -0.098, 0.112, 30, vel, func(_u: float, a: float) -> Color:
		var sa := absf(sin(a))
		return seam if sa > 0.78 and sa < 0.9 and cos(a) > 0.0 else velcro)
	var pat := func(u: float) -> Array:
		var b: Array = vel.call(u)
		return [float(b[0]) + float(b[2]) - 0.001, 0.0125, 0.0022, 0.0008]
	var acc := accent
	if _strap_st3 != null:
		st = _strap_st3
		st.set_smooth_group(0)
	_strap_layer(st, xf, -0.03, 0.03, 8, pat, func(u: float, a: float) -> Color:
		if absf(sin(a)) > 0.8 or absf(u) > 0.026:
			return Color(0.9, 0.9, 0.92)
		# chevrons stylisés de la marque (inventée) en relief clair sur fond d'accent
		var k := fposmod((u + absf(sin(a)) * 0.012) * 90.0, 1.0)
		return Color(0.92, 0.92, 0.94) if k < 0.35 else acc)
	st.set_smooth_group(-1)


static func _strap_back_span(sgn: float) -> Vector3:
	return Vector3(0.35 * sgn, 0.0, -0.94) if _foil else Vector3(-0.22 * sgn, 0.0, 1.0)


## Où attraper le footstrap arrière du bord `sgn`, repère de la planche : origine sur le dessus de la
## sangle à `u` (m) de son milieu vers l'arrière, x le long de la sangle, y vers l'extérieur.
static func strap_back_grab(sgn: float, u: float) -> Transform3D:
	var c := _mx(strap_back(), sgn)
	var span := _strap_back_span(sgn)
	span *= signf(span.z)
	var n := deck_normal(c.x, c.z)
	var x := (span - n * span.dot(n)).normalized()
	var o := Vector3(c.x, deck_y(c.x, c.z) + PAD_H - 0.002, c.z)
	var t := (x * 0.01 + n * (_strap_h(u + 0.005) - _strap_h(u - 0.005))).normalized()
	var y := t.cross(x.cross(n)) * -1.0
	return Transform3D(Basis(t, y, t.cross(y)), o + x * u + n * _strap_h(u) + y * 0.016)


## Hauteur de l'arche du strap (repère local, x le long de la sangle).
static func _strap_h(u: float) -> float:
	var a := 0.079
	if absf(u) >= a:
		return 0.0
	return 0.088 * pow(1.0 - pow(u / a, 2.0), 0.55)   # arche haute : le pied entre jusqu'au cou-de-pied


## Couche de strap : tube aplati (superellipse) suivant l'arche de x0 à x1.
## prof.call(u) -> [y, demi-largeur, épaisseur au-dessus, au-dessous] ; col.call(u, angle).
static func _strap_layer(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, m: int,
		prof: Callable, col: Callable) -> void:
	var segs := 16
	var us := PackedFloat32Array()
	for i in m + 1:
		# stations resserrées là où l'arche se plie (près de |u| = 0,072)
		var t := float(i) / m
		us.append(lerpf(x0, x1, t))
	var cs: Array[Vector3] = []
	for u in us:
		var pr: Array = prof.call(u)
		cs.append(Vector3(u, float(pr[0]), 0.0))
	var rings: Array[PackedVector3Array] = []
	for i in us.size():
		var pr: Array = prof.call(us[i])
		var t3: Vector3 = (cs[mini(i + 1, us.size() - 1)] - cs[maxi(i - 1, 0)]).normalized()
		var nn := Vector3(-t3.y, t3.x, 0.0)
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			var ca := cos(a)
			var sa := sin(a)
			var ey := signf(ca) * pow(absf(ca), 0.55) * (float(pr[2]) if ca > 0.0 else float(pr[3]))
			var ez := signf(sa) * pow(absf(sa), 0.35) * float(pr[1])
			ring[j] = xf * (cs[i] + nn * ey + Vector3(0.0, 0.0, ez))
		rings.append(ring)
	for i in rings.size() - 1:
		var ra := rings[i]
		var rb := rings[i + 1]
		var um := (us[i] + us[i + 1]) * 0.5
		for j in segs:
			st.set_color(col.call(um, TAU * (float(j) + 0.5) / float(segs)))
			_tri(st, rb[j + 1], ra[j], rb[j])
			_tri(st, rb[j + 1], ra[j + 1], ra[j])
	var c0: Vector3 = xf * cs[0]
	var c1: Vector3 = xf * cs[cs.size() - 1]
	var r0 := rings[0]
	var r1 := rings[rings.size() - 1]
	for j in segs:
		st.set_color(col.call(us[0], TAU * (float(j) + 0.5) / float(segs)))
		_tri(st, c0, r0[j], r0[j + 1])
		st.set_color(col.call(us[us.size() - 1], TAU * (float(j) + 0.5) / float(segs)))
		_tri(st, c1, r1[j + 1], r1[j])



# ---------------------------------------------------------------------------
# Utilitaires de maillage partagés
# ---------------------------------------------------------------------------

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Tube d'ellipses le long de +Y local. Chaque anneau : Vector4(y, rayon x, rayon z, décalage z).
## col.call(y, angle) -> Color ; rsc (optionnel) .call(y, angle) -> facteur de rayon.
## L'angle 0 est +X, PI/2 est +Z (arrière), -PI/2 est -Z (avant).
static func loft(st: SurfaceTool, rings: Array, segs: int, xf: Transform3D, col: Callable,
		rsc: Callable, caps: bool) -> void:
	var n := rings.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var r: Vector4 = rings[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			var k := 1.0
			if rsc.is_valid():
				k = float(rsc.call(r.x, a))
			ring[j] = xf * Vector3(cos(a) * r.y * k, r.x, sin(a) * r.z * k + r.w)
		pts.append(ring)
	for i in n - 1:
		var r0: Vector4 = rings[i]
		var r1: Vector4 = rings[i + 1]
		var ym := (r0.x + r1.x) * 0.5
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(ym, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], rb[j], ra[j])
			_tri(st, rb[j + 1], ra[j], ra[j + 1])
	if caps and n > 1:
		var f: Vector4 = rings[0]
		var l: Vector4 = rings[n - 1]
		var c0 := xf * Vector3(0.0, f.x, f.w)
		var c1 := xf * Vector3(0.0, l.x, l.w)
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var a := TAU * (float(j) + 0.5) / float(segs)
			var cf: Color = col.call(f.x, a)
			st.set_color(cf)
			_tri(st, c0, ra[j + 1], ra[j])
			var cl: Color = col.call(l.x, a)
			st.set_color(cl)
			_tri(st, c1, rb[j], rb[j + 1])


## Tube le long d'une courbe. radii[i] = (rayon selon N, rayon selon B), N = ref × T.
## col.call(index du point, angle) -> Color.
static func sweep(st: SurfaceTool, path: PackedVector3Array, radii: PackedVector2Array, ref: Vector3,
		segs: int, xf: Transform3D, col: Callable, caps: bool) -> void:
	var n := path.size()
	var pts: Array[PackedVector3Array] = []
	for i in n:
		var t := path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]
		t = t.normalized()
		var nn := ref.cross(t)
		if nn.length_squared() < 1e-8:
			nn = Vector3(0.0, 1.0, 0.0).cross(t)
			if nn.length_squared() < 1e-8:
				nn = Vector3(1.0, 0.0, 0.0)
		nn = nn.normalized()
		var bb := t.cross(nn)
		var r := radii[i]
		var ring := PackedVector3Array()
		ring.resize(segs + 1)
		for j in segs + 1:
			var a := TAU * float(j % segs) / float(segs)
			ring[j] = xf * (path[i] + nn * (cos(a) * r.x) + bb * (sin(a) * r.y))
		pts.append(ring)
	for i in n - 1:
		var ra := pts[i]
		var rb := pts[i + 1]
		for j in segs:
			var c: Color = col.call(i, TAU * (float(j) + 0.5) / float(segs))
			st.set_color(c)
			_tri(st, rb[j + 1], ra[j], rb[j])
			_tri(st, rb[j + 1], ra[j + 1], ra[j])
	if caps and n > 1:
		var c0 := xf * path[0]
		var c1 := xf * path[n - 1]
		var ra := pts[0]
		var rb := pts[n - 1]
		for j in segs:
			var cf: Color = col.call(0, 0.0)
			st.set_color(cf)
			_tri(st, c0, ra[j], ra[j + 1])
			var cl: Color = col.call(n - 1, 0.0)
			st.set_color(cl)
			_tri(st, c1, rb[j + 1], rb[j])


## Bande entre anneaux successifs de même taille (couleur courante du SurfaceTool).
## Même sens que `loft` quand les anneaux tournent de +X vers +Z et se suivent vers +Y ;
## `flip` inverse les faces.
static func ring_strip(st: SurfaceTool, rings: Array[PackedVector3Array], closed: bool, flip: bool) -> void:
	var m := rings[0].size()
	var cols := m if closed else m - 1
	for i in rings.size() - 1:
		var ra := rings[i]
		var rb := rings[i + 1]
		for j in cols:
			var j1 := (j + 1) % m
			if flip:
				_tri(st, rb[j1], ra[j], rb[j])
				_tri(st, rb[j1], ra[j1], ra[j])
			else:
				_tri(st, rb[j1], rb[j], ra[j])
				_tri(st, rb[j1], ra[j], ra[j1])


# ---------------------------------------------------------------------------
# Matériaux et textures procédurales
# ---------------------------------------------------------------------------

## Sergé de carbone 2/2 en niveaux de gris clairs (sert de détail multiplié).
static func carbon_texture() -> ImageTexture:
	if _carbon_tex != null:
		return _carbon_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var tow := 8
	for y in s:
		for x in s:
			@warning_ignore("integer_division")
			var cx := x / tow
			@warning_ignore("integer_division")
			var cy := y / tow
			var horiz := posmod(cx - cy, 4) < 2
			var f := float(y % tow) + 0.5 if horiz else float(x % tow) + 0.5
			var shade := sin(PI * f / tow)
			var v := (0.6 + 0.32 * shade) if horiz else (0.52 + 0.3 * shade)
			img.set_pixel(x, y, Color(v, v, v * 1.02, 1.0))
	img.generate_mipmaps()
	_carbon_tex = ImageTexture.create_from_image(img)
	return _carbon_tex


static func _deck_material(accent: Color) -> StandardMaterial3D:
	var img := paint_cached("deck_" + accent.to_html(), _at_default_shape.bind("slalom", _deck_image.bind(accent)))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	add_micro_uv2(m, "peel", 0.45)
	m.roughness = 0.28
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.6
	m.clearcoat_roughness = 0.15
	return m

## Peint à la forme du volume par défaut (l'image sert à tous les volumes) : la livrée et son masque
## de zones tombent ainsi toujours l'un sur l'autre.
static func _at_default_shape(model: String, paint: Callable) -> Image:
	var keep := _shape_key.split("|")
	_set_model(model, default_volume(model))
	var img: Image = paint.call()
	if keep.size() > 1:
		_set_model(keep[0], float(keep[1]))
	return img


## Poids des zones recolorables (DeckDesign) : rouge deck_a, vert deck_b, bleu deck_c, alpha accent,
## tout à zéro = lettrage.
const ZONE_A := Color(1, 0, 0, 0)
const ZONE_B := Color(0, 1, 0, 0)
const ZONE_C := Color(0, 0, 1, 0)
const ZONE_ACCENT := Color(0, 0, 0, 1)
const ZONE_INK := Color(0, 0, 0, 0)

## Masque des zones d'une livrée peinte par code (pont SLALOM, carènes SLALOM et STARSHIPS).
static func deck_zone_mask(model: String, bottom: bool) -> ImageTexture:
	var paint := _bottom_image.bind(true) if bottom else _deck_image.bind(Color.WHITE, true)
	var key := "zones_%s_%s" % [model, "bottom" if bottom else "deck"]
	return ImageTexture.create_from_image(paint_cached(key, _at_default_shape.bind(model, paint)))


static func _deck_image(accent: Color, zones: bool = false) -> Image:
	# Grands aplats diagonaux : nez rouge brique, bande prune en travers, arrière bleu nuit,
	# un coin rouge qui revient sur la poupe. Pas de logo.
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var red := Color(0.5, 0.13, 0.13)
	var plum := Color(0.33, 0.12, 0.22)
	var navy := Color(0.19, 0.19, 0.32)
	var line := accent.lightened(0.2)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var d := t + 0.16 * sx
			var c := red.lerp(Color(0.72, 0.2, 0.16), clampf(0.5 - absf(t - 0.25) * 2.0, 0.0, 1.0) * 0.4)
			if d > 0.42:
				c = plum
			if d > 0.62:
				c = navy
			if d > 0.418 and d < 0.424:
				c = line
			var d2 := t - 0.2 * sx
			if d2 > 0.86 and t > 0.7:
				c = red.darkened(0.15)
			if zones:
				c = ZONE_C if d > 0.62 else (ZONE_B if d > 0.42 else ZONE_A)
				if d > 0.418 and d < 0.424:
					c = ZONE_ACCENT
				if d2 > 0.86 and t > 0.7:
					c = ZONE_A
				img.set_pixel(x, y, _deck_decals(c, sx, t, "SLALOM", ZONE_INK, ZONE_ACCENT, ZONE_ACCENT, "100L 238X75"))
				continue
			c = _deck_decals(c, sx, t, "SLALOM", Color(0.95, 0.93, 0.9), accent.lightened(0.15), Color(0.85, 0.3, 0.2), "100L 238X75")
			if a > 0.93:
				c = c.darkened(0.3)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


## Police bitmap 5 × 7 pour le nom peint sur le pont (seulement les glyphes utiles).
const _GLYPHS := {
	"B": ["1111.", "1...1", "1...1", "1111.", "1...1", "1...1", "1111."],
	"A": [".111.", "1...1", "1...1", "11111", "1...1", "1...1", "1...1"],
	"o": [".....", ".....", ".111.", "1...1", "1...1", "1...1", ".111."],
	"u": [".....", ".....", "1...1", "1...1", "1...1", "1..11", ".11.1"],
	"r": [".....", ".....", "1.11.", "11..1", "1....", "1....", "1...."],
	"c": [".....", ".....", ".1111", "1....", "1....", "1....", ".1111"],
	"k": ["1....", "1....", "1..1.", "1.1..", "11...", "1.1..", "1..1."],
	"e": [".....", ".....", ".111.", "1...1", "11111", "1....", ".1111"],
	"t": [".1...", ".1...", "1111.", ".1...", ".1...", ".1..1", "..11."],
}
const ROCKET_TURQ := Color(0.38, 0.86, 0.84)
const ROCKET_NAME := "BABOU STARSHIPS"


## Pont de la « BABOU STARSHIPS » : nez lie-de-vin, bande diagonale bleu-violet au milieu,
## carbone à l'arrière, petit hexagone au nez et nom peint le long des deux rails avant.
static func _rocket_deck_material() -> StandardMaterial3D:
	# pont peint fourni par remi (même mise en page UV que la texture générée)
	var path := "res://assets/textures/custom/planche_starships_pont.jpg"
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	if t == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	# la texture générée n'est peinte que si le pont de remi manque (0,4 s de gagnées)
	var m := _rocket_deck_material_proc(t == null)
	if t != null:
		m.albedo_texture = t
	return m


static func _rocket_deck_material_proc(paint: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if paint:
		m.albedo_texture = ImageTexture.create_from_image(paint_cached("rocket_deck", _rocket_deck_image))
	add_micro_uv2(m, "peel", 0.45)
	m.roughness = 0.26
	m.metallic_specular = 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 0.7
	m.clearcoat_roughness = 0.12
	return m

static func _rocket_deck_image() -> Image:
	# Nez turquoise, bandes bleues diagonales superposées sur l'arrière, filets clairs,
	# lettrage STARSHIPS le long du rail, hexagones rouge et bleu au nez.
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var turq := Color(0.36, 0.8, 0.76)
	var blue := Color(0.16, 0.45, 0.78)
	var deep := Color(0.1, 0.3, 0.62)
	var red := Color(0.86, 0.24, 0.2)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var d := t + 0.3 * sx
			var c := turq.lerp(turq.lightened(0.12), clampf(1.0 - t * 2.0, 0.0, 1.0) * 0.4)
			if d > 0.42:
				c = blue
			if d > 0.55 and d < 0.7:
				c = deep
			if d > 0.82:
				c = deep.darkened(0.12)
			if absf(d - 0.42) < 0.004 or absf(d - 0.7) < 0.003:
				c = Color(0.9, 0.97, 0.97)
			# pointe turquoise qui remonte vers le rail de mât
			if absf(sx) < 0.05 and t > 0.4 and t < 0.47:
				c = turq
			c = _deck_decals(c, sx, t, "STARSHIPS", Color(0.78, 0.95, 0.95), red, blue, "100L 234X78")
			if a > 0.93:
				c = c.darkened(0.25)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


## Carène : teinte unie, grand lettrage dans l'axe, hexagones vers le nez, cut-outs rouges
## de chaque côté de la poupe (creusés dans la coque, voir _build_hull).
static func _bottom_material() -> StandardMaterial3D:
	var img := paint_cached("bottom_rocket" if _rocket else "bottom", _at_default_shape.bind("rocket" if _rocket else "slalom", _bottom_image))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.34
	m.metallic_specular = 0.5
	add_micro_uv2(m, "peel", 0.4)
	return m

static func _bottom_image(zones: bool = false) -> Image:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base := Color(0.36, 0.8, 0.76) if _rocket else Color(0.2, 0.2, 0.32)
	var ink := Color(0.16, 0.45, 0.78) if _rocket else Color(0.85, 0.86, 0.9)
	var red := Color(0.86, 0.2, 0.17)
	if zones:
		base = ZONE_A
		ink = ZONE_INK
		red = ZONE_ACCENT
	var L := _len
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var c := base
			# lettrage dans l'axe, lu de la poupe vers le nez
			if a < 0.3 and t > 0.22 and t < 0.6:
				if block_text("BABOU", 1.0 - (t - 0.22) / 0.38, (sx + 0.3) / 0.6):
					c = ink
			var p := Vector2(sx * half_width_t(t), t * L)
			if _hex_line(p, Vector2(-0.12, 0.3), 0.055, 0.004) or _hex_line(p, Vector2(-0.12, 0.41), 0.055, 0.004):
				c = ink
			# cut-outs (côté rail, derrière les wings)
			if t > WING_T - 0.004 and a > 0.68:
				c = red
			if a > 0.96 and not zones:
				c = c.darkened(0.15)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


const PAD_FRONT_SLALOM := Color(0.2, 0.23, 0.34)
const PAD_FRONT_ROCKET := Color(0.12, 0.4, 0.44)
const PAD_BACK_ROCKET := Color(0.78, 0.2, 0.2)

## Pad EVA à losanges (texture répétée, UV en mètres x 5,5) : losanges bombés à rainures
## profondes (normal map), petits picots dans chaque losange, grain de mousse.
static func _pad_material(col: Color) -> StandardMaterial3D:
	var w := 128
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var groove := col.darkened(0.45)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in w:
		var v := (float(y) + 0.5) / w
		for x in w:
			var u := (float(x) + 0.5) / w
			# losanges : deux familles de rainures à ±60°
			var g1 := fposmod(u * 4.0 + v * 2.0, 1.0)
			var g2 := fposmod(u * 4.0 - v * 2.0, 1.0)
			var e := minf(minf(g1, 1.0 - g1), minf(g2, 1.0 - g2))
			var h := smoothstep(0.03, 0.16, e)
			# picot central de chaque losange
			var cu := g1 - 0.5
			var cv := g2 - 0.5
			var dot := 1.0 - smoothstep(0.06, 0.12, sqrt(cu * cu + cv * cv))
			h = h * 0.8 + 0.2 * dot * h
			var grain := rng.randf_range(-0.04, 0.04)
			var c := groove.lerp(col.lightened(0.06), h)
			c = c.lightened(0.1 * dot).darkened(maxf(0.0, -grain))
			img.set_pixel(x, y, c)
			var hv := clampf(h + grain * 0.5, 0.0, 1.0)
			hgt.set_pixel(x, y, Color(hv, hv, hv))
	img.generate_mipmaps()
	hgt.bump_map_to_normal_map(6.0)
	hgt.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(hgt)
	m.normal_scale = 1.4
	m.texture_repeat = true
	m.roughness = 0.93
	m.metallic_specular = 0.25
	return m


## Chant et chanfrein des pads : EVA brut, plus sombre, mat.
static func _pad_edge_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.3)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.97
	m.metallic_specular = 0.15
	return m


# ---------------------------------------------------------------------------
# Lettrage des décos (police bloc 5 x 7, marques inventées)
# ---------------------------------------------------------------------------
const GLYPHS := {
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"0": ["01110", "10011", "10101", "10101", "10101", "11001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


## Vrai si (a, b) dans [0,1]² tombe sur un pixel plein du texte (a le long du texte, b = 1 en
## haut des lettres), en italique.
const DECAL_FILES := {"SHOTSAIL": "shotsail", "STARSHIPS": "starships", "SLALOM": "slalom",
		"BABOU": "babou", "100L 238X75": "spec_slalom", "100L 234X78": "spec_rocket",
		"SKYFISH": "skyfish", "1250": "wing_1250", "1450": "wing_1450", "1750": "wing_1750",
		"2000": "wing_2000", "135L 215X84": "spec_foil_135", "145L 215X84": "spec_foil_145",
		"SKYWING": "skywing", "1100": "wing_1100", "1500": "wing_1500", "1900": "wing_1900", "2400": "wing_2400",
		"TRIOTONE": "triotone", "TRIDENT": "trident", "60L": "spec_wave_60", "70L": "spec_wave_70",
		"80L": "spec_wave_80", "90L": "spec_wave_90", "100L": "spec_wave_100",
		"5.8": "size_58", "6.8": "size_68", "7.8": "size_78", "8.4": "size_84"}
static var _decal_img := {}


## Masque du texte rendu dans la police Designer (assets/decals/*.png, générés depuis
## assets/fonts/Designer.otf), ou null si absent.
static func _decal(text: String) -> Image:
	if _decal_img.has(text):
		return _decal_img[text]
	var img: Image = null
	if DECAL_FILES.has(text):
		var path := "res://assets/decals/%s.png" % DECAL_FILES[text]
		# ressource importée (marche aussi à l'export) ; fichier brut seulement en secours
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex != null:
				img = tex.get_image()
		if img == null and FileAccess.file_exists(path):
			img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and img.is_compressed():
			img = img.duplicate()
			img.decompress()
		if img != null and img.is_empty():
			img = null
	_decal_img[text] = img
	return img


static func block_text(text: String, a: float, b: float) -> bool:
	var dimg := _decal(text)
	if dimg != null:
		if a < 0.0 or a >= 1.0 or b < 0.0 or b >= 1.0:
			return false
		var px := clampi(int(a * dimg.get_width()), 0, dimg.get_width() - 1)
		var py := clampi(int((1.0 - b) * dimg.get_height()), 0, dimg.get_height() - 1)
		return dimg.get_pixel(px, py).r > 0.5
	var n := text.length()
	var cols := n * 6 - 1
	a += (b - 0.5) * 0.06
	if a < 0.0 or a >= 1.0 or b < 0.0 or b >= 1.0:
		return false
	var cx := int(a * cols)
	@warning_ignore("integer_division")
	var gi := cx / 6
	var gx := cx % 6
	if gx == 5:
		return false
	var gy := clampi(int((1.0 - b) * 7.0), 0, 6)
	var g: Array = GLYPHS.get(text[gi], GLYPHS[" "])
	return String(g[gy])[gx] == "1"


## Contour d'hexagone (centre c, rayon r, épaisseur e), coordonnées en mètres.
static func _hex_line(p: Vector2, c: Vector2, r: float, e: float) -> bool:
	var q := (p - c).abs()
	var d := maxf(q.x * 0.866 + q.y * 0.5, q.y) - r
	return absf(d) < e


static func _hex_fill(p: Vector2, c: Vector2, r: float) -> bool:
	var q := (p - c).abs()
	return maxf(q.x * 0.866 + q.y * 0.5, q.y) < r


## Décos communes au pont : motif d'hexagones au nez, lettrage le long du rail tribord,
## marquages techniques, filet le long du rail. sx = -1..1 (largeur), t = 0 nez .. 1 poupe.
static func _deck_decals(c: Color, sx: float, t: float, name: String, ink: Color, hexa: Color, hexb: Color, spec: String) -> Color:
	var L := _len
	var p := Vector2(sx * half_width_t(t), t * L)
	# motif du nez : trois hexagones (un plein, deux en contour), côté bâbord
	var hc := Vector2(-0.11, 0.3)
	if _hex_fill(p, hc + Vector2(-0.07, 0.0), 0.06):
		c = hexb
	if _hex_line(p, hc, 0.06, 0.005) or _hex_line(p, hc + Vector2(0.035, 0.104), 0.06, 0.005):
		c = hexa
	if _hex_fill(p, hc + Vector2(0.035, 0.104), 0.035):
		c = hexa
	# grand lettrage le long du rail tribord, lu de la poupe vers le nez
	if sx > 0.46 and sx < 0.8 and t > 0.17 and t < 0.52:
		if block_text(name, 1.0 - (t - 0.17) / 0.35, (0.8 - sx) / 0.34):
			c = ink
	# marquages techniques (volume, dimensions) devant le pad arrière, côté tribord
	if sx > 0.18 and sx < 0.62 and t > 0.775 and t < 0.795:
		if block_text(spec, (sx - 0.18) / 0.44, 1.0 - (t - 0.775) / 0.02):
			c = ink
	# marque BABOU en travers, à bâbord du rail de mât
	if sx > -0.62 and sx < -0.14 and t > 0.5 and t < 0.525:
		if block_text("BABOU", (sx + 0.62) / 0.48, 1.0 - (t - 0.5) / 0.025):
			c = ink
	# filet le long du rail
	var a := absf(sx)
	if a > 0.86 and a < 0.875:
		c = hexa
	return c

# ---------------------------------------------------------------------------
# Micro-relief PBR (normal maps et rugosité très légères, procédurales)
# ---------------------------------------------------------------------------
static var _micro_cache := {}
static var _white_tex: ImageTexture


## kind : "peel" (peau d'orange du vernis), "weave" (trame monofilm / dacron),
## "carbon" (sergé de carbone), "grain" (grain fin : caoutchouc, néoprène, plastique).
static func micro_height(kind: String) -> Image:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.seed = kind.hash() & 0xffff
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.09 if kind == "peel" else 0.25
	for y in n:
		for x in n:
			var h := 0.5
			# bruit périodique (tuile sans couture) : mélange de 4 échantillons décalés
			var fx := float(x) / n
			var fy := float(y) / n
			var nz := fn.get_noise_2d(x, y) * (1.0 - fx) * (1.0 - fy) + fn.get_noise_2d(x - n, y) * fx * (1.0 - fy) \
					+ fn.get_noise_2d(x, y - n) * (1.0 - fx) * fy + fn.get_noise_2d(x - n, y - n) * fx * fy
			match kind:
				"peel":
					h = 0.5 + 0.5 * nz
				"weave":
					var wx := absf(sin(PI * x / 4.0))
					var wy := absf(sin(PI * y / 4.0))
					@warning_ignore("integer_division")
					var chk := 1.0 if (int(x / 4) + int(y / 4)) % 2 == 0 else -1.0
					h = 0.5 + 0.22 * (wx - wy) * chk + 0.12 * nz
				"carbon":
					var tw := fposmod(float(x + y) / 8.0, 1.0)
					@warning_ignore("integer_division")
					var dir := (int(x / 8) + int(y / 8)) % 2
					h = 0.5 + 0.3 * (sin(TAU * tw) if dir == 0 else cos(TAU * tw)) + 0.08 * nz
				_:
					h = 0.5 + 0.45 * nz
			h = clampf(h, 0.0, 1.0)
			img.set_pixel(x, y, Color(h, h, h))
	return img


static func micro_normal(kind: String, strength: float) -> ImageTexture:
	var key := "%s_%.2f" % [kind, strength]
	if _micro_cache.has(key):
		return _micro_cache[key]
	var img := micro_height(kind)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_micro_cache[key] = t
	return t


static func micro_rough(kind: String, base: float, amp: float) -> ImageTexture:
	var key := "r_%s_%.2f_%.2f" % [kind, base, amp]
	if _micro_cache.has(key):
		return _micro_cache[key]
	var img := micro_height(kind)
	for y in img.get_height():
		for x in img.get_width():
			var v := clampf(base + (img.get_pixel(x, y).r - 0.5) * amp, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_micro_cache[key] = t
	return t


## Micro-relief en couche de détail sur l'UV2 (garde l'albedo de l'UV1 intact).
static func add_micro_uv2(m: StandardMaterial3D, kind: String, strength: float) -> void:
	if _white_tex == null:
		var w := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		w.fill(Color(1, 1, 1))
		_white_tex = ImageTexture.create_from_image(w)
	m.detail_enabled = true
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = _white_tex
	m.detail_normal = micro_normal(kind, strength)
	m.texture_repeat = true


## Micro-relief triplanaire (matériaux sans texture d'albedo : couleur unie ou de sommet).
static func add_micro_tri(m: StandardMaterial3D, kind: String, strength: float, scale: float, rough_amp: float = 0.12) -> void:
	m.normal_enabled = true
	m.normal_texture = micro_normal(kind, strength)
	m.normal_scale = 0.6
	m.roughness_texture = micro_rough(kind, m.roughness, rough_amp)
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(scale, scale, scale)
	m.texture_repeat = true

# ---------------------------------------------------------------------------
# Carbone tissé (Fabric004, ambientCG, CC0) : assets/textures/carbon
# ---------------------------------------------------------------------------

static var _carbon_cache := {}

static func _carbon_texture(name: String) -> Texture2D:
	if _carbon_cache.has(name):
		return _carbon_cache[name]
	var path := "res://assets/textures/carbon/carbon_%s.jpg" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	if t == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			t = ImageTexture.create_from_image(img)
	_carbon_cache[name] = t
	return t

## Matériau carbone verni, triplanaire. force : tout le maillage en carbone ; sinon seuls
## les sommets à alpha < 0,5 le sont. scale : répétitions de la trame par mètre.
static func carbon_material(scale: float, force: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/carbon.gdshader")
	m.set_shader_parameter("tex_color", _carbon_texture("color"))
	m.set_shader_parameter("tex_normal", _carbon_texture("normalgl"))
	m.set_shader_parameter("tex_rough", _carbon_texture("roughness"))
	m.set_shader_parameter("uv_scale", scale)
	m.set_shader_parameter("force_carbon", 1.0 if force else 0.0)
	return m


## Textures peintes en GDScript (remi 13 déc. : chargement trop long) : l'image livrée avec le jeu
## (paint_store.gd), sinon celle du cache disque user://cache, sinon on la peint et on la garde. Le nom
## du fichier de cache contient l'empreinte du code de peinture : le changer fait repeindre.
const PaintStore := preload("res://scripts/player/paint_store.gd")
const PAINT_DIR := "user://cache"
static var _paint_hash := ""

static func _paint_src() -> String:
	if _paint_hash == "":
		_paint_hash = PaintStore.signature()
		if _paint_hash == "":
			# jeu exporté : pas de texte source, la date de l'exécutable sert de version
			_paint_hash = ("exe%d" % FileAccess.get_modified_time(OS.get_executable_path())).md5_text().substr(0, 10)
	return _paint_hash

static func paint_cached(key: String, paint: Callable) -> Image:
	var tag := key.validate_filename().replace(" ", "_")
	var path := PAINT_DIR.path_join("paint_%s_%s.res" % [tag, _paint_src()])
	if OS.get_environment("WINDRUSH_NO_CACHE") == "":
		var made := PaintStore.fetch(tag)
		if made != null:
			return made
		if FileAccess.file_exists(path):
			var got = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			if got is Image and not (got as Image).is_empty():
				return got
	var img: Image = paint.call()
	if OS.get_environment("WINDRUSH_NO_CACHE") == "" and img != null and not img.is_empty():
		DirAccess.make_dir_recursive_absolute(PAINT_DIR)
		for f in DirAccess.get_files_at(PAINT_DIR):
			if f.begins_with("paint_%s_" % tag) and PAINT_DIR.path_join(f) != path:
				DirAccess.remove_absolute(PAINT_DIR.path_join(f))
		if ResourceSaver.save(img, path + ".tmp.res", ResourceSaver.FLAG_COMPRESS) == OK:
			DirAccess.rename_absolute(path + ".tmp.res", path)
	return img

## Cache des matériaux peints pixel par pixel (pont, carène) : changer d'aileron ou de
## planche dans l'écran Matériel ne repeint plus ~1 Mpixel à chaque clic.
static var _mat_cache := {}
static func _mat_cached(kind: String, col: Color) -> Material:
	var key := kind + "|" + col.to_html() + ("|r" if kind == "bottom" and _rocket else "")
	if kind.begins_with("foil_") or kind.begins_with("wingb_"):
		key += "|%d|%.3f" % [roundi(_vol_now()), _len]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m: Material
	if kind == "rocket_deck":
		m = _rocket_deck_material()
	elif kind == "bern_deck" or kind == "bern_bottom":
		m = _bern_material(kind == "bern_bottom")
	elif kind == "foil_deck" or kind == "foil_bottom":
		m = _foil_board_material(kind == "foil_bottom")
	elif kind == "wingb_deck" or kind == "wingb_bottom":
		m = _wingb_board_material(kind == "wingb_bottom")
	elif kind == "bottom":
		m = _bottom_material()
	elif kind == "pad":
		m = _pad_material(col)
	elif kind == "pad_edge":
		m = _pad_edge_material(col)
	else:
		m = _deck_material(col)
	_mat_cache[key] = m
	return m


# ---------------------------------------------------------------------------
# Planche de foil BABOU SKYFISH et foil carbone (remi 14 déc.)
# ---------------------------------------------------------------------------

const FOIL_PAD := Color(0.9, 0.9, 0.91)

## Planche de foil : coque épaisse à poupe carrée, quatre pads EVA blancs (un par strap),
## straps arrière sur les rails, boîtier Deep Tuttle, et le foil monté dessous (nœud « Foil »).
static func _build_foil_board(accent: Color, wing_cm2: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()
	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull(st_deck, st_bot)
	_commit(st_deck, mesh, _mat_cached("foil_deck", Color.WHITE))
	_commit(st_bot, mesh, _mat_cached("foil_bottom", Color.WHITE))

	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_edge := SurfaceTool.new()
	st_edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sf := strap_front()
	var sb := strap_back()
	for sgn: float in [1.0, -1.0]:
		var sg := sgn
		# pad avant : pans coupés, bourrelet côté rail
		var fp := PackedVector2Array()
		for q: Vector2 in [Vector2(-0.12, -0.17), Vector2(0.0, -0.22), Vector2(0.095, -0.17),
				Vector2(0.1, 0.1), Vector2(0.02, 0.18), Vector2(-0.11, 0.13)]:
			fp.append(Vector2((sf.x + q.x) * sgn, sf.z + q.y))
		var fbump := func(q: Vector2) -> float:
			var rx := q.x * sg - sf.x
			var rail := smoothstep(0.05, 0.095, rx) * smoothstep(-0.12, -0.04, q.y - sf.z) * (1.0 - smoothstep(0.06, 0.13, q.y - sf.z))
			var arch := exp(-pow((rx + 0.02) / 0.05, 2.0) - pow((q.y - sf.z + 0.02) / 0.07, 2.0))
			return 0.009 * rail + 0.005 * arch
		_build_pad_poly(st_pad, fp, st_edge, FOIL_PAD, fbump)
		# pad arrière : un par pied, sur le rail, kick relevé côté poupe
		var bp := PackedVector2Array()
		for q: Vector2 in [Vector2(-0.105, -0.1), Vector2(0.06, -0.125), Vector2(0.095, -0.06),
				Vector2(0.095, 0.1), Vector2(0.05, 0.15), Vector2(-0.1, 0.15), Vector2(-0.12, 0.03)]:
			bp.append(Vector2((sb.x + q.x) * sgn, sb.z + q.y))
		var bbump := func(q: Vector2) -> float:
			return 0.013 * smoothstep(0.1, 0.15, q.y - sb.z) + 0.006 * smoothstep(0.05, 0.09, q.x * sg - sb.x)
		_build_pad_poly(st_pad, bp, st_edge, FOIL_PAD, bbump)
	_commit_fd_pad(st_pad, st_edge, mesh, "foil", "pad")

	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	begin_straps()
	_build_hardware(st_hw, accent)
	# vis du boîtier Deep Tuttle sur le pont (tête inox dans un insert noir)
	for dz: float in [-0.075, 0.075]:
		var z := FOIL_Z + dz
		var xf := Transform3D(Basis(), Vector3(0.0, deck_y(0.0, z) - 0.001, z))
		loft(st_hw, [Vector4(0.0, 0.019, 0.019, 0.0), Vector4(0.0025, 0.019, 0.019, 0.0)], 20, xf,
				func(_y: float, _a: float) -> Color: return Color(0.03, 0.03, 0.035), Callable(), true)
		loft(st_hw, [Vector4(0.0025, 0.009, 0.009, 0.0), Vector4(0.004, 0.008, 0.008, 0.0)], 12, xf,
				func(_y: float, _a: float) -> Color: return Color(0.55, 0.56, 0.58), Callable(), true)
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.6
	add_micro_tri(hw_mat, "grain", 3.0, 30.0, 0.2)
	_commit(st_hw, mesh, hw_mat)
	commit_straps(mesh)

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)

	var st_mf := SurfaceTool.new()
	st_mf.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_mast_foot(st_mf)
	var mf_mesh := ArrayMesh.new()
	var mf_mat := StandardMaterial3D.new()
	mf_mat.vertex_color_use_as_albedo = true
	mf_mat.roughness = 0.85
	add_micro_tri(mf_mat, "grain", 3.0, 60.0, 0.25)
	_commit(st_mf, mf_mesh, mf_mat)
	var mf := MeshInstance3D.new()
	mf.name = "MastFoot"
	mf.mesh = mf_mesh
	mf.position = MAST_FOOT
	root.add_child(mf)

	var foil := MeshInstance3D.new()
	foil.name = "Foil"
	foil.mesh = foil_mesh(wing_cm2)
	root.add_child(foil)
	return root


static var _foil_meshes := {}

## Foil complet en repère planche (le haut du mât affleure la carène à FOIL_Z) :
## platine, mât carbone (profil 13 %), fuselage, aile avant en croissant (corde elliptique,
## saumons reculés et qui tombent), stabilisateur. Surfaces : 0 ailes, 1 mât, 2 pièces noires.
## Géométrie du foil selon la discipline. "wind" : foil de windfoil (mât long de 1 m, long
## fuselage, aile fine en croissant). "wing" : foil de wingfoil (remi 14 déc.) : mât court,
## fuselage court, grande aile porteuse elliptique à bouts arrondis et relevés, gros stab.
static func _fstyle(style: String) -> Dictionary:
	if style == "wing":
		return {"mast": WFOIL_MAST, "z": WFOIL_Z, "fuse_f": WFOIL_Z - 0.42, "fuse_b": WFOIL_Z + 0.36,
				"ar": WFOIL_AR, "stab": 300.0, "stab_ar": 6.0, "sweep": 0.11, "droop": -0.035,
				"t_root": 0.13, "t_tip": 0.085, "tip": 1.8, "cam": 0.05, "mchord": 0.13}
	return {"mast": FOIL_MAST, "z": FOIL_Z, "fuse_f": FOIL_FUSE_F, "fuse_b": FOIL_FUSE_B,
			"ar": FOIL_AR, "stab": FOIL_STAB_CM2, "stab_ar": 7.0, "sweep": 0.2, "droop": 0.07,
			"t_root": 0.12, "t_tip": 0.075, "tip": 2.3, "cam": 0.035, "mchord": 0.125}


static func foil_mesh(wing_cm2: float, style: String = "wind") -> ArrayMesh:
	var fs := _fstyle(style)
	var wingf := style == "wing"
	var cm2 := snap_wfoil(wing_cm2) if wingf else snap_wing(wing_cm2)
	var mkey := "%s|%d" % [style, int(cm2)]
	if _foil_meshes.has(mkey):
		return _foil_meshes[mkey]
	var mesh := ArrayMesh.new()
	var f_z: float = fs.z
	var f_fb: float = fs.fuse_b
	var f_ff: float = fs.fuse_f
	var fy := -float(fs.mast) - 0.012      # axe du fuselage
	# --- ailes ---
	var st_w := SurfaceTool.new()
	st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := sqrt(float(fs.ar) * cm2 / 10000.0)
	var c0 := cm2 / 10000.0 / span * 4.0 / PI
	_build_wing(st_w, span, c0, f_ff + 0.025, fy - 0.004, fs.sweep, fs.droop, fs.t_root, fs.t_tip, 0.0, fs.tip, fs.cam)
	var stab_s := float(fs.stab) / 10000.0
	var sd := Vector2(sqrt(float(fs.stab_ar) * stab_s), 0.0)
	sd.y = stab_s / sd.x
	_build_wing(st_w, sd.x, sd.y * 4.0 / PI, f_fb - sd.y * 1.35 - 0.012, fy + 0.002, 0.09,
			-0.006 if wingf else 0.012, 0.1, 0.08, 1.0, fs.tip, fs.cam * 0.6)
	st_w.generate_normals()
	st_w.generate_tangents()
	st_w.set_material(foil_material("wingw" if wingf else "wing", cm2))
	st_w.commit(mesh)
	# --- mât ---
	var st_m := SurfaceTool.new()
	st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_foil_mast(st_m, fy, f_z, fs.mchord)
	st_m.generate_normals()
	st_m.generate_tangents()
	st_m.set_material(foil_material("mastw" if wingf else "mast", cm2))
	st_m.commit(mesh)
	# --- fuselage, platine, carénage de jonction ---
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_b.set_smooth_group(0)
	var ax := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0.0, fy, 0.0))
	var rings := []
	var nf := 28
	for i in nf + 1:
		var u := float(i) / nf
		var z := lerpf(f_ff, f_fb, u)
		# nez en ogive, ventre sous le mât, queue effilée jusqu'au stabilisateur
		var nose := sqrt(clampf(u / 0.06, 0.0, 1.0))
		var r := (0.0175 + 0.003 * exp(-pow((z - f_z) / 0.12, 2.0)) - 0.007 * smoothstep(0.55, 1.0, u)) * nose
		if i == nf:
			r = 0.0
		rings.append(Vector4(z, maxf(r * 0.9, 0.0005), maxf(r, 0.0005), 0.0))
	var black := Color(0.025, 0.025, 0.028)
	loft(st_b, rings, 18, ax, func(_y: float, _a: float) -> Color: return black, Callable(), false)
	# carénage mât / fuselage
	var fair := []
	for i in 9:
		var k := float(i) / 8.0
		var z2 := lerpf(f_z - 0.085, f_z + 0.11, k)
		var rr := 0.022 * sin(PI * k) + 0.0005
		fair.append(Vector4(z2, rr * 0.75, rr, -0.008))
	loft(st_b, fair, 14, ax, func(_y: float, _a: float) -> Color: return black, Callable(), true)
	if wingf:
		# platine de tête plate (rails US sous la carène) : 16,5 x 9 cm, 4 vis inox
		_box(st_b, Vector3(0.0, -0.007, f_z), Vector3(0.045, 0.006, 0.0825), Color(0.04, 0.04, 0.045))
		for px: float in [-0.03, 0.03]:
			for pz: float in [-0.06, 0.06]:
				var xs := Transform3D(Basis(Vector3.RIGHT, PI), Vector3(px, -0.013, f_z + pz))
				loft(st_b, [Vector4(0.0, 0.0065, 0.0065, 0.0), Vector4(0.003, 0.006, 0.006, 0.0)], 10, xs,
						func(_y: float, _a: float) -> Color: return Color(0.62, 0.63, 0.65), Callable(), true)
	else:
		# platine de tête (dans le boîtier, à fleur de carène)
		var pl := Transform3D(Basis(), Vector3(0.0, -0.014, f_z))
		loft(st_b, [Vector4(0.0, 0.05, 0.09, 0.0), Vector4(0.012, 0.05, 0.09, 0.0)], 24, pl,
				func(_y: float, _a: float) -> Color: return Color(0.05, 0.05, 0.055), Callable(), true)
	# vis inox des ailes (dessous du fuselage)
	for zb: float in [f_ff + 0.07, f_ff + 0.16, f_fb - 0.05]:
		var xb := Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, fy - 0.016, zb))
		loft(st_b, [Vector4(0.0, 0.006, 0.006, 0.0), Vector4(0.0035, 0.0055, 0.0055, 0.0)], 10, xb,
				func(_y: float, _a: float) -> Color: return Color(0.6, 0.61, 0.63), Callable(), true)
	st_b.generate_normals()
	st_b.set_material(foil_material("black", cm2))
	st_b.commit(mesh)
	_foil_meshes[mkey] = mesh
	return mesh


## Aile portante le long de X : envergure b, corde d'emplanture c0, bord d'attaque d'emplanture
## en z_le, à la hauteur y. sweep : recul des saumons (fraction de demi-envergure), droop :
## chute des saumons (m), épaisseur relative t_root -> t_tip, stab_v : 0 aile avant, 1 stab
## (UV du stab dans le bas de la texture). Profil cambré (extrados bombé, intrados plat).
static func _build_wing(st: SurfaceTool, b: float, c0: float, z_le: float, y: float, sweep: float,
		droop: float, t_root: float, t_tip: float, stab_v: float, tip: float = 2.3, camber: float = 0.035) -> void:
	var ns := 44
	var fx := [0.0, 0.006, 0.02, 0.05, 0.1, 0.18, 0.28, 0.4, 0.52, 0.64, 0.76, 0.87, 0.95, 1.0]
	var nfx := fx.size()
	var rows: Array[PackedVector3Array] = []
	var uvr: Array[PackedVector2Array] = []
	var hb := b * 0.5
	for i in ns + 1:
		# stations resserrées vers les saumons
		var s := -cos(PI * float(i) / ns)
		var a := absf(s)
		var chord := maxf(c0 * pow(maxf(0.0, 1.0 - pow(a, tip)), 0.5), 0.004)
		# bord d'attaque en arc : les saumons reculent, le centre de poussée reste sur l'axe
		var le := z_le + sweep * hb * pow(a, 1.7) + (c0 - chord) * 0.12
		var yy := y - droop * pow(a, 2.4)
		var tc := lerpf(t_root, t_tip, a)
		var ring := PackedVector3Array()
		var uvs := PackedVector2Array()
		# du bord de fuite par l'extrados jusqu'au bord d'attaque, puis l'intrados
		var nper := (nfx - 1) * 2
		for j in nper + 1:
			var up := j <= nfx - 1
			var xi: float = fx[nfx - 1 - j] if up else fx[j - (nfx - 1)]
			var th := _naca(xi, tc) * chord
			var cam := camber * 4.0 * xi * (1.0 - xi) * chord
			var yo := cam + (th if up else -th * 0.55)
			ring.append(Vector3(s * hb, yy + yo, le + xi * chord))
			var v := float(j) / nper
			uvs.append(Vector2(0.5 + 0.5 * s, v * 0.5 + 0.5 * stab_v))
		rows.append(ring)
		uvr.append(uvs)
	st.set_smooth_group(0)
	for i in ns:
		for j in rows[i].size() - 1:
			var a0 := rows[i][j]
			var a1 := rows[i][j + 1]
			var b0 := rows[i + 1][j]
			var b1 := rows[i + 1][j + 1]
			_uvt(st, a0, uvr[i][j], b1, uvr[i + 1][j + 1], b0, uvr[i + 1][j])
			_uvt(st, a0, uvr[i][j], a1, uvr[i][j + 1], b1, uvr[i + 1][j + 1])


static func _uvt(st: SurfaceTool, a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)


## Mât : profil symétrique 13 %, corde 12,5 cm, du dessous de la carène (y = 0) au fuselage.
## UV : u = hauteur (0 en haut), v = tour du profil (0,5 au bord d'attaque).
static func _build_foil_mast(st: SurfaceTool, fy: float, mz: float = FOIL_Z, chord: float = 0.125) -> void:
	var fx := [0.0, 0.008, 0.03, 0.07, 0.14, 0.24, 0.36, 0.5, 0.64, 0.78, 0.9, 0.97, 1.0]
	var nfx := fx.size()
	var nh := 16
	var rows: Array[PackedVector3Array] = []
	var uvr: Array[PackedVector2Array] = []
	for i in nh + 1:
		var u := float(i) / nh
		var y := lerpf(-0.002, fy + 0.006, u)
		var le := mz - chord * 0.42
		var ring := PackedVector3Array()
		var uvs := PackedVector2Array()
		var nper := (nfx - 1) * 2
		for j in nper + 1:
			var right := j <= nfx - 1
			var xi: float = fx[nfx - 1 - j] if right else fx[j - (nfx - 1)]
			var th := _naca(xi, 0.13) * chord
			ring.append(Vector3(th if right else -th, y, le + xi * chord))
			uvs.append(Vector2(float(j) / nper, u))
		rows.append(ring)
		uvr.append(uvs)
	st.set_smooth_group(0)
	for i in nh:
		for j in rows[i].size() - 1:
			var a0 := rows[i][j]
			var a1 := rows[i][j + 1]
			var b0 := rows[i + 1][j]
			var b1 := rows[i + 1][j + 1]
			_uvt(st, a0, uvr[i][j], b1, uvr[i + 1][j + 1], a1, uvr[i][j + 1])
			_uvt(st, a0, uvr[i][j], b0, uvr[i + 1][j], b1, uvr[i + 1][j + 1])


static var _foil_mats := {}

## Matériaux du foil (shaders/foil.gdshader : la partie sous l'eau est découpée à la surface,
## paramètre d'instance water_y posé par Windsurfer). kind : "wing", "mast" (windfoil),
## "wingw", "mastw" (wingfoil), "black". Aile et mât : masque peint une fois (taille, style),
## couleurs choisies dans CUSTOM (FoilDesign) posées en uniforms, mises à jour en direct.
static func foil_material(kind: String, cm2: float) -> ShaderMaterial:
	var key := kind + ("|%d" % int(cm2) if kind == "wing" or kind == "wingw" else "")
	if _foil_mats.has(key):
		return _foil_mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foil.gdshader")
	match kind:
		"wing", "wingw":
			var wf := kind == "wingw"
			var img := paint_cached("foilm_wing_%s_%d" % ["w" if wf else "f", int(cm2)], _foil_wing_mask.bind(int(cm2), wf))
			m.set_shader_parameter("mask_tex", ImageTexture.create_from_image(img))
			m.set_shader_parameter("mode", 1)
			m.set_meta("fd_section", "wingfoil" if wf else "foil")
		"mast", "mastw":
			var wf2 := kind == "mastw"
			var img2 := paint_cached("foilm_mast_%s" % ("w" if wf2 else "f"), _foil_mast_mask.bind(wf2))
			m.set_shader_parameter("mask_tex", ImageTexture.create_from_image(img2))
			m.set_shader_parameter("mode", 2)
			m.set_shader_parameter("rough", 0.42)
			m.set_shader_parameter("clear", 0.35)
			m.set_meta("fd_section", "wingfoil" if wf2 else "foil")
		_:
			m.set_shader_parameter("mode", 0)
			m.set_shader_parameter("tint", Color(0.03, 0.03, 0.033))
			m.set_shader_parameter("rough", 0.3)
			m.set_shader_parameter("clear", 0.75)
	_foil_mats[key] = m
	_fd_apply_mat(m)
	return m


## Bruit de valeur périodique simple (marbrure de la résine), sans FastNoiseLite par pixel.
static func _vnoise(p: Vector2, sd: int) -> float:
	var i := Vector2(floorf(p.x), floorf(p.y))
	var f := p - i
	var u := f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var h := func(q: Vector2) -> float:
		return fposmod(sin(q.x * 127.1 + q.y * 311.7 + float(sd) * 74.7) * 43758.5453, 1.0)
	var a: float = h.call(i)
	var b: float = h.call(i + Vector2(1, 0))
	var c: float = h.call(i + Vector2(0, 1))
	var d: float = h.call(i + Vector2(1, 1))
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)


static func _fbm(p: Vector2, sd: int) -> float:
	var v := 0.0
	var a := 0.5
	for k in 4:
		v += a * _vnoise(p, sd + k * 13)
		p *= 2.03
		a *= 0.5
	return v / 0.9375


## Masque de l'aile (R marbrure sombre, G encre des textes, B éclaircissement des saumons et du
## bord d'attaque autour de 0,5 / bord de fuite sombre sous 0,5, A sergé du carbone).
## Haut de la texture : aile avant (extrados puis intrados), bas (v > 0,5) : stabilisateur.
static func _foil_wing_mask(cm2: int, wingf: bool) -> Image:
	var w := 1024
	var h := 384
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var size_txt := str(cm2)
	for y in h:
		var vv := (float(y) + 0.5) / h
		var stab := vv >= 0.5
		var v := fposmod(vv * 2.0, 1.0)
		var up := v < 0.5
		var xc := 1.0 - 2.0 * v if up else 2.0 * v - 1.0     # 0 bord d'attaque .. 1 bord de fuite
		for x in w:
			var u := (float(x) + 0.5) / w
			var s := u * 2.0 - 1.0
			var a := absf(s)
			var p := Vector2(u * 7.0, xc * 2.2 + (0.0 if up else 5.0))
			var warp := _fbm(p * 0.7, 3)
			var n := _fbm(p + Vector2(warp * 2.4, warp * 1.3), 11)
			var vein := 1.0 - smoothstep(0.0, 0.06, absf(n - 0.5))
			var dark := smoothstep(0.42, 0.75, n) * 0.75
			var pale := smoothstep(0.55, 0.25, n) * 0.35 + vein * 0.25 + smoothstep(0.78, 1.0, a) * 0.45 + smoothstep(0.08, 0.0, xc) * 0.3
			var ink := 0.0
			if not stab and up:
				if s > -0.78 and s < -0.08 and xc > 0.24 and xc < 0.78:
					if block_text("BABOU", (s + 0.78) / 0.7, 1.0 - (xc - 0.24) / 0.54):
						ink = 0.85
				if xc > 0.14 and xc < 0.19 and ((s > 0.12 and s < 0.34) or (s > 0.4 and s < 0.5)) and not wingf:
					ink = 0.85
				if s > 0.2 and s < 0.44 and xc > 0.5 and xc < 0.66:
					if block_text(size_txt, (s - 0.2) / 0.24, 1.0 - (xc - 0.5) / 0.16):
						ink = 0.8
			elif not stab:
				if s > -0.3 and s < 0.3 and xc > 0.3 and xc < 0.72:
					if block_text(size_txt, 1.0 - (s + 0.3) / 0.6, 1.0 - (xc - 0.3) / 0.42):
						ink = 0.75
			else:
				if up and s > -0.5 and s < 0.1 and xc > 0.3 and xc < 0.75:
					if block_text("BABOU", (s + 0.5) / 0.6, (xc - 0.3) / 0.45):
						ink = 0.8
			var te := smoothstep(0.94, 0.985, xc)
			var b := clampf(0.5 + 0.5 * clampf(pale, 0.0, 1.0) * (1.0 - te) - 0.5 * te, 0.0, 1.0)
			var tw := int(floor(float(x + y) * 0.25) + floor(float(x - y + 2000) * 0.25)) % 2
			img.set_pixel(x, y, Color(dark, ink, b, 0.5 * float(tw) + 0.5 * n))
	img.generate_mipmaps()
	return img


## Masque du mât (R étiquette, G texte principal BABOU, B petits marquages clairs : nom,
## filet, graduations, A fibres). Windfoil : étiquette en haut des deux faces avec BABOU et
## SKYFISH ; wingfoil : BABOU en grand dans la hauteur et SKYWING, sans étiquette.
static func _foil_mast_mask(wingf: bool) -> Image:
	var w := 96
	var h := 512
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var u := (float(y) + 0.5) / h       # 0 en haut .. 1 au fuselage
		for x in w:
			var v := (float(x) + 0.5) / w
			var right := v < 0.5
			var xc := 1.0 - 2.0 * v if right else 2.0 * v - 1.0
			var fib := _vnoise(Vector2(x * 0.9, u * 6.0), 5)
			var lab := 0.0
			var txt := 0.0
			var small := 0.0
			if wingf:
				if u > 0.08 and u < 0.42 and xc > 0.3 and xc < 0.7:
					var tb2 := (xc - 0.3) / 0.4
					if not right:
						tb2 = 1.0 - tb2
					if block_text("BABOU", (u - 0.08) / 0.34, tb2):
						txt = 1.0
				if u > 0.45 and u < 0.475 and xc > 0.3 and xc < 0.7:
					if block_text("SKYWING", (xc - 0.3) / 0.4 if right else (0.7 - xc) / 0.4, 1.0 - (u - 0.45) / 0.025):
						small = 0.7
			elif u > 0.06 and u < 0.33 and xc > 0.12 and xc < 0.88:
				lab = 1.0
				var ta := (u - 0.08) / 0.2
				var tb := (xc - 0.2) / 0.6
				if not right:
					tb = 1.0 - tb
				if block_text("BABOU", ta, tb):
					txt = 1.0
				if u > 0.29 and u < 0.315 and xc > 0.2 and xc < 0.8:
					if block_text("SKYFISH", (xc - 0.2) / 0.6 if right else (0.8 - xc) / 0.6, 1.0 - (u - 0.29) / 0.025):
						small = 1.0
			if not wingf and u > 0.345 and u < 0.35 and xc > 0.12 and xc < 0.88:
				small = 0.6
			if xc > 0.8 and xc < 0.86 and u > 0.4 and u < 0.9 and fposmod(u * 50.0, 1.0) < 0.12:
				small = 0.5
			img.set_pixel(x, y, Color(lab, txt, small, fib))
	img.generate_mipmaps()
	return img


## Pont de la SKYFISH (masque) : R part de la couleur 2 (franche à tribord sur l'arrière,
## retenue à bâbord : bande sombre dans l'axe), G encre (BABOU au nez, nom, hexagone),
## B nuance (fibres étirées, 0,5 = neutre), A bloc de poupe en biais.
static func _foil_deck_mask() -> Image:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var g := _fbm(Vector2(sx * 9.0, t * 1.6), 21)
			var fine := _fbm(Vector2(sx * 70.0 + g * 6.0, t * 3.0), 33)
			var edge := smoothstep(0.5, 0.92, t + 0.18 * (g - 0.5))
			var side_k := smoothstep(-0.06, 0.06, sx) + (1.0 - smoothstep(-0.06, 0.06, sx)) * smoothstep(0.8, 0.97, a) * 0.85
			var o := clampf(edge * side_k, 0.0, 1.0)
			var sh_a := 1.0 + 0.48 * (smoothstep(0.3, 0.85, g) * 0.6 + smoothstep(0.45, 0.75, fine) * 0.35)
			var sh_b := 1.0 - 0.25 * g
			var shade := lerpf(sh_a, sh_b, o)
			var p := Vector2(sx * half_width_t(t), t * _len)
			var ink := 0.0
			if sx > -0.5 and sx < 0.5 and t > 0.17 and t < 0.215:
				if block_text("BABOU", (sx + 0.5) / 1.0, 1.0 - (t - 0.17) / 0.045):
					ink = 1.0
			if sx > -0.62 and sx < -0.12 and t > 0.735 and t < 0.765:
				if block_text("SKYFISH", (sx + 0.62) / 0.5, 1.0 - (t - 0.735) / 0.03):
					ink = 1.0
			if _hex_line(p, Vector2(0.0, 0.14 * _len), 0.03, 0.003):
				ink = 1.0
			var blk := 0.0
			if t > 0.905 - 0.03 * sx:
				blk = 1.0
				shade = 1.0 - 0.15 * g
			if a > 0.95:
				shade *= 0.75
			img.set_pixel(x, y, Color(o, ink, clampf(shade - 0.5, 0.0, 1.0), blk))
	img.generate_mipmaps()
	return img


## Calque fixe du pont SKYFISH (couleur, alpha = couverture) : graduations et filets blancs,
## cotes grises, protection carbone de la poupe.
static func _foil_deck_over() -> Image:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := "%dL 215X84" % roundi(_vol_now())
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var c := Color(0, 0, 0, 0)
			if sx > 0.09 and sx < 0.16 and t > 0.38 and t < 0.47:
				var k := fposmod((t - 0.38) / 0.09 * 9.0, 1.0)
				if k < 0.16 and sx < (0.16 if int((t - 0.38) / 0.01) % 3 == 0 else 0.13):
					c = Color(0.92, 0.92, 0.94, 1.0)
			if sx > -0.62 and sx < -0.2 and t > 0.772 and t < 0.786:
				if block_text(spec, (sx + 0.62) / 0.42, 1.0 - (t - 0.772) / 0.014):
					c = Color(0.85, 0.86, 0.9, 1.0)
			var tb := 0.905 - 0.03 * sx
			if absf(t - tb + 0.004) < 0.0014:
				c = Color(0.93, 0.93, 0.95, 1.0)
			elif absf(t - tb + 0.008) < 0.001:
				c = Color(0.06, 0.07, 0.12, 1.0)
			if t > 1.0 - 0.028 / _len:
				var wv := (int(float(x) / 3.0) + int(float(y) / 3.0)) % 2
				var kk := 0.05 + 0.03 * float(wv) + 0.02 * _vnoise(Vector2(x * 0.7, y * 0.7), 9)
				c = Color(kk, kk, kk * 1.1, 1.0)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


## Volume affiché sur le pont (déduit de la forme active).
static func _vol_now() -> float:
	return 145.0 if _thk > 1.01 else 135.0


## Carène SKYFISH (masque) : couleur 2 vers la poupe, BABOU dans la longueur (encre).
static func _foil_bottom_mask() -> Image:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var g := _fbm(Vector2(sx * 9.0, t * 1.6), 41)
			var o := smoothstep(0.62, 0.98, t + 0.15 * (g - 0.5)) * 0.9
			var shade := 0.88 + 0.3 * smoothstep(0.4, 0.8, g) * (1.0 - o)
			var ink := 0.0
			if absf(sx) < 0.36 and t > 0.25 and t < 0.6:
				if block_text("BABOU", 1.0 - (t - 0.25) / 0.35, (sx + 0.36) / 0.72):
					ink = 1.0
			if absf(sx) > 0.96:
				shade *= 0.8
			img.set_pixel(x, y, Color(o, ink, clampf(shade - 0.5, 0.0, 1.0), 0.0))
	img.generate_mipmaps()
	return img


## Calque fixe de la carène SKYFISH : fente noire du boîtier Deep Tuttle.
static func _foil_bottom_over() -> Image:
	var w := 256
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		var z := t * _len + _z0
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			if absf(sx) < 0.04 and absf(z - FOIL_Z) < 0.1:
				img.set_pixel(x, y, Color(0.02, 0.02, 0.025, 1.0))
	img.generate_mipmaps()
	return img


static var _board_mats := []    # [ShaderMaterial] des coques foil (couleurs suivies en direct)

## Matériau peint des coques foil et wingfoil (shaders/board_paint.gdshader) : masque +
## calque fixe peints une fois par forme, couleurs de FoilDesign en uniforms.
static func _paint_board_material(section: String, bottom: bool, mask: Callable, over: Callable, key: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/board_paint.gdshader")
	m.set_shader_parameter("mask_tex", ImageTexture.create_from_image(paint_cached(key + "_m", mask)))
	m.set_shader_parameter("over_tex", ImageTexture.create_from_image(paint_cached(key + "_o", over)))
	m.set_shader_parameter("micro_n", micro_normal("peel", 0.42 if section == "foil" else 0.35))
	m.set_shader_parameter("rough", (0.3 if bottom else 0.24) if section == "foil" else 0.34)
	m.set_shader_parameter("clear", 0.75 if section == "foil" else 0.6)
	m.set_shader_parameter("b_amt", 1.0 if section == "foil" else 0.6)
	m.set_meta("fd_section", section)
	m.set_meta("fd_bottom", bottom)
	_board_mats.append(m)
	_fd_apply_mat(m)
	return m


static func _foil_board_material(bottom: bool) -> ShaderMaterial:
	var key := "foilm_%s_%d" % ["bottom" if bottom else "deck", roundi(_vol_now())]
	if bottom:
		return _paint_board_material("foil", true, _foil_bottom_mask, _foil_bottom_over, key)
	return _paint_board_material("foil", false, _foil_deck_mask, _foil_deck_over, key)


# ---------------------------------------------------------------------------
# Couleurs personnalisées (page CUSTOM, onglet FOIL) : scripts/player/foil_design.gd
# ---------------------------------------------------------------------------

static var _fd_hooked := false
static var _pad_slots := []     # [[ArrayMesh, surface, section, clé de pad, chant ?]]

static func _fd() -> Script:
	return load("res://scripts/player/foil_design.gd")


static func _fd_hook() -> void:
	if _fd_hooked:
		return
	_fd_hooked = true
	var custom: Script = load("res://scripts/core/custom.gd")
	if custom == null:
		return
	var b: Object = custom.call("bus")
	b.connect("changed", func(section: String) -> void:
		if section == "foil" or section == "wingfoil":
			refresh_foil_design())


## Réapplique les couleurs du joueur à tous les matériaux foil déjà créés (aperçu et jeu).
static func refresh_foil_design() -> void:
	for m in _board_mats:
		_fd_apply_mat(m)
	for k in _foil_mats:
		_fd_apply_mat(_foil_mats[k])
	for slot: Array in _pad_slots:
		var mesh: ArrayMesh = slot[0]
		if is_instance_valid(mesh) and int(slot[1]) < mesh.get_surface_count():
			var mat: Material = _fd_pad_edge(str(slot[2]), str(slot[3])) if bool(slot[4]) else _fd_pad_mat(str(slot[2]), str(slot[3]))
			mesh.surface_set_material(int(slot[1]), mat)


static func _fd_apply_mat(m: ShaderMaterial) -> void:
	if not m.has_meta("fd_section"):
		return
	_fd_hook()
	var fd := _fd()
	if fd == null:
		return
	var sec := str(m.get_meta("fd_section"))
	var d: Dictionary = fd.call("player", sec)
	var col := func(k: String) -> Color: return fd.call("color_of", d.get(k, ""))
	var carb := func(k: String) -> bool: return fd.call("is_carbon", d.get(k, ""))
	if m.has_meta("fd_bottom"):
		m.set_shader_parameter("col_a", col.call("deck_a"))
		m.set_shader_parameter("col_b", col.call("deck_b"))
		m.set_shader_parameter("col_c", col.call("tail"))
		m.set_shader_parameter("col_ink", col.call("logo"))
		return
	var mode := int(m.get_shader_parameter("mode"))
	if mode == 1:
		var c: bool = carb.call("wing")
		m.set_shader_parameter("carbon", c)
		m.set_shader_parameter("col_main", col.call("wing"))
		m.set_shader_parameter("col_ink", col.call("wing_ink"))
		m.set_shader_parameter("rough", 0.34 if c else 0.16)
		m.set_shader_parameter("clear", 0.55 if c else 0.9)
		m.set_shader_parameter("translucent", 0.0 if c else 0.55)
	elif mode == 2:
		m.set_shader_parameter("carbon", carb.call("label"))
		m.set_shader_parameter("col_main", col.call("label"))
		m.set_shader_parameter("col_ink", col.call("wing_ink"))


static var _fd_pad_cache := {}

## Matériau de pad aux couleurs du joueur (pad = "pad" ou "pad2").
static func _fd_pad_mat(section: String, pad: String) -> StandardMaterial3D:
	var fd := _fd()
	var c := Color(0.9, 0.9, 0.91)
	if fd != null:
		c = fd.call("color_of", (fd.call("player", section) as Dictionary).get(pad, ""))
	var key := c.to_html()
	if not _fd_pad_cache.has(key):
		_fd_pad_cache[key] = _pad_material(c)
	return _fd_pad_cache[key]


static func _fd_pad_edge(section: String, pad: String) -> StandardMaterial3D:
	var fd := _fd()
	var c := Color(0.9, 0.9, 0.91)
	if fd != null:
		c = fd.call("color_of", (fd.call("player", section) as Dictionary).get(pad, ""))
	return _mat_cached("pad_edge", c)


## Engage un pad (dessus et chant) dans le maillage avec la couleur du joueur, suivie en direct.
static func _commit_fd_pad(st: SurfaceTool, st_edge: SurfaceTool, mesh: ArrayMesh, section: String, pad: String) -> void:
	_fd_hook()
	_commit(st, mesh, _fd_pad_mat(section, pad))
	_pad_slots.append([mesh, mesh.get_surface_count() - 1, section, pad, false])
	_commit(st_edge, mesh, _fd_pad_edge(section, pad))
	_pad_slots.append([mesh, mesh.get_surface_count() - 1, section, pad, true])


# ---------------------------------------------------------------------------
# Planche de wingfoil BABOU SKYWING et son foil (remi 14 déc.)
# ---------------------------------------------------------------------------

const WINGB_PAD_A := Color(0.8, 0.81, 0.82)
const WINGB_PAD_B := Color(0.27, 0.28, 0.3)
## Footstraps de la SKYWING (23 dec) : un strap au centre par pied, bride le long de la planche, pied
## en travers qui passe dessous. Positions = pieds du mode wingfoil (FRONT_Z / BACK_Z de wing_mode.gd
## + f_back -0,07 des reglages de remi), donc les pieds n'ont pas bouge.
const WSTRAP_F_Z := 0.27
const WSTRAP_B_Z := 0.79
const WSTRAP_ACCENT := Color(0.95, 0.42, 0.1)

## Aile de wingfoil valable (la plus proche de WFOIL_SIZES).
static func snap_wfoil(cm2: float) -> float:
	if cm2 <= 0.0:
		return WFOIL_DEFAULT
	var best: float = WFOIL_SIZES[0]
	for v in WFOIL_SIZES:
		if absf(float(v) - cm2) < absf(best - cm2):
			best = float(v)
	return best


## Contour : nez court et rond, maître-bau au milieu, poupe carrée large aux coins ronds.
static func _wingb_half_width(t: float) -> float:
	var hw := _hw
	var tw := _tw
	var w: float
	var tm := 0.46
	if t < tm:
		var q := 1.0 - t / tm
		w = hw * pow(maxf(0.0, 1.0 - pow(q, 2.2)), 1.0 / 2.2)
	else:
		var f := clampf((t - 0.56) / 0.44, 0.0, 1.0)
		w = lerpf(hw, tw, pow(f, 1.6))
	var d := (1.0 - t) * _len
	if d < WFOIL_TAIL_R:
		var k := 1.0 - d / WFOIL_TAIL_R
		w = minf(w, tw * pow(maxf(0.0, 1.0 - pow(k, 3.2)), 1.0 / 3.2))
	return maxf(w, 0.003)


## Boîte pleine (centre c, demi-tailles h), couleurs par sommet, faces plates.
static func _box(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	st.set_smooth_group(-1)
	st.set_color(col)
	var p := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [3, 7, 6, 2], [0, 4, 7, 3], [1, 2, 6, 5]]
	for f: Array in faces:
		var q := []
		for idx: int in f:
			var v: Vector3 = p[idx]
			q.append(c + v * h)
		for tri: Array in [[0, 1, 2], [0, 2, 3]]:
			for k: int in tri:
				st.add_vertex(q[k])


## Point du contour du pont (x signé = fraction u de la demi-largeur) à la station t.
static func _deck_pt(t: float, u: float) -> Vector2:
	return Vector2(u * half_width_t(t), _z0 + t * _len)


## Planche de wingfoil : coque épaisse aux rails ronds, grand pad de pont en deux teintes
## (avant clair, arrière gris foncé, coupe en biais), inserts de straps, plug de leash,
## poignée sous le pont, deux rails US sous la carène et le foil de wing (nœud « Foil »).
static func _build_wingfoil_board(wing_cm2: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Board"
	var mesh := ArrayMesh.new()
	var st_deck := SurfaceTool.new()
	var st_bot := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull(st_deck, st_bot)
	_commit(st_deck, mesh, _mat_cached("wingb_deck", Color.WHITE))
	_commit(st_bot, mesh, _mat_cached("wingb_bottom", Color.WHITE))

	# pad avant clair (pointe vers le nez) et pad arrière foncé, séparés par une coupe en biais
	var t_cut_l := 0.7
	var t_cut_r := 0.62
	var fp := PackedVector2Array()
	fp.append(_deck_pt(0.3, 0.0))
	fp.append(_deck_pt(0.36, 0.5))
	for i in 7:
		var t := lerpf(0.42, t_cut_r, float(i) / 6.0)
		fp.append(_deck_pt(t, 0.78))
	for i in 7:
		var t := lerpf(t_cut_l, 0.42, float(i) / 6.0)
		fp.append(_deck_pt(t, -0.78))
	fp.append(_deck_pt(0.36, -0.5))
	var bp := PackedVector2Array()
	bp.append(_deck_pt(t_cut_r + 0.008, 0.78))
	bp.append(_deck_pt(t_cut_l + 0.008, -0.78))
	for i in range(1, 8):
		var t := lerpf(t_cut_l + 0.008, 0.965, float(i) / 7.0)
		bp.append(_deck_pt(t, -0.78 + 0.1 * smoothstep(0.85, 0.965, t)))
	for i in range(0, 7):
		var t := lerpf(0.965, t_cut_r + 0.008, float(i) / 7.0)
		bp.append(_deck_pt(t, 0.78 - 0.1 * smoothstep(0.85, 0.965, t)))
	# le polygone arrière doit tourner dans le même sens que l'avant
	var area_f := 0.0
	var area_b := 0.0
	for i in fp.size():
		area_f += fp[i].cross(fp[(i + 1) % fp.size()])
	for i in bp.size():
		area_b += bp[i].cross(bp[(i + 1) % bp.size()])
	if signf(area_f) != signf(area_b):
		bp.reverse()
	var st_pa := SurfaceTool.new()
	st_pa.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ea := SurfaceTool.new()
	st_ea.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_pad_poly(st_pa, fp, st_ea, WINGB_PAD_A)
	_commit_fd_pad(st_pa, st_ea, mesh, "wingfoil", "pad")
	var st_pb := SurfaceTool.new()
	st_pb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_eb := SurfaceTool.new()
	st_eb.begin(Mesh.PRIMITIVE_TRIANGLES)
	# kick discret en bout de pad arrière
	var tail_z := _z0 + 0.965 * _len
	var kick := func(q: Vector2) -> float:
		return 0.012 * smoothstep(tail_z - 0.09, tail_z - 0.02, q.y)
	_build_pad_poly(st_pb, bp, st_eb, WINGB_PAD_B, kick)
	_commit_fd_pad(st_pb, st_eb, mesh, "wingfoil", "pad2")

	# inserts de straps (paires), plug de leash, poignée encastrée
	var st_hw := SurfaceTool.new()
	st_hw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := func(_y: float, _a: float) -> Color: return Color(0.05, 0.05, 0.055)
	var steel := func(_y: float, _a: float) -> Color: return Color(0.58, 0.59, 0.61)
	# inserts : un par bout de strap (devant et derriere), 
	var ins_f0 := (WSTRAP_F_Z - 0.095 - _z0) / _len
	var ins_f1 := (WSTRAP_F_Z + 0.095 - _z0) / _len
	var ins_b0 := (WSTRAP_B_Z - 0.095 - _z0) / _len
	var ins_b1 := (WSTRAP_B_Z + 0.095 - _z0) / _len
	for ins: Vector2 in [Vector2(0.0, ins_f0), Vector2(0.0, ins_f1),
			Vector2(0.0, ins_b0), Vector2(0.0, ins_b1)]:
		var z := _z0 + ins.y * _len
		var y := deck_y(ins.x, z) + PAD_H + 0.0005
		var xf := Transform3D(Basis(), Vector3(ins.x, y, z))
		loft(st_hw, [Vector4(0.0, 0.009, 0.009, 0.0), Vector4(0.0012, 0.009, 0.009, 0.0)], 12, xf, dark, Callable(), true)
		loft(st_hw, [Vector4(0.0012, 0.0035, 0.0035, 0.0), Vector4(0.0016, 0.0035, 0.0035, 0.0)], 8, xf, steel, Callable(), true)
	# footstraps : deux sangles centrees, le pied passe en travers dessous
	begin_straps()
	_strap(st_hw, Vector3(0.0, 0.0, WSTRAP_F_Z), Vector3(0.0, 0.0, 1.0), WSTRAP_ACCENT)
	_strap(st_hw, Vector3(0.0, 0.0, WSTRAP_B_Z), Vector3(0.0, 0.0, 1.0), WSTRAP_ACCENT)
	var zl := _z0 + 0.975 * _len
	var xl := Transform3D(Basis(), Vector3(0.0, deck_y(0.0, zl) + PAD_H - 0.002, zl))
	loft(st_hw, [Vector4(0.0, 0.016, 0.016, 0.0), Vector4(0.004, 0.016, 0.016, 0.0)], 16, xl, steel, Callable(), true)
	loft(st_hw, [Vector4(0.004, 0.006, 0.006, 0.0), Vector4(0.011, 0.005, 0.005, 0.0)], 10, xl, dark, Callable(), true)
	# poignée de portage : sangle noire tendue en travers, sous le pont au centre de la carène
	var zh := _z0 + 0.5 * _len
	_box(st_hw, Vector3(0.0, bottom_t(0.5) - 0.004, zh), Vector3(0.07, 0.004, 0.02), Color(0.04, 0.04, 0.045))
	var hw_mat := StandardMaterial3D.new()
	hw_mat.vertex_color_use_as_albedo = true
	hw_mat.roughness = 0.55
	_commit(st_hw, mesh, hw_mat)
	commit_straps(mesh)

	var mi := MeshInstance3D.new()
	mi.name = "Hull"
	mi.mesh = mesh
	root.add_child(mi)
	var foil := MeshInstance3D.new()
	foil.name = "Foil"
	foil.mesh = foil_mesh(wing_cm2, "wing")
	root.add_child(foil)
	return root


static func _wingb_board_material(bottom: bool) -> ShaderMaterial:
	var key := "wingbm_%s_%d" % ["bottom" if bottom else "deck", roundi(_vol_cur)]
	if bottom:
		return _paint_board_material("wingfoil", true, _wingb_bottom_mask, _wingb_bottom_over, key)
	return _paint_board_material("wingfoil", false, _wingb_deck_mask, _wingb_deck_over, key)


## Marbrure du carbone (taches de résine) : x = part de la couleur 2, y = nuance (1 = neutre).
static func _wingb_skin(sx: float, t: float, seed: int) -> Vector2:
	var p := Vector2(sx * 2.6, t * 4.5)
	var warp := _fbm(p * 0.8, seed)
	var n := _fbm(p * 2.2 + Vector2(warp * 2.0, warp * 1.2), seed + 7)
	return Vector2(smoothstep(0.48, 0.7, n) * 0.75, 1.0 + 0.18 * smoothstep(0.35, 0.2, n))


## Pont SKYWING (masque) : marbrure couleur 1 / couleur 2, BABOU et SKYWING au nez (encre),
## filet en biais (encre), poupe couleur 3 coupée en biais, rails un peu plus sombres.
static func _wingb_deck_mask() -> Image:
	var w := 256
	var h := 768
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var a := absf(sx)
			var sk := _wingb_skin(sx, t, 51)
			var shade := sk.y
			var blk := 0.0
			var tg := 0.9 + 0.035 * sx
			if t > tg:
				blk = 1.0
				shade = 1.0 - 0.2 * _fbm(Vector2(sx * 6.0, t * 20.0), 61) * 0.5
			var ink := 0.0
			if t > tg - 0.004 and t <= tg:
				ink = 1.0
			if sx > -0.6 and sx < 0.6 and t > 0.13 and t < 0.185:
				if block_text("BABOU", (sx + 0.6) / 1.2, 1.0 - (t - 0.13) / 0.055):
					ink = 1.0
			if sx > -0.42 and sx < 0.42 and t > 0.198 and t < 0.218:
				if block_text("SKYWING", (sx + 0.42) / 0.84, 1.0 - (t - 0.198) / 0.02):
					ink = 1.0
			if absf(t - 0.232 - 0.02 * sx) < 0.0012 and a < 0.55:
				ink = 1.0
			if a > 0.93:
				shade *= 0.82
			img.set_pixel(x, y, Color(sk.x, ink, clampf(shade - 0.5, 0.0, 1.0), blk))
	img.generate_mipmaps()
	return img


static func _wingb_deck_over() -> Image:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


## Carène SKYWING (masque) : même marbrure, poupe couleur 3, logement de poignée plus sombre,
## BABOU au nez (encre, lu depuis le dessous).
static func _wingb_bottom_mask() -> Image:
	var w := 256
	var h := 768
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var xm := sx * half_width_t(t)
			var sk := _wingb_skin(sx, t, 71)
			var shade := sk.y
			var blk := 1.0 if t > 0.93 - 0.03 * sx else 0.0
			if blk > 0.0:
				shade = 1.0
			if absf(xm) < 0.08 and absf(t - 0.5) * _len < 0.03:
				shade *= 0.45
			var ink := 0.0
			if sx > -0.5 and sx < 0.5 and t > 0.12 and t < 0.17:
				if block_text("BABOU", 1.0 - (sx + 0.5) / 1.0, 1.0 - (t - 0.12) / 0.05):
					ink = 1.0
			if absf(sx) > 0.95:
				shade *= 0.85
			img.set_pixel(x, y, Color(sk.x, ink, clampf(shade - 0.5, 0.0, 1.0), blk))
	img.generate_mipmaps()
	return img


## Calque fixe de la carène SKYWING : deux rails US noirs (32 cm, entraxe 9 cm).
static func _wingb_bottom_over() -> Image:
	var w := 256
	var h := 768
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := (float(y) + 0.5) / h
		var z := _z0 + t * _len
		for x in w:
			var sx := (float(x) + 0.5) / w * 2.0 - 1.0
			var xm := sx * half_width_t(t)
			if absf(absf(xm) - 0.045) < 0.006 and absf(z - WFOIL_Z) < 0.16:
				img.set_pixel(x, y, Color(0.02, 0.02, 0.025, 1.0))
			elif absf(absf(xm) - 0.045) < 0.009 and absf(z - WFOIL_Z) < 0.165:
				img.set_pixel(x, y, Color(0.12, 0.12, 0.13, 1.0))
	img.generate_mipmaps()
	return img
