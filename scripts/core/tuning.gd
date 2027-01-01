extends RefCounted
## Réglages faits à la main dans le mode réglage (F4 ou pause > Mode réglage) :
## caméra de chaque vue (poursuite, rapprochée, POV) et décalages de la pose du planchiste.
## Les valeurs par défaut sont celles du code ; ce qui est réglé en jeu est enregistré dans
## res://data/reglages.json (lancé depuis l'éditeur Godot : le fichier est dans le projet, donc
## versionné et repris tel quel) et dans user://reglages.json (jeu exporté). Export lisible :
## res://data/reglages_export.txt + presse-papiers.
## Script sans class_name : à charger par preload (comme wallet.gd).

const RES_PATH := "res://data/reglages.json"
const USER_PATH := "user://reglages.json"
const EXPORT_RES := "res://data/reglages_export.txt"
const EXPORT_USER := "user://reglages_export.txt"

## Vues réglables : id de camera_rig.mode -> nom affiché.
const VIEWS := [[0, "POURSUITE"], [1, "RAPPROCHÉE"], [4, "POV"]]

## Paramètres caméra : [clé, libellé, min, max, pas, unité]. Les angles sont en degrés.
const CAM_PARAMS_3P := [
	["__", "Position", 0, 0, 0, ""],
	["dist", "Distance derrière", 0.5, 20.0, 0.05, "m"],
	["height", "Hauteur", -3.0, 8.0, 0.05, "m"],
	["side", "Décalage au vent", -6.0, 6.0, 0.05, "m"],
	["target_h", "Hauteur du point suivi", 0.0, 4.0, 0.05, "m"],
	["min_water", "Hauteur mini sur l'eau", 0.1, 3.0, 0.05, "m"],
	["__", "Vitesse et planing", 0, 0, 0, ""],
	["dist_speed", "Recul avec la vitesse", -3.0, 5.0, 0.05, "m"],
	["height_speed", "Montée avec la vitesse", -2.0, 3.0, 0.05, "m"],
	["dist_planing", "Rapprochement au planing", -3.0, 4.0, 0.05, "m"],
	["height_planing", "Descente au planing", -2.0, 3.0, 0.05, "m"],
	["acc_back", "Recul à l'accélération", 0.0, 3.0, 0.05, "x"],
	["__", "Saut et waterstart", 0, 0, 0, ""],
	["air_dist", "Recul en saut", 0.0, 10.0, 0.1, "m"],
	["air_h", "Montée en saut", 0.0, 8.0, 0.1, "m"],
	["far_dist", "Recul à l'eau / waterstart", 0.0, 10.0, 0.1, "m"],
	["far_h", "Montée à l'eau / waterstart", 0.0, 6.0, 0.1, "m"],
	["__", "Regard", 0, 0, 0, ""],
	["look_dist", "Point visé devant", 0.0, 40.0, 0.5, "m"],
	["look_dist_speed", "Point visé + vitesse", -10.0, 30.0, 0.5, "m"],
	["look_h", "Hauteur du point visé", -5.0, 5.0, 0.05, "m"],
	["look_side", "Point visé au vent", -6.0, 6.0, 0.05, "m"],
	["pitch", "Inclinaison (haut/bas)", -45.0, 45.0, 0.5, "°"],
	["yaw", "Rotation (vers le vent)", -60.0, 60.0, 0.5, "°"],
	["roll", "Roulis fixe", -30.0, 30.0, 0.5, "°"],
	["__", "Objectif", 0, 0, 0, ""],
	["fov", "FOV à l'arrêt", 20.0, 120.0, 0.5, "°"],
	["fov_speed", "FOV + vitesse", -20.0, 40.0, 0.5, "°"],
	["fov_planing", "FOV + planing", -20.0, 50.0, 0.5, "°"],
	["surge_fov", "FOV coup d'accélérateur", 0.0, 30.0, 0.5, "°"],
	["__", "Lissages et effets", 0, 0, 0, ""],
	["follow", "Suivi de la position", 0.3, 20.0, 0.1, "/s"],
	["yaw_smooth", "Suivi du cap", 0.2, 10.0, 0.1, "/s"],
	["side_smooth", "Bascule de côté", 0.2, 10.0, 0.1, "/s"],
	["look_smooth", "Suivi du regard", 0.3, 20.0, 0.1, "/s"],
	["fov_smooth", "Lissage du FOV", 0.3, 20.0, 0.1, "/s"],
	["turn_lag", "Retard en virage", 0.0, 5.0, 0.05, "x"],
	["lag_side", "Décalage en virage", 0.0, 3.0, 0.05, "x"],
	["bank", "Roulis en virage", 0.0, 4.0, 0.05, "x"],
	["shake", "Tremblement", 0.0, 3.0, 0.05, "x"],
	["land_shake", "Secousse à l'atterrissage", 0.0, 3.0, 0.05, "x"],
]
const CAM_PARAMS_POV := [
	["__", "Position dans la tête", 0, 0, 0, ""],
	["fwd", "Avant / arrière", -1.0, 1.0, 0.01, "m"],
	["up", "Hauteur", -1.0, 1.0, 0.01, "m"],
	["lat", "Gauche / droite (+ droite)", -1.0, 1.0, 0.01, "m"],
	["__", "À l'arrêt", 0, 0, 0, ""],
	["fwd_slow", "Avant / arrière à l'arrêt", -1.0, 1.0, 0.01, "m"],
	["up_slow", "Hauteur à l'arrêt", -1.0, 1.0, 0.01, "m"],
	["lat_slow", "Écart au vent du mât", 0.0, 1.5, 0.01, "m"],
	["__", "Pleine vitesse", 0, 0, 0, ""],
	["lat_fast", "Gauche / droite en plus", -1.0, 1.0, 0.01, "m"],
	["wind_fast", "Écart au vent en plus", -0.5, 0.8, 0.01, "m"],
	["up_fast", "Hauteur en plus", -1.0, 1.0, 0.01, "m"],
	["pitch_fast", "Inclinaison en plus", -30.0, 30.0, 0.5, "°"],
	["__", "Regard", 0, 0, 0, ""],
	["pitch", "Inclinaison (haut/bas)", -60.0, 45.0, 0.5, "°"],
	["yaw", "Rotation (vers le vent)", -60.0, 60.0, 0.5, "°"],
	["roll", "Roulis fixe", -30.0, 30.0, 0.5, "°"],
	["horizon", "Horizon redressé (0 suit la planche, 1 droit)", 0.0, 1.0, 0.05, "x"],
	["__", "Objectif", 0, 0, 0, ""],
	["fov", "FOV", 30.0, 130.0, 0.5, "°"],
	["fov_speed", "FOV + vitesse", -20.0, 40.0, 0.5, "°"],
	["surge_fov", "FOV coup d'accélérateur", 0.0, 30.0, 0.5, "°"],
	["__", "Lissages et effets", 0, 0, 0, ""],
	["smooth", "Suivi de la planche", 1.0, 40.0, 0.5, "/s"],
	["fov_smooth", "Lissage du FOV", 0.3, 20.0, 0.1, "/s"],
	["shake", "Tremblement", 0.0, 3.0, 0.05, "x"],
	["land_shake", "Secousse à l'atterrissage", 0.0, 3.0, 0.05, "x"],
	["hide_head", "Masquer la tête (1 oui, 0 non)", 0.0, 1.0, 1.0, ""],
]

## Valeurs du code (reprises de camera_rig.gd avant le mode réglage).
const CAM_DEFAULTS := {
	0: {
		"dist": 4.1, "height": -0.45, "side": 1.9, "target_h": 1.6, "min_water": 0.55,
		"dist_speed": 0.35, "height_speed": 0.15, "dist_planing": 0.55, "height_planing": 0.5, "acc_back": 1.0,
		"air_dist": 3.2, "air_h": 1.9, "far_dist": 2.6, "far_h": 0.9,
		"look_dist": 9.0, "look_dist_speed": 6.0, "look_h": -0.5, "look_side": 0.0,
		"pitch": 0.0, "yaw": 0.0, "roll": 0.0,
		"fov": 56.0, "fov_speed": 4.0, "fov_planing": 14.0, "surge_fov": 9.0,
		"follow": 3.6, "yaw_smooth": 1.6, "side_smooth": 1.2, "look_smooth": 3.0, "fov_smooth": 2.5,
		"turn_lag": 1.4, "lag_side": 1.0, "bank": 1.0, "shake": 1.0, "land_shake": 1.0,
	},
	1: {
		"dist": 2.9, "height": -0.55, "side": 1.4, "target_h": 1.6, "min_water": 0.55,
		"dist_speed": 0.25, "height_speed": 0.1, "dist_planing": 0.35, "height_planing": 0.4, "acc_back": 0.7,
		"air_dist": 2.4, "air_h": 1.4, "far_dist": 2.0, "far_h": 0.7,
		"look_dist": 9.0, "look_dist_speed": 6.0, "look_h": -0.5, "look_side": 0.0,
		"pitch": 0.0, "yaw": 0.0, "roll": 0.0,
		"fov": 56.0, "fov_speed": 4.0, "fov_planing": 14.0, "surge_fov": 9.0,
		"follow": 4.2, "yaw_smooth": 1.6, "side_smooth": 1.2, "look_smooth": 3.0, "fov_smooth": 2.5,
		"turn_lag": 1.4, "lag_side": 0.7, "bank": 1.0, "shake": 1.0, "land_shake": 1.0,
	},
	4: {
		"fwd": 0.08, "up": 0.04, "lat": -0.2,
		"fwd_slow": -0.18, "up_slow": 0.06, "lat_slow": 0.4,
		"lat_fast": -0.12, "wind_fast": 0.0, "up_fast": -0.12, "pitch_fast": -3.4377,
		"pitch": -9.1673, "yaw": 6.8755, "roll": 0.0, "horizon": 0.0,
		"fov": 92.0, "fov_speed": 5.0, "surge_fov": 9.0,
		"smooth": 14.0, "fov_smooth": 2.5, "shake": 1.0, "land_shake": 1.0, "hide_head": 1.0,
	},
}

