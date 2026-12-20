// Réglage des matériaux de la map (outil Ctrl+M, scripts/ui/map_tune.gd).
// Valeurs neutres par défaut : aucun effet tant que l'outil n'y touche pas.
uniform float tune_gain = 1.0;    // luminosité
uniform float tune_con = 1.0;     // contraste (pivot 0,2)
uniform float tune_sat = 1.0;     // saturation
uniform float tune_hue = 0.0;     // teinte, degrés
uniform float tune_warm = 0.0;    // chaleur : > 0 plus chaud
uniform float tune_rough = 0.0;   // décalage de rugosité
uniform float tune_spec = 1.0;    // reflets

vec3 tune_col(vec3 c) {
	c *= tune_gain;
	c = max((c - 0.2) * tune_con + 0.2, vec3(0.0));
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, tune_sat);
	if (tune_hue != 0.0) {
		float a = radians(tune_hue);
		float cs = cos(a);
		float sn = sin(a);
		vec3 ax = vec3(0.57735027);
		c = c * cs + cross(ax, c) * sn + ax * dot(ax, c) * (1.0 - cs);
	}
	return c * vec3(1.0 + tune_warm, 1.0, 1.0 - tune_warm);
}
