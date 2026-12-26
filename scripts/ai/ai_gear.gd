class_name AiGear
extends RefCounted
## Choix du matériel d'un planchiste IA, comme sur la plage : il regarde le plan d'eau, se fait
## une idée du vent (souvent fausse : les conditions ont changé depuis qu'il a gréé, il se
## surestime ou se sous-estime), puis prend dans SON quiver la voile qui s'en approche.
## Résultat statistique : la plupart sont bien toilés, certains surtoilés (ils tombent en
## catapulte, choquent tout le temps), d'autres sous-toilés (ils pompent, déjaugent mal).
## Personne n'a le même matériel : planche, modèle et taille de voile, aileron, couleurs.

## Tailles de voile existantes chez les IA (m²). Le joueur a 5,8 / 6,8 / 7,8 / 8,4.
const SIZES := [3.3, 3.7, 4.0, 4.2, 4.5, 4.7, 5.0, 5.3, 5.8, 6.3, 6.8, 7.3, 7.8, 8.4, 9.0]  # petites voiles ajoutées (remi 20h57)
const FINS := [36.0, 40.0, 44.0, 48.0]
const SailDesign := preload("res://scripts/player/sail_design.gd")
const SailSizes := preload("res://scripts/core/sail_sizes.gd")
## Teintes de voile et de pont (multipliées sur les textures : couleurs franches mais pas fluo).
const SAIL_TINTS := [
	Color(1, 1, 1), Color(1.0, 0.86, 0.55), Color(0.62, 0.86, 1.0), Color(1.0, 0.66, 0.62),
	Color(0.72, 1.0, 0.74), Color(0.86, 0.74, 1.0), Color(1.0, 0.95, 0.4), Color(0.55, 0.72, 0.95),
	Color(1.0, 0.78, 0.9), Color(0.8, 0.95, 0.95), Color(0.95, 0.6, 0.35), Color(0.7, 0.7, 0.75),
]
const DECK_TINTS := [
	Color(1, 1, 1), Color(0.55, 0.75, 1.0), Color(1.0, 0.55, 0.45), Color(0.55, 0.9, 0.6),
	Color(0.35, 0.35, 0.4), Color(1.0, 0.85, 0.35), Color(0.8, 0.55, 1.0), Color(0.95, 0.95, 0.9),
]

## Voile « idéale » pour un poids et un vent (même règle que l'écran Matériel, SetupPanel.advised_sail).
static func ideal_m2(kg: float, kts: float) -> float:
	return clampf(kg / 70.0 * 451.0 / pow(maxf(kts, 6.0), 1.42), 3.3, 9.5)

## Tirage gaussien (Box-Muller).
static func gauss(rng: RandomNumberGenerator, mu: float, sigma: float) -> float:
	return rng.randfn(mu, sigma)

