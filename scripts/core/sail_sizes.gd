extends RefCounted
## Gamme de tailles de chaque modèle de voile (m²), comme chez les voileries (remi 25 déc.) :
## pas de slalom ni de freeride en 3,3 ou 4,5 ; les petites surfaces sont des voiles de vague.
## Pas de class_name : const SailSizes = preload("res://scripts/core/sail_sizes.gd").

## Modèle -> [plus petite, plus grande].
const RANGE := {
	"slalom": [5.3, 8.4],    # SHOTSAIL FREERIDE
	"rafale": [5.8, 9.0],    # SHOTSAIL SLALOM CAM
	"race": [5.8, 9.0],      # SHOTSAIL RACE CAM
	"foil": [4.5, 7.8],      # SHOTSAIL FOIL RACE
	"wave": [3.3, 5.8],      # SHOT WAVE
}


static func fits(model: String, m2: float) -> bool:
	return absf(clamp_to(model, m2) - m2) < 0.05


## Surface ramenée dans la gamme du modèle (modèle inconnu : inchangée).
static func clamp_to(model: String, m2: float) -> float:
	var r: Array = RANGE.get(model, [])
	return m2 if r.is_empty() else clampf(m2, float(r[0]), float(r[1]))


## Taille de la liste la plus proche de want, dans la gamme du modèle.
static func nearest(model: String, want: float, sizes: Array) -> float:
	var best := -1.0
	for x in sizes:
		if fits(model, float(x)) and (best < 0.0 or absf(float(x) - want) < absf(best - want)):
			best = float(x)
	return best if best > 0.0 else clamp_to(model, want)
