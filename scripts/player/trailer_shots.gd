extends RefCounted
## Catalogue du mode trailer (trailer_mode.gd) : actions des riders, mouvements de caméra, rythmes, lieux,
## lumières et plans prêts à filmer. Ajouter un plan = ajouter une ligne ici.
##
## Repères de temps (secondes de jeu) d'une action : "deb", "tk" (décollage), "ap" (sommet), "ld" (réception), "fin".
## Sans saut, "ap" est le milieu de l'action, "tk" et "ld" tombent 1,2 s avant et après.
##
## ACTIONS : v = vitesse (m/s), pre / post = durée avant le décollage / après la réception, h = hauteur du saut (m),
##   fig = figure, autres = planchistes en plus : f, w = place (m devant, m au vent) ; rev = sur l'autre bord ;
##   h, fig, dt = son saut et son retard (s) ; sommet = il passe sous le sommet du saut (f, w comptés de là).
##   ondule = [degrés, période] : slalom ; jibe = empannage ; bateau = modèle posé sous le sommet.
##   Figures sur l'eau ("tk" = début, "ld" = fin, durée lue dans le jeu) : eau = figure freestyle (FreestyleContest.MOVES),
##   wing = figure de wing (WingMode.FIGS), vire = virement. lent = sans planing ; coque = foil posé sur l'eau ;
##   toe = commence en toeside. sp = sports qui ont cette figure (absent : tous).
## CAMERAS : clés dans l'ordre du temps, [repère, décalage (s), {valeurs}] ; une valeur absente garde celle d'avant.
##   az = angle autour du rider (0 devant, 90 au vent, -90 sous le vent, 180 derrière), d = distance,
##   ou f, w = place en mètres (devant, au vent) avec "xy": true ; y = hauteur sur l'eau ;
##   m = part de la hauteur du rider suivie ; k = 1 suit le rider, 0 reste sur place (au point b : "tk", "ap", "ld") ;
##   fov, roll ; ox, oy = place du rider dans l'image (-1..1) ; lh = hauteur visée sur lui.
##   cadre = angle qui sert à placer le décor derrière le rider. jeu = vue du jeu (numéro de CameraRig).
## RYTHMES : [repère, décalage, vitesse] ; 1 = temps réel, 0,2 = cinq fois plus lent.

const VOILE := ["windsurf", "windfoil"]
const WING := ["wingfoil"]

