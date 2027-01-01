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
uniform float cloud_type = 0.0;        // couche choisie par le joueur : 0 auto, 1 cumulus, 2 stratus (couche grise)
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;   // carte météo 2D (r : bruit, g : amas répartis)
uniform sampler3D cloud_shape : filter_linear, repeat_enable;          // forme 3D (fbm)
uniform sampler3D cloud_detail : filter_linear, repeat_enable;         // érosion (bulles de Worley)

// Côte (scripts/world/cloud_shadow.gd) : les amas grossissent en arrivant au-dessus du rivage du continent
uniform sampler2D coast_map : filter_linear, repeat_disable;
uniform float coast_k = 0.0;           // renfort de la carte météo au plus fort (0 = aucun)
uniform vec4 coast_rect = vec4(0.0, 0.0, 1.0, 1.0);   // x0, z0, largeur, hauteur de coast_map (km, monde)

uniform float edge_detail : hint_range(0.0, 1.0) = 1.0;   // 3e octave d'érosion (frisure des bords)
uniform float billow : hint_range(0.0, 1.0) = 1.0;   // gros choux-fleurs (creux entre les bulles)
uniform float interior : hint_range(0.0, 1.0) = 1.0;   // relief de densité à l'intérieur des nuages
const float SIGMA = 18.0;   // extinction par km à densité 1

float remap01(float x, float a, float b) {
	return clamp((x - a) / max(b - a, 1e-4), 0.0, 1.0);
}

// Dérive des nuages avec le vent (même formule dans le ciel et sur la carte d'ombres).
vec3 cloud_drift() {
	// wind_dir = direction VERS laquelle souffle le vent ; le champ est lu en p + drift, donc
	// le motif avance dans le sens opposé au décalage : on le prend négatif.
	vec2 w = -wind_dir * TIME * cloud_speed / 0.075;
	return vec3(w.x, 0.0, w.y);
}

// Forme : fbm 3D. Une 2e lecture à fréquence double ajoute des lobes moyens (les gros nuages ne
// sont plus de simples blobs lisses).
float cloud_form(vec3 q, float tow_k) {
	float a = textureLod(cloud_shape, q * vec3(0.27, 0.36, 0.27), 0.0).r;
	float b = textureLod(cloud_shape, q * vec3(0.62, 0.8, 0.62) + vec3(0.19, 0.5, 0.33), 0.0).r;
	return mix(a, b, 0.34 + 0.12 * tow_k);
}

