// Ciel breton + couche de nuages volumétriques (raymarching), partagé par sky.gdshader
// (passe au quart de résolution, défaut) et sky_hq.gdshader (passe à mi-résolution).
// Le fichier qui inclut définit LOWRES_PASS et LOWRES_COLOR avant l'include.
//
// Unités : km, caméra à l'origine (sa hauteur est négligeable devant la couche nuageuse).
// Coût : la marche ne tourne que dans la passe basse résolution, avec cloud_steps pas et
// 2 échantillons d'ombre par pas ; la passe pleine résolution ne fait qu'un mélange.
// Aucun bruit aléatoire par pixel (pas de « jitter ») : nuages lisses, sans grain.

uniform vec3 zenith : source_color = vec3(0.25, 0.47, 0.72);
uniform vec3 horizon : source_color = vec3(0.70, 0.79, 0.85);
uniform vec3 below : source_color = vec3(0.36, 0.46, 0.5);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.52, 0.58, 0.66);
uniform float cover = 0.5;
uniform float clouds_on = 1.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float cloud_speed = 0.004;
uniform float sun_vis = 1.0;
uniform float rain = 0.0;
uniform vec3 sun_glow : source_color = vec3(0.0);   // lueur de l'horizon côté soleil (lever, coucher)
uniform int cloud_steps = 20;
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;   // carte météo 2D (amas)
uniform sampler3D cloud_shape : filter_linear, repeat_enable;          // forme 3D (bourgeons)
uniform sampler3D cloud_detail : filter_linear, repeat_enable;         // érosion des bords

const float C_BASE = 0.55;   // remi : nuages bas, proches et imposants
const float C_TOP = 2.3;
const float SIGMA = 16.0;      // extinction par km à densité 1
const float MAX_DIST = 26.0;   // au-delà, les nuages se fondent dans la brume d'horizon

float remap01(float x, float a, float b) {
	return clamp((x - a) / max(b - a, 1e-4), 0.0, 1.0);
}

vec3 cloud_drift() {
	// cloud_speed est en unités de carte par seconde (ancienne échelle 0,075 / km)
	vec2 w = wind_dir * TIME * cloud_speed / 0.075;
	return vec3(w.x, 0.0, w.y);
}

// Densité 0..1 en p (km). detail = érosion fine des bords (inutile pour les rayons d'ombre).
float cloud_density(vec3 p, vec3 drift, bool detail) {
	float h = (p.y - C_BASE) / (C_TOP - C_BASE);
	if (h < 0.0 || h > 1.0) return 0.0;
	vec3 q = p + drift;
	// carte météo : où sont les amas et jusqu'où ils montent
	float wm = smoothstep(0.28, 0.72, texture(cloud_noise, q.xz * 0.038).r);
	// couverture : même ciel « couvert » garde du relief et quelques trouées
	float cov = clamp(mix(0.12, 0.9, cover), 0.0, 0.92);
	float c = clamp(cov * (0.45 + 1.1 * wm), 0.0, 0.97);
	// profil vertical : base plate et nette, sommet arrondi plus haut dans les amas denses
	float top = mix(0.35, 1.0, wm * cov);
	float prof = smoothstep(0.0, 0.06, h) * (1.0 - smoothstep(top * 0.45, top, h));
	// stratus bas par temps couvert : nappe plus plate et plus régulière
	prof = max(prof, smoothstep(0.55, 0.95, cover) * smoothstep(0.0, 0.05, h) * (1.0 - smoothstep(0.12, 0.3, h)));
	float shp = smoothstep(0.25, 0.78, texture(cloud_shape, q * vec3(0.17, 0.3, 0.17)).r);
	float d = remap01(shp * prof, 1.0 - c, 1.0);
	if (detail && d > 0.0) {
		float det = texture(cloud_detail, q * vec3(0.9, 1.3, 0.9)).r;
		// bas des nuages : bords plus effilochés ; sommets : choux-fleurs plus ronds
		float er = mix(0.32, 0.18, h);
		d = remap01(d, det * er, 1.0);
	}
	return d;
}

// Fonction de phase Henyey-Greenstein normalisée (moyenne 1 sur la sphère).
float hg(float c, float g) {
	float g2 = g * g;
	return (1.0 - g2) / pow(1.0 + g2 - 2.0 * g * c, 1.5);
}