const ACTIONS := [
	{"id": "grand_saut", "nom": "Grand saut", "v": 13.0, "pre": 2.6, "post": 2.4, "h": 6.0, "fig": "droit"},
	{"id": "saut_geant", "nom": "Saut géant", "v": 14.5, "pre": 2.6, "post": 2.4, "h": 10.0, "fig": "droit"},
	{"id": "saut_vague", "nom": "Décollage sur la vague", "v": 12.0, "pre": 2.8, "post": 2.4, "h": 6.5, "fig": "droit", "crete": true},
	{"id": "table_top", "nom": "Table top", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.0, "fig": "table", "sp": VOILE},
	{"id": "no_footer", "nom": "No-footer, les deux pieds sortis", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.0, "fig": "pieds", "sp": VOILE},
	{"id": "one_footer", "nom": "One-footer, un pied sorti", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.0, "fig": "pied", "sp": VOILE},
	{"id": "tweak", "nom": "Tweak", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.0, "fig": "tweak", "sp": VOILE},
	{"id": "grab", "nom": "Grab", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.0, "fig": "table", "sp": WING},
	{"id": "backflip", "nom": "Backflip", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 7.5, "fig": "back"},
	{"id": "frontflip", "nom": "Frontflip", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 7.5, "fig": "front"},
	{"id": "double_back", "nom": "Double backflip", "v": 14.0, "pre": 2.4, "post": 2.2, "h": 11.0, "fig": "back2"},
	{"id": "double_front", "nom": "Double frontflip", "v": 14.0, "pre": 2.4, "post": 2.2, "h": 11.0, "fig": "front2"},
	{"id": "backloop", "nom": "Backloop", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 7.5, "fig": "bloop", "sp": WING},
	{"id": "frontloop", "nom": "Frontloop", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 7.5, "fig": "floop", "sp": WING},
	{"id": "helico", "nom": "Hélico 360", "v": 13.0, "pre": 2.4, "post": 2.2, "h": 6.5, "fig": "helico"},
	{"id": "double_helico", "nom": "Double hélico 720", "v": 14.0, "pre": 2.4, "post": 2.2, "h": 10.0, "fig": "helico2"},
	{"id": "dessus_rider", "nom": "Par-dessus un planchiste", "v": 13.5, "pre": 2.6, "post": 2.4, "h": 9.0, "fig": "droit",
		"autres": [{"sommet": true, "rev": true, "f": 0.0, "w": 0.0, "v": 9.0}]},
	{"id": "dessus_peloton", "nom": "Par-dessus le peloton", "v": 14.0, "pre": 2.8, "post": 2.4, "h": 9.5, "fig": "droit",
		"autres": [{"sommet": true, "rev": true, "f": 0.0, "w": 0.0, "v": 9.0}, {"sommet": true, "rev": true, "f": 7.5, "w": 2.5, "v": 9.0},
			{"sommet": true, "rev": true, "f": -7.5, "w": -2.5, "v": 9.0}]},
	{"id": "dessus_bateau", "nom": "Par-dessus un bateau", "v": 13.5, "pre": 2.6, "post": 2.4, "h": 7.5, "fig": "droit", "bateau": "deux_moteurs"},
	{"id": "synchro", "nom": "Trois sauts synchro", "v": 13.0, "pre": 2.6, "post": 2.4, "h": 6.5, "fig": "droit",
		"autres": [{"f": -3.5, "w": 7.0, "h": 6.5, "dt": 0.0}, {"f": -7.0, "w": 14.0, "h": 6.5, "dt": 0.0}]},
	{"id": "synchro_back", "nom": "Backflips synchro", "v": 13.0, "pre": 2.6, "post": 2.4, "h": 8.0, "fig": "back",
		"autres": [{"f": -2.5, "w": 8.0, "h": 8.0, "fig": "back", "dt": 0.0}]},
	{"id": "cascade", "nom": "Sauts en cascade", "v": 13.0, "pre": 2.6, "post": 3.6, "h": 6.0, "fig": "droit",
		"autres": [{"f": -5.0, "w": 5.5, "h": 6.5, "dt": 0.45}, {"f": -10.0, "w": -1.0, "h": 6.0, "dt": 0.9}, {"f": -15.0, "w": 5.0, "h": 7.0, "dt": 1.35}]},
	{"id": "croisement", "nom": "Croisement en l'air", "v": 12.5, "pre": 2.6, "post": 2.4, "h": 7.0, "fig": "droit",
		"autres": [{"sommet": true, "rev": true, "f": 0.0, "w": 6.5, "v": 12.5, "h": 8.5, "dt": 0.0}]},
	{"id": "vitesse", "nom": "Pleine vitesse", "v": 17.5, "pre": 3.5, "post": 3.5},
	{"id": "slalom_vagues", "nom": "Slalom au milieu des vagues", "v": 11.5, "pre": 4.0, "post": 4.0, "ondule": [20.0, 4.2]},
	{"id": "croisiere", "nom": "Longue glisse droite", "v": 11.0, "pre": 9.0, "post": 9.0, "decor": 7.5},
	{"id": "jibe", "nom": "Jibe lancé", "v": 12.5, "pre": 3.4, "post": 3.6, "jibe": true},
	{"id": "jibe_planant", "nom": "Jibe planant", "v": 7.6, "pre": 3.4, "post": 3.6, "jibe": true},
	{"id": "jibe_lent", "nom": "Jibe lent", "v": 3.2, "pre": 3.4, "post": 3.6, "jibe": true, "lent": true, "sp": ["windsurf"]},
	{"id": "virement", "nom": "Virement", "v": 9.0, "pre": 3.4, "post": 2.8, "vire": true},
	{"id": "spock", "nom": "Spock", "v": 11.5, "pre": 2.6, "post": 2.4, "eau": "spock", "sp": ["windsurf"]},
	{"id": "vulcan", "nom": "Vulcan", "v": 12.0, "pre": 2.6, "post": 2.4, "eau": "vulcan", "sp": ["windsurf"]},
	{"id": "culo", "nom": "Culo", "v": 11.5, "pre": 2.6, "post": 2.4, "eau": "culo", "sp": ["windsurf"]},
	{"id": "flaka", "nom": "Flaka", "v": 12.5, "pre": 2.6, "post": 2.4, "eau": "flaka", "sp": ["windsurf"]},
	{"id": "w_360", "nom": "360° en vol", "v": 9.0, "pre": 3.4, "post": 2.8, "wing": "fly360", "sp": WING},
	{"id": "w_duck_jibe", "nom": "Duck jibe", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "duck_jibe", "sp": WING},
	{"id": "w_duck_tack", "nom": "Duck tack", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "duck_tack", "sp": WING},
	{"id": "w_jibe_toe", "nom": "Jibe toeside", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "jibe_toe", "sp": WING},
	{"id": "w_tack_toe", "nom": "Tack to toeside", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "tack_toe", "sp": WING},
	{"id": "w_jibe_switch", "nom": "Jibe to switch", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "jibe_switch", "sp": WING},
	{"id": "w_wing360", "nom": "360° avec la wing", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "wing360", "sp": WING},
	{"id": "w_sans_mains", "nom": "360° sans les mains", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "nohands360", "sp": WING},
	{"id": "w_handle", "nom": "Handle pass", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "handle_pass", "sp": WING},
	{"id": "w_back360", "nom": "Backwinded 360°", "v": 9.0, "pre": 3.4, "post": 2.8, "wing": "back360", "sp": WING},
	{"id": "w_flaka", "nom": "Flaka", "v": 10.0, "pre": 3.4, "post": 2.8, "wing": "flaka", "sp": WING},
	{"id": "w_pieds", "nom": "Changement de pieds", "v": 9.5, "pre": 3.4, "post": 2.8, "wing": "feet", "sp": WING, "toe": true},
	{"id": "w_plat360", "nom": "360° à plat", "v": 2.6, "pre": 3.4, "post": 2.8, "wing": "flat360", "sp": WING, "coque": true},
	# surf = virages en haut de la vague [instant, m devant la crête, m après la cassure], voir trailer_surf.gd
	{"id": "surf_virages", "nom": "Surf : bottom turn et roller", "v": 11.0, "pre": 5.2, "post": 3.6, "sp": ["windsurf"], "surf": [[-6.6, 0.8, -3.0], [-3.1, 0.5, -1.5], [0.4, 0.45, -0.5], [3.9, 0.5, -1.0], [7.4, 1.0, -3.0]]},
	{"id": "surf_cutback", "nom": "Surf : grand cutback vers la mousse", "v": 11.0, "pre": 4.4, "post": 3.2, "sp": ["windsurf"], "surf": [[-5.6, 0.6, -2.0], [-1.9, 1.4, -11.0], [2.2, 0.45, 0.0], [5.8, 0.8, -3.0]]},
	{"id": "surf_aerien", "nom": "Surf : aérien sur la lèvre", "v": 11.0, "pre": 4.4, "post": 3.4, "h": 2.6, "fig": "tweak", "sp": ["windsurf"], "surf": [[-3.9, 0.6, -2.0], [0.35, -0.2, -1.0], [4.4, 0.6, -2.0], [8.0, 1.0, -3.0]]},
	{"id": "surf_creux", "nom": "Surf : calé sous la lèvre", "v": 11.0, "pre": 4.5, "post": 4.5, "sp": ["windsurf"], "surf": [], "surf_x": [[-8.0, 6.0], [-5.2, 2.0], [-3.4, 4.9], [-1.0, 3.9], [1.5, 4.5], [3.6, 3.8], [5.6, 7.0], [8.5, 2.0]],
		"surf_q": [[-8.0, -11.0], [-3.4, 1.0], [-1.0, 5.0], [1.5, 6.5], [3.6, 5.0], [5.6, -2.0], [8.5, -7.0]]},
	{"id": "peloton", "nom": "Peloton de course", "v": 14.0, "pre": 4.0, "post": 4.0,
		"autres": [{"f": -6.0, "w": 4.5}, {"f": -9.0, "w": -3.0}, {"f": -14.5, "w": 3.0}, {"f": -18.0, "w": -4.5}, {"f": -23.0, "w": 5.5}]},
	{"id": "coude_a_coude", "nom": "Coude à coude", "v": 14.5, "pre": 3.5, "post": 3.5, "autres": [{"f": -1.6, "w": 4.2, "dv": 0.35}]},
	{"id": "formation", "nom": "Vol en formation", "v": 11.5, "pre": 4.0, "post": 4.0, "ondule": [9.0, 7.0],
		"autres": [{"f": -4.5, "w": 5.0}, {"f": -4.5, "w": -5.0}, {"f": -9.0, "w": 10.0}, {"f": -9.0, "w": -10.0}]},
	{"id": "balade", "nom": "Balade à plusieurs", "v": 7.5, "pre": 5.0, "post": 5.0,
		"autres": [{"f": -14.0, "w": 9.0, "v": 7.2}, {"f": 15.0, "w": 16.0, "v": 7.8}, {"f": -32.0, "w": 24.0, "v": 7.0},
			{"f": 34.0, "w": 32.0, "v": 7.0, "rev": true}]},
	{"id": "croise", "nom": "Croisement au ras de l'eau", "v": 13.5, "pre": 3.5, "post": 3.5,
		"autres": [{"sommet": true, "rev": true, "f": 0.0, "w": 4.0, "v": 13.5}]},
	# --- plans spéciaux (clés en plus : voir trailer_special.gd)
	{"id": "zodiac_course", "nom": "Course contre un zodiac", "v": 15.5, "pre": 3.6, "post": 3.6,
		"zodiac": [{"f": 2.5, "w": -7.5, "dv": 1.0}], "autres": [{"f": -11.0, "w": 4.5, "dv": 0.3}]},
	{"id": "dauphin_entre", "nom": "Un dauphin saute entre deux riders", "v": 13.5, "pre": 3.0, "post": 3.0,
		"autres": [{"f": -1.5, "w": 8.0}, {"f": -14.0, "w": 2.0}, {"f": -19.0, "w": 10.0}],
		"dauphins": [{"t": 0.0, "f": 2.5, "w": 4.0, "saut": 7.4, "ang": 5.0}, {"t": -0.45, "f": -4.0, "w": 4.6, "saut": 6.6, "ang": -4.0, "taille": 0.7},
			{"t": 1.5, "f": -7.0, "w": 5.5, "saut": 8.4, "ang": 6.0}]},
	{"id": "chute_violente", "nom": "Chute violente", "v": 16.5, "pre": 2.2, "post": 2.2, "chute": {"t": 0.0, "k": "catapult"},
		"autres": [{"f": -12.0, "w": 6.0}, {"f": -19.0, "w": -6.0}]},
	{"id": "fuite", "nom": "Tout le monde fuit, lui y va", "v": 12.5, "pre": 4.0, "post": 4.0,
		"autres": [{"sommet": true, "rev": true, "f": 4.0, "w": 6.5, "v": 12.0}, {"sommet": true, "rev": true, "f": 17.0, "w": -7.0, "v": 12.6, "sport": "wingfoil"},
			{"sommet": true, "rev": true, "f": 29.0, "w": 11.0, "v": 12.2}, {"sommet": true, "rev": true, "f": 41.0, "w": -4.5, "v": 12.8, "sport": "windfoil"},
			{"sommet": true, "rev": true, "f": 52.0, "w": 7.0, "v": 12.4}, {"sommet": true, "rev": true, "f": 66.0, "w": -12.0, "v": 12.9}]},
	{"id": "bouee_dix", "nom": "Dix voiles virent à la bouée", "v": 11.0, "pre": 1.6, "post": 5.4, "jibe": true, "bouees": [[0.0, 5.0]],
		"autres": [{"f": -6.9, "w": 1.4, "jibe": true, "jt": 0.63}, {"f": -13.8, "w": -1.2, "jibe": true, "jt": 1.25}, {"f": -20.7, "w": 1.0, "jibe": true, "jt": 1.88},
			{"f": -27.6, "w": -1.6, "jibe": true, "jt": 2.51}, {"f": -34.5, "w": 0.6, "jibe": true, "jt": 3.14}, {"f": -41.4, "w": -0.8, "jibe": true, "jt": 3.76},
			{"f": -48.3, "w": 1.6, "jibe": true, "jt": 4.39}, {"f": -55.2, "w": -1.4, "jibe": true, "jt": 5.02}, {"f": -62.1, "w": 0.4, "jibe": true, "jt": 5.65}]},
	{"id": "saut_epave", "nom": "Par-dessus l'épave", "v": 15.0, "pre": 2.4, "post": 2.2, "h": 10.0, "fig": "droit", "ap_en": Vector2(-19.0, 3.0), "cap": 90.0,
		"autres": [{"f": -18.0, "w": 4.0, "h": 9.5, "dt": 1.2, "fig": "tweak"}]},
	{"id": "saut_jetee", "nom": "Par-dessus la jetée", "v": 13.0, "pre": 2.2, "post": 2.0, "h": 7.5, "fig": "back", "ap_en": Vector2(-420.0, 800.0), "cap": 240.0},
	{"id": "saut_eolienne", "nom": "Saut à côté de l'éolienne", "v": 14.5, "pre": 2.6, "post": 2.4, "h": 12.5, "fig": "table", "eolienne": [0, 9.0], "cap": 30.0,
		"autres": [{"f": -24.0, "w": 9.0}, {"f": -33.0, "w": 2.0}]},
	{"id": "saut_tidebull", "nom": "Grand saut du Tide Bull", "v": 13.5, "pre": 2.4, "post": 2.4, "h": 4.4, "fig": "tweak", "tk_en": Vector2(645.7, -489.9), "cap": 210.0},
	{"id": "signature", "nom": "Plan signature : le grand saut final", "v": 14.5, "pre": 1.2, "post": -0.78, "h": 13.0, "fig": "droit",
		"foudre": [["ap", 0.46, 0.26, 1.0, 0.0]]},
]

