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
uniform float clear_blue = 0.0;   // beau temps (0..1) : autour du soleil haut, le bleu s'éclaire au lieu de virer au gris
uniform vec3 sun_glow : source_color = vec3(0.0);   // lueur de l'horizon côté soleil (lever, coucher)
uniform int cloud_steps = 64;
uniform float edge_sharp : hint_range(0.0, 1.0) = 0.3;   // dureté des bords (passe basse résolution)
uniform float cloud_jitter = 0.15;   // décalage de départ par pixel (bruit à gradients entrelacés, immobile) : casse le crénelage en strates
// Couches hautes en nappes 2D (pas de marche : 1 lecture de texture chacune, pleine résolution) :
// altocumulus à 3,6 km, voile d'altostratus à 4,5 km, cirrus à 8 km. Textures tuilables
// (assets/textures/sky), opacités high_k (x cirrus, y altocumulus, z voile, w filaments à 10 km) et rotation/graine
// high_par (x, y : décalage en km ; z : échelle ; w : angle) posées par cloud_shadow.gd.
uniform sampler2D high_cirrus : filter_linear_mipmap, repeat_enable;
uniform sampler2D high_alto : filter_linear_mipmap, repeat_enable;
uniform sampler2D high_veil : filter_linear_mipmap, repeat_enable;
uniform vec4 high_k = vec4(0.0);
uniform vec4 high_par = vec4(0.0, 0.0, 1.0, 0.0);
// Traînées d'avion (scripts/world/contrails.gd) : trail_pos = tête (km, monde) et direction ;
// trail_par = durée de vie (s), graine, opacité
const int TRAIL_N = 2;
const float TRAIL_H = 10.5;   // altitude (km)
const float TRAIL_V = 0.23;   // vitesse de l'avion (km/s)
uniform vec4 trail_pos[TRAIL_N];
uniform vec4 trail_par[TRAIL_N];

#ifndef TEXEL_K
#define TEXEL_K 0.0045   // km de texel par km de distance (quart de résolution) ; sky_hq : moitié
#endif
const float T_FIN = 0.12;      // transparence restante sous laquelle on cesse de calculer le nuage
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

// Épaisseur optique vers le soleil (5 échantillons). Les 3 premiers (20 m, 70 m, 160 m) lisent
// l'érosion fine : chaque bulle projette une petite ombre sur sa voisine, c'est ce qui donne le
// relief « choux-fleurs » au lieu d'un volume lisse.
// fin = faux : le point est presque caché par le nuage devant lui, l'érosion n'y change plus rien.
float light_od(vec3 p, vec3 ld, vec3 drift, float tx, bool fin) {
	float od = cloud_density_t(p + ld * 0.015, drift, fin, tx) * 0.05;
	od += cloud_density_t(p + ld * 0.05, drift, fin, tx) * 0.09;
	od += cloud_density_t(p + ld * 0.13, drift, fin, tx) * 0.14;
	od += cloud_density(p + ld * 0.36, drift, false) * 0.32;
	od += cloud_density(p + ld * 0.90, drift, false) * 0.64;
	return od;
}