## Réglage conseillé de chaque vue (remi 25 déc.), proposé par un bouton dans F4 et jamais appliqué
## tout seul. Écarts par rapport à CAM_DEFAULTS ; mesurés avec tools/cam_bench.tscn.
const CAM_ADVICE := {
	0: {
		"dist": 6.1, "height": 0.1, "side": 2.4, "dist_speed": 0.2, "height_speed": 0.05, "dist_planing": 0.7, "height_planing": 0.5,
		"acc_back": 0.9, "air_dist": 2.2, "air_h": 0.9, "far_dist": 2.4, "far_h": 0.8,
		"look_dist": 10.0, "look_dist_speed": 5.0, "look_h": -0.5,
		"fov": 55.0, "fov_speed": 5.0, "fov_planing": 20.0, "surge_fov": 6.0,
		"follow": 4.0, "yaw_smooth": 3.2, "side_smooth": 2.0, "look_smooth": 5.0, "fov_smooth": 2.4,
		"turn_lag": 1.4, "lag_side": 1.3, "bank": 1.5, "shake": 1.5,
	},
	1: {
		"dist": 4.2, "height": -0.25, "side": 2.0, "min_water": 0.65, "dist_speed": 0.2, "height_speed": 0.05, "dist_planing": 0.3, "height_planing": 0.35,
		"acc_back": 0.8, "air_dist": 2.2, "air_h": 0.9, "far_dist": 1.8, "far_h": 0.7,
		"look_dist": 9.0, "look_dist_speed": 5.0, "look_h": -0.4,
		"fov": 60.0, "fov_speed": 4.0, "fov_planing": 12.0, "surge_fov": 7.0,
		"follow": 4.6, "yaw_smooth": 2.6, "side_smooth": 1.8, "look_smooth": 4.5, "fov_smooth": 2.5,
		"turn_lag": 1.4, "lag_side": 0.9, "bank": 1.3, "shake": 1.2,
	},
	4: {
		"fwd": -0.02, "up": 0.3, "lat": 0.0, "fwd_slow": 0.05, "up_slow": -0.15, "lat_slow": 0.5,
		"lat_fast": 0.0, "wind_fast": 0.2, "up_fast": -0.12, "pitch_fast": -4.0,
		"pitch": -10.0, "yaw": 18.0, "roll": 0.0, "horizon": 0.6,
		"fov": 83.0, "fov_speed": 9.0, "surge_fov": 7.0,
		"smooth": 15.0, "fov_smooth": 2.5, "shake": 1.0,
	},
}
## Ce qui change en wingfoil par rapport au conseil ci-dessus.
const CAM_ADVICE_WING := {
	0: {"dist": 4.7, "height": 0.05, "side": 2.0, "target_h": 1.65},   # aile plus basse qu'une voile : on peut rester plus près
	1: {"dist": 3.6, "height": -0.25, "side": 1.8},
	# la planche gîte beaucoup plus : horizon presque droit ; l'aile est devant les yeux : regard plus dans l'axe
	4: {"yaw": 8.0, "wind_fast": 0.3, "pitch": -13.0, "horizon": 0.85, "fov": 88.0, "lat_slow": 0.35},
}

## Points du personnage. t = translation (m), r = rotation (degrés), ou les deux.
## Repère : X vers le vent (côté où se tient le rider), Y vers le haut, Z vers le nez de la
## planche. Il suit le bord : un réglage reste juste après un virement ou un jibe.
## « avant » = côté du mât (main et pied avant), « arrière » = côté de la poupe.

## Voile (windsurfer.gd, partie visuelle : gréement et wishbone). Angles en degrés.
const SAIL_PARAMS := [
	["__", "Inclinaison au vent", 0, 0, 0, ""],
	["tilt_base", "Inclinaison de base", -20.0, 40.0, 0.5, "°"],
	["tilt_lean", "En plus selon l'appui du rider", -10.0, 40.0, 0.5, "°"],
	["tilt_lean_slow", "Part de l'appui à basse vitesse", 0.0, 1.5, 0.05, "x"],
	["tilt_lean_cut", "Réduction de l'appui à pleine vitesse", 0.0, 1.0, 0.05, "x"],
	["tilt_speed", "En plus à pleine vitesse", -10.0, 30.0, 0.5, "°"],
	["tilt_hang", "En plus au harnais en vitesse", -10.0, 30.0, 0.5, "°"],
	["tilt_reach", "Max en plus au largue", 0.0, 30.0, 0.5, "°"],
	["tilt_max", "Inclinaison max au vent", 0.0, 70.0, 0.5, "°"],
	["tilt_v0", "Vitesse où l'appui commence", 0.0, 15.0, 0.1, "m/s"],
	["tilt_v1", "Vitesse où l'appui est complet", 0.5, 20.0, 0.1, "m/s"],
	["tilt_smooth", "Rapidité du mouvement", 0.3, 15.0, 0.1, ""],
	["__", "Vers l'arrière (rake)", 0, 0, 0, ""],
	["rake_base", "Rake de base", -30.0, 40.0, 0.5, "°"],
	["rake_planing", "En plus au planing", -20.0, 30.0, 0.5, "°"],
	["rake_speed", "En plus à pleine vitesse", -20.0, 40.0, 0.5, "°"],
	["rake_hang", "En plus au harnais en vitesse", -20.0, 30.0, 0.5, "°"],
	["rake_steer", "Bascule avant/arrière pour tourner", 0.0, 40.0, 0.5, "°"],
	["rake_min", "Rake mini (vers l'avant)", -60.0, 0.0, 0.5, "°"],
	["rake_max", "Rake maxi (vers l'arrière)", 0.0, 60.0, 0.5, "°"],
	["rake_air", "En plus en saut", -20.0, 40.0, 0.5, "°"],
	["air_hand_h", "Main au footstrap en saut : hauteur mini", 0.5, 15.0, 0.1, "m"],
	["air_grab_p", "Main au footstrap en saut : fréquence (0.2 = 1 saut sur 5)", 0.0, 1.0, 0.05, "x"],
	["__", "Ouverture (angle du wishbone)", 0, 0, 0, ""],
	["open_planing", "Ouverture gardée au planing bordé", 0.1, 1.5, 0.01, "x"],
	["open_fast", "Ouverture gardée à pleine vitesse", 0.1, 1.5, 0.01, "x"],
	["open_min", "Ouverture mini", 0.0, 40.0, 0.5, "°"],
	["open_max", "Ouverture maxi", 10.0, 180.0, 0.5, "°"],
	["open_fast_max", "Ouverture maxi à pleine vitesse", 10.0, 90.0, 0.5, "°"],
	["air_open", "Ouverture mini en saut", 0.0, 90.0, 0.5, "°"],
	["open_smooth", "Rapidité de l'écoute", 0.3, 15.0, 0.1, ""],
	["pump_pull", "Bordé en plus au pompage (tirer)", 0.0, 60.0, 0.5, "°"],
	["pump_release", "Choqué en plus au pompage (relâcher)", 0.0, 60.0, 0.5, "°"],
	["__", "Vitesse de référence de la voile", 0, 0, 0, ""],
	["spd_v0", "Vitesse où les effets commencent", 0.0, 20.0, 0.1, "m/s"],
	["spd_v1", "Vitesse de plein effet", 1.0, 30.0, 0.1, "m/s"],
	["__", "Profil", 0, 0, 0, ""],
	["camber_k", "Creux de la voile", 0.2, 2.5, 0.05, "x"],
	["twist_base", "Vrillage de base", 0.0, 1.0, 0.01, ""],
	["twist_sheet", "Vrillage en plus choqué", 0.0, 1.5, 0.01, ""],
	["twist_gust", "Vrillage en plus en rafale", 0.0, 1.5, 0.01, ""],
	["flutter_k", "Faseyement", 0.0, 3.0, 0.05, "x"],
	["flick_k", "Battement du haut de chute", 0.0, 3.0, 0.05, "x"],
]

const SAIL_DEFAULTS := {
	"tilt_base": 5.73,
	"tilt_lean": 8.02,
	"tilt_lean_slow": 0.3,
	"tilt_lean_cut": 0.3,
	"tilt_speed": 1.72,
	"tilt_hang": 1.72,
	"tilt_reach": 4.58,
	"tilt_max": 17.19,
	"tilt_v0": 3.0,
	"tilt_v1": 6.5,
	"tilt_smooth": 3.0,
	"rake_base": 5.73,
	"rake_planing": 2.29,
	"rake_speed": 5.73,
	"rake_hang": 2.86,
	"rake_steer": 11.46,
	"rake_min": -14.32,
	"rake_max": 17.19,
	"rake_air": 18.33,
	"air_hand_h": 2.2,
	"air_grab_p": 0.2,
	"open_planing": 0.55,
	"open_fast": 1.0,
	"open_min": 2.86,
	"open_max": 100.27,
	"open_fast_max": 30.0,
	"air_open": 38.0,
	"open_smooth": 3.0,
	"pump_pull": 11.46,
	"pump_release": 24.06,
	"spd_v0": 5.0,
	"spd_v1": 15.0,
	"camber_k": 1.0,
	"twist_base": 0.3,
	"twist_sheet": 0.5,
	"twist_gust": 0.3,
	"flutter_k": 1.0,
	"flick_k": 1.0,
}