const CAMERAS := [
	{"id": "tour360", "nom": "Tour complet 360", "cadre": -60.0, "cles": [
		["deb", 0.0, {"az": -78.0, "d": 10.0, "y": 1.3, "m": 0.5, "fov": 42.0}], ["tk", 0.0, {"az": -60.0, "d": 9.0, "m": 0.85}],
		["ld", 0.0, {"az": 300.0, "d": 9.0}], ["fin", 0.0, {"az": 322.0, "d": 10.5, "m": 0.5}]]},
	{"id": "demi_tour", "nom": "Demi-tour autour du rider", "cadre": -90.0, "cles": [
		["deb", 0.0, {"az": -18.0, "d": 9.0, "y": 1.0, "m": 0.4, "fov": 44.0}], ["tk", 0.0, {"az": -28.0, "d": 8.0, "m": 0.7}],
		["ld", 0.0, {"az": -150.0, "d": 8.5}], ["fin", 0.0, {"az": -166.0, "d": 8.0, "m": 0.4}]]},
	{"id": "spirale", "nom": "Spirale qui monte", "cadre": -60.0, "cles": [
		["deb", 0.0, {"az": -50.0, "d": 7.0, "y": 0.7, "m": 0.3, "fov": 48.0}], ["tk", 0.0, {"az": -35.0, "m": 0.8}],
		["ld", 0.0, {"az": -235.0, "d": 11.0, "y": 5.0}], ["fin", 0.0, {"az": -262.0, "d": 15.0, "y": 8.0}]]},
	{"id": "dessous", "nom": "Passage sous le rider", "cadre": -12.0, "cles": [
		["deb", 0.0, {"xy": true, "k": 0.0, "b": "ap", "f": 11.0, "w": -3.4, "y": 0.9, "m": 0.0, "fov": 58.0, "lh": 1.0}],
		["tk", 0.0, {"f": 9.0, "w": -3.0}], ["ap", 0.0, {"f": 1.0, "w": -2.3, "y": 0.75, "fov": 52.0}],
		["ld", 0.0, {"f": -6.0, "w": -2.8, "fov": 56.0}], ["fin", 0.0, {"f": -8.0, "w": -3.2}]]},
	{"id": "franchir", "nom": "De côté, avec ce qu'il survole", "cadre": -78.0, "cles": [
		["deb", 0.0, {"az": -66.0, "d": 15.0, "y": 1.2, "m": 0.1, "fov": 40.0, "lh": 1.7}], ["tk", 0.0, {"az": -70.0, "fov": 46.0, "lh": 0.8}],
		["ap", 0.0, {"az": -80.0, "d": 16.5, "fov": 50.0, "lh": -2.6}], ["ld", 0.0, {"az": -90.0, "d": 15.0, "fov": 44.0, "lh": 1.2}],
		["fin", 0.0, {"az": -96.0, "d": 14.0, "fov": 38.0, "lh": 1.7}]]},
	{"id": "surplomb", "nom": "Par-dessus son épaule, vers l'eau", "cadre": -150.0, "cles": [
		["deb", 0.0, {"az": -160.0, "d": 10.0, "y": 1.6, "m": 0.3, "fov": 48.0, "lh": 1.6}], ["tk", 0.0, {"az": -152.0, "d": 10.0, "y": 2.6, "m": 0.9}],
		["ap", 0.0, {"az": -138.0, "d": 10.5, "y": 6.0, "m": 1.0, "fov": 58.0, "lh": -1.2}], ["ld", 0.0, {"az": -120.0, "d": 10.0, "y": 4.0, "m": 0.9, "lh": 1.0}],
		["fin", 0.0, {"az": -104.0, "d": 10.0, "y": 1.6, "m": 0.3, "fov": 46.0, "lh": 1.6}]]},
	{"id": "bullet", "nom": "Temps figé, caméra qui tourne", "cadre": -60.0, "ryt": "gel", "cles": [
		["deb", 0.0, {"az": -72.0, "d": 11.0, "y": 1.2, "m": 0.5, "fov": 40.0}], ["tk", 0.0, {"az": -62.0, "d": 9.5, "m": 0.9}],
		["ap", -0.14, {"az": -45.0, "d": 8.0}], ["ap", 0.14, {"az": 165.0, "d": 8.0}],
		["ld", 0.0, {"az": 190.0, "d": 9.0, "m": 0.7}], ["fin", 0.0, {"az": 196.0, "m": 0.4}]]},
	{"id": "lateral", "nom": "Travelling latéral", "cadre": -86.0, "cles": [
		["deb", 0.0, {"az": -74.0, "d": 12.5, "y": 1.1, "m": 0.35, "fov": 33.0, "ox": 0.18}], ["ap", 0.0, {"az": -86.0, "d": 11.0}],
		["fin", 0.0, {"az": -100.0, "d": 12.0, "ox": -0.12}]]},
	{"id": "profil", "nom": "De profil, rider immobile dans l'image", "cadre": -90.0, "cles": [
		["deb", 0.0, {"az": -90.0, "d": 15.0, "y": 1.7, "m": 0.0, "fov": 31.0, "lh": 2.1, "ox": -0.12}], ["fin", 0.0, {"az": -90.0}]]},
	{"id": "avant", "nom": "Travelling devant le rider", "cadre": -22.0, "cles": [
		["deb", 0.0, {"az": -26.0, "d": 11.0, "y": 0.8, "m": 0.25, "fov": 40.0, "ox": 0.1}], ["ap", 0.0, {"az": -20.0, "d": 8.5}],
		["fin", 0.0, {"az": -12.0, "d": 7.0}]]},
	{"id": "poursuite", "nom": "Poursuite au ras de l'eau", "cadre": 172.0, "cles": [
		["deb", 0.0, {"az": -166.0, "d": 9.0, "y": 0.75, "m": 0.3, "fov": 62.0}], ["tk", 0.0, {"d": 6.0, "az": -170.0}],
		["ap", 0.0, {"d": 6.5, "fov": 70.0}], ["fin", 0.0, {"d": 8.0, "az": -158.0, "fov": 62.0}]]},
	{"id": "ras_fixe", "nom": "Posée sur l'eau, il décolle devant", "cadre": -150.0, "cles": [
		["deb", 0.0, {"az": -28.0, "d": 7.5, "y": 0.45, "m": 0.0, "k": 0.0, "b": "tk", "fov": 50.0, "lh": 1.6}], ["tk", 0.0, {"fov": 54.0}],
		["ap", 0.0, {"fov": 46.0}], ["ld", 0.0, {"y": 2.4}], ["fin", 0.0, {"fov": 34.0, "y": 3.2}]]},
	{"id": "vers_camera", "nom": "Il fonce sur la caméra", "cadre": -4.0, "cles": [
		["deb", 0.0, {"xy": true, "k": 0.0, "b": "ld", "f": 10.0, "w": -2.2, "y": 0.6, "m": 0.0, "fov": 26.0, "lh": 1.5}],
		["ap", 0.0, {"fov": 36.0}], ["ld", 0.0, {"fov": 52.0}], ["fin", 0.0, {"fov": 56.0}]]},
	{"id": "reception", "nom": "Réception dans l'écume", "cadre": -35.0, "cles": [
		["deb", 0.0, {"az": -38.0, "d": 7.5, "y": 0.5, "m": 0.0, "k": 0.0, "b": "ld", "fov": 44.0, "lh": 1.4}], ["ld", 0.0, {"d": 6.5, "fov": 50.0}],
		["fin", 0.0, {"d": 7.0, "fov": 40.0}]]},
	{"id": "grue", "nom": "Grue, du ras de l'eau au ciel", "cadre": -50.0, "cles": [
		["deb", 0.0, {"az": -46.0, "d": 9.0, "y": 0.5, "m": 0.0, "fov": 46.0}], ["tk", 0.0, {"y": 0.8}],
		["ld", 0.0, {"az": -66.0, "y": 9.0, "d": 11.0}], ["fin", 0.0, {"y": 13.0, "d": 16.0, "az": -74.0}]]},
	{"id": "drone", "nom": "Drone qui plonge", "cadre": -120.0, "cles": [
		["deb", 0.0, {"az": -178.0, "d": 26.0, "y": 12.0, "m": 0.0, "fov": 46.0}], ["tk", 0.0, {"az": -150.0, "d": 15.0, "y": 8.0}],
		["ap", 0.0, {"az": -112.0, "d": 9.0, "y": 2.2, "m": 0.5}], ["fin", 0.0, {"az": -62.0, "d": 9.0, "y": 1.0, "m": 0.2}]]},
	{"id": "helico", "nom": "Hélicoptère", "cadre": 130.0, "cles": [
		["deb", 0.0, {"az": 150.0, "d": 34.0, "y": 9.0, "m": 0.2, "fov": 27.0}], ["fin", 0.0, {"az": 98.0, "d": 27.0, "y": 6.5}]]},
	{"id": "dessus", "nom": "Vue du dessus", "cadre": 180.0, "cles": [
		["deb", 0.0, {"az": 180.0, "d": 4.0, "y": 17.0, "m": 0.4, "fov": 42.0, "ox": 0.0}], ["ap", 0.0, {"y": 15.0}], ["fin", 0.0, {"y": 21.0}]]},
	{"id": "dolly_zoom", "nom": "Dolly zoom (effet vertigo)", "cadre": -64.0, "cles": [
		["deb", 0.0, {"az": -64.0, "d": 27.0, "y": 1.8, "m": 0.6, "fov": 15.0}], ["tk", 0.0, {"d": 25.0, "fov": 16.0}],
		["ld", 0.0, {"d": 6.3, "fov": 62.0}], ["fin", 0.0, {"d": 6.0, "fov": 64.0}]]},
	{"id": "tele", "nom": "Téléobjectif depuis un bateau", "cadre": -72.0, "cles": [
		["deb", 0.0, {"az": -72.0, "d": 62.0, "y": 1.9, "m": 0.0, "k": 0.0, "b": "ap", "fov": 9.5, "ox": 0.12, "lh": 1.9}], ["fin", 0.0, {"fov": 9.0, "ox": -0.08}]]},
	{"id": "tele_face", "nom": "Téléobjectif de face", "cadre": -8.0, "cles": [
		["deb", 0.0, {"xy": true, "f": 105.0, "w": -9.0, "y": 1.6, "m": 0.0, "k": 0.0, "b": "ap", "fov": 6.5, "lh": 1.9}], ["fin", 0.0, {"fov": 7.5}]]},
	{"id": "large", "nom": "Plan large au loin", "cadre": -84.0, "cles": [
		["deb", 0.0, {"az": -84.0, "d": 150.0, "y": 7.0, "m": 0.0, "k": 0.0, "b": "ap", "vise": 0.5, "fov": 17.0, "oy": -0.25, "lh": 3.0}],
		["fin", 0.0, {"az": -88.0, "fov": 15.5}]]},
	{"id": "decouverte", "nom": "Découverte du paysage", "cadre": -120.0, "cles": [
		["deb", 0.0, {"az": -128.0, "d": 17.0, "y": 1.2, "m": 0.0, "fov": 40.0, "oy": -0.2}], ["fin", 0.0, {"az": -112.0, "d": 62.0, "y": 24.0}]]},
	{"id": "nez", "nom": "Caméra au bout de la planche", "cadre": 0.0, "cles": [
		["deb", 0.0, {"xy": true, "f": 2.7, "w": -1.3, "y": 0.85, "m": 1.0, "fov": 72.0, "lh": 1.25, "ox": 0.1}], ["fin", 0.0, {"f": 2.5}]]},
	{"id": "gros_plan", "nom": "Gros plan sur le rider", "cadre": -50.0, "cles": [
		["deb", 0.0, {"az": -58.0, "d": 7.0, "y": 1.5, "m": 0.9, "fov": 21.0, "lh": 1.35}], ["fin", 0.0, {"az": -42.0, "d": 6.0}]]},
	# --- plans spéciaux
	{"id": "suivi_f1", "nom": "Suivi de course, tout le tour flou", "cadre": 82.0, "flou": 3.0, "cles": [
		["deb", 0.0, {"xy": true, "k": 0.0, "b": "ap", "f": 9.0, "w": 46.0, "y": 1.5, "m": 0.15, "fov": 9.5, "lh": 2.0, "ox": -0.22}],
		["ap", -1.3, {"fov": 7.0, "ox": 0.06}], ["ap", -0.5, {"fov": 3.6, "lh": 1.6, "ox": 0.0}], ["ap", 0.7, {"fov": 3.9, "lh": 1.7}],
		["ap", 1.3, {"fov": 7.5, "lh": 2.1, "ox": -0.1}], ["fin", 0.0, {"fov": 6.0, "ox": 0.18}]]},
	{"id": "tete", "nom": "Gros plan sur la tête", "cadre": 40.0, "flou": 2.6, "cles": [
		["deb", 0.0, {"az": 62.0, "d": 4.6, "y": 0.15, "yeux": 1.0, "tete": 1.0, "fov": 15.0, "ox": 0.16}], ["ap", -0.6, {"az": 50.0, "d": 4.0, "fov": 13.0}],
		["ap", 0.5, {"az": 24.0, "d": 3.4, "fov": 11.0, "ox": 0.1}], ["fin", 0.0, {"az": 16.0, "d": 3.5, "y": 0.05, "ox": -0.14}]]},
	{"id": "tete_travelling", "nom": "Travelling de tête en tête", "cadre": 60.0, "flou": 2.4, "cles": [
		["deb", 0.0, {"qui": 0.0, "az": 74.0, "d": 4.4, "y": 0.1, "yeux": 1.0, "tete": 1.0, "fov": 17.0, "ox": 0.1}], ["ap", -1.5, {"az": 60.0, "d": 3.9, "fov": 14.0}],
		["ap", -0.5, {"qui": 1.0, "az": 52.0}], ["ap", 1.0, {"az": 38.0, "fov": 12.5}], ["ap", 2.0, {"qui": 2.0, "az": 30.0, "fov": 14.0}],
		["fin", 0.0, {"az": 22.0, "ox": -0.1}]]},
	{"id": "mi_eau", "nom": "À moitié sous l'eau", "cadre": -60.0, "flou": 0.0, "cles": [
		["deb", 0.0, {"az": -38.0, "d": 3.7, "y": 0.0, "ras": 1.0, "m": 0.0, "fov": 72.0, "lh": 0.25}], ["ap", 0.0, {"az": -66.0, "d": 2.8, "y": -0.05}],
		["fin", 0.0, {"az": -104.0, "d": 3.2, "y": 0.02}]]},
	{"id": "hyper_loin", "nom": "D'hyper loin, minuscule dans la mer", "cadre": -78.0, "degage": [-77.0, 170.0, 16.0], "cles": [
		["deb", 0.0, {"az": -74.0, "d": 170.0, "y": 16.0, "m": 0.0, "k": 0.0, "b": "ap", "vise": 0.55, "fov": 17.0, "lh": 5.0, "ox": 0.28, "oy": -0.1}],
		["ap", 0.0, {"fov": 15.5, "ox": 0.05}], ["fin", 0.0, {"az": -79.0, "fov": 14.5, "ox": -0.22}]]},
	{"id": "plan_continu", "nom": "Des yeux du rider jusqu'au point au loin", "cadre": -72.0, "dlog": true, "degage": [-72.0, 170.0, 17.0], "cles": [
		["deb", 0.0, {"az": 180.0, "d": 0.03, "y": 0.15, "yeux": 1.0, "tete": 1.0, "avant": 1.0, "fov": 78.0}],
		["deb", 0.4, {"y": 0.2, "d": 0.06}], ["tk", -0.15, {"az": 180.0, "d": 0.09, "y": 0.24}], ["tk", 0.12, {"d": 0.5, "y": 0.5}], ["tk", 0.45, {"az": 172.0, "d": 3.2, "y": 0.9, "fov": 66.0, "avant": 0.25}],
		["ap", -0.6, {"az": 60.0, "d": 7.0, "y": -0.4, "avant": 0.0, "fov": 56.0}], ["ap", -0.1, {"az": -20.0, "d": 15.0, "y": -1.5, "fov": 46.0}],
		["ap", 0.35, {"az": -58.0, "d": 70.0, "y": 2.0, "fov": 38.0, "yeux": 0.6}], ["ap", 0.75, {"az": -72.0, "d": 165.0, "y": 17.0, "fov": 30.0, "yeux": 0.0, "tete": 0.4, "lh": 2.0}],
		["fin", 0.0, {"az": -76.0, "d": 180.0, "y": 17.5, "fov": 29.5}]]},
	{"id": "voile_sort", "nom": "La voile passe et cache l'image (fin de plan)", "cadre": -70.0, "masque": "sort", "cles": [
		["deb", 0.0, {"az": -58.0, "d": 9.0, "y": 1.2, "m": 0.4, "fov": 40.0, "ox": 0.1}], ["fin", 0.0, {"az": -84.0, "d": 5.5, "fov": 44.0}]]},
	{"id": "voile_entre", "nom": "La voile découvre l'image (début de plan)", "cadre": -70.0, "masque": "entre", "cles": [
		["deb", 0.0, {"az": -96.0, "d": 6.5, "y": 1.0, "m": 0.4, "fov": 44.0}], ["fin", 0.0, {"az": -64.0, "d": 11.0, "y": 1.6, "fov": 36.0}]]},
	{"id": "plonge", "nom": "La caméra plonge (fin de plan)", "cadre": -60.0, "masque": "plonge", "cles": [
		["deb", 0.0, {"az": -46.0, "d": 7.5, "y": 1.3, "ras": 1.0, "m": 0.0, "fov": 58.0, "lh": 1.4}], ["fin", -1.3, {"az": -62.0, "d": 4.6, "y": 0.35, "lh": 0.8}],
		["fin", -0.7, {"az": -70.0, "d": 4.0, "y": -0.5, "lh": 0.1}], ["fin", 0.0, {"az": -84.0, "d": 4.4, "y": -2.4, "lh": -0.5}]]},
	{"id": "ressort", "nom": "La caméra sort de l'eau (début de plan)", "cadre": -40.0, "masque": "ressort", "cles": [
		["deb", 0.0, {"az": -84.0, "d": 5.5, "y": -2.4, "ras": 1.0, "m": 0.0, "fov": 58.0, "lh": -0.3}], ["deb", 0.7, {"az": -66.0, "d": 6.5, "y": -0.5, "lh": 0.8}],
		["deb", 1.1, {"y": 0.5, "lh": 1.6}], ["fin", 0.0, {"az": -38.0, "d": 12.0, "y": 2.6, "fov": 48.0, "lh": 2.0}]]},
	{"id": "entre_deux", "nom": "De face, entre le héros et son voisin", "cadre": 8.0, "flou": 1.4, "cles": [
		["deb", 0.0, {"qui": 0.5, "az": 2.0, "d": 21.0, "y": 1.1, "m": 0.2, "fov": 30.0, "lh": 2.2}], ["ap", 0.0, {"az": 9.0, "d": 16.0, "y": 0.8, "fov": 34.0, "lh": 2.5}],
		["fin", 0.0, {"az": 15.0, "d": 13.0, "lh": 2.0}]]},
	{"id": "planche", "nom": "Fixée au nez de la planche, face au rider", "cadre": 0.0, "planche": true, "cles": [
		["deb", 0.0, {"xy": true, "f": 1.55, "w": 0.32, "y": 0.5, "fov": 88.0}], ["fin", 0.0, {"f": 1.5}]]},
	{"id": "bouee_tele", "nom": "Téléobjectif à la sortie de la bouée", "cadre": -108.0, "flou": 1.6, "cles": [
		["deb", 0.0, {"xy": true, "k": 0.0, "b": "ap", "f": 44.0, "w": -30.0, "y": 1.7, "m": 0.0, "vise": 0.35, "fov": 26.0, "lh": 3.2, "ox": 0.05}],
		["ap", 0.6, {"fov": 17.0}], ["fin", 0.0, {"fov": 21.0, "vise": 0.25}]]},
	{"id": "surf_eau", "nom": "Surf : photographe dans l'eau", "cadre": -16.0, "cles": [
		["deb", 0.0, {"az": 22.0, "d": 15.0, "y": 0.9, "m": 0.25, "fov": 46.0, "lh": 1.6, "ox": -0.1}], ["ap", 0.0, {"az": 10.0, "d": 11.0}],
		["fin", 0.0, {"az": -4.0, "d": 12.0}]]},
	{"id": "surf_epaule", "nom": "Surf : depuis l'épaule, face au creux", "cadre": -44.0, "cles": [
		["deb", 0.0, {"az": -28.0, "d": 17.0, "y": 2.4, "m": 0.3, "fov": 40.0, "lh": 1.4, "ox": 0.12}], ["fin", 0.0, {"az": -18.0, "d": 12.0, "y": 1.6}]]},
	{"id": "surf_drone", "nom": "Surf : drone devant la vague", "cadre": 50.0, "cles": [
		["deb", 0.0, {"az": 62.0, "d": 27.0, "y": 11.0, "m": 0.1, "fov": 42.0, "lh": 0.5}], ["fin", 0.0, {"az": 30.0, "d": 17.0, "y": 5.5}]]},
	{"id": "surf_plage", "nom": "Surf : téléobjectif depuis la plage", "cadre": 45.0, "cles": [
		["deb", 0.0, {"az": 48.0, "d": 95.0, "y": 5.0, "m": 0.1, "fov": 9.5, "lh": 1.5, "ox": -0.1}], ["fin", 0.0, {"az": 40.0, "d": 80.0, "fov": 10.0}]]},
	{"id": "surf_derriere", "nom": "Surf : poursuite dans la pente", "cadre": 165.0, "cles": [
		["deb", 0.0, {"az": 150.0, "d": 9.0, "y": 2.2, "m": 0.5, "fov": 62.0, "lh": 1.3}], ["fin", 0.0, {"az": 135.0, "d": 8.0}]]},
	# page Trailer
	{"id": "nuque", "nom": "Derrière lui, tout près", "cadre": 170.0, "cles": [
		["deb", 0.0, {"az": 164.0, "d": 3.6, "y": 1.95, "m": 0.9, "fov": 40.0, "lh": 1.75, "ox": -0.18}], ["fin", 0.0, {"az": 172.0, "d": 3.0}]]},
	{"id": "epaule", "nom": "Trois quarts dos", "cadre": 140.0, "cles": [
		["deb", 0.0, {"az": 148.0, "d": 6.5, "y": 1.7, "m": 0.9, "fov": 34.0, "lh": 1.45, "ox": -0.3}], ["fin", 0.0, {"az": 128.0, "d": 5.5}]]},
	{"id": "titre_large", "nom": "Il s'éloigne vers le titre", "cadre": 176.0, "cles": [
		["deb", 0.0, {"xy": true, "k": 0.0, "b": "ap", "f": -40.0, "w": -5.0, "y": 2.4, "m": 0.0, "vise": 0.0, "fov": 30.0, "lh": 2.0, "oy": -0.5}], ["fin", 0.0, {"f": -37.0}]]},
	{"id": "jeu_poursuite", "nom": "Vue du jeu", "cadre": 180.0, "jeu": 1, "cles": []},
	{"id": "jeu_pov", "nom": "Vue du rider (POV)", "cadre": 180.0, "jeu": 3, "cles": []},
]