// Densité grossière (carte météo + forme, sans érosion) : sert au test d'entrée, aux rayons
// d'ombre et à la carte d'ombres. hh reçoit la hauteur relative dans la couche.
// 23 dec. (remi : "nuages grossiers, forme trop simple") : types de nuages par zone (carte de
// type basse fréquence) : strato-cumulus étirés par le vent en rouleaux, cumulus classiques,
// cumulus congestus hauts ; déformation de domaine (formes non répétitives), cisaillement du
// vent (les sommets penchent sous le vent), 2e octave de forme (lobes moyens).
// marge : ce qui manque à la forme pour devenir un nuage (0 = bord, 1 = loin de tout nuage) ; le ciel
// s'en sert pour raccourcir ses pas près d'un bord.
float cloud_coarse_m(vec3 p, vec3 drift, out float hh, out float marge) {
	marge = 1.0;
	float lay = max(cloud_top - cloud_base, 0.05);
	float h = (p.y - cloud_base) / lay;
	hh = h;
	if (h <= 0.0 || h >= 1.0) return 0.0;
	vec3 q = (p + drift + vec3(cloud_seed.x, 0.0, cloud_seed.y)) * vec3(1.0 / cloud_scale, 1.0, 1.0 / cloud_scale);
	// carte météo : où sont les amas (tuile de 28 km, amas de 1 à 4 km). Le bruit normalisé
	// vaut ~0,5 en moyenne : le seuil descend avec la couverture demandée
	// canal vert : carte répartie (tools/carte_nuages.py), sans gros paquet qui reste d'un seul côté,
	// par exemple toute une partie au-dessus des terres (les nuages dérivent lentement)
	float wm = textureLod(cloud_noise, q.xz * 0.036, 0.0).g;
	float th = mix(0.74, 0.18, cover);
	float wc = wm;
	// perfs : la carte de la côte n'est lue que là où elle peut changer quelque chose
	if (coast_k > 0.0 && wm + coast_k > th && wm < th + 0.3) {
		vec2 g = p.xz + drift.xz - cloud_drift().xz;   // position au sol, sans la dérive
		wc += coast_k * textureLod(coast_map, (g - coast_rect.xy) / coast_rect.zw, 0.0).r;
	}
	float cvg = smoothstep(th, th + 0.3, wc);
	// couche grise : à forte quantité les trous se bouchent, la nappe devient continue
	float sheet = cloud_type > 1.5 ? smoothstep(0.55, 0.85, cover) : 0.0;
	cvg = max(cvg, sheet);
	if (cvg <= 0.002) return 0.0;
	// hauteur de la colonne : les gros amas montent en cumulus, les petits restent plats ;
	// par ciel de tempête tout est bas et plat
	float wm2 = textureLod(cloud_noise, q.xz * 0.11 + vec2(0.37, 0.61), 0.0).r;   // variété des hauteurs : tours et plats
	// type de nuage par grande zone (~15 km) : 0 strato-cumulus plat, 0,5 cumulus, 1 congestus ;
	// plus la couverture est forte plus le plat domine, la tempête est toute plate
	float ty = textureLod(cloud_noise, q.xz * 0.014 + vec2(0.71, 0.23), 0.0).r;
	ty = clamp((ty - 0.5) * 2.2 + 0.5, 0.0, 1.0);
	ty = ty - 0.35 * smoothstep(0.55, 0.95, cover) + 0.18 * (1.0 - smoothstep(0.1, 0.45, cover));
	ty = mix(ty, 0.0, cloud_dark);
	if (cloud_type > 1.5) ty = 0.0;
	else if (cloud_type > 0.5) ty = max(ty, 0.5);
	float flat_k = 1.0 - smoothstep(0.2, 0.5, ty);     // strato-cumulus
	float tow_k = smoothstep(0.6, 0.92, ty);           // congestus
	float tall = mix(0.22, 1.0, cvg * cvg) * mix(0.55, 1.25, smoothstep(0.25, 0.75, wm2));
	tall = mix(tall, 0.34, flat_k) * mix(1.0, 1.35, tow_k);
	tall = min(tall, 1.0);
	tall = mix(tall, mix(0.3, 0.55, wm), cloud_dark);
	// profil vertical : base plate et nette, sommet arrondi
	float prof = smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(tall * 0.35, tall, h));
	// nappe de stratocumulus par temps couvert
	float strat = smoothstep(0.62, 0.95, cover);
	if (cloud_type > 1.5) strat = 1.0;
	else if (cloud_type > 0.5) strat = 0.0;
	prof = max(prof, strat * smoothstep(0.0, 0.035, h) * (1.0 - smoothstep(mix(0.2, 0.45, cloud_dark), mix(0.45, 0.9, cloud_dark), h)));
	float t0 = mix(0.62, 0.3, cvg) - 0.16 * cloud_dark - 0.05 * flat_k;
	t0 = mix(t0, 0.08, sheet);
	// perfs : la forme (0..1) ne fait que réduire le profil ; sous le seuil la densité est nulle
	// quoi qu'il arrive, inutile de lire les deux textures 3D (résultat identique)
	marge = t0 - prof + 0.05;
	if (prof <= t0) return 0.0;
	// cisaillement : les sommets penchent sous le vent (jusqu'à ~450 m), irrégulièrement
	vec2 wd = normalize(wind_dir + vec2(1e-4));
	vec2 off = -wd * (h * h * (0.25 + 0.2 * wm2)) * mix(1.0, 0.4, flat_k);
	q.xz += off;
	// déformation de domaine basse fréquence : casse la régularité des lobes, formes organiques
	// (2 cartes 2D déjà lues : aucune lecture 3D de plus)
	q.xz += vec2(wm2 - 0.5, 0.5 - wm) * 1.3;
	// étirement le long du vent pour les strato-cumulus (rouleaux). Les coordonnées sont absolues
	// (jusqu'à 40 km avec la graine) : l'échelle doit rester la même partout. La faire varier avec
	// flat_k comprimait la forme en lamelles verticales ou l'étalait en dalle lisse entre deux
	// types de nuages ; on mélange donc les deux formes, pas leurs coordonnées.
	float shp = 0.0;
	if (flat_k < 1.0) shp = cloud_form(q, tow_k);
	if (flat_k > 0.0) {
		float along = dot(q.xz, wd) * mix(1.0, 0.42, 1.0 - 0.6 * cloud_dark);
		float across = dot(q.xz, vec2(-wd.y, wd.x)) * 1.3;
		vec3 qs = vec3(wd.x * along - wd.y * across, q.y, wd.y * along + wd.x * across);
		// la moyenne de deux bruits est plus molle : on lui rend son contraste
		float k1 = 1.0 - flat_k;
		shp = 0.5 + (mix(shp, cloud_form(qs, tow_k), flat_k) - 0.5) / sqrt(flat_k * flat_k + k1 * k1);
	}
	shp = clamp((shp - 0.5) * 1.18 + 0.5, 0.0, 1.0);
	float sd = shp * prof;
	marge = max(t0 - sd, 0.0);
	float d = smoothstep(t0, t0 + 0.12, sd);
	// densité : plus forte au coeur bas, plus légère vers le sommet
	d *= mix(0.7, 1.0, smoothstep(0.0, 0.2, h)) * mix(1.0, 0.65, smoothstep(0.45, 1.0, h));
	return d * 0.8;
}
float cloud_coarse(vec3 p, vec3 drift, out float hh) {
	float marge;
	return cloud_coarse_m(p, drift, hh, marge);
}