const POINTS := [
	["bassin", "Bassin", "tr"],
	["buste", "Buste", "tr"],
	["tete", "Tête", "r"],
	["main_av", "Main avant", "tr"],
	["main_ar", "Main arrière", "tr"],
	["coude_av", "Coude avant", "t"],
	["coude_ar", "Coude arrière", "t"],
	["genou_av", "Genou avant", "t"],
	["genou_ar", "Genou arrière", "t"],
	["pied_av", "Pied avant", "tr"],
	["pied_ar", "Pied arrière", "tr"],
	["orteils_av", "Orteils avant", "r"],
	["orteils_ar", "Orteils arrière", "r"],
	["doigts_av", "Doigts main avant", "r"],
	["pouce_av", "Pouce main avant", "r"],
	["doigts_ar", "Doigts main arrière", "r"],
	["pouce_ar", "Pouce main arrière", "r"],
]
## Libellés des trois rotations selon le point (les doigts et orteils ne tournent pas dans le
## repère du corps : X plie, Y écarte, Z tourne autour du doigt).
const ROT_LABELS := {
	"doigts": ["X  fermer (+) / ouvrir (-)", "Y  écarter du pouce", "Z  tourner"],
	"pouce": ["X  fermer (+) / ouvrir (-)", "Y  écarter de la main", "Z  tourner"],
	"orteils": ["X  plier vers le bas (+) / relever (-)", "Y  (sans effet)", "Z  (sans effet)"],
}
static func rot_labels(pt: String) -> Array:
	for k in ROT_LABELS:
		if pt.begins_with(k):
			return ROT_LABELS[k]
	return ["X  pencher avant / arrière", "Y  tourner (axe vertical)", "Z  pencher sur le côté"]

## Position de la voile par pose (remi : simple, à la souris comme le corps). En degrés :
## x = penchée au vent (+) / sous le vent (-), y = vers l'arrière (+) / vers l'avant (-).
## Ajoutée à la voile calculée par le jeu, mélangée lent/planing comme le personnage.
static var sail_pose := {"lent": Vector2.ZERO, "planing": Vector2.ZERO}
## Wingfoil (remi 14 déc.) : position de la wing par rapport au rider et posture du corps,
## réglées dans l'onglet VOILE du mode réglage quand on est en wingfoil.
const WING_PARAMS := [
	["__", "Position de la wing", 0, 0, 0, ""],
	["w_up", "Hauteur de la wing", -0.8, 1.0, 0.01, "m"],
	["w_fwd", "Wing vers l'avant (+) / l'arrière (-)", -0.8, 0.8, 0.01, "m"],
	["w_out", "Wing au vent (+) / sous le vent (-)", -0.8, 0.8, 0.01, "m"],
	["w_tilt", "Wing penchée au vent (+) / sous le vent (-)", -60.0, 60.0, 0.5, "°"],
	["w_rake", "Nez de la wing relevé (+) / baissé (-)", -60.0, 60.0, 0.5, "°"],
	["w_open", "Wing ouverte (+) / fermée (-)", -60.0, 60.0, 0.5, "°"],
	["__", "Corps entier (pieds compris)", 0, 0, 0, ""],
	["f_back", "Corps vers l'arrière de la planche (+) / l'avant (-)", -0.5, 0.6, 0.01, "m"],
	["f_out", "Corps vers le rail au vent (+) / sous le vent (-)", -0.25, 0.35, 0.01, "m"],
	["__", "Bassin et buste", 0, 0, 0, ""],
	["b_out", "Bassin sorti au vent", -0.3, 1.0, 0.01, "m"],
	["b_out_speed", "En plus avec la vitesse et la puissance", 0.0, 1.0, 0.01, "m"],
	["b_back", "Bassin vers l'arrière (+) / l'avant (-)", -0.6, 0.6, 0.01, "m"],
	["b_low", "Bassin plus bas (jambes fléchies)", -0.2, 0.5, 0.01, "m"],
	["b_lean", "Buste penché au vent", -30.0, 60.0, 0.5, "°"],
	["b_lean_speed", "En plus avec la vitesse et la puissance", 0.0, 50.0, 0.5, "°"],
]
## Wingfoil (remi 25 déc.) : position et angle de la planche sous le rider (onglet PLANCHE). Les
## pieds restent dessus, la wing et le corps ne bougent pas ; la hauteur de vol ne change pas.
const BOARD_PARAMS := [
	["__", "Position de la planche", 0, 0, 0, ""],
	["p_fwd", "Planche vers l'avant (+) / l'arrière (-)", -0.6, 0.6, 0.01, "m"],
	["p_out", "Planche au vent (+) / sous le vent (-)", -0.5, 0.5, 0.01, "m"],
	["p_up", "Planche plus haute (+) / plus basse (-)", -0.3, 0.3, 0.01, "m"],
	["__", "Angle de la planche", 0, 0, 0, ""],
	["p_roll", "Couchée au vent (+) / sous le vent (-)", -45.0, 45.0, 0.5, "°"],
	["p_pitch", "Nez relevé (+) / baissé (-)", -30.0, 30.0, 0.5, "°"],
	["p_yaw", "Nez tourné au vent (+) / sous le vent (-)", -45.0, 45.0, 0.5, "°"],
	["__", "En plus avec la vitesse et la puissance", 0, 0, 0, ""],
	["p_roll_speed", "Couchée au vent en plus", -30.0, 30.0, 0.5, "°"],
	["p_pitch_speed", "Nez relevé en plus", -20.0, 20.0, 0.5, "°"],
]
## La planche est rangée avec la wing (même bloc « wing » du fichier, clés p_*).
const WING_DEFAULTS := {"p_fwd": 0.0, "p_out": 0.0, "p_up": 0.0, "p_roll": 0.0, "p_pitch": 0.0, "p_yaw": 0.0,
	"p_roll_speed": 0.0, "p_pitch_speed": 0.0,
	"w_up": 0.0, "w_fwd": 0.0, "w_out": 0.0, "w_tilt": 0.0, "w_rake": 0.0, "w_open": 0.0,
	"f_back": 0.0, "f_out": 0.0, "b_out": 0.3, "b_out_speed": 0.75, "b_back": -0.04, "b_low": 0.04, "b_lean": 2.0, "b_lean_speed": 19.0}
static var wing := {}
## Deux poses : à basse vitesse (debout) et au planing (au harnais). Le jeu passe de l'une à
## l'autre en fondu, comme la posture du code.
## remi 13 déc. 18h : plus de pose TRANSITION ; le passage arrêt -> planing est calculé
## (rotations prises par le plus court chemin, buste et bassin tournent ensemble) et piloté
## par le bordage de la voile.
const PROFILES := [["lent", "ARRÊT / VOILE CHOQUÉE"], ["planing", "PLANING / VOILE BORDÉE"]]