const RYTHMES := [
	{"id": "normal", "nom": "Temps réel", "cles": [["deb", 0.0, 1.0]]},
	{"id": "ralenti", "nom": "Ralenti pendant le saut", "cles": [["tk", 0.0, 1.0], ["tk", 0.35, 0.33], ["ld", -0.25, 0.33], ["ld", 0.15, 1.0]]},
	{"id": "rampe", "nom": "Rampe sport (fonce, ralentit, repart)", "cles": [["deb", 0.0, 1.5], ["tk", -0.1, 1.5], ["tk", 0.3, 0.28], ["ld", -0.3, 0.28], ["ld", 0.1, 1.6], ["fin", 0.0, 1.5]]},
	{"id": "super", "nom": "Super ralenti", "cles": [["tk", 0.1, 1.0], ["ap", -0.4, 0.11], ["ap", 0.4, 0.11], ["ld", -0.1, 1.0]]},
	{"id": "gel", "nom": "Temps figé au sommet", "cles": [["tk", 0.0, 1.0], ["ap", -0.3, 0.5], ["ap", -0.07, 0.03], ["ap", 0.07, 0.03], ["ap", 0.3, 0.6], ["ld", 0.0, 1.0]]},
	{"id": "double", "nom": "Décollage et réception au ralenti", "cles": [["tk", -0.35, 1.0], ["tk", -0.1, 0.25], ["tk", 0.25, 0.25], ["ap", 0.0, 1.0], ["ld", -0.3, 0.25], ["ld", 0.3, 0.2], ["ld", 0.6, 1.0]]},
	{"id": "impact", "nom": "Ralenti à la réception", "cles": [["ld", -0.35, 1.0], ["ld", -0.1, 0.15], ["ld", 0.3, 0.15], ["ld", 0.7, 1.0]]},
	{"id": "tout", "nom": "Tout au ralenti", "cles": [["deb", 0.0, 0.4]]},
	{"id": "vite", "nom": "Accéléré", "cles": [["deb", 0.0, 1.7]]},
	{"id": "eclair", "nom": "Un éclair fige le saut en silhouette", "foudre": [["ap", -0.25, 0.5, 1.0, 1.0]], "cles": [
		["tk", 0.0, 1.0], ["ap", -0.16, 0.8], ["ap", -0.015, 0.03], ["ap", 0.005, 0.03], ["ap", 0.14, 0.9], ["ld", 0.0, 1.0]]},
]

