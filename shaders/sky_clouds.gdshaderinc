// Ciel + couche de nuages volumétriques (raymarching), partagé par sky.gdshader
// (passe au quart de résolution, défaut) et sky_hq.gdshader (passe à mi-résolution).
// Le fichier qui inclut définit LOWRES_PASS et LOWRES_COLOR avant l'include.
//
// Forme des nuages : shaders/cloud_field.gdshaderinc (partagé avec la carte d'ombres au sol).
// Unités : km. Les nuages sont ancrés au monde (POSITION = caméra) : parallaxe en avançant.
// Coût : la marche ne tourne que dans la passe basse résolution ; chaque pas fait un test
// d'entrée à 2 lectures, et seulement dans le nuage l'érosion, 5 échantillons vers le soleil
// et 1 vers le haut. Aucun bruit aléatoire par pixel (pas de « jitter ») : nuages lisses, sans grain.

#include "res://shaders/cloud_field.gdshaderinc"

uniform vec3 zenith : source_color = vec3(0.25, 0.47, 0.72);
uniform vec3 horizon : source_color = vec3(0.70, 0.79, 0.85);
uniform vec3 below : source_color = vec3(0.36, 0.46, 0.5);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.52, 0.58, 0.66);
uniform float clouds_on = 1.0;
uniform float sun_vis = 1.0;
uniform float rain = 0.0;
uniform vec3 sun_glow : source_color = vec3(0.0);   // lueur de l'horizon côté soleil (lever, coucher)
uniform int cloud_steps = 64;
uniform float cloud_jitter = 0.0;   // décalage de départ par pixel (0 = aucun, bords lisses)
// Couches hautes en nappes 2D (pas de marche : 1 lecture de texture chacune, pleine résolution) :
// altocumulus à 3,6 km, voile d'altostratus à 4,5 km, cirrus à 8 km. Textures tuilables
// (assets/textures/sky), opacités high_k (x cirrus, y altocumulus, z voile) et rotation/graine
// high_par (x, y : décalage en km ; z : échelle ; w : angle) posées par cloud_shadow.gd.
uniform sampler2D high_cirrus : filter_linear_mipmap, repeat_enable;
uniform sampler2D high_alto : filter_linear_mipmap, repeat_enable;
uniform sampler2D high_veil : filter_linear_mipmap, repeat_enable;
uniform vec4 high_k = vec4(0.0);
uniform vec4 high_par = vec4(0.0, 0.0, 1.0, 0.0);

const float MAX_DIST = 30.0;   // au-delà, les nuages se fondent dans la brume d'horizon

// Fonction de phase Henyey-Greenstein normalisée (moyenne 1 sur la sphère).
float hg(float c, float g) {
	float g2 = g * g;
	return (1.0 - g2) / pow(1.0 + g2 - 2.0 * g * c, 1.5);
}

// Deux lobes : très avant (liseré d'argent face au soleil) + un peu arrière.
float phase2(float cs, float k) {
	return mix(hg(cs, 0.72 * k), hg(cs, -0.22 * k), 0.3);
}

// Épaisseur optique vers le soleil (5 échantillons, le premier avec les détails des bords).
float light_od(vec3 p, vec3 ld, vec3 drift) {
	float od = cloud_density(p + ld * 0.03, drift, true) * 0.05;
	od += cloud_density(p + ld * 0.10, drift, false) * 0.09;
	od += cloud_density(p + ld * 0.24, drift, false) * 0.18;
	od += cloud_density(p + ld * 0.55, drift, false) * 0.40;
	od += cloud_density(p + ld * 1.20, drift, false) * 0.65;
	return od;
}