## remi 13 déc. soir : corps refait de zéro (meshy_rider.gd), chaîne de contraintes simple.
## Ordre : pieds dans les straps -> bassin (bout de harnais de longueur fixe X quand on est
## crocheté) -> buste qui va chercher le wishbone (il suit la voile) -> bras et jambes en IK à
## deux os (genoux toujours vers l'avant, coudes vers le bas). Règles réglables par pose
## (ARRÊT / PLANING, fondu selon le bordage) : [clé, libellé, min, max, pas, unité].
const BODY_PARAMS := [
	["__", "Jambes", 0, 0, 0, ""],
	["leg_ext", "Jambes tendues (1 = tendues)", 0.6, 1.0, 0.01, "x"],
	["knee_open", "Genoux écartés (avant / arrière)", 0.0, 1.0, 0.01, ""],
	["__", "Bassin", 0, 0, 0, ""],
	["hip_back", "Bassin vers le pied arrière (0 avant, 1 arrière)", 0.0, 1.0, 0.01, ""],
	["hip_out", "Bassin au vent des pieds", -0.2, 1.0, 0.01, "m"],
	["hip_open", "Hanches tournées vers le nez", -30.0, 80.0, 1.0, "°"],
	["__", "Buste", 0, 0, 0, ""],
	["torso_lean", "Buste penché au vent (sans harnais)", -15.0, 60.0, 0.5, "°"],
	["torso_sail", "Buste qui suit la voile (0 hanches, 1 wishbone)", 0.0, 1.0, 0.01, ""],
	["torso_max", "Inclinaison maxi du buste", 10.0, 85.0, 1.0, "°"],
	["__", "Bras", 0, 0, 0, ""],
	["arm_ext", "Bras tendus (1 = tendus)", 0.6, 1.0, 0.01, "x"],
	["elbow_out", "Coudes vers l'extérieur", 0.0, 1.5, 0.01, ""],
	["__", "Tête", 0, 0, 0, ""],
	["head_sail", "Regard vers la voile (0 = vers le nez)", 0.0, 1.0, 0.01, ""],
]
const BODY_DEFAULTS := {
	"lent": {"leg_ext": 0.97, "knee_open": 0.3, "hip_back": 0.55, "hip_out": 0.1, "hip_open": 35.0,
		"torso_lean": 6.0, "torso_sail": 0.6, "torso_max": 40.0, "arm_ext": 0.9, "elbow_out": 0.55, "head_sail": 0.3},
	"planing": {"leg_ext": 0.98, "knee_open": 0.35, "hip_back": 0.6, "hip_out": 0.45, "hip_open": 20.0,
		"torso_lean": 30.0, "torso_sail": 0.85, "torso_max": 62.0, "arm_ext": 0.95, "elbow_out": 0.6, "head_sail": 0.2},
}
## Réglages communs aux deux poses. harness_len = X : distance fixe entre le crochet et le
## milieu des attaches du bout sur le wishbone (le bout est toujours tendu quand on est crocheté).
const BODY_G_PARAMS := [
	["__", "NATUREL : réglages simples (0 = comme avant, 1 = conseillé)", 0, 0, 0, ""],
	["nat_lay", "Racing jibe : voile couchée sur l'eau", 0.0, 1.5, 0.05, "x"],
	["nat_low", "Racing jibe : rider accroupi au-dessus du wishbone", 0.0, 1.5, 0.05, "x"],
	["nat_look", "Jibes : la tête regarde la sortie du virage", 0.0, 1.5, 0.05, "x"],
	["nat_pose", "PLANING PENDU : pose du jeu, jambes tendues, pendu au harnais (1) ou tes retouches du corps (0), rien n'est effacé", 0.0, 1.0, 1.0, ""],
	["__", "Harnais", 0, 0, 0, ""],
	["harness_len", "Longueur des bouts de harnais (X)", 0.3, 1.2, 0.01, "m"],
	["harness_k", "Le harnais place le corps (0 non, 1 oui)", 0.0, 1.0, 0.01, ""],
	["line_pos", "Départ des bouts sur le wishbone : vers l'arrière (+) / vers le mât (-)", -30.0, 60.0, 0.5, " cm"],
	["line_gap", "Écartement des deux attaches : plus large (+) / plus serré (-)", -10.0, 40.0, 0.5, " cm"],
	["free_body", "CORPS DÉTACHÉ (1 = ni mains, ni harnais, ni bras ne le déplacent)", 0.0, 1.0, 1.0, ""],
	["__", "Nouveau calcul (assis dans le harnais)", 0, 0, 0, ""],
	["pose_v2", "NOUVEAU CALCUL (1 = corps, puis bras, puis jambes ; 0 = ancien)", 0.0, 1.0, 1.0, ""],
	["seat_len", "Distance crochet - wishbone (X) : plus grand = plus penché en arrière", 0.2, 1.0, 0.01, "m"],
	["body_line", "Buste dans la ligne des jambes (0 = vertical, 1 = aligné)", 0.0, 1.0, 0.01, ""],
	["seat_aft", "Corps basculé vers l'arrière de la planche (planing)", -10.0, 35.0, 0.5, "°"],
	["seat_torso", "Buste par rapport aux jambes (- = redressé, + = encore plus penché)", -45.0, 30.0, 0.5, "°"],
	["seat_arms", "Accroché : le buste se penche jusqu'à avoir les bras à « Bras tendus » (0 = non)", 0.0, 1.0, 0.05, ""],
	["seat_reach", "Buste qui se penche pour garder les mains sur le wishbone (0 = jamais)", 0.0, 1.0, 0.05, ""],
	["v2_man", "Manœuvres sur le nouveau calcul (1 = oui, 0 = ancien)", 0.0, 1.0, 1.0, ""],
	["limb_arms", "BRAS (1 = actifs, 0 = désactivés)", 0.0, 1.0, 1.0, ""],
	["limb_legs", "JAMBES (1 = actives, 0 = désactivées)", 0.0, 1.0, 1.0, ""],
	["__", "Waterstart", 0, 0, 0, ""],
	["ws_out", "Corps au vent de la planche", 0.0, 1.5, 0.01, "m"],
	["ws_depth", "Bassin sous le pont", 0.0, 1.0, 0.01, "m"],
	["ws_lean", "Buste couché au vent", 0.0, 85.0, 1.0, "°"],
	["__", "Tête et regard", 0, 0, 0, ""],
	["head_turn", "Regarde dans le virage (anticipation)", 0.0, 2.0, 0.05, "x"],
	["head_var", "Petits mouvements de tête (amplitude)", 0.0, 25.0, 0.5, "°"],
	["head_glance", "Regarde un planchiste frôlé (durée, 0 = jamais)", 0.0, 4.0, 0.1, "s"],
	["head_glance_dist", "Distance du coup d'œil", 2.0, 20.0, 0.5, "m"],
	["head_speed", "Vitesse de la tête (douceur)", 0.5, 3.5, 0.05, "/s"],
	["head_life", "Regards, visage et corps vivants (0 = figé)", 0.0, 1.5, 0.05, "x"],
	["__", "Mains sur le wishbone (prise)", 0, 0, 0, ""],
	["hg_rate", "Collage des mains au tube (haut = collé sans retard)", 6.0, 120.0, 1.0, "/s"],
	["hg_follow", "La main suit l'avant-bras (0 = fixe sur le tube)", 0.0, 1.0, 0.01, ""],
	["hg_smooth", "Lissage de l'orientation des mains (bas = stable)", 0.5, 20.0, 0.1, "/s"],
	["hg_supple", "Souplesse du bassin et du buste (0 = rigide)", 0.0, 1.5, 0.05, "x"],
	["hg_tilt", "Talon de la main relevé (les deux)", -10.0, 25.0, 0.5, "°"],
	["hg_roll_av", "Main AVANT : rotation autour du tube", -90.0, 90.0, 1.0, "°"],
	["hg_yaw_av", "Main AVANT : rotation à plat (doigts vers l'avant)", -45.0, 45.0, 1.0, "°"],
	["hg_lift_av", "Main AVANT : paume au-dessus du tube", -15.0, 15.0, 0.5, "mm"],
	["hg_slide_av", "Main AVANT : doigts plus loin / plus près du tube", -25.0, 25.0, 0.5, "mm"],
	["hg_roll_ar", "Main ARRIÈRE : rotation autour du tube", -90.0, 90.0, 1.0, "°"],
	["hg_yaw_ar", "Main ARRIÈRE : rotation à plat (doigts vers l'avant)", -45.0, 45.0, 1.0, "°"],
	["hg_lift_ar", "Main ARRIÈRE : paume au-dessus du tube", -15.0, 15.0, 0.5, "mm"],
	["hg_slide_ar", "Main ARRIÈRE : doigts plus loin / plus près du tube", -25.0, 25.0, 0.5, "mm"],
]
const BODY_G_DEFAULTS := {"nat_lay": 1.0, "nat_low": 1.0, "nat_look": 1.0, "nat_pose": 0.0, "line_pos": 0.0, "line_gap": 0.0, "harness_len": 0.5, "harness_k": 1.0, "free_body": 0.0,
	"pose_v2": 1.0, "seat_len": 0.36, "body_line": 1.0, "seat_torso": -12.0, "seat_aft": 12, "limb_arms": 1.0, "limb_legs": 1.0, "seat_arms": 1.0, "v2_man": 1, "seat_reach": 1.0,
	"ws_out": 0.75, "ws_depth": 0.45, "ws_lean": 62.0,
	"head_turn": 1.0, "head_var": 7.0, "head_glance": 1.6, "head_glance_dist": 9.0, "head_speed": 2.4, "head_life": 1.0,
	"hg_rate": 90.0, "hg_follow": 0.35, "hg_smooth": 4.0, "hg_supple": 0.7, "hg_tilt": 2.9,
	"hg_roll_av": 0.0, "hg_yaw_av": 0.0, "hg_lift_av": 0.0, "hg_slide_av": 0.0,
	"hg_roll_ar": 0.0, "hg_yaw_ar": 0.0, "hg_lift_ar": 0.0, "hg_slide_ar": 0.0}
static var body := {}     # "lent" / "planing" -> {clé: valeur}
static var body_g := {}   # clé -> valeur
## Ancien fichier (version 1) : les décalages du corps visaient l'ancienne pose et sont ignorés.
static var legacy_pose_dropped := false
static var broken_offsets_reset := 0   # décalages aberrants remis à zéro au dernier chargement
const T_LIMIT := 0.8                    # décalage par point : ±80 cm par axe (comme le curseur)

## remi 13 déc. : poses par étape des manœuvres, AJOUTÉES à la pose normale pendant la
## manœuvre (0 partout = rien ne change). Phase de chaque étape répartie sur la manœuvre :
## 2 étapes = début / fin, 3 étapes = début / milieu / fin ; fondu entre les étapes.
## remi 22 déc. : keyframes. Chaque étape est une keyframe réglée par quelques curseurs
## (KF_PARAMS) ; entre deux keyframes tout est calculé (fondu), puis le calcul de pose fait le reste.
const MAN_STEPS := {
	"ws": [["ws_1", "WATERSTART 1 : DANS L'EAU"], ["ws_2", "WATERSTART 2 : TRACTION"], ["ws_3", "WATERSTART 3 : SORTIE"]],
	"tack": [["tack_1", "VIREMENT 1 : ENTRÉE"], ["tack_2", "VIREMENT 2 : DEVANT LE MÂT"], ["tack_3", "VIREMENT 3 : NOUVEAU BORD"], ["tack_4", "VIREMENT 4 : SORTIE"]],
	"jibe": [["jibe_1", "JIBE 1 : ENTRÉE (CARVE)"], ["jibe_2", "JIBE 2 : VENT ARRIÈRE"], ["jibe_3", "JIBE 3 : LA VOILE PASSE"], ["jibe_4", "JIBE 4 : SORTIE"]],
	"jibe_r": [["jr_1", "RACING JIBE 1 : ENTRÉE (CARVE)"], ["jr_2", "RACING JIBE 2 : VENT ARRIÈRE"], ["jr_3", "RACING JIBE 3 : LA VOILE PASSE"], ["jr_4", "RACING JIBE 4 : SORTIE"]],
	"jump": [["jump_1", "SAUT 1 : DÉCOLLAGE"], ["jump_2", "SAUT 2 : EN L'AIR"], ["jump_3", "SAUT 3 : RÉCEPTION"]],
}
const MAN_NAMES := {"ws": "Waterstart", "tack": "Virement", "jibe": "Jibe", "jibe_r": "Racing jibe", "jump": "Saut"}
## Curseurs d'une keyframe : écarts AJOUTÉS aux règles du corps pendant la manœuvre (0 = rien).
## [clé, libellé, mini, maxi, pas, unité]
const KF_PARAMS := [
	["leg_ext", "Jambes : pliées (-) / tendues (+)", -0.4, 0.4, 0.01, ""],
	["hip_back", "Bassin : vers l'avant (-) / vers l'arrière (+)", -0.8, 0.8, 0.01, ""],
	["hip_out", "Bassin : sous le vent (-) / au vent (+)", -0.6, 0.6, 0.01, "m"],
	["hip_open", "Hanches : tournées vers le nez (+)", -70.0, 70.0, 1.0, "°"],
	["torso_lean", "Buste : penché au vent (+) / sous le vent (-)", -45.0, 45.0, 0.5, "°"],
	["torso_fwd", "Buste : penché vers le nez (+) / vers l'arrière (-)", -45.0, 45.0, 0.5, "°"],
	["arm_ext", "Bras : pliés (-) / tendus (+)", -0.35, 0.35, 0.01, ""],
]
static var kf := {}       # keyframe -> {clé: écart}