## l = décor visé, dist = distance du rider au décor ; p = place imposée du rider ; mer = réglages de la mer.
const LIEUX := [
	{"id": "phare_rouge", "nom": "Phare rouge", "l": Vector2(1713.6, -598.4), "dist": 190.0},
	{"id": "phare_carre", "nom": "Phare carré", "l": Vector2(-1700.0, -544.0), "dist": 190.0},
	{"id": "phare_damier", "nom": "Phare à damier", "l": Vector2(108.8, -680.0), "dist": 190.0},
	{"id": "phare_pierre", "nom": "Phare de pierre", "l": Vector2(-986.0, -817.7), "dist": 190.0},
	{"id": "fort", "nom": "Le fort", "l": Vector2(571.2, -892.0), "dist": 210.0},
	{"id": "eoliennes", "nom": "Parc éolien", "l": Vector2(1275.0, -663.0), "dist": 260.0},
	{"id": "vagues", "nom": "Les déferlantes", "p": Vector2(-1564.0, 230.0), "mer": {"shore": true, "chop": 1.5, "surf": 4.0, "swell": 3.2}},
	{"id": "plage", "nom": "Grande plage", "l": Vector2(1030.0, 900.0), "dist": 330.0},
	{"id": "large", "nom": "Au large", "p": Vector2(-500.0, -1350.0)},
	{"id": "epave", "nom": "L'épave", "l": Vector2(-18.0, -5.0), "dist": 48.0},
	{"id": "jetee", "nom": "La jetée du port", "l": Vector2(-420.0, 800.0), "dist": 60.0},
	{"id": "tidebull", "nom": "Le parcours du Tide Bull", "l": Vector2(645.6, -489.7), "dist": 62.0},
	{"id": "base", "nom": "Base sous-marine", "l": Vector2(-1122.0, 512.0), "dist": 150.0},
]