// Renvoie (lumière diffusée, transmittance) pour la direction d (caméra en cam, km).
vec4 march_clouds(vec3 d, vec3 cam, vec3 ld, vec3 lcol, int steps, float jit) {
	if (clouds_on < 0.5 || d.y <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
	float yy = max(d.y, 0.012);
	float t0 = cloud_base / yy;
	if (t0 > MAX_DIST) return vec4(0.0, 0.0, 0.0, 1.0);
	float t1 = min(cloud_top / yy, t0 + 4.5);
	float stp = (t1 - t0) / float(steps);
	vec3 drift = cloud_drift() + vec3(cam.x, 0.0, cam.z);
	float cs = dot(d, ld);
	float sunk = mix(0.3, 1.0, sun_vis);
	// multi-diffusion approchée (3 octaves : atténuation, extinction et phase divisées par 2)
	float ph0 = phase2(cs, 1.0);
	float ph1 = phase2(cs, 0.5);
	float ph2 = phase2(cs, 0.25);
	// 19 dec : nuages plus blancs (remi : "sales") -> ombres moins sombres et moins bleues
	vec3 shade_w = mix(cloud_shade, cloud_lit, 0.35);
	vec3 amb_top = mix(shade_w, cloud_lit, 0.9);
	float T = 1.0;
	vec3 L = vec3(0.0);
	float t = t0 + jit * stp * cloud_jitter;
	for (int i = 0; i < steps; i++) {
		vec3 p = vec3(0.0, cam.y, 0.0) + d * (t + 0.5 * stp);
		t += stp;
		// test d'entrée bon marché (2 lectures) ; érosion et lumière seulement dans le nuage
		float h;
		float dn = cloud_coarse(p, drift, h);
		if (dn <= 0.002) continue;
		dn = cloud_erode(p, drift, dn, h);
		if (dn <= 0.002) continue;
		float od = light_od(p, ld, drift) * SIGMA;
		// soleil : Beer multi-octaves + « poudre » (les bords fins s'éclairent moins)
		float beer = exp(-od) * ph0 + 0.5 * exp(-od * 0.5) * ph1 + 0.25 * exp(-od * 0.25) * ph2;
		float powder = 1.0 - exp(-dn * 7.0);
		vec3 sun = cloud_lit * lcol * beer * mix(0.7, 1.0, powder) * sunk * 1.45;
		// ambiance : ciel au-dessus (clair), sol/ombre en dessous ; assombrie sous un nuage épais
		float up = cloud_density(p + vec3(0.0, 0.2, 0.0), drift, false);
		vec3 amb = mix(shade_w * 0.95, amb_top, h) * mix(1.0, 0.6, min(up * 2.0, 1.0));
		vec3 S = amb + sun;
		// blanc : on rapproche la teinte du gris neutre (le beige venait de la lumière chaude et de l'ombre bleue)
		S = mix(vec3(dot(S, vec3(0.333))), S, 0.7);
		// perspective aérienne : les nuages lointains se fondent dans l'horizon
		S = mix(horizon, S, exp(-t * 0.04));
		float a = 1.0 - exp(-dn * SIGMA * stp);
		L += T * a * S;
		T *= 1.0 - a;
		if (T < 0.015) break;
	}
	// approche de l'horizon : la couche s'amincit et se perd dans la brume
	float fade = smoothstep(0.0, 0.05, d.y) * (1.0 - smoothstep(MAX_DIST * 0.6, MAX_DIST, t0));
	T = mix(1.0, T, fade);
	L *= fade;
	return vec4(L, T);
}

// Coordonnées (km) du point où le rayon d perce la nappe à la hauteur h, avec dérive du vent
// d'altitude (plus rapide, tourné de 25°) et rotation de session.
vec2 layer_uv(vec3 d, vec3 cam, float h, float speed_k) {
	vec2 w = cam.xz + d.xz * (h / max(d.y, 0.01));
	float ca = cos(high_par.w);
	float sa = sin(high_par.w);
	w = vec2(ca * w.x - sa * w.y, sa * w.x + ca * w.y);
	vec2 wd = normalize(wind_dir);
	wd = vec2(0.906 * wd.x - 0.423 * wd.y, 0.423 * wd.x + 0.906 * wd.y);
	w += wd * TIME * cloud_speed / 0.075 * speed_k + high_par.xy;
	return w * high_par.z;
}

// Nappes hautes composées sous les cumulus (elles sont au-dessus, donc derrière).
vec3 high_layers(vec3 col, vec3 d, vec3 cam, vec3 ld, vec3 lcol) {
	if (d.y <= 0.004 || dot(high_k.xyz, vec3(1.0)) <= 0.001) return col;
	float cs = dot(d, ld);
	float glow = hg(cs, 0.7);                       // diffusion avant : halo autour du soleil
	float hz = smoothstep(0.0, 0.09, d.y);          // la nappe s'amincit à l'horizon
	float sunk = mix(0.35, 1.0, sun_vis);
	vec3 lit = cloud_lit * (0.55 + 0.5 * lcol * sunk);
	// --- altocumulus (3,6 km) : cellules épaisses au centre (plus sombres), bords translucides
	if (high_k.y > 0.001) {
		vec2 uv = layer_uv(d, cam, 3.6, 1.6);
		float a = textureLod(high_alto, uv * 0.05, clamp(2.5 - d.y * 6.0, 0.0, 5.0)).r;
		a = smoothstep(0.08, 0.6, a) * high_k.y * hz;
		vec3 c = mix(lit, cloud_shade * 1.1, a * 0.6) + lit * glow * 0.15 * sunk * (1.0 - a);
		c = mix(horizon, c, exp(-3.6 / max(d.y, 0.05) * 0.028));
		col = mix(col, c, a);
	}
	// --- voile d'altostratus (4,5 km) : gris lumineux, soleil blafard à travers
	if (high_k.z > 0.001) {
		vec2 uv = layer_uv(d, cam, 4.5, 1.3);
		float a = textureLod(high_veil, uv * 0.03, clamp(2.5 - d.y * 6.0, 0.0, 5.0)).r;
		a = smoothstep(0.1, 0.9, a) * high_k.z * hz;
		vec3 c = mix(lit * 0.92, cloud_shade * 1.25, a * 0.5) + lit * glow * 0.25 * sunk;
		c = mix(horizon, c, exp(-4.5 / max(d.y, 0.05) * 0.028));
		col = mix(col, c, a);
	}
	// --- cirrus (8 km) : fibres fines, très claires, qui s'embrasent au soleil bas
	if (high_k.x > 0.001) {
		vec2 uv = layer_uv(d, cam, 8.0, 0.9);
		float a = textureLod(high_cirrus, uv * 0.022, clamp(2.5 - d.y * 6.0, 0.0, 5.0)).r;
		a = smoothstep(0.05, 0.7, a) * high_k.x * hz;
		vec3 c = lit * (0.9 + 0.5 * glow * sunk) + sun_glow * 0.6;
		c = mix(horizon, c, exp(-8.0 / max(d.y, 0.05) * 0.02));
		col = mix(col, c, a * 0.85);
	}
	return col;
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
		int n = AT_CUBEMAP_PASS ? 12 : cloud_steps;
		// décalage de départ fixe par pixel (bruit à gradients entrelacés, immobile dans le
		// temps) : casse les strates de la marche sans grain animé
		float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec4 c = march_clouds(d, POSITION * 0.001, ld, lcol, n, jit);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else {
		vec3 col = sky_base(d, ld, lcol, AT_CUBEMAP_PASS);
		if (clouds_on > 0.5) {
			col = high_layers(col, d, POSITION * 0.001, ld, lcol);
		}
		if (clouds_on > 0.5 && d.y > 0.0) {
			vec4 c = LOWRES_COLOR;
			col = col * c.a + c.rgb;
		}
		// voile de brume au ras de l'horizon (plus épais sous la pluie)
		col = mix(col, horizon, (1.0 - smoothstep(0.0, 0.07 + rain * 0.1, max(d.y, 0.0))) * (0.6 + rain * 0.25) * step(0.0, d.y));
		COLOR = col;
	}
}