// Érosion fine des bords (bulles de Worley) appliquée à une densité grossière d > 0.
// 3 octaves : bulles de ~300 m (gros choux-fleurs), ~100 m (grumeaux), ~35 m (frisure des
// bords, visible surtout sur les nuages bas et proches). Les sommets gardent les bulles
// (aspect cumulus), les bases s'effilochent entre les bulles.
// texel = taille (km) d'un texel de la passe nuages à la distance du pas : les octaves d'érosion
// plus fines que ~3 texels sont fondues (sinon crénelage = grain en écailles). 0 = pleine finesse.
float cloud_erode(vec3 p, vec3 drift, float d, float h, float cd_texel) {
	vec3 q = p + drift;
	// l'érosion suit le cisaillement (sommets penchés) et se déforme avec un bruit moyen : les
	// bulles ne forment plus un réseau régulier, les bords s'effilochent en volutes
	vec2 wd = normalize(wind_dir + vec2(1e-4));
	q.xz -= wd * (h * h * 0.3);
	q += vec3(sin(q.z * 3.1 + q.y * 2.3), 0.0, cos(q.x * 2.7 - q.y * 1.9)) * (0.05 * edge_detail);
	// gros choux-fleurs (~600 m) : creux nets entre les bulles, surtout vers le sommet
	float det0 = textureLod(cloud_detail, q * vec3(0.4, 0.55, 0.4) + vec3(0.13), 0.0).r;
	float det = textureLod(cloud_detail, q * vec3(0.8, 1.1, 0.8), 0.0).r;   // 1 au centre des bulles
	det0 = clamp((det0 - 0.5) * 1.8 + 0.5, 0.0, 1.0);
	det = clamp((det - 0.5) * 1.8 + 0.5, 0.0, 1.0);
	float tops = smoothstep(0.0, 0.3, h);
	float er_n = mix(det, 1.0 - det, tops);
	er_n = mix(er_n, 1.0 - det0, 0.5 * tops * billow);
	float f2 = 1.0 - smoothstep(0.004, 0.018, cd_texel);   // octave ~80 m
	float f3 = 1.0 - smoothstep(0.0015, 0.006, cd_texel);  // octave ~30 m
	// perfs : une octave entièrement fondue (nuage lointain) n'est pas lue
	if (f2 > 0.0) {
		float det2 = clamp((textureLod(cloud_detail, q * vec3(2.7, 3.5, 2.7) + vec3(0.37), 0.0).r - 0.5) * 2.0 + 0.5, 0.0, 1.0);
		er_n = mix(er_n, 1.0 - det2, 0.34 * f2);
	}
	if (f3 > 0.0) {
		float det3 = textureLod(cloud_detail, q * vec3(7.3, 8.6, 7.3) + vec3(0.71), 0.0).r;
		er_n = mix(er_n, 1.0 - det3, 0.10 * edge_detail * f3);
	}
	float er = mix(0.30, 0.88, pow(h, 0.7)) * (1.0 + 0.3 * cloud_dark);
	float dd = min(remap01(d, er_n * er, 0.8) * 1.15, 1.0);
	// relief intérieur : le coeur des bulles est plus dense que les creux, donc plus sombre en
	// dessous et mieux ombré (auto-ombrage entre choux-fleurs)
	return dd * mix(1.0, mix(0.22, 1.0, 1.0 - er_n), interior * tops);
}

// Densité 0..1 au point p (km, monde). detail = érosion fine des bords.
float cloud_density_t(vec3 p, vec3 drift, bool detail, float texel) {
	float h;
	float d = cloud_coarse(p, drift, h);
	if (detail && d > 0.0) d = cloud_erode(p, drift, d, h, texel);
	return d;
}
float cloud_density(vec3 p, vec3 drift, bool detail) {
	return cloud_density_t(p, drift, detail, 0.0);
}