// Renvoie (lumière diffusée, transmittance) pour la direction d.
vec4 march_clouds(vec3 d, vec3 ld, vec3 lcol, int steps) {
	if (clouds_on < 0.5 || d.y <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
	float yy = max(d.y, 0.02);
	float t0 = C_BASE / yy;
	if (t0 > MAX_DIST) return vec4(0.0, 0.0, 0.0, 1.0);
	float t1 = min(C_TOP / yy, t0 + 7.0);
	float stp = (t1 - t0) / float(steps);
	vec3 drift = cloud_drift();
	float cs = dot(d, ld);
	// diffusion très avant (liseré d'argent face au soleil) + un peu arrière
	float ph = mix(hg(cs, 0.55), hg(cs, -0.15), 0.35);
	ph = mix(1.0, ph, 0.85);
	float sunk = mix(0.35, 1.0, sun_vis);
	float T = 1.0;
	vec3 L = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		float t = t0 + (float(i) + 0.5) * stp;
		vec3 p = d * t;
		float dn = cloud_density(p, drift, true);
		if (dn <= 0.001) continue;
		// ombre propre : 2 échantillons vers le soleil (forme seule)
		float o = cloud_density(p + ld * 0.12, drift, false) * 0.12
				+ cloud_density(p + ld * 0.45, drift, false) * 0.33;
		float beer = exp(-o * SIGMA * 0.9);
		// effet « poudre » : les bords fins s'éclairent moins côté soleil
		float powder = 1.0 - exp(-dn * 4.0);
		float h = clamp((p.y - C_BASE) / (C_TOP - C_BASE), 0.0, 1.0);
		vec3 amb = cloud_shade * mix(0.72, 1.18, h);
		vec3 sun = cloud_lit * lcol * beer * ph * mix(0.55, 1.0, powder) * sunk;
		vec3 S = amb + sun;
		// perspective aérienne : les nuages lointains se fondent dans l'horizon
		S = mix(horizon, S, exp(-t * 0.075));
		float a = 1.0 - exp(-dn * SIGMA * stp);
		L += T * a * S;
		T *= 1.0 - a;
		if (T < 0.02) break;
	}
	// approche de l'horizon : la couche s'amincit et se perd dans la brume
	float fade = smoothstep(0.0, 0.07, d.y) * (1.0 - smoothstep(MAX_DIST * 0.6, MAX_DIST, t0));
	T = mix(1.0, T, fade);
	L *= fade;
	return vec4(L, T);
}

vec3 sky_base(vec3 d, vec3 ld, vec3 lcol, bool cubemap) {
	float y = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(y, 0.0, 1.0), 0.5));
	col = mix(col, below, smoothstep(0.0, -0.25, y));
	float sd = max(dot(d, ld), 0.0);
	// soleil bas : bande chaude le long de l'horizon, plus intense vers le soleil,
	// qui remonte un peu dans le ciel (dégradé orangé -> bleu)
	vec2 dh = normalize(d.xz + vec2(1e-5));
	vec2 lh = normalize(ld.xz + vec2(1e-5));
	float az = dot(dh, lh) * 0.5 + 0.5;
	float band = exp(-max(y, 0.0) * 9.5);
	col += sun_glow * band * (0.25 + 0.75 * pow(az, 3.0)) * step(-0.02, y);
	col += lcol * (pow(sd, 4.0) * 0.12 + pow(sd, 48.0) * 0.4 + pow(sd, 600.0) * 1.2) * sun_vis;
	if (!cubemap) {
		col += lcol * smoothstep(0.99965, 0.99985, sd) * 24.0 * sun_vis;
	}
	return col;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 ld = LIGHT0_DIRECTION;
	vec3 lcol = LIGHT0_COLOR;
	if (LOWRES_PASS) {
		int n = AT_CUBEMAP_PASS ? 8 : cloud_steps;
		vec4 c = march_clouds(d, ld, lcol, n);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else {
		vec3 col = sky_base(d, ld, lcol, AT_CUBEMAP_PASS);
		if (clouds_on > 0.5 && d.y > 0.0) {
			vec4 c = LOWRES_COLOR;
			col = col * c.a + c.rgb;
		}
		// voile de brume au ras de l'horizon (plus épais sous la pluie)
		col = mix(col, horizon, (1.0 - smoothstep(0.0, 0.08 + rain * 0.25, max(d.y, 0.0))) * (0.6 + rain * 0.35) * step(0.0, d.y));
		COLOR = col;
	}
}