static func _kf_zero() -> Dictionary:
	var out := {}
	for m in MAN_STEPS:
		for e in MAN_STEPS[m]:
			var d := {}
			for p in KF_PARAMS:
				d[p[0]] = 0.0
			out[e[0]] = d
	return out

static func get_kf(step: String, key: String) -> float:
	ensure()
	return float(kf.get(step, {}).get(key, 0.0))

static func set_kf(step: String, key: String, v: float) -> void:
	ensure()
	if kf.has(step) and kf[step].has(key):
		kf[step][key] = v
		revision += 1

static func reset_kf(step: String) -> void:
	ensure()
	if kf.has(step):
		for k in kf[step]:
			kf[step][k] = 0.0
		revision += 1

static func kf_is_zero(step: String) -> bool:
	ensure()
	for k in kf.get(step, {}):
		if float(kf[step][k]) != 0.0:
			return false
	return true

## Écarts des keyframes mélangés par leurs poids (weights : keyframe -> 0..1). Vide = rien.
static func kf_blend(weights: Dictionary) -> Dictionary:
	ensure()
	var out := {}
	for st in weights:
		var w := float(weights[st])
		if w <= 0.001 or not kf.has(st):
			continue
		for k in kf[st]:
			var v := float(kf[st][k])
			if v != 0.0:
				out[k] = float(out.get(k, 0.0)) + v * w
	return out
## Étape où le jeu se fige tout seul (mode réglage ouvert dessus), "" = jamais.
static var freeze_step := ""

## Toutes les poses enregistrées : les trois de base puis les étapes des manœuvres.
static func all_profiles() -> Array:
	var a: Array = PROFILES.duplicate()
	for m in MAN_STEPS:
		a.append_array(MAN_STEPS[m])
	return a

static func is_step(profile: String) -> bool:
	return profile.begins_with("ws_") or profile.begins_with("tack_") or profile.begins_with("jibe_") or profile.begins_with("jr_") or profile.begins_with("jump_")

## Manœuvre et phase (0..1) d'une étape.
static func step_info(profile: String) -> Array:
	for m in MAN_STEPS:
		var st: Array = MAN_STEPS[m]
		for i in st.size():
			if st[i][0] == profile:
				return [m, float(i) / float(st.size() - 1)]
	return ["", 0.0]

## Poids de chaque étape d'une manœuvre à la phase k (fonctions chapeau, somme = 1).
static func step_weights(man: String, k: float) -> Dictionary:
	var out := {}
	if not MAN_STEPS.has(man):
		return out
	var st: Array = MAN_STEPS[man]
	var n := st.size()
	var x := clampf(k, 0.0, 1.0) * float(n - 1)
	for i in n:
		out[st[i][0]] = maxf(1.0 - absf(x - float(i)), 0.0)
	return out

static var cam := {}      # mode -> {clé: valeur}
static var sail := {}     # clé -> valeur (SAIL_DEFAULTS)
static var pose := {}     # profil -> {point: {"t": Vector3, "r": Vector3}}
## remi 15 déc. : réglages WINGFOIL et WINDSURF séparés. cam / body / body_g / pose = windsurf ;
## w_* = wingfoil (la voile et la wing avaient déjà chacune les leurs). Les scripts du jeu disent
## quelle planche ils suivent (w = 0 windsurf, 1 wingfoil) : les autres planchistes restent donc en
## windsurf pendant une session de wing. w = -1 : la discipline réglée dans F4 (edit_wing).
## L'équipement (casque, harnais, gilet) reste commun : il est posé sur le corps, pas sur la planche.
static var w_cam := {}
static var w_body := {}
static var w_body_g := {}
static var w_pose := {}
static var edit_wing := false

static func _is_w(w: int) -> bool:
	return edit_wing if w < 0 else w == 1

static func _c(w: int = -1) -> Dictionary:
	return w_cam if _is_w(w) else cam

static func _b(w: int = -1) -> Dictionary:
	return w_body if _is_w(w) else body

static func _bg(w: int = -1) -> Dictionary:
	return w_body_g if _is_w(w) else body_g

static func pose_of(w: int = -1) -> Dictionary:
	ensure()
	return w_pose if _is_w(w) else pose

static func body_g_of(w: int = -1) -> Dictionary:
	ensure()
	return _bg(w)

## Réglages du joueur mis de côté quand il essaie le conseil : "0:4" (jeu:vue) -> {clé: valeur}.
## Enregistrés avec le reste : il peut y revenir même après avoir enregistré ou relancé le jeu.
static var cam_mine := {}

static func _mine_key(m: int) -> String:
	return "%d:%d" % [1 if _is_w(-1) else 0, m]

static func cam_advice(m: int, w: int = -1) -> Dictionary:
	var d: Dictionary = (CAM_DEFAULTS[m] as Dictionary).duplicate()
	d.merge(CAM_ADVICE[m], true)
	if _is_w(w):
		d.merge(CAM_ADVICE_WING[m], true)
	return d

## Vrai si la vue est partie du conseil (les réglages du joueur attendent à côté).
static func cam_on_advice(m: int) -> bool:
	ensure()
	return cam_mine.has(_mine_key(m))

## Applique le conseil à la vue et garde les réglages du joueur.
static func cam_advise(m: int) -> bool:
	ensure()
	if not CAM_ADVICE.has(m):
		return false
	if not cam_mine.has(_mine_key(m)):
		cam_mine[_mine_key(m)] = (_c()[m] as Dictionary).duplicate()
	_c()[m] = cam_advice(m)
	revision += 1
	return true

## Rend à la vue les réglages du joueur.
static func cam_back(m: int) -> bool:
	ensure()
	var k := _mine_key(m)
	if not cam_mine.has(k):
		return false
	_c()[m] = (cam_mine[k] as Dictionary).duplicate()
	cam_mine.erase(k)
	revision += 1
	return true

static var _loaded := false
static var revision := 0  # +1 à chaque changement (les scripts qui cachent des valeurs relisent)


static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	reset_all(false)
	# le plus récent des deux fichiers (13 déc. : un data/reglages.json modifié à la main ou
	# recopié doit l'emporter sur l'ancienne copie de user://)
	var path := USER_PATH if FileAccess.file_exists(USER_PATH) else RES_PATH
	if FileAccess.file_exists(USER_PATH) and FileAccess.file_exists(RES_PATH):
		path = RES_PATH if FileAccess.get_modified_time(RES_PATH) > FileAccess.get_modified_time(USER_PATH) else USER_PATH
	if not FileAccess.file_exists(path):
		return
	load_text(FileAccess.get_file_as_string(path))