## Choisit le matériel d'une IA.
##  wind_kts : vent moyen réel ; style : "speed" | "jump" | "wave" | "free" | "race" ;
##  skill 0..1 (plus il est bon, mieux il lit le plan d'eau) ; used : combinaisons déjà prises.
static func choose(rng: RandomNumberGenerator, wind_kts: float, style: String, skill: float, used: Dictionary) -> Dictionary:
	var kg := 70.0  # même poids pour tous (remi 20h36)
	rng.randfn(76.0, 9.0)  # tirage gardé : la suite aléatoire des autres choix ne change pas
	# lecture du vent : erreur de jugement (rafales, vent qui a forci ou molli depuis le gréement)
	var read_err := rng.randfn(0.0, lerpf(0.24, 0.08, skill))
	# biais personnel : certains se surestiment (grande voile), d'autres se sous-estiment
	var ego := rng.randfn(0.0, 0.12)
	# les wave et freestyle prennent volontiers plus petit (maniabilité), les speed plus grand
	var style_k := {"speed": 1.08, "race": 1.05, "foil": 0.86, "free": 1.0, "jump": 0.9, "wave": 0.84}.get(style, 1.0) as float
	var seen_kts := wind_kts * exp(read_err)
	var want := ideal_m2(kg, seen_kts) * style_k * (1.0 + ego)
	# quiver personnel : 3 ou 4 voiles espacées autour de sa taille « habituelle » (pas
	# forcément celle qu'il faudrait aujourd'hui)
	var usual := ideal_m2(kg, wind_kts) * style_k * exp(rng.randfn(0.0, 0.18))
	var ci := 0
	for k in SIZES.size():
		if absf(float(SIZES[k]) - usual) < absf(float(SIZES[ci]) - usual):
			ci = k
	var step := rng.randi_range(1, 2)
	var quiver: Array = []
	var lo := -1 if rng.randf() < 0.7 else -2
	for i in range(lo, lo + rng.randi_range(3, 4)):
		var k := clampi(ci + i * step, 0, SIZES.size() - 1)
		if not quiver.has(SIZES[k]):
			quiver.append(SIZES[k])
	var best: float = quiver[0]
	for q in quiver:
		if absf(float(q) - want) < absf(best - want):
			best = float(q)
	# planche selon le style (remi 13 déc.) : slalom pour la vitesse, freeride pour la balade,
	# vague pour les sauts et les vagues ; volume autour de l'habituel, plus gros en petit vent
	var rb := rng.randf()
	var board := "rocket"
	if style == "speed" or style == "race" or style == "foil":
		board = "slalom" if rb < 0.75 else "rocket"
	elif style == "wave" or style == "jump":
		board = "wave" if rb < 0.7 else "rocket"
	else:
		board = "rocket" if rb < 0.6 else ("slalom" if rb < 0.85 else "wave")
	var vols: Array = Gear.BOARD_VOLUMES[board]
	var vi := vols.find(Gear.default_volume(board))
	vi += rng.randi_range(-1, 1) + (1 if wind_kts < 16.0 else 0) - (1 if wind_kts > 26.0 else 0)
	var board_l: float = float(vols[clampi(vi, 0, vols.size() - 1)])
	var sail := "slalom"
	var r := rng.randf()
	if style == "foil":
		sail = "foil" if r < 0.7 else ("race" if r < 0.85 else "rafale")   # voile de windfoil pour la plupart
	elif style == "speed" or style == "race":
		sail = "race" if r < 0.55 else ("rafale" if r < 0.85 else "slalom")
	elif style == "free":
		sail = "slalom" if r < 0.6 else ("race" if r < 0.85 else "rafale")
	elif style == "wave":
		sail = "wave" if r < 0.8 else "slalom"
	else:
		sail = "slalom" if r < 0.85 else "race"
	# modèle et taille cohérents : trop de vent pour la plus petite voile du modèle, il sort sa voile
	# de vague (de foil en windfoil) ; trop peu de vent pour une voile de vague, il prend sa freeride
	if best < float(SailSizes.RANGE[sail][0]) - (1.2 if style in ["speed", "race"] else 0.6):
		sail = "foil" if style == "foil" else "wave"
	elif sail == "wave" and not SailSizes.fits("wave", best):
		sail = "slalom"
	best = SailSizes.clamp_to(sail, best)
	# aileron proportionné à la voile (plus une part de goût)
	var fin_want := 26.0 + best * 2.6 + rng.randfn(0.0, 2.5)
	var fin: float = FINS[0]
	for f in FINS:
		if absf(float(f) - fin_want) < absf(fin - fin_want):
			fin = float(f)
	var outhaul := clampf(0.35 + (wind_kts - 15.0) / 25.0 + rng.randfn(0.0, 0.15), 0.05, 0.95)
	var mast := clampf(0.5 + rng.randfn(0.0, 0.18) + (0.1 if style == "speed" else 0.0), 0.05, 0.95)
	# couleurs : jamais deux fois le même ensemble
	var si := rng.randi_range(0, SAIL_TINTS.size() - 1)
	var di := rng.randi_range(0, DECK_TINTS.size() - 1)
	for _t in 40:
		var key := "%s|%s|%.1f|%d|%d" % [board, sail, best, si, di]
		if not used.has(key):
			used[key] = true
			break
		si = (si + 1) % SAIL_TINTS.size()
		if _t % SAIL_TINTS.size() == SAIL_TINTS.size() - 1:
			di = (di + 1) % DECK_TINTS.size()
	var ideal := ideal_m2(kg, wind_kts) * style_k
	# Foil Race (16 déc.) : windfoil BABOU SKYFISH pour tout le monde, aile avant selon le vent
	# (grande dans le petit temps pour décoller, petite dans la brise pour rester contrôlable)
	var foil_cm2 := 0.0
	if style == "foil":
		board = "foil"
		board_l = 145.0 if wind_kts < 14.0 else 135.0
		var fi := 0 if wind_kts > 25.0 else (1 if wind_kts > 19.0 else (2 if wind_kts > 14.0 else 3))
		if skill < 0.4 and fi < 3 and rng.randf() < 0.5:
			fi += 1      # les moins bons prennent plus grand (décollent plus tôt, moins vite)
		foil_cm2 = float(Gear.FOIL_SIZES[fi])
	# décor de voile procédural propre à chaque IA (tirage à part : la suite aléatoire des
	# autres choix ne change pas)
	var drng := RandomNumberGenerator.new()
	drng.seed = hash("%s|%s|%.1f|%d|%d|%d" % [board, sail, best, si, di, used.size()])
	var design := SailDesign.random_ai(drng)
	return {
		"sail_m2": best,
		"outhaul": outhaul,
		"fin_cm": fin,
		"mast_foot": mast,
		"board_model": board,
		"board_l": board_l,
		"sail_model": sail,
		"rider_kg": kg,
		"foil_cm2": foil_cm2 if foil_cm2 > 0.0 else Gear.FOIL_DEFAULT,
		"sail_tint": SAIL_TINTS[si],
		"sail_design": design,
		"deck_tint": DECK_TINTS[di],
		# > 0 : surtoilé, < 0 : sous-toilé (pour le comportement et les tests)
		"over": (best - ideal) / ideal,
	}