## sol = soleil par rapport à l'image : 180 dans le dos de la caméra, 0 derrière le rider (contre-jour).
const LUMIERES := [
	{"id": "soleil", "nom": "Plein soleil", "h": 15.0, "el": 34.0, "sol": 130.0, "cover": 0.15, "kts": 20.0, "swell": 0.9},
	{"id": "contre", "nom": "Contre-jour", "h": 16.5, "el": 17.0, "sol": 24.0, "cover": 0.2, "kts": 20.0, "swell": 0.9},
	{"id": "doree", "nom": "Heure dorée", "h": 18.9, "el": 9.0, "sol": 62.0, "cover": 0.3, "kts": 18.0, "swell": 0.8},
	{"id": "coucher", "nom": "Soleil couchant derrière lui", "h": 19.6, "el": 5.0, "sol": 14.0, "cover": 0.35, "kts": 14.0, "swell": 0.6},
	{"id": "calme", "nom": "Matin calme", "h": 8.0, "el": 12.0, "sol": 70.0, "cover": 0.2, "kts": 11.0, "swell": 0.3},
	{"id": "gris", "nom": "Ciel gris, vent fort", "h": 14.0, "el": 35.0, "sol": 110.0, "cover": 0.85, "dark": 0.25, "kts": 27.0, "swell": 1.8},
	{"id": "tempete", "nom": "Tempête", "h": 14.0, "el": 32.0, "sol": 110.0, "cover": 0.97, "dark": 0.7, "rain": 0.55, "kts": 38.0, "swell": 3.4, "chop": 1.4},
	{"id": "aube", "nom": "Aube", "h": 6.7, "el": 4.0, "sol": 28.0, "cover": 0.22, "kts": 12.0, "swell": 0.5},
	{"id": "nuages", "nom": "Le ciel se couvre", "h": 14.0, "el": 34.0, "sol": 120.0, "cover": 0.72, "dark": 0.1, "kts": 24.0, "swell": 1.3},
	{"id": "nuit", "nom": "Nuit, phares allumés", "h": 20.6, "el": 20.0, "sol": 120.0, "cover": 0.4, "dark": 0.1, "nuit": 1.0, "kts": 18.0, "swell": 0.9},
	{"id": "storm", "nom": "Mode STORM, lames énormes", "storm": 1, "h": 14.0, "el": 30.0, "sol": 70.0, "cover": 1.0, "dark": 0.85, "rain": 0.6, "kts": 36.0, "swell": 2.2, "chop": 1.4},
	{"id": "tidebull", "nom": "Coup de vent du Tide Bull", "ambiance": "tidebull", "h": 15.0, "el": 15.0, "sol": 60.0, "cover": 0.81, "dark": 0.49, "rain": 0.2, "kts": 36.0, "swell": 4.2, "chop": 2.2},
	# le ciel change pendant le plan (part de la durée, 0..1) ; le vent et la houle restent ceux du début
	{"id": "journee", "nom": "Temps qui évolue", "kts": 20.0, "swell": 0.9, "cles": [
		[0.0, {"h": 6.6, "el": 3.0, "sol": 28.0, "cover": 0.2}], [0.25, {"h": 10.5, "el": 32.0, "sol": 80.0, "cover": 0.15}],
		[0.42, {"h": 13.5, "el": 42.0, "sol": 110.0, "cover": 0.55}], [0.58, {"h": 15.5, "el": 34.0, "sol": 125.0, "cover": 0.97, "dark": 0.7, "rain": 0.6}],
		[0.7, {"h": 18.0, "el": 16.0, "sol": 140.0, "cover": 0.85, "dark": 0.55, "rain": 0.3}],
		[0.86, {"h": 20.6, "el": 14.0, "sol": 150.0, "cover": 0.45, "dark": 0.15, "nuit": 0.85}], [1.0, {"h": 20.6, "el": 20.0, "sol": 150.0, "cover": 0.4, "dark": 0.1, "nuit": 1.0}]]},
	{"id": "orage_arrive", "nom": "L'orage arrive", "kts": 26.0, "swell": 1.6, "cles": [
		[0.0, {"h": 15.0, "el": 34.0, "sol": 120.0, "cover": 0.2}], [0.35, {"h": 15.3, "el": 32.0, "sol": 120.0, "cover": 0.45}],
		[1.0, {"h": 16.0, "el": 28.0, "sol": 120.0, "cover": 0.97, "dark": 0.75, "rain": 0.6}]]},
]
## Mer et vent communs des plans à raccorder, et les cinq temps proposés.
const RACCORD := "soleil"
const CINQ := ["aube", "soleil", "nuages", "tempete", "nuit"]