## Charge un fichier de réglages (texte JSON) par-dessus les valeurs du code. Rien n'est enregistré.
static func load_text(txt: String) -> void:
	var d = JSON.parse_string(txt)
	if not (d is Dictionary):
		return
	var dc0 = d.get("camera", {})
	var dcm = d.get("camera_perso", {})
	if dcm is Dictionary:
		for k: String in dcm:
			var mv := int(k.get_slice(":", 1))
			if CAM_DEFAULTS.has(mv) and dcm[k] is Dictionary:
				var e: Dictionary = (CAM_DEFAULTS[mv] as Dictionary).duplicate()
				for p in dcm[k]:
					if e.has(p):
						e[p] = float(dcm[k][p])
				cam_mine[k] = e
	var dsl = d.get("sail", {})
	if dsl is Dictionary:
		for k in dsl:
			if sail.has(k):
				sail[k] = float(dsl[k])
	# wing_v 2 (remi 14 déc. soir) : pose de vol refaite, les valeurs de la 1re version sont ignorées
	var dwg = d.get("wing", {}) if int(d.get("wing_v", 1)) >= 2 else {}
	# wing_v 3 (remi 1er janv. 2027 : « pas du tout réaliste ») : pose de navigation refaite d'après des
	# photos (debout, bras devant, corps droit penché au vent). Les anciennes retouches de la wing et du
	# corps (w_*, b_*, f_*) visaient l'ancienne pose et repartent de zéro ; la planche (p_*) est gardée.
	var wing_old := int(d.get("wing_v", 1)) < 3
	if dwg is Dictionary:
		for k in dwg:
			if wing_old and not str(k).begins_with("p_"):
				continue
			if wing.has(k):
				wing[k] = float(dwg[k])
	var dsp = d.get("sail_pose", {})
	if dsp is Dictionary:
		for pr in dsp:
			if sail_pose.has(pr) and dsp[pr] is Array and (dsp[pr] as Array).size() >= 2:
				sail_pose[pr] = _sp_clamp(Vector2(float(dsp[pr][0]), float(dsp[pr][1])))
	# version 3 (remi 14 déc.) : pose de planing refaite (le harnais ne repousse plus le corps).
	# Les règles du corps et les retouches réglées sur l'ancienne pose sont laissées de côté.
	var ver := int(d.get("version", 1))
	# version 4 (remi 22 déc.) : calcul de pose v2 (assis dans le harnais). Les règles du corps
	# et les retouches par point réglées contre l'ancien calcul (curseurs en butée) sont laissées
	# de côté ; l'ancien fichier est gardé dans data/reglages_avant_pose_v4.json.
	var dco = d.get("corps", {}) if ver >= 4 else {}
	if ver < 4 and (d.has("corps") or d.has("pose")):
		legacy_pose_dropped = true
	var deq = d.get("equipement", {})
	if deq is Dictionary:
		for it in deq:
			if gear.has(it) and deq[it] is Dictionary:
				gear[it]["t"] = _v3(deq[it].get("t", [0, 0, 0]))
				gear[it]["r"] = _v3(deq[it].get("r", [0, 0, 0]))
				var sv = deq[it].get("s", [1, 1, 1])
				gear[it]["s"] = _v3(sv) if sv is Array and sv.size() >= 3 else Vector3.ONE
	# version 1 = décalages faits sur l'ancien corps (buggé) : ils n'ont plus de sens sur le
	# nouveau, on repart de zéro (caméra et voile gardées)
	broken_offsets_reset = 0
	var dp = d.get("pose", {}) if ver >= 4 else {}
	_load_bank(dc0, dco, dp, cam, body, body_g, pose)
	# mains_v 2 (26 déc.) : l'ancienne retouche F4 « Main avant » de la pose PLANING la ramenait 19 cm en
	# arrière sur le wishbone, quelle que soit la prise visée. Remise à zéro une seule fois.
	if int(d.get("mains_v", 0)) < 2:
		if (pose["planing"]["main_av"]["t"] as Vector3).z < 0.0:
			pose["planing"]["main_av"]["t"] = Vector3.ZERO
	# mains_v 1 (22 déc.) : les rotations F4 des mains (anneaux) et les axes Y / Z des doigts et
	# du pouce sont enfin appliqués. Les valeurs réglées quand ils ne faisaient rien sont remises
	# à zéro, sinon la main se tordrait d'un coup.
	if int(d.get("mains_v", 0)) < 1:
		for pr in pose:
			for pt in pose[pr]:
				var rv: Vector3 = pose[pr][pt]["r"]
				if pt.begins_with("main_"):
					pose[pr][pt]["r"] = Vector3.ZERO
				elif pt.begins_with("doigts_") or pt.begins_with("pouce_"):
					pose[pr][pt]["r"] = Vector3(rv.x, 0.0, 0.0)
	# arret_v 1 (26 déc.) : posture à l'arrêt refaite (MeshyRider, « debout à l'arrêt »). Les retouches
	# du profil ARRÊT corrigeaient l'ancienne pose, curseurs en butée : elles repartent de zéro.
	if int(d.get("arret_v", 0)) < 1:
		for pt in pose["lent"]:
			pose["lent"][pt] = {"t": Vector3.ZERO, "r": Vector3.ZERO}
	var dkf = d.get("keyframes", {})
	if dkf is Dictionary:
		for st in dkf:
			if kf.has(st) and dkf[st] is Dictionary:
				for k in dkf[st]:
					if kf[st].has(k):
						kf[st][k] = float(dkf[st][k])
	# wingfoil : son propre bloc. Fichier d'avant la séparation : la caméra et les règles du corps
	# partent de celles du windsurf (rien ne change à l'écran) ; les retouches par point partent de
	# zéro, elles n'ont jamais été appliquées en wingfoil.
	var dw = d.get("wingfoil", null)
	if dw is Dictionary:
		_load_bank(dw.get("camera", {}), dw.get("corps", {}), dw.get("pose", {}), w_cam, w_body, w_body_g, w_pose)
	else:
		w_cam = cam.duplicate(true)
		w_body = body.duplicate(true)
		w_body_g = body_g.duplicate(true)
	revision += 1


## Remplit un jeu de réglages (windsurf ou wingfoil) depuis les blocs du fichier.
static func _load_bank(dc, dco, dp, tc: Dictionary, tb: Dictionary, tbg: Dictionary, tp: Dictionary) -> void:
	if dc is Dictionary:
		for mk in dc:
			var m := int(mk)
			if not tc.has(m) or not (dc[mk] is Dictionary):
				continue
			for k in dc[mk]:
				if tc[m].has(k):
					tc[m][k] = float(dc[mk][k])
	if dco is Dictionary:
		for pr in ["lent", "planing"]:
			var e = dco.get(pr, {})
			if e is Dictionary:
				for k in e:
					if tb[pr].has(k):
						tb[pr][k] = float(e[k])
		var eg = dco.get("global", {})
		if eg is Dictionary:
			for k in eg:
				if tbg.has(k):
					tbg[k] = float(eg[k])
	if dp is Dictionary:
		for pr in dp:
			if not tp.has(pr) or not (dp[pr] is Dictionary):
				continue
			for pt in dp[pr]:
				if not tp[pr].has(pt):
					continue
				var e = dp[pr][pt]
				if e is Dictionary:
					var tv := _v3(e.get("t", [0, 0, 0]))
					# remi 14 déc. : un décalage hors de la plage du curseur (±80 cm) vient d'un
					# glisser qui s'est emballé (bassin à 15 m) : remis à zéro au chargement
					if absf(tv.x) > T_LIMIT + 0.001 or absf(tv.y) > T_LIMIT + 0.001 or absf(tv.z) > T_LIMIT + 0.001:
						tv = Vector3.ZERO
						broken_offsets_reset += 1
					tp[pr][pt]["t"] = tv
					tp[pr][pt]["r"] = _v3(e.get("r", [0, 0, 0])).clamp(Vector3.ONE * -90.0, Vector3.ONE * 90.0)


static func _v3(a) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func reset_all(bump := true) -> void:
	cam = CAM_DEFAULTS.duplicate(true)
	w_cam = CAM_DEFAULTS.duplicate(true)
	cam_mine = {}
	sail = SAIL_DEFAULTS.duplicate()
	wing = WING_DEFAULTS.duplicate()
	sail_pose = {"lent": Vector2.ZERO, "planing": Vector2.ZERO}
	body = BODY_DEFAULTS.duplicate(true)
	body_g = BODY_G_DEFAULTS.duplicate()
	w_body = BODY_DEFAULTS.duplicate(true)
	w_body_g = BODY_G_DEFAULTS.duplicate()
	gear = _gear_zero()
	kf = _kf_zero()
	pose = {}
	for pr in all_profiles():
		var d := {}
		for p in POINTS:
			d[p[0]] = {"t": Vector3.ZERO, "r": Vector3.ZERO}
		pose[pr[0]] = d
	w_pose = pose.duplicate(true)
	if bump:
		revision += 1


static func reset_view(m: int) -> void:
	ensure()
	if CAM_DEFAULTS.has(m):
		_c()[m] = (CAM_DEFAULTS[m] as Dictionary).duplicate()
		revision += 1


static func reset_point(profile: String, pt: String) -> void:
	ensure()
	for pr in _profiles_of(profile):
		pose_of()[pr][pt] = {"t": Vector3.ZERO, "r": Vector3.ZERO}
	revision += 1


static func reset_pose() -> void:
	ensure()
	var ps := pose_of()
	for pr in ps:
		for pt in ps[pr]:
			ps[pr][pt] = {"t": Vector3.ZERO, "r": Vector3.ZERO}
	revision += 1


static func reset_sail() -> void:
	ensure()
	sail = SAIL_DEFAULTS.duplicate()
	sail_pose = {"lent": Vector2.ZERO, "planing": Vector2.ZERO}
	revision += 1


static func get_sail_pose(profile: String) -> Vector2:
	ensure()
	return sail_pose.get("lent" if profile == "both" else profile, Vector2.ZERO)


static func add_sail_pose(profile: String, axis: int, delta: float) -> void:
	ensure()
	for pr in _profiles_of(profile):
		if not sail_pose.has(pr):
			continue
		var v: Vector2 = sail_pose[pr]
		v[axis] += delta
		sail_pose[pr] = _sp_clamp(v)
	revision += 1


static func set_sail_pose(profile: String, axis: int, value: float) -> void:
	ensure()
	for pr in _profiles_of(profile):
		if not sail_pose.has(pr):
			continue
		var v: Vector2 = sail_pose[pr]
		v[axis] = value
		sail_pose[pr] = _sp_clamp(v)
	revision += 1


## Borne de la position de voile (degrés), même plage que les curseurs du F4 :
## au-delà le gréement se retourne sous la planche (vu le 14 déc. : -141° enregistré).
const SAIL_POSE_MAX := 30.0
static func _sp_clamp(v: Vector2) -> Vector2:
	return Vector2(clampf(v.x, -SAIL_POSE_MAX, SAIL_POSE_MAX), clampf(v.y, -SAIL_POSE_MAX, SAIL_POSE_MAX))


## Décalage de la voile (degrés) mélangé entre les deux poses.
static func sail_pose_blend(k_planing: float) -> Vector2:
	ensure()
	var k := clampf(k_planing, 0.0, 1.0)
	return _sp_clamp((sail_pose["lent"] as Vector2).lerp(sail_pose["planing"], k))


static func wing_of() -> Dictionary:
	ensure()
	return wing

static func set_wing(key: String, v: float) -> void:
	ensure()
	if wing.has(key):
		wing[key] = v
		revision += 1

