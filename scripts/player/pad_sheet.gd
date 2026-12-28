extends RefCounted
## Écoute à la manette (windsurf, windfoil et wingfoil) : la gâchette droite EST l'écoute. Sa course donne
## directement la position de la voile (relâchée = choquée, à fond = bordée), comme un accélérateur. La gâchette
## gauche choque par-dessus, puis met la voile à contre pour freiner.
## Réglages > Commandes > Gâchettes : « Progressives » garde l'ancienne façon (l'appui donne la vitesse de l'écoute).
##
## Le meilleur réglage est vers 73 % de la course (incidence de la voile, _sail dans windsurfer.gd), pas en butée.

const Pad := preload("res://scripts/core/pad.gd")

const IN_RATE := 2.2         # course d'écoute par seconde en bordant : une vraie traction, pas un interrupteur
const OUT_RATE := 3.2        # en choquant : on ouvre les mains, ça part plus vite
const FOLLOW := 14.0         # suivi doux près de la position demandée
const FULL := 0.94           # gâchette vraiment écrasée = le joueur borde volontairement (risque de catapulte)

var ease_k := 0.0            # ce que le rider choque tout seul dans la surcharge (part de la course)

static func active(w: Windsurfer) -> bool:
	return w.pad_dev() >= 0 and Settings.pad_trigger != "progressive" and Pad.analog("border")

## Équivalent de « border moins choquer » pour le reste de la physique (freinage, catapulte, réflexe).
static func intent(d: int) -> float:
	var lt := Pad.strength("deborder", d)
	if lt > 0.1:
		return -lt
	return 1.0 if Pad.strength("border", d) >= FULL else 0.0

func move(w: Windsurfer, dt: float) -> void:
	var d := w.pad_dev()
	# surchargé, le rider choque un peu tout seul ; gâchette écrasée, il ne lâche que dans la vraie surcharge
	var lim := 1.4 if intent(d) > 0.0 else 1.1
	ease_k = clampf(ease_k + clampf((w.force_ratio - lim) * 1.2, -0.5, 1.2) * dt, 0.0, 1.0)
	if w.state == Windsurfer.S.JIBE:
		return   # le jibe choque et reborde lui-même ; la gâchette reprend la main à la sortie
	var t := Pad.strength("border", d) * (1.0 - Pad.strength("deborder", d)) - ease_k
	if w.stamina <= 0.0:
		t = minf(t, 0.2)
	t = clampf(t, 0.0, w.sheet_max)
	var s := lerpf(w.sheet, t, 1.0 - exp(-FOLLOW * dt))
	w.sheet = clampf(s, w.sheet - OUT_RATE * dt, w.sheet + IN_RATE * dt)