const PLANS := [
	{"nom": "Le temps qui évolue, de l'aube à la nuit", "act": "croisiere", "cam": "profil", "ryt": "normal", "lieu": "phare_rouge", "lum": "journee"},
	{"nom": "360 autour du saut", "act": "grand_saut", "cam": "tour360", "ryt": "rampe", "lieu": "phare_rouge", "lum": "soleil"},
	{"nom": "Sous le saut géant", "act": "saut_geant", "cam": "dessous", "ryt": "ralenti", "lieu": "phare_carre", "lum": "soleil"},
	{"nom": "Temps figé au sommet", "act": "table_top", "cam": "bullet", "ryt": "gel", "lieu": "phare_damier", "lum": "soleil"},
	{"nom": "Décollage sur la déferlante", "act": "saut_vague", "cam": "ras_fixe", "ryt": "ralenti", "lieu": "vagues", "lum": "soleil"},
	{"nom": "Réception dans l'écume", "act": "grand_saut", "cam": "reception", "ryt": "impact", "lieu": "fort", "lum": "contre"},
	{"nom": "Surf, bottom turn et roller", "act": "surf_virages", "cam": "surf_eau", "ryt": "normal", "lieu": "phare_pierre", "lum": "soleil"},
	{"nom": "Surf, grand cutback", "act": "surf_cutback", "cam": "surf_drone", "ryt": "normal", "lieu": "fort", "lum": "soleil"},
	{"nom": "Surf, aérien sur la lèvre", "act": "surf_aerien", "cam": "surf_epaule", "ryt": "ralenti", "lieu": "phare_carre", "lum": "soleil"},
	{"nom": "Surf, calé sous la lèvre", "act": "surf_creux", "cam": "surf_eau", "ryt": "tout", "lieu": "phare_pierre", "lum": "contre"},
	{"nom": "Surf, vu de la plage", "act": "surf_virages", "cam": "surf_plage", "ryt": "normal", "lieu": "phare_damier", "lum": "doree"},
	{"nom": "Backflip en contre-jour", "act": "backflip", "cam": "lateral", "ryt": "rampe", "lieu": "phare_pierre", "lum": "contre"},
	{"nom": "Par-dessus un planchiste", "act": "dessus_rider", "cam": "franchir", "ryt": "ralenti", "lieu": "phare_rouge", "lum": "soleil"},
	{"nom": "Par-dessus le peloton", "act": "dessus_peloton", "cam": "surplomb", "ryt": "ralenti", "lieu": "eoliennes", "lum": "soleil"},
	{"nom": "Par-dessus un bateau", "act": "dessus_bateau", "cam": "franchir", "ryt": "rampe", "lieu": "plage", "lum": "soleil"},
	{"nom": "Trois sauts synchro", "act": "synchro", "cam": "avant", "ryt": "ralenti", "lieu": "phare_carre", "lum": "doree", "kd": 1.7},
	{"nom": "Sauts en cascade", "act": "cascade", "cam": "tele", "ryt": "normal", "lieu": "phare_damier", "lum": "soleil"},
	{"nom": "Croisement en l'air", "act": "croisement", "cam": "spirale", "ryt": "ralenti", "lieu": "phare_rouge", "lum": "contre"},
	{"nom": "Hélico vu du dessus", "act": "helico", "cam": "dessus", "ryt": "ralenti", "lieu": "large", "lum": "soleil"},
	{"nom": "Pleine vitesse au ras de l'eau", "act": "vitesse", "cam": "poursuite", "ryt": "normal", "lieu": "phare_rouge", "lum": "soleil"},
	{"nom": "Il fonce sur la caméra", "act": "vitesse", "cam": "vers_camera", "ryt": "impact", "lieu": "fort", "lum": "contre"},
	{"nom": "Slalom dans les vagues", "act": "slalom_vagues", "cam": "drone", "ryt": "normal", "lieu": "vagues", "lum": "soleil"},
	{"nom": "Peloton de face", "act": "peloton", "cam": "tele_face", "ryt": "normal", "lieu": "eoliennes", "lum": "soleil"},
	{"nom": "Peloton vu d'hélicoptère", "act": "peloton", "cam": "helico", "ryt": "normal", "lieu": "fort", "lum": "soleil", "recul": 11.0, "kd": 1.25},
	{"nom": "Jibe lancé", "act": "jibe", "cam": "avant", "ryt": "normal", "lieu": "phare_pierre", "lum": "soleil"},
	{"nom": "Balade au loin, lever du jour", "act": "balade", "cam": "large", "ryt": "normal", "lieu": "phare_carre", "lum": "calme"},
	{"nom": "Le soleil se couche", "act": "balade", "cam": "decouverte", "ryt": "normal", "lieu": "phare_rouge", "lum": "coucher"},
	{"nom": "Windfoil en formation", "act": "formation", "cam": "helico", "ryt": "normal", "lieu": "phare_damier", "lum": "doree", "recul": 4.5, "sport": "windfoil"},
	{"nom": "Wingfoil, 360 autour du saut", "act": "grand_saut", "cam": "tour360", "ryt": "rampe", "lieu": "plage", "lum": "soleil", "sport": "wingfoil"},
	{"nom": "Flaka de tout près", "act": "flaka", "cam": "demi_tour", "ryt": "ralenti", "lieu": "phare_damier", "lum": "soleil", "kd": 0.85},
	{"nom": "Virement face au phare", "act": "virement", "cam": "avant", "ryt": "normal", "lieu": "phare_rouge", "lum": "doree"},
	{"nom": "Wingfoil, duck jibe", "act": "w_duck_jibe", "cam": "avant", "ryt": "ralenti", "lieu": "plage", "lum": "soleil", "sport": "wingfoil"},
	{"nom": "Seul dans la tempête", "act": "saut_geant", "cam": "tele", "ryt": "ralenti", "lieu": "large", "lum": "tempete"},
	{"nom": "Course contre un zodiac", "act": "zodiac_course", "cam": "suivi_f1", "ryt": "normal", "lieu": "fort", "lum": "soleil"},
	{"nom": "Un dauphin entre deux riders", "act": "dauphin_entre", "cam": "entre_deux", "ryt": "ralenti", "lieu": "phare_carre", "lum": "doree"},
	{"nom": "Chute vue de la planche", "act": "chute_violente", "cam": "planche", "ryt": "normal", "lieu": "phare_damier", "lum": "nuages"},
	{"nom": "Tout le monde fuit la tempête", "act": "fuite", "cam": "poursuite", "ryt": "normal", "lieu": "phare_rouge", "lum": "tempete"},
	{"nom": "Dix voiles à la bouée, contre-jour", "act": "bouee_dix", "cam": "bouee_tele", "ryt": "normal", "lieu": "phare_pierre", "lum": "contre"},
	{"nom": "Par-dessus l'épave", "act": "saut_epave", "cam": "franchir", "ryt": "ralenti", "lieu": "epave", "lum": "soleil", "kd": 1.5},
	{"nom": "Par-dessus la jetée", "act": "saut_jetee", "cam": "franchir", "ryt": "rampe", "lieu": "jetee", "lum": "doree", "kd": 1.1},
	{"nom": "Saut à côté de l'éolienne", "act": "saut_eolienne", "cam": "grue", "ryt": "ralenti", "lieu": "eoliennes", "lum": "nuages", "kd": 2.2},
	{"nom": "Grand saut du Tide Bull", "act": "saut_tidebull", "cam": "spirale", "ryt": "ralenti", "lieu": "tidebull", "lum": "tidebull", "kd": 1.3},
	{"nom": "Plan signature", "act": "signature", "cam": "plan_continu", "ryt": "normal", "lieu": "phare_rouge", "lum": "storm"},
	{"nom": "Gros plan sur la tête", "act": "coude_a_coude", "cam": "tete", "ryt": "normal", "lieu": "phare_damier", "lum": "soleil"},
	{"nom": "De tête en tête dans le peloton", "act": "peloton", "cam": "tete_travelling", "ryt": "normal", "lieu": "fort", "lum": "doree"},
	{"nom": "À moitié sous l'eau, foil et course", "act": "formation", "cam": "mi_eau", "ryt": "normal", "lieu": "base", "lum": "soleil", "sport": "windfoil"},
	{"nom": "Minuscule dans les lames", "act": "saut_geant", "cam": "hyper_loin", "ryt": "normal", "lieu": "phare_pierre", "lum": "storm"},
	{"nom": "Un éclair fige le saut", "act": "saut_geant", "cam": "lateral", "ryt": "eclair", "lieu": "large", "lum": "storm"},
	{"nom": "Transition : la voile cache", "act": "coude_a_coude", "cam": "voile_sort", "ryt": "normal", "lieu": "plage", "lum": "soleil"},
	{"nom": "Transition : la voile découvre", "act": "peloton", "cam": "voile_entre", "ryt": "normal", "lieu": "eoliennes", "lum": "contre"},
	{"nom": "Transition : plongée", "act": "vitesse", "cam": "plonge", "ryt": "normal", "lieu": "phare_carre", "lum": "soleil"},
	{"nom": "Transition : sortie dans la tempête", "act": "vitesse", "cam": "ressort", "ryt": "normal", "lieu": "phare_rouge", "lum": "storm"},
]