## Remet au code les réglages de la liste donnée (WING_PARAMS ou BOARD_PARAMS).
static func reset_wing(params: Array = WING_PARAMS) -> void:
	ensure()
	for p in params:
		if p[0] != "__":
			wing[p[0]] = WING_DEFAULTS[p[0]]
	revision += 1

static func sail_of() -> Dictionary:
	ensure()
	return sail


static func set_sail(key: String, v: float) -> void:
	ensure()
	if sail.has(key):
		sail[key] = v
		revision += 1


## Valeurs de la vue (toujours complètes : défauts du code si la vue n'est pas réglable).
static func cam_of(m: int, w: int = -1) -> Dictionary:
	ensure()
	var c := _c(w)
	return c[m] if c.has(m) else c[0]


static func cam_params(m: int) -> Array:
	return CAM_PARAMS_POV if m == 4 else CAM_PARAMS_3P


static func set_cam(m: int, key: String, v: float) -> void:
	ensure()
	if _c().has(m):
		_c()[m][key] = v
		revision += 1


static func _profiles_of(profile: String) -> Array:
	if profile == "both":
		return ["lent", "planing"]
	return [profile]


static func get_point(profile: String, pt: String) -> Dictionary:
	ensure()
	var pr := "lent" if profile == "both" else profile
	return pose_of()[pr][pt]


## Change une composante (kind "t" ou "r", axe 0..2). En mode « les deux », la même
## différence est ajoutée aux deux poses.
static func add_point(profile: String, pt: String, kind: String, axis: int, delta: float) -> void:
	ensure()
	for pr in _profiles_of(profile):
		var v: Vector3 = pose_of()[pr][pt][kind]
		v[axis] += delta
		# borné comme les curseurs : un glisser ne peut plus envoyer un point à des mètres
		v[axis] = clampf(v[axis], -T_LIMIT, T_LIMIT) if kind == "t" else clampf(v[axis], -90.0, 90.0)
		pose_of()[pr][pt][kind] = v
	revision += 1


static func set_point(profile: String, pt: String, kind: String, axis: int, value: float) -> void:
	ensure()
	for pr in _profiles_of(profile):
		var v: Vector3 = pose_of()[pr][pt][kind]
		v[axis] = value
		pose_of()[pr][pt][kind] = v
	revision += 1


## Décalage du point mélangé entre les deux poses (k_planing 0 = lent, 1 = planing).
static func blended(pt: String, k_planing: float, w: int = 0) -> Dictionary:
	ensure()
	# arrêt (0) -> planing (1) : positions en ligne droite, rotations « dépliées » (voir _unwrap)
	var k := clampf(k_planing, 0.0, 1.0)
	var ps := pose_of(w)
	var a: Dictionary = ps["lent"][pt]
	var b: Dictionary = ps["planing"][pt]
	return {"t": (a["t"] as Vector3).lerp(b["t"], k), "r": _r_from(pt, w).lerp(b["r"], k)}


## Rotation ARRÊT dépliée pour le fondu vers PLANING : chaque angle est ramené à moins de 180°
## de celui du planing (on tourne par le plus court chemin, -204° devient +156°), et la tête et
## le buste prennent le tour (±360°) le plus proche du bassin : les trois tournent dans le même
## sens au lieu de se vriller en tire-bouchon. Recalculé quand les réglages changent.
static var _rf := {}
static var _rf_rev := -1
static func _r_from(pt: String, w: int = 0) -> Vector3:
	if _rf_rev != revision:
		_rf_rev = revision
		_rf = {}
	var wk := 1 if _is_w(w) else 0
	if not _rf.has(wk):
		var ps := pose_of(wk)
		var rf := {}
		_rf[wk] = rf
		for p in POINTS:
			var a: Vector3 = ps["lent"][p[0]]["r"]
			var b: Vector3 = ps["planing"][p[0]]["r"]
			for ax in 3:
				a[ax] = b[ax] + wrapf(a[ax] - b[ax], -180.0, 180.0)
			rf[p[0]] = a
		var by: float = (rf["bassin"] as Vector3).y
		for p2 in ["buste", "tete"]:
			if not rf.has(p2):
				continue
			var v: Vector3 = rf[p2]
			var best := v.y
			for c in [v.y - 360.0, v.y + 360.0]:
				if absf(c - by) < absf(best - by):
					best = c
			v.y = best
			rf[p2] = v
	return _rf[wk].get(pt, pose_of(wk)["lent"][pt]["r"])


# --- Équipement (remi 14 déc.) : casque, harnais, gilet replacés en jeu ---------------------
## t = position (m), r = rotation (degrés), s = échelle par axe (1 = taille d'origine).
## Repère du perso au repos : X = sa gauche, Y = haut, Z = devant.
const GEAR_ITEMS := [["helmet", "CASQUE"], ["harness", "HARNAIS"], ["vest", "GILET"],
		["glasses", "LUNETTES"], ["cap", "CASQUETTE"]]
static var gear := {}

static func _gear_zero() -> Dictionary:
	var d := {}
	for it in GEAR_ITEMS:
		d[it[0]] = {"t": Vector3.ZERO, "r": Vector3.ZERO, "s": Vector3.ONE}
	return d


static func get_gear(item: String) -> Dictionary:
	ensure()
	return gear.get(item, {"t": Vector3.ZERO, "r": Vector3.ZERO, "s": Vector3.ONE})


static func set_gear(item: String, kind: String, axis: int, v: float) -> void:
	ensure()
	if not gear.has(item):
		return
	var e: Vector3 = gear[item][kind]
	e[axis] = v
	gear[item][kind] = e
	revision += 1


static func reset_gear(item: String) -> void:
	ensure()
	if gear.has(item):
		gear[item] = {"t": Vector3.ZERO, "r": Vector3.ZERO, "s": Vector3.ONE}
		revision += 1


## Transformation réglée d'une pièce, autour de son centre (repère du perso au repos).
static func gear_xform(item: String, pivot: Vector3) -> Transform3D:
	var e := get_gear(item)
	var sc: Vector3 = e["s"]
	sc = sc.clamp(Vector3.ONE * 0.3, Vector3.ONE * 3.0)
	var r: Vector3 = e["r"] * (PI / 180.0)
	var b := Basis.from_euler(r) * Basis.from_scale(sc)
	return Transform3D(Basis.IDENTITY, pivot + (e["t"] as Vector3)) * Transform3D(b, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)


static func gear_is_zero(item: String) -> bool:
	var e := get_gear(item)
	return e["t"] == Vector3.ZERO and e["r"] == Vector3.ZERO and e["s"] == Vector3.ONE


# --- Corps (règles de la chaîne de contraintes) ------------------------------------------

static func get_body(profile: String, key: String) -> float:
	ensure()
	return float(_b()["lent" if profile == "both" or is_step(profile) else profile].get(key, 0.0))


static func set_body(profile: String, key: String, v: float) -> void:
	ensure()
	if profile == "both" or is_step(profile):
		# les deux poses : on décale les deux du même écart, sans effacer leur différence
		var d := v - float(_b()["lent"].get(key, 0.0))
		for pr in ["lent", "planing"]:
			_b()[pr][key] = float(_b()[pr].get(key, 0.0)) + d
	else:
		_b()[profile][key] = v
	revision += 1


static func set_body_g(key: String, v: float) -> void:
	ensure()
	if _bg().has(key):
		_bg()[key] = v
		revision += 1


static func reset_body() -> void:
	ensure()
	if edit_wing:
		w_body = BODY_DEFAULTS.duplicate(true)
		w_body_g = BODY_G_DEFAULTS.duplicate()
	else:
		body = BODY_DEFAULTS.duplicate(true)
		body_g = BODY_G_DEFAULTS.duplicate()
	revision += 1


## Règles du corps mélangées entre ARRÊT (0) et PLANING (1), plus les réglages communs.
static func body_blend(k_planing: float, w: int = 0) -> Dictionary:
	ensure()
	var k := clampf(k_planing, 0.0, 1.0)
	var out := _bg(w).duplicate()
	var a: Dictionary = _b(w)["lent"]
	var b: Dictionary = _b(w)["planing"]
	for key in a:
		out[key] = lerpf(float(a[key]), float(b.get(key, a[key])), k)
	return out


## Rotation réglée d'un point (degrés, repère du réglage) en quaternion, mélangée entre les deux
## poses par slerp (pas de mélange d'angles d'Euler) et bornée à ±ROT_LIMIT par axe.
const ROT_LIMIT := 75.0
static func rot_q(r_deg: Vector3) -> Quaternion:
	var r := r_deg.clamp(Vector3.ONE * -ROT_LIMIT, Vector3.ONE * ROT_LIMIT) * (PI / 180.0)
	return Quaternion.from_euler(r)


static func blended_q(pt: String, k_planing: float, w: int = 0) -> Quaternion:
	ensure()
	var qa := rot_q(pose_of(w)["lent"][pt]["r"])
	var qb := rot_q(pose_of(w)["planing"][pt]["r"])
	return qa.slerp(qb, clampf(k_planing, 0.0, 1.0))


static func pose_is_zero(w: int = -1) -> bool:
	var ps := pose_of(w)
	for pr in ps:
		for pt in ps[pr]:
			if ps[pr][pt]["t"] != Vector3.ZERO or ps[pr][pt]["r"] != Vector3.ZERO:
				return false
	return true


# --- Sauvegarde --------------------------------------------------------------------------

