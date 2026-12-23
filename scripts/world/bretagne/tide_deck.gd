extends RefCounted
## Rampes TIDE BULL vues comme une surface d'eau : lu par WaveField.sample (donc sans aucune
## dependance, pour ne pas creer de boucle de chargement). tide_bull_parcours.gd remplit `deck`
## quand le joueur est engage sur une rampe ; sinon null, et rien ne coute.

const TOE := -0.45            # le nez de la rampe trempe (m)
const RAMP_EXP := 2.0         # courbure : plate au pied, raide a la levre

static var deck = null
static var mute := false      # lectures de la mer par le parcours lui-meme

## Hauteur du pont au-dessus de la flottaison ; u = distance depuis le pied (0..L).
static func prof(u: float, L: float, H: float) -> float:
	return TOE + (H - TOE) * pow(clampf(u / L, 0.0, 1.0), RAMP_EXP)

## Pente (dy/du).
static func slope(u: float, L: float, H: float) -> float:
	return (H - TOE) * RAMP_EXP / L * pow(clampf(u / L, 0.001, 1.0), RAMP_EXP - 1.0)

## Altitude du pont : flottaison lissee + assiette + profil.
static func deck_y(b: Dictionary, u: float, v: float) -> float:
	return float(b.h) + float(b.su) * (u - float(b.L) * 0.5) + float(b.sv) * v + prof(u, b.L, b.H)

## ws = (hauteur, dh/dx, dh/dz, crete) de la mer ; rend la plus haute des deux surfaces.
static func lift(x: float, z: float, ws: Vector4) -> Vector4:
	if deck == null or mute:
		return ws
	var b: Dictionary = deck
	var q := Vector2(x, z) - (b.c as Vector2)
	var along := q.dot(b.d)
	var u := float(b.L) + along
	if u < 0.0 or along > 0.0 or absf(q.dot(b.r)) > float(b.W) * 0.5 + 0.35:
		return ws
	var y := deck_y(b, u, q.dot(b.r))
	if y <= ws.x:
		return ws
	var s := slope(u, b.L, b.H) + float(b.su)
	var g: Vector2 = (b.d as Vector2) * s + (b.r as Vector2) * float(b.sv)
	return Vector4(y, g.x, g.y, 0.0)
