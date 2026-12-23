extends RefCounted
## Réglages de COULEUR et de LUMIÈRE propres à chaque map : retoucher Hookoka ne change ni Port Gwen
## ni Dakala. Les valeurs par défaut (DEFAULT) sont neutres : une map sans entrée est rendue
## exactement comme avant. Lus par SkyEnv (ciel, lumière, brume, étalonnage), CloudShadow
## (hauteur des nuages) et Terrain / FarSync (montagne lointaine de Hookoka).
##
## Utilisation : MapLook.of(Terrain.map_id) -> Dictionary (DEFAULT + entrées de la map).
## Pour retoucher une map : modifier SEULEMENT son bloc dans MAPS.

const DEFAULT := {
	# lumière et étalonnage (multiplient le réglage météo / moment / style d'image)
	"sun_k": 1.0,            # énergie du soleil
	"sun_mul": Color(1, 1, 1),   # teinte de la lumière directe
	"amb_k": 1.0,            # lumière d'ambiance
	"exp_k": 1.0,            # exposition
	"bright": 1.0, "contrast": 1.0, "sat": 1.0,   # étalonnage final
	"glow_k": 1.0,           # halo
	# couleurs du ciel (multiplicateurs des couleurs du moment)
	"zen_mul": Color(1, 1, 1), "hor_mul": Color(1, 1, 1),
	"cloud_lit_mul": Color(1, 1, 1), "cloud_shade_mul": Color(1, 1, 1),
	"sun_glow_k": 1.0,       # lueur d'horizon du lever / coucher
	# hauteur de la couche de nuages (multiplicateurs de la hauteur météo)
	"cloud_base_k": 1.0, "cloud_top_k": 1.0,
	# brume de profondeur : teinte (mélange fog_tint_k, multiplié par la lumière basse si fog_tint_low),
	# bornes (-1 = inchangé), courbe, perspective aérienne, brouillard volumétrique
	"fog_tint": Color(1, 1, 1), "fog_tint_k": 0.0, "fog_tint_low": false,
	"fog_begin_max": -1.0, "fog_end_max": -1.0, "fog_curve": -1.0, "fog_curve_set": false, "fog_aerial": 0.5, "vol_density": -1.0,
	# montagne lointaine (Hookoka) : uniforms de far_mountain.gdshader + teinte de la brume
	"mount": {},
}

const MAPS := {
	# Port Gwen : brume bleue de perspective aérienne (îles lointaines)
	"porz_gwenn": {
		"fog_tint": Color(0.6, 0.7, 0.82), "fog_tint_k": 0.4,
		"fog_begin_max": 140.0, "fog_end_max": 3000.0, "fog_curve": 1.3, "fog_aerial": 0.6,
	},
	# Bretagne : même brume bleue, un peu plus loin (map plus large)
	"bretagne": {
		"fog_tint": Color(0.6, 0.7, 0.82), "fog_tint_k": 0.4,
		"fog_begin_max": 180.0, "fog_end_max": 3600.0, "fog_curve": 1.3, "fog_aerial": 0.6,
	},
	# Dakala : voile de poussière chaud, volume de brouillard presque nul
	"dakala": {
		"fog_tint": Color(0.78, 0.72, 0.62), "fog_tint_k": 0.35, "fog_tint_low": true,
		"fog_begin_max": 120.0, "fog_end_max": 4200.0, "fog_curve": 1.25, "fog_curve_set": true, "fog_aerial": 0.55, "vol_density": 0.0006,
	},
	# Hookoka : ciel et lumière inchangés ; seule la montagne lointaine est réglée ici
	"hookoka": {
		# 22 déc. (remi : "pas grandiose") : relief de la montagne lointaine exagéré en hauteur (1 = tel quel)
		"far_vscale": 1.15,
		# 22 déc. (remi : couleurs de la montagne fausses) : brume moins épaisse et plus verte, plus de
		# couleur dans les versants ; la brume suit l'horizon du ciel (lever, coucher) via far_sync.gd
		"mount": {"bright": 0.85, "final_sat": 1.0, "haze_max": 0.36,
			"haze_tint": Color(0.5, 0.68, 0.72), "haze_tint_k": 0.25},
	},
}

static func of(id: String) -> Dictionary:
	var d: Dictionary = DEFAULT.duplicate(true)
	var m: Dictionary = MAPS.get(id, {})
	for k in m:
		d[k] = m[k]
	return d