// Renvoie (lumière diffusée, transmittance) pour la direction d (caméra en cam, km).
vec4 march_clouds(vec3 d, vec3 cam, vec3 ld, vec3 lcol, int steps, float jit) {
	if (clouds_on < 0.5 || d.y <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
	float yy = max(d.y, 0.012);
	float t0 = cloud_base / yy;
	if (t0 > MAX_DIST) return vec4(0.0, 0.0, 0.0, 1.0);
	float t1 = min(cloud_top / yy, t0 + 4.5);
	// pas GEOMETRIQUES (fins pres de la camera, larges au loin) : un nuage proche n'est plus tranche en
	// strates epaisses ; un nuage lointain, petit a l'ecran, garde des pas larges. Decalage par pixel complet.
	float rr = pow(max(t1 / t0, 1.0001), 1.0 / float(steps));
	vec3 drift = cloud_drift() + vec3(cam.x, 0.0, cam.z);
	float cs = dot(d, ld);
	float sunk = mix(0.3, 1.0, sun_vis);
	// multi-diffusion approchée (3 octaves : atténuation, extinction et phase divisées par 2)
	float ph0 = phase2(cs, 1.0);
	float ph1 = phase2(cs, 0.5);
	float ph2 = phase2(cs, 0.25);
	// 19 dec : nuages plus blancs (remi : "sales") -> ombres moins sombres et moins bleues
	vec3 shade_w = mix(cloud_shade, cloud_lit, 0.04);
	vec3 amb_top = mix(shade_w, cloud_lit, 0.9);
	// soleil bas (lever, coucher) : l'ombre prend la couleur du ciel (violet-bleu froid), la
	// lumière directe reste dorée mais non teintée deux fois (cloud_lit est déjà chaud)
	float low = 1.0 - smoothstep(0.08, 0.42, ld.y);
	vec3 cool = mix(zenith, vec3(dot(horizon, vec3(0.333))), 0.45) * 1.15;
	shade_w = mix(shade_w, cool * 0.5, low * 0.9);
	amb_top = mix(amb_top, cool * 1.0 + cloud_lit * 0.12, low * 0.7);
	vec3 sun_tint = lcol * mix(vec3(1.0), cloud_lit, 0.2);
	float T = 1.0;
	vec3 L = vec3(0.0);
	float t = t0 * pow(rr, jit * cloud_jitter);
	// pas adaptatif : grands pas dans le ciel vide, pas divisés par 2 dès qu'on est dans un nuage
	// (les pas fixes de ~48 découpaient les nuages en strates : grain en écailles)
	bool fine = false;
	// Entrée dans un nuage : pas très courts qui s'allongent ensuite. C'est la surface qu'on voit ;
	// avec de grands pas, le décalage par pixel y dessinait des hachures répétées (nuages lointains).
	bool pres = false;   // tout près d'un bord : pas courts pour ne pas sauter les bouts fins (bords dentelés)
	float fk = 1.0;      // longueur du pas dans le nuage, en part d'un grand pas (exposant)
	float t_hit = 0.0;   // le nuage commence avant cette distance : on ne repasse pas en grands pas
	float t_vide = t;    // dernier point lu hors du nuage
	for (int i = 0; i < steps * 4; i++) {
		if (t >= t1) break;
		float tn = t * ((fine || pres) ? pow(rr, fine ? fk : 0.35) : rr);
		float stp = tn - t;
		vec3 p = vec3(0.0, cam.y, 0.0) + d * (t + 0.5 * stp);
		float tm = t + 0.5 * stp;
		t = tn;
		// test d'entrée bon marché (2 lectures) ; érosion et lumière seulement dans le nuage
		float h;
		float marge;
		float dn = cloud_coarse_m(p, drift, h, marge);
		bool was_fine = fine;
		fine = dn > 0.002 || (was_fine && t < t_hit);
		if (!fine) { t_vide = tm; pres = marge < 0.15; continue; }
		if (!was_fine) {
			// Entrée dans un nuage : on cherche sa surface entre le dernier point vide et celui-ci, et les
			// pas fins partent de là. Les faire partir du grand pas précédent alignait les lectures sur des
			// sphères autour de la caméra : stries en couches sur les bords.
			t_hit = t;
			float ta = t_vide;
			float tb = tm;
			for (int k = 0; k < 5; k++) {
				float tc = 0.5 * (ta + tb);
				float hc;
				if (cloud_coarse(vec3(0.0, cam.y, 0.0) + d * tc, drift, hc) > 0.002) tb = tc; else ta = tc;
			}
			t = ta;
			fk = 0.12;
			continue;
		}
		if (dn <= 0.002) continue;
		dn = cloud_erode(p, drift, dn, h, t * TEXEL_K);
		if (dn <= 0.002) continue;
		// perfs : plus on s'enfonce dans le nuage, moins ce qu'on y lit compte dans l'image : pas plus longs
		fk = min(fk * 1.3, mix(1.0, 0.5, T));
		float od = light_od(p, ld, drift, t * TEXEL_K, T > 0.4) * SIGMA * 1.35;
		// soleil : Beer multi-octaves + « poudre » (les bords fins s'éclairent moins)
		float beer = exp(-od) * ph0 + 0.5 * exp(-od * 0.5) * ph1 + 0.25 * exp(-od * 0.25) * ph2;
		float powder = 1.0 - exp(-dn * 7.0);
		vec3 sun = sun_tint * beer * mix(0.5, 1.0, powder) * sunk * mix(1.9, 2.3, low);
		// ambiance : ciel au-dessus (clair), sol/ombre en dessous ; assombrie sous un nuage épais
		float up = cloud_density(p + vec3(0.0, 0.2, 0.0), drift, false);
		vec3 amb = mix(shade_w * 0.62, amb_top, pow(clamp(h, 0.0, 1.0), 0.8)) * mix(1.0, 0.42, min(up * 2.4, 1.0));
		vec3 S = amb + sun;
		// blanc : on rapproche la teinte du gris neutre (le beige venait de la lumière chaude et de l'ombre bleue)
		S = mix(vec3(dot(S, vec3(0.333))), S, mix(0.7, 0.95, low));
		// perspective aérienne : les nuages lointains se fondent dans l'horizon
		S = mix(horizon, S, exp(-t * 0.04));
		float a = 1.0 - exp(-dn * SIGMA * stp);
		L += T * a * S;
		T *= 1.0 - a;
		if (T < T_FIN) break;
	}
	// fond de nuage presque opaque non calculé : rendu opaque, avec la couleur moyenne déjà trouvée
	// (fondu continu : aucun contour)
	float T2 = max(T - T_FIN, 0.0) / (1.0 - T_FIN);
	L *= (1.0 - T2) / max(1.0 - T, 1e-4);
	T = T2;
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
	w -= wd * TIME * cloud_speed / 0.075 * speed_k;   // le motif avance VERS wd (w = point de lecture)
	w += high_par.xy;
	return w * high_par.z;
}

// Traînées d'avion : distance à une droite dans le plan de vol ; l'âge augmente en s'éloignant
// derrière l'avion et élargit, adoucit puis efface la traînée.
vec3 contrails(vec3 col, vec3 d, vec3 cam, vec3 ld, vec3 lcol) {
	if (d.y <= 0.05 || trail_par[0].z + trail_par[1].z <= 0.001) return col;
	float r = TRAIL_H / d.y;
	vec2 w = cam.xz + d.xz * r;
	vec2 rad = normalize(d.xz + vec2(1e-5));
	float sunk = mix(0.35, 1.0, sun_vis);
	vec3 lit = cloud_lit * (0.62 + 0.55 * lcol * sunk) * (1.0 + 0.4 * hg(dot(d, ld), 0.6) * sunk * 0.3) + sun_glow * 0.6;
	lit = mix(horizon, lit, exp(-r * 0.018));
	for (int i = 0; i < TRAIL_N; i++) {
		vec4 q = trail_par[i];
		if (q.z <= 0.001) continue;
		vec2 v = w - trail_pos[i].xy;
		vec2 dir = trail_pos[i].zw;
		float s = -dot(v, dir);               // km derrière l'avion
		float age = s / TRAIL_V;
		if (age <= 0.25 || age >= q.x) continue;
		float x = dot(v, vec2(-dir.y, dir.x));
		float old = age / q.x;
		float wid = 0.016 + 0.0011 * age;     // demi-largeur (km) : 16 m, puis +1,1 m par seconde
		if (abs(x) > wid * 4.0 + 0.6) continue;
		// ondulation et effilochage, nuls près de l'avion
		vec2 nuv = vec2(s * 0.021, x * 0.05) + q.y;
		float n1 = textureLod(cloud_noise, nuv, 0.0).r - 0.5;
		float n2 = textureLod(cloud_noise, nuv * vec2(9.0, 14.0) + 0.31, 0.0).r;
		x += n1 * min(age * 0.004, 0.7);
		// taille d'un pixel projetée en travers de la traînée : jamais plus fine, seulement plus pâle
		float px = 0.0009 * r * (1.0 + abs(dot(rad, vec2(-dir.y, dir.x))) / d.y);
		float ws = max(wid, px);
		// deux filets de moteurs qui se rejoignent en ~25 s
		float sep = 0.03 * (1.0 - smoothstep(6.0, 25.0, age));
		float xx = abs(abs(x) - sep) / ws;
		float a = exp(-xx * xx) * wid / ws;
		a *= smoothstep(0.25, 1.2, age) * (1.0 - smoothstep(0.45, 1.0, old));
		a *= mix(1.0, smoothstep(0.25, 0.7, n2), smoothstep(15.0, 120.0, age) * 0.75);
		a *= mix(0.85, 0.4, smoothstep(0.0, 200.0, age)) * q.z * smoothstep(0.05, 0.16, d.y);
		col = mix(col, lit, a);
	}
	return col;
}

// Nappes hautes composées sous les cumulus (elles sont au-dessus, donc derrière).
vec3 high_layers(vec3 col, vec3 d, vec3 cam, vec3 ld, vec3 lcol) {
	if (d.y <= 0.004 || dot(high_k, vec4(1.0)) <= 0.001) return col;
	float cs = dot(d, ld);
	float glow = hg(cs, 0.7);                       // diffusion avant : halo autour du soleil
	float hz = smoothstep(0.0, 0.09, d.y);          // la nappe s'amincit à l'horizon
	float sunk = mix(0.35, 1.0, sun_vis);
	vec3 lit = cloud_lit * (0.55 + 0.5 * lcol * sunk);
	// --- filaments très hauts (10 km) : fibres fines étirées en longues mèches, par bancs
	if (high_k.w > 0.001) {
		vec2 uv = layer_uv(d, cam, 10.0, 0.7);
		uv = vec2(0.6 * uv.x - 0.8 * uv.y, 0.8 * uv.x + 0.6 * uv.y);
		float bank = textureLod(high_veil, uv * vec2(0.021, 0.013) + 0.43, 0.0).r;
		vec2 fuv = uv * vec2(0.055, 0.017) + (bank - 0.5) * vec2(0.09, 0.03);
		float lod = clamp(log2(0.5 / pow(max(d.y, 0.02), 1.5)), 0.0, 4.0);   // fibres fondues au loin : pas de grain
		float f = textureLod(high_cirrus, fuv, lod).r * 0.6 + textureLod(high_cirrus, fuv * vec2(1.7, 1.3) + vec2(0.37, 0.61), lod + 0.6).r * 0.5;
		float a = smoothstep(0.06, 0.75, f) * smoothstep(0.3, 0.65, bank);
		a *= high_k.w * 0.6 * smoothstep(0.04, 0.22, d.y);
		vec3 c = lit * (0.9 + 0.35 * glow * sunk) + sun_glow * 0.6;
		c = mix(horizon, c, exp(-10.0 / max(d.y, 0.05) * 0.018));
		col = mix(col, c, a);
	}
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

// STORM (storm_k, 0 partout ailleurs) : la nappe volumétrique de tempête est pleine et lisse vue de dessous.
// On lui sculpte un plafond en pleine résolution : ventres sombres et creux clairs éclairés de côté, puis des
// lambeaux bas et déchirés qui filent dessous. Huit lectures 2D, aucune marche.
uniform float storm_k = 0.0;
float st_n(vec2 w, float s, float foot) {
	return textureLod(cloud_noise, w * s, max(log2(foot * s * 512.0), 0.0)).r;
}
vec3 storm_ceiling(vec3 col, vec3 d, vec3 cam, vec3 ld) {
	if (storm_k <= 0.001 || d.y <= 0.01) return col;
	vec2 wd = normalize(wind_dir + vec2(1e-4));
	vec2 ls = normalize(ld.xz + vec2(1e-4)) * 0.11;
	float hz = smoothstep(0.015, 0.16, d.y) * storm_k;
	// plafond à 600 m : gros ventres de 1 km, bourgeons de 300 m, grain de 100 m
	float foot = 0.0011 * 0.6 / (d.y * d.y);
	vec2 w = cam.xz + d.xz * (0.6 / d.y) - wd * TIME * 0.012 + cloud_seed;
	vec2 wp = vec2(st_n(w, 0.11, foot), st_n(w.yx + 3.7, 0.13, foot)) - 0.5;
	w += wp * 0.45;
	float a = st_n(w, 0.21, foot);
	float b = st_n(w + 5.3, 0.57, foot);
	float c = st_n(w.yx + 1.9, 1.63, foot);
	float h0 = a * 0.50 + b * 0.30 + c * 0.20;
	float h1 = st_n(w + ls, 0.21, foot) * 0.55 + st_n(w + 5.3 + ls, 0.57, foot) * 0.30 + c * 0.20;
	float lum = mix(0.36, 1.32, smoothstep(0.30, 0.70, h0)) + clamp((h1 - h0) * 3.2, -0.3, 0.45);
	col *= mix(1.0, lum, hz);
	// lambeaux à 260 m, deux fois plus rapides à l'oeil
	float foot2 = 0.0011 * 0.26 / (d.y * d.y);
	vec2 v = cam.xz + d.xz * (0.26 / d.y) - wd * TIME * 0.019 + cloud_seed.yx;
	v += wp * 0.15;
	float s = st_n(v, 0.38, foot2) * 0.58 + st_n(v + 2.1, 1.21, foot2) * 0.27 + st_n(v.yx, 3.7, foot2) * 0.15;
	float k = smoothstep(0.53, 0.68, s);
	vec3 scud = cloud_shade * mix(0.95, 0.5, k);
	return mix(col, scud, k * 0.72 * hz);
}

vec3 sky_base(vec3 d, vec3 ld, vec3 lcol, bool cubemap) {
	float y = d.y;
	float sd = max(dot(d, ld), 0.0);
	// soleil bas : bande chaude le long de l'horizon, plus intense vers le soleil,
	// qui remonte un peu dans le ciel (dégradé orangé -> bleu)
	vec2 dh = normalize(d.xz + vec2(1e-5));
	vec2 lh = normalize(ld.xz + vec2(1e-5));
	float az = dot(dh, lh) * 0.5 + 0.5;
	// 22 dec. (remi : "trop rose") : loin du soleil bas l'horizon se refroidit (gris-bleu, moins
	// saturé) ; la couleur chaude reste côté soleil
	float lowk = 1.0 - smoothstep(0.08, 0.42, ld.y);
	vec3 hz_cool = mix(vec3(dot(horizon, vec3(0.333))), zenith * 1.35, 0.4);
	vec3 hor_e = mix(horizon, hz_cool, lowk * (1.0 - az) * 0.75);
	float yt = pow(clamp(y, 0.0, 1.0), 0.5);
	vec3 col = mix(hor_e, zenith, yt);
	// 22 dec. (remi : "trop rose") : orange -> bleu direct passe par du mauve ; au soleil bas on
	// insere un palier jaune pale / bleu-vert clair entre les deux (comme les photos de reference)
	vec3 mid_c = mix(vec3(dot(horizon, vec3(0.333))) * vec3(1.08, 1.04, 0.92), zenith * 1.5, 0.3);
	mid_c = mix(mid_c, horizon * vec3(1.0, 1.0, 0.8), az * az * 0.7);   // cote soleil : le palier reste jaune dore
	vec3 col_g = yt < 0.4 ? mix(hor_e, mid_c, yt / 0.4) : mix(mid_c, zenith, (yt - 0.4) / 0.6);
	col = mix(col, col_g, lowk * 0.85);
	col = mix(col, below, smoothstep(0.0, -0.25, y));
	float band = exp(-max(y, 0.0) * 9.5);
	col += sun_glow * band * (0.25 + 0.75 * pow(az, 3.0)) * step(-0.02, y);
	col += sun_glow * (pow(sd, 3.0) * 0.5 + pow(sd, 14.0) * 0.7) * smoothstep(-0.05, 0.1, y) * (1.0 - smoothstep(0.0, 0.7, y));
	// Halo du soleil. La lumière chaude ajoutée en large par-dessus le bleu donnait du gris : par beau
	// temps et soleil haut, le large halo éclaircit le bleu du ciel, seul le coeur reste blanc.
	float cb = clear_blue * sun_vis * smoothstep(0.12, 0.4, ld.y);
	col *= 1.0 + cb * (pow(sd, 5.0) * 0.45 + 0.12) * smoothstep(-0.02, 0.1, y);
	col += lcol * (pow(sd, 4.0) * 0.12 * (1.0 - cb) + pow(sd, 48.0) * mix(0.4, 0.26, cb) + pow(sd, 600.0) * 1.2) * sun_vis;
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
		// 1er janv. 2027 : 11/16 des pas ; la surface des nuages est cherchée à part (march_clouds)
		int n = AT_CUBEMAP_PASS ? 12 : max(24, (cloud_steps * 11) / 16);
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
			if (!AT_CUBEMAP_PASS) {
				col = contrails(col, d, POSITION * 0.001, ld, lcol);
			}
		}
		if (clouds_on > 0.5 && d.y > 0.0) {
			vec4 c = LOWRES_COLOR;
			// bords nets malgré la passe basse résolution : on durcit l'opacité (0 = transparent,
			// 1 = opaque) autour de ses valeurs moyennes et on garde la couleur moyenne du nuage
			// (L / o), sinon un liseré sombre apparaîtrait. Les voiles très fins (o < 0,12) restent
			// intacts. Le bord du nuage ne bouge pas (o = 0,5 reste à 0,5).
			float o = 1.0 - c.a;
			float o2 = mix(o, smoothstep(0.12, 0.88, o), edge_sharp) ;
			vec3 avg = c.rgb / max(o, 0.03);
			vec3 Lr = avg * o2 * smoothstep(0.0, 0.03, o);
			col = col * (1.0 - o2) + Lr;
		}
		if (!AT_CUBEMAP_PASS && clouds_on > 0.5) col = storm_ceiling(col, d, POSITION * 0.001, ld);
		// voile de brume au ras de l'horizon (plus épais sous la pluie)
		col = mix(col, horizon, (1.0 - smoothstep(0.0, 0.07 + rain * 0.1, max(d.y, 0.0))) * (0.6 + rain * 0.25) * step(0.0, d.y));
		COLOR = col;
	}
}