static func _bank_dict(tc: Dictionary, tb: Dictionary, tbg: Dictionary, tp: Dictionary) -> Dictionary:
	var dc := {}
	for m in tc:
		var d := {}
		for k in tc[m]:
			d[k] = snappedf(float(tc[m][k]), 0.0001)
		dc[str(m)] = d
	var dp := {}
	for pr in tp:
		var d := {}
		for pt in tp[pr]:
			var t: Vector3 = tp[pr][pt]["t"]
			var r: Vector3 = tp[pr][pt]["r"]
			d[pt] = {"t": [snappedf(t.x, 0.0001), snappedf(t.y, 0.0001), snappedf(t.z, 0.0001)],
				"r": [snappedf(r.x, 0.01), snappedf(r.y, 0.01), snappedf(r.z, 0.01)]}
		dp[pr] = d
	var dco := {"global": {}}
	for pr in tb:
		var e := {}
		for k in tb[pr]:
			e[k] = snappedf(float(tb[pr][k]), 0.0001)
		dco[pr] = e
	for k in tbg:
		dco["global"][k] = snappedf(float(tbg[k]), 0.0001)
	return {"camera": dc, "corps": dco, "pose": dp}


static func to_dict() -> Dictionary:
	ensure()
	var sf := _bank_dict(cam, body, body_g, pose)
	var ds := {}
	for k in sail:
		ds[k] = snappedf(float(sail[k]), 0.0001)
	var dwg := {}
	for k in wing:
		dwg[k] = snappedf(float(wing[k]), 0.0001)
	var dsp := {}
	for pr in sail_pose:
		var v: Vector2 = sail_pose[pr]
		dsp[pr] = [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]
	var deq := {}
	for it in gear:
		var t: Vector3 = gear[it]["t"]
		var r: Vector3 = gear[it]["r"]
		var sv: Vector3 = gear[it]["s"]
		deq[it] = {"t": [snappedf(t.x, 0.0001), snappedf(t.y, 0.0001), snappedf(t.z, 0.0001)],
			"r": [snappedf(r.x, 0.01), snappedf(r.y, 0.01), snappedf(r.z, 0.01)],
			"s": [snappedf(sv.x, 0.001), snappedf(sv.y, 0.001), snappedf(sv.z, 0.001)]}
	var dkf := {}
	for st in kf:
		var e := {}
		for k in kf[st]:
			e[k] = snappedf(float(kf[st][k]), 0.0001)
		dkf[st] = e
	return {"version": 4, "mains_v": 2, "arret_v": 1, "keyframes": dkf, "camera": sf["camera"], "sail": ds, "wing": dwg, "wing_v": 3, "sail_pose": dsp, "corps": sf["corps"], "pose": sf["pose"], "equipement": deq,
		"camera_perso": _mine_dict(), "wingfoil": _bank_dict(w_cam, w_body, w_body_g, w_pose)}


static func _mine_dict() -> Dictionary:
	var out := {}
	for k in cam_mine:
		var e := {}
		for p in cam_mine[k]:
			e[p] = snappedf(float(cam_mine[k][p]), 0.0001)
		out[k] = e
	return out


## remi 22 déc. 22h30 : retour en arrière dans F4. Copie complète des réglages en mémoire.
static func _state() -> Array:
	return [cam, sail, wing, sail_pose, body, body_g, pose, kf, gear, w_cam, w_body, w_body_g, w_pose, cam_mine]


static func snapshot() -> Array:
	ensure()
	var out := []
	for d in _state():
		out.append((d as Dictionary).duplicate(true))
	return out


## Remet les réglages d'une copie (les dictionnaires gardent leur identité : ceux qui les lisent
## voient le changement, `revision` avance).
static func restore(snap: Array) -> void:
	var st := _state()
	if snap.size() != st.size():
		return
	for i in st.size():
		var d: Dictionary = st[i]
		d.clear()
		d.merge((snap[i] as Dictionary).duplicate(true))
	revision += 1


## Empreinte de tout ce qui n'est pas la caméra (corps, voile, wing, équipement).
static func rider_key() -> int:
	ensure()
	return snap_key([sail, wing, sail_pose, body, body_g, pose, kf, gear, w_body, w_body_g, w_pose])


static func snap_key(snap: Array) -> int:
	return var_to_str(snap).hash()


## Enregistre dans le projet (si on lance depuis l'éditeur) et dans user://.
## Rend la liste des chemins écrits.
static func save() -> Array:
	var txt := JSON.stringify(to_dict(), "  ")
	var out := []
	for p in [RES_PATH, USER_PATH]:
		if p.begins_with("res://"):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()
			out.append(ProjectSettings.globalize_path(p))
	return out


# --- Export lisible ------------------------------------------------------------------------

static func _fmt(v: float) -> String:
	var s := "%.3f" % v
	while s.ends_with("0") and not s.ends_with(".0"):
		s = s.substr(0, s.length() - 1)
	return s


static func _export_bank(lines: Array[String], who: String, tc: Dictionary, tb: Dictionary, tbg: Dictionary, tp: Dictionary) -> void:
	for vw in VIEWS:
		var m: int = vw[0]
		lines.append("[%s : CAMÉRA %s]  (camera_rig mode %d)" % [who, vw[1], m])
		for p in cam_params(m):
			if p[0] == "__":
				continue
			var v: float = tc[m][p[0]]
			var d: float = CAM_DEFAULTS[m][p[0]]
			var star := "*" if absf(v - d) > 0.00005 else " "
			lines.append("%s %-16s = %-9s %-3s  (code %s)  %s" % [star, p[0], _fmt(v), p[5], _fmt(d), p[1]])
		lines.append("")
	lines.append("[%s : CORPS]  règles de la pose (meshy_rider.gd)" % who)
	for p in BODY_G_PARAMS:
		if p[0] == "__":
			continue
		var v: float = tbg[p[0]]
		var d: float = BODY_G_DEFAULTS[p[0]]
		lines.append("%s %-16s = %-9s %-3s  (code %s)  %s" % ["*" if absf(v - d) > 0.00005 else " ", p[0], _fmt(v), p[5], _fmt(d), p[1]])
	for pr in PROFILES:
		lines.append("  Pose %s" % pr[1])
		for p in BODY_PARAMS:
			if p[0] == "__":
				continue
			var v: float = tb[pr[0]][p[0]]
			var d: float = BODY_DEFAULTS[pr[0]][p[0]]
			lines.append("%s %-16s = %-9s %-3s  (code %s)  %s" % ["*" if absf(v - d) > 0.00005 else " ", p[0], _fmt(v), p[5], _fmt(d), p[1]])
	lines.append("")
	lines.append("[%s : PERSONNAGE]  retouches par point, ajoutées à la pose du code" % who)
	lines.append("Repère : X vers le vent, Y vers le haut, Z vers le nez. T en cm, R en degrés.")
	for pr in all_profiles():
		lines.append("")
		lines.append("  Pose %s" % pr[1])
		var any := false
		for p in POINTS:
			var t: Vector3 = tp[pr[0]][p[0]]["t"]
			var r: Vector3 = tp[pr[0]][p[0]]["r"]
			if t == Vector3.ZERO and r == Vector3.ZERO:
				continue
			any = true
			var s := "  * %-26s" % p[1]
			if t != Vector3.ZERO:
				s += "  T X %+.1f  Y %+.1f  Z %+.1f" % [t.x * 100.0, t.y * 100.0, t.z * 100.0]
			if r != Vector3.ZERO:
				s += "  R X %+.1f  Y %+.1f  Z %+.1f" % [r.x, r.y, r.z]
			lines.append(s)
		if not any:
			lines.append("    (aucun décalage)")
	lines.append("")


static func export_text() -> String:
	ensure()
	var lines: Array[String] = []
	lines.append("WINDCHASERS - réglages caméra, voile et personnage")
	lines.append("Exporté le " + Time.get_datetime_string_from_system(false, true))
	lines.append("Les lignes marquées * diffèrent des valeurs du code.")
	lines.append("")
	lines.append("[WINDSURF : VOILE]  (windsurfer.gd, gréement et wishbone)")
	for p in SAIL_PARAMS:
		if p[0] == "__":
			continue
		var v: float = sail[p[0]]
		var d: float = SAIL_DEFAULTS[p[0]]
		var star := "*" if absf(v - d) > 0.00005 else " "
		lines.append("%s %-16s = %-9s %-3s  (code %s)  %s" % [star, p[0], _fmt(v), p[5], _fmt(d), p[1]])
	for pr in PROFILES:
		var v: Vector2 = sail_pose[pr[0]]
		var star := "*" if v != Vector2.ZERO else " "
		lines.append("%s position %-18s : penchée au vent %+.1f°, vers l'arrière %+.1f°" % [star, pr[1], v.x, v.y])
	lines.append("")
	_export_bank(lines, "WINDSURF", cam, body, body_g, pose)
	lines.append("")
	lines.append("[WINGFOIL : WING ET PLANCHE]  (wing_mode.gd, position de la wing, posture, planche)")
	for p in WING_PARAMS + BOARD_PARAMS:
		if p[0] == "__":
			continue
		var v: float = wing[p[0]]
		var d: float = WING_DEFAULTS[p[0]]
		lines.append("%s %-16s = %-9s %-3s  (code %s)  %s" % ["*" if absf(v - d) > 0.00005 else " ", p[0], _fmt(v), p[5], _fmt(d), p[1]])
	lines.append("")
	_export_bank(lines, "WINGFOIL", w_cam, w_body, w_body_g, w_pose)
	lines.append("JSON (data/reglages.json) :")
	lines.append(JSON.stringify(to_dict()))
	return "\n".join(lines)


static func export() -> Array:
	var txt := export_text()
	var out := []
	for p in [EXPORT_RES, EXPORT_USER]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()
			out.append(ProjectSettings.globalize_path(p))
	DisplayServer.clipboard_set(txt)
	return out