## « Toutes les figures » : l'ordre, et la caméra [caméra, rythme, distance] qui montre le mieux chacune.
const SAUTS := ["table_top", "one_footer", "no_footer", "tweak", "grab", "backflip", "frontflip", "double_back", "double_front",
		"backloop", "frontloop", "helico", "double_helico"]
const SUR_L_EAU := ["spock", "vulcan", "culo", "flaka", "jibe", "jibe_planant", "jibe_lent", "virement", "w_360", "w_duck_jibe", "w_duck_tack",
		"w_jibe_toe", "w_tack_toe", "w_jibe_switch", "w_wing360", "w_sans_mains", "w_handle", "w_back360", "w_flaka", "w_pieds", "w_plat360"]
const VUES_SAUT := [["lateral", "rampe", 1.0], ["tour360", "rampe", 1.0], ["avant", "ralenti", 1.0], ["dessous", "ralenti", 1.0]]
const VUES_EAU := [["demi_tour", "ralenti", 0.9], ["avant", "ralenti", 1.0], ["lateral", "ralenti", 0.9]]
const VUES_TOUR := [["avant", "normal", 1.0], ["demi_tour", "normal", 1.0]]      # virements et jibes : longs, en temps réel

static func pour(act: Dictionary, sport: String) -> bool:
	return not act.has("sp") or (act.sp as Array).has(sport)

static func suite(sport: String) -> Array:
	var out := []
	var lieux := ["phare_rouge", "phare_carre", "phare_damier", "phare_pierre", "fort"]
	for ids: Array in [SAUTS, SUR_L_EAU]:
		for id: String in ids:
			var a := by(ACTIONS, id)
			if not pour(a, sport):
				continue
			var vues: Array = VUES_SAUT if ids == SAUTS else (VUES_TOUR if a.has("jibe") or a.has("vire") else VUES_EAU)
			var v: Array = vues[out.size() % vues.size()]
			out.append({"nom": a.nom, "act": id, "cam": v[0], "ryt": v[1], "kd": v[2], "lieu": lieux[out.size() % lieux.size()], "lum": "soleil", "sport": sport})
	return out

static func by(list: Array, id: String) -> Dictionary:
	for e: Dictionary in list:
		if e.id == id:
			return e
	return list[0]
