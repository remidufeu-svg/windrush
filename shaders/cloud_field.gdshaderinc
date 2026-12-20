// Champ de nuages partagé par le ciel (sky_clouds.gdshaderinc) et la carte d'ombres des nuages
// (cloud_shadow_map.gdshader). Toute modification de forme doit rester ici pour que l'ombre au
// sol corresponde exactement au nuage dans le ciel.
//
// Unités : km, coordonnées monde (le ciel ajoute la position de la caméra : les nuages sont
// ancrés au monde, ils défilent en parallaxe quand on avance).

uniform float cover = 0.5;             // couverture 0..1 (météo)
uniform float cloud_dark = 0.0;        // 0 beau temps .. 1 ciel bas de tempête (stratus déchirés)
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float cloud_speed = 0.004;     // ancienne échelle : unités de carte par seconde
uniform float cloud_base = 0.33;       // base de la couche (km)
uniform float cloud_top = 1.55;        // sommet de la couche (km)
uniform vec2 cloud_seed = vec2(0.0);   // décalage de session (km) : un ciel différent à chaque partie
uniform float cloud_scale = 1.0;       // taille des amas de session (0,8 petits cumulus .. 1,3 gros)
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;   // carte météo 2D (amas)
uniform sampler3D cloud_shape : filter_linear, repeat_enable;          // forme 3D (fbm)
uniform sampler3D cloud_detail : filter_linear, repeat_enable;         // érosion (bulles de Worley)

const float SIGMA = 18.0;   // extinction par km à densité 1

float remap01(float x, float a, float b) {
	return clamp((x - a) / max(b - a, 1e-4), 0.0, 1.0);
}

// Dérive des nuages avec le vent (même formule dans le ciel et sur la carte d'ombres).
vec3 cloud_drift() {
	vec2 w = wind_dir * TIME * cloud_speed / 0.075;
	return vec3(w.x, 0.0, w.y);
}

// Densité 0..1 au point p (km, monde). detail = érosion fine des bords (inutile pour les
// rayons d'ombre lointains).
// Densité grossière (carte météo + forme, sans érosion) : sert au test d'entrée, aux rayons
// d'ombre et à la carte d'ombres. hh reçoit la hauteur relative dans la couche.
float cloud_coarse(vec3 p, vec3 drift, out float hh) {
	float lay = max(cloud_top - cloud_base, 0.05);
	float h = (p.y - cloud_base) / lay;
	hh = h;
	if (h <= 0.0 || h >= 1.0) return 0.0;
	vec3 q = (p + drift + vec3(cloud_seed.x, 0.0, cloud_seed.y)) * vec3(1.0 / cloud_scale, 1.0, 1.0 / cloud_scale);
	// carte météo : où sont les amas (tuile de 28 km, amas de 1 à 4 km). Le bruit normalisé
	// vaut ~0,5 en moyenne : le seuil descend avec la couverture demandée
	float wm = textureLod(cloud_noise, q.xz * 0.036, 0.0).r;
	float th = mix(0.74, 0.18, cover);
	float cvg = smoothstep(th, th + 0.3, wm);
	if (cvg <= 0.002) return 0.0;
	// hauteur de la colonne : les gros amas montent en cumulus, les petits restent plats ;
	// par ciel de tempête tout est bas et plat
	float tall = mix(0.26, 1.0, cvg * cvg);
	tall = mix(tall, mix(0.3, 0.55, wm), cloud_dark);
	// profil vertical : base plate et nette, sommet arrondi
	float prof = smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(tall * 0.45, tall, h));
	// nappe de stratocumulus par temps couvert
	float strat = smoothstep(0.62, 0.95, cover);
	prof = max(prof, strat * smoothstep(0.0, 0.035, h) * (1.0 - smoothstep(mix(0.2, 0.45, cloud_dark), mix(0.45, 0.9, cloud_dark), h)));
	// forme : fbm 3D ; seuil remonté par (1 - couverture), rampe douce (bords fondus : la passe
	// basse résolution du ciel ne supporte pas les bords durs)
	float shp = textureLod(cloud_shape, q * vec3(0.19, 0.27, 0.19), 0.0).r;
	float sd = shp * prof;
	float t0 = mix(0.62, 0.3, cvg) - 0.16 * cloud_dark;
	float d = smoothstep(t0, t0 + 0.36, sd);
	// densité : plus forte au coeur bas, plus légère vers le sommet
	d *= mix(0.7, 1.0, smoothstep(0.0, 0.2, h)) * mix(1.0, 0.65, smoothstep(0.45, 1.0, h));
	return d;
}

// Érosion fine des bords (bulles de Worley) appliquée à une densité grossière d > 0.
float cloud_erode(vec3 p, vec3 drift, float d, float h) {
	vec3 q = p + drift;
	float det = textureLod(cloud_detail, q * vec3(0.8, 1.1, 0.8), 0.0).r;   // 1 au centre des bulles
	// base : bords effilochés (entre les bulles) ; sommets : choux-fleurs (les bulles restent)
	float er_n = mix(det, 1.0 - det, smoothstep(0.0, 0.3, h));
	// seconde octave plus fine : grumeaux visibles de près (nuages bas, tempête)
	float det2 = textureLod(cloud_detail, q * vec3(2.7, 3.5, 2.7) + vec3(0.37), 0.0).r;
	er_n = mix(er_n, 1.0 - det2, 0.3);
	float er = mix(0.24, 0.46, h) * (1.0 + 0.3 * cloud_dark);
	return remap01(d, er_n * er, 1.0);
}

// Densité 0..1 au point p (km, monde). detail = érosion fine des bords.
float cloud_density(vec3 p, vec3 drift, bool detail) {
	float h;
	float d = cloud_coarse(p, drift, h);
	if (detail && d > 0.0) d = cloud_erode(p, drift, d, h);
	return d;
}
