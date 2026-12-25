extends RefCounted
## Réglages du jibe choisis par le joueur (Réglages fins, groupe JIBE) : 5 clés de Settings, de 0 à 1.
## 0,5 = jibe par défaut (même physique que le jibe d'origine, gréement plus près du rider). Chaque
## réglage a un gain et un prix (sauf la vitesse de passage et le cap de sortie, affaire de style).
## Les IA restent à 0,5.
## Script sans class_name : à charger par preload (comme wallet.gd).

const KEYS := ["jibe_edge", "jibe_open", "jibe_rig", "jibe_flip", "jibe_exit"]

const SA_FLAT := 0.45       # wishbone dans la courbe (rad), voile couchée
const TILT_IN := 0.42       # gréement couché vers l'intérieur du virage (rad)
const RAKE_IN := -0.12      # ... et vers l'avant
const EXIT_DEG := 15.0      # amplitude du cap de sortie de part et d'autre du cap d'origine
const HEEL := 0.5             # gîte typique de la planche en pleine courbe (rad), mesurée en jeu

## Valeur symétrique : 1 - amp à 0, 1 à 0,5, 1 + amp à 1.
static func around(x: float, amp: float) -> float:
	return 1.0 + (clampf(x, 0.0, 1.0) - 0.5) * 2.0 * amp

# Angle de la planche : plus sur la tranche = virage plus serré (donc plus de vitesse perdue)
static func heel_mult(edge: float) -> float:
	return around(edge, 0.35)

static func turn_mult(edge: float) -> float:
	return around(edge, 0.2)

# Ouverture : wishbone vu dans la courbe, écoute physique, tolérance du flip, vitesse perdue
static func sheet_angle(open: float) -> float:
	return SA_FLAT + (clampf(open, 0.0, 1.0) - 0.5) * 0.5

static func sheet_target(open: float) -> float:
	return 0.3 - (clampf(open, 0.0, 1.0) - 0.5) * 0.24

static func flip_tol_mult(open: float) -> float:
	return around(open, 0.25)

static func loss_mult(open: float) -> float:
	return around(open, 0.3)

# Position : couchée = la planche tient un virage plus serré sans freiner ; redressée = relance
static func rig_mult(rig: float) -> float:
	return around(rig, 0.4)

static func grip_mult(rig: float) -> float:
	return around(rig, 0.12)

static func kick_mult(rig: float) -> float:
	return around(1.0 - clampf(rig, 0.0, 1.0), 0.3)

# Passage de la voile : multiplie la vitesse de rotation autour du mât
static func flip_rate_mult(flip: float) -> float:
	return pow(1.5, (clampf(flip, 0.0, 1.0) - 0.5) * 2.0)

# Cap de sortie : décalage de l'angle au vent (degrés), positif = plus vent arrière
static func exit_offset(ex: float) -> float:
	return (clampf(ex, 0.0, 1.0) - 0.5) * 2.0 * EXIT_DEG

## Pose de la planche et du gréement en pleine courbe (radians), pour un aperçu dans un menu.
static func pose(edge: float, open: float, rig: float) -> Dictionary:
	return {"heel": HEEL * heel_mult(edge), "sheet": sheet_angle(open),
		"tilt": TILT_IN * rig_mult(rig), "rake": RAKE_IN * rig_mult(rig)}

## Valeur lisible d'un réglage, pour l'interface.
static func value_text(key: String, x: float) -> String:
	match key:
		"jibe_edge":
			return "%d°" % roundi(rad_to_deg(HEEL * heel_mult(x)))
		"jibe_flip":
			return "x %.2f" % flip_rate_mult(x)
		"jibe_exit":
			var d := roundi(exit_offset(x))
			return "0°" if d == 0 else "%+d°" % d
	return "%d %%" % roundi(x * 100.0)
