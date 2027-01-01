shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Maisons bretonnes : UN seul matériau pour tout le bâti (MultiMesh).
// COLOR.a * 15 = matière : 0 mur (pierre ou chaux selon l'instance), 1 pierre sèche, 2 granit taillé,
// 3 ardoise, 4 volets/portes (couleur de l'instance), 5 menuiserie blanche, 6 vitre, 7 terre cuite,
// 8 zinc/fer, 9 teinte libre (COLOR.rgb), 10 enduit toujours blanc, 11 crépi des années 50 (teinte selon
// INSTANCE_CUSTOM.x : 0 ciment, 0,5 crème, 1 rose passé), 12 tôle ondulée (COLOR.rgb), 13 béton, 14 fibrociment.
// UV = mètres sur la face (vitre : 0..1). UV2.x = occlusion, UV2.y = coulure (1 sous un appui).
// INSTANCE_CUSTOM : x teinte du granit (0 gris, 0,5 rose, 1 ocre), y chaux (0 pierre nue, 0,5 badigeon,
// 1 enduit lisse), z couleur des volets (indice / 10), w graine.

#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"

uniform sampler2D moellon_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moellon_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sec_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sec_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ardoise_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ardoise_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float nuit = 0.0;      // 0 jour, 1 fenêtres allumées
uniform float mouille = 0.0;   // 0 sec, 1 pluie

varying vec3 lp;
varying vec3 tw;
varying vec3 bw_;
varying flat vec4 ic;
varying flat vec3 volet;
varying vec3 lum;     // ombre des nuages et du relief, par sommet

const vec3 VOLETS[10] = {
	vec3(0.055, 0.17, 0.36), vec3(0.20, 0.40, 0.56), vec3(0.36, 0.52, 0.60), vec3(0.05, 0.19, 0.14),
	vec3(0.36, 0.055, 0.045), vec3(0.78, 0.78, 0.75), vec3(0.30, 0.36, 0.34), vec3(0.10, 0.12, 0.15),
	vec3(0.42, 0.47, 0.36), vec3(0.24, 0.15, 0.09)};

void vertex() {
	ic = INSTANCE_CUSTOM;
	volet = VOLETS[int(clamp(round(ic.z * 10.0), 0.0, 9.0))];
	lp = VERTEX;
	lum = vec3(1.0);
	if (!IN_SHADOW_PASS) {   // la passe d'ombre n'a pas de couleur
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
		lum = cloud_light(wp.xz) * relief_objet(wp, max(dot(wn, relief_dir), 0.0), wn.y);
	}
	vec3 t = abs(NORMAL.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	vec3 b = cross(NORMAL, t);
	tw = normalize(MODEL_NORMAL_MATRIX * t);
	bw_ = normalize(MODEL_NORMAL_MATRIX * b);
}

vec3 teinte_granit(float h) {
	vec3 gris = vec3(0.285, 0.283, 0.272);
	vec3 rose = vec3(0.355, 0.268, 0.228);
	vec3 ocre = vec3(0.345, 0.285, 0.198);
	return h < 0.5 ? mix(gris, rose, h * 2.0) : mix(rose, ocre, h * 2.0 - 1.0);
}
// photo ramenée à la teinte du granit, chaque pierre garde un peu de sa couleur
vec3 pierre(vec3 t, vec3 cible) {
	float l = dot(t, vec3(0.299, 0.587, 0.114));
	vec3 neutre = cible * (l / 0.235);
	vec3 c = mix(neutre, t * cible / 0.24, 0.42);
	// joints de chaux salis : on rabat les clairs sans toucher aux pierres
	float lc = dot(c, vec3(0.333));
	return c * (1.0 - 0.45 * smoothstep(0.33, 0.75, lc));
}

void fragment() {
	int k = int(round(COLOR.a * 15.0));
	float dist = length(VERTEX);
	float pres = 1.0 - smoothstep(12.0, 45.0, dist);
	float mi = 1.0 - smoothstep(90.0, 220.0, dist);
	vec2 uv = UV + ic.w * vec2(17.3, 0.0);
	vec3 gr = teinte_granit(ic.x);
	vec3 col = COLOR.rgb;
	vec3 nm = vec3(0.0, 0.0, 1.0);
	float rough = 0.85;
	float ao = UV2.x;
	float spec = 0.35;
	float gros = pz_vn(uv * 0.55 + ic.w * 31.0);
	float fin = pz_vn(uv * vec2(3.1, 2.3) + 7.0);

	if (k == 0 || k == 1) {
		vec4 t;
		if (k == 0) { t = texture(moellon_a, uv / 2.3); nm = texture(moellon_n, uv / 2.3).xyz * 2.0 - 1.0; nm.z = sqrt(max(0.0, 1.0 - dot(nm.xy, nm.xy))); }
		else { t = texture(sec_a, uv / 2.0); nm = texture(sec_n, uv / 2.0).xyz * 2.0 - 1.0; nm.z = sqrt(max(0.0, 1.0 - dot(nm.xy, nm.xy))); }
		vec3 p = pierre(t.rgb, gr) * (0.82 + 0.36 * gros);
		ao *= mix(1.0, 0.55 + 0.45 * smoothstep(0.1, 0.6, t.a), mi);
		nm.xy *= 1.25;
		rough = 0.92;
		if (k == 0 && ic.y > 0.02) {
			// chaux : badigeon épais qui laisse deviner les pierres, ou enduit taloché
			float lisse = smoothstep(0.55, 0.95, ic.y);
			vec3 chaux = vec3(0.67, 0.655, 0.61) * (0.93 + 0.07 * gros + 0.05 * fin);
			chaux *= mix(0.80 + 0.2 * smoothstep(0.1, 0.65, t.a), 1.0, lisse);
			float bas = smoothstep(1.1, 0.0, lp.y + (gros - 0.5) * 1.1);
			// écailles : la pierre reparaît au pied et par endroits
			float ecaille = smoothstep(0.70, 0.78, fin * 0.45 + gros * 0.4 + bas * 0.20) * (1.0 - lisse * 0.65);
			nm.xy *= mix(0.55, 0.10, lisse) * (1.0 - ecaille) + ecaille;
			nm.xy += (vec2(pz_vn(uv * 34.0), pz_vn(uv * 34.0 + 9.0)) - 0.5) * 0.30 * pres;
			col = mix(chaux, p, ecaille);
			col = mix(col, col * vec3(0.66, 0.67, 0.58), bas * 0.75);
		} else {
			col = p;
		}
	} else if (k == 2) {
		// granit taillé : grains de feldspath, quartz et mica, bouchardé
		float g1 = pz_vn(uv * 58.0);
		float g2 = pz_vn(uv * 131.0 + 3.0);
		float g3 = pz_vn(uv * 9.0 + COLOR.r * 40.0);
		col = gr * 1.22 * (0.72 + 0.56 * COLOR.r) * (0.88 + 0.24 * g3);
		col *= mix(1.0, 0.70 + 0.42 * g1 + 0.22 * g2, pres);
		col = mix(col, vec3(0.09), step(0.80, g2) * 0.45 * pres);
		nm.xy += (vec2(g1, pz_vn(uv * 58.0 + 5.0)) - 0.5) * 0.55 * pres;
		rough = 0.86;
		float lich = smoothstep(0.62, 0.74, pz_vn(uv * 5.0 + ic.w * 9.0) * 0.6 + pz_vn(uv * 17.0) * 0.4);
		col = mix(col, vec3(0.34, 0.33, 0.24), lich * 0.45);
	} else if (k == 3) {
		vec2 q = uv / vec2(3.0, 2.276);
		vec4 t = texture(ardoise_a, q);
		nm = texture(ardoise_n, q).xyz * 2.0 - 1.0;
		nm.z = sqrt(max(0.0, 1.0 - dot(nm.xy, nm.xy)));
		nm.xy *= 1.5;
		float l = dot(t.rgb, vec3(0.333));
		col = vec3(0.071, 0.078, 0.090) * (l / 0.155);
		col = mix(col, col * vec3(1.05, 0.98, 1.12), gros);
		col *= 0.80 + 0.4 * gros;
		ao *= mix(1.0, 0.5 + 0.5 * smoothstep(0.05, 0.5, t.a), mi);
		// lichen jaune et gris, mousse au nord, coulures dans la pente
		float lz = pz_vn(uv * 0.8 + 40.0) * 0.36 + pz_vn(uv * 5.5) * 0.32 + pz_vn(uv * 15.0) * 0.32;
		col = mix(col, vec3(0.23, 0.225, 0.165), smoothstep(0.54, 0.76, lz) * 0.45);
		col = mix(col, vec3(0.36, 0.23, 0.04), smoothstep(0.70, 0.79, lz) * 0.42);
		col *= 0.86 + 0.22 * pz_vn(uv * vec2(4.2, 0.35));
		rough = 0.50 + 0.18 * gros;
		spec = 0.5;
	} else if (k == 4) {
		// lames verticales, peinture passée par le sel
		float x = UV.x / 0.115;
		float j = abs(fract(x) - 0.5);
		float joint = smoothstep(0.43, 0.49, j) * mi;
		float lame = pz_hash(vec2(floor(x), ic.w * 91.0));
		col = volet * 0.72 * (0.86 + 0.26 * lame) * COLOR.r;
		float use = pz_vn(UV * vec2(38.0, 3.0) + ic.w * 50.0) * 0.6 + pz_vn(UV * vec2(9.0, 2.0)) * 0.4;
		col = mix(col, mix(volet, vec3(0.55), 0.35), smoothstep(0.58, 0.9, use) * 0.3);
		col *= 1.0 - joint * 0.62;
		nm.x += sign(fract(x) - 0.5) * smoothstep(0.38, 0.47, j) * 0.5 * pres;
		rough = 0.55;
	} else if (k == 5) {
		col = vec3(0.62, 0.615, 0.59) * (0.92 + 0.08 * fin);
		rough = 0.45;
	} else if (k == 6) {
		// vitre : pièce sombre, voilage, reflet du ciel
		vec2 w = UV;
		float id = pz_hash(vec2(round(COLOR.r * 255.0) * 0.37, ic.w * 71.0));
		float pli = 0.5 + 0.5 * sin(w.x * 62.0 + sin(w.y * 5.0) * 1.2);
		float bord = 0.20 + 0.12 * id + 0.10 * w.y;
		float cote = 1.0 - smoothstep(bord - 0.02, bord + 0.02, min(w.x, 1.0 - w.x));
		float brise = step(w.y, 0.52) * step(0.45, id);
		float voile = max(cote, brise * 0.9) * step(0.18, id);
		vec3 piece = mix(vec3(0.012, 0.014, 0.017), vec3(0.06, 0.055, 0.048), smoothstep(0.0, 1.0, w.y) * 0.6);
		col = mix(piece, vec3(0.33, 0.32, 0.29) * (0.62 + 0.38 * pli), voile * 0.72);
		nm.xy = (vec2(pz_vn(w * 2.2 + id * 9.0), pz_vn(w * 2.0 + 5.0 + id * 9.0)) - 0.5) * 0.07;
		if (COLOR.g > 0.75) {
			// maillage lointain : menuiserie dessinée ici pour éviter le saut au changement de LOD
			vec2 b2 = min(w, 1.0 - w);
			float cadre = max(max(step(b2.x, 0.10), step(b2.y, 0.07)), max(step(abs(w.x - 0.5), 0.055), step(abs(w.y - 0.5), 0.02)));
			col = mix(col, vec3(0.50, 0.495, 0.475), cadre);
		}
		rough = 0.06;
		spec = 0.75;
		EMISSION = vec3(1.0, 0.62, 0.28) * nuit * step(0.42, id) * (0.5 + 0.9 * voile) * 1.6;
	} else if (k == 7) {
		col = COLOR.rgb * 0.6 * (0.78 + 0.4 * fin);
		col = mix(col, vec3(0.24, 0.23, 0.17), smoothstep(0.60, 0.74, pz_vn(uv * 7.0)) * 0.6);
		rough = 0.9;
	} else if (k == 8) {
		col = COLOR.rgb * (0.85 + 0.3 * fin);
		rough = 0.48;
		METALLIC = 0.35;
	} else if (k == 10) {
		col = vec3(0.67, 0.655, 0.61) * (0.9 + 0.1 * gros);
	} else if (k == 11) {
		vec3 cim = vec3(0.225, 0.222, 0.208);
		vec3 creme = vec3(0.345, 0.300, 0.220);
		vec3 rosat = vec3(0.315, 0.205, 0.155);
		col = ic.x < 0.5 ? mix(cim, creme, ic.x * 2.0) : mix(creme, rosat, ic.x * 2.0 - 1.0);
		col *= 0.84 + 0.22 * gros + 0.08 * fin;
		// reprises au ciment, salissures d'embruns
		col = mix(col, cim * 0.86, smoothstep(0.62, 0.68, pz_vn(uv * 0.42 + ic.w * 57.0) * 0.8 + fin * 0.2) * 0.75);
		col *= 1.0 - 0.24 * smoothstep(0.5, 0.9, pz_vn(vec2(uv.x * 0.9, uv.y * 0.3) + ic.w * 23.0));
		nm.xy = (vec2(pz_vn(uv * 26.0), pz_vn(uv * 26.0 + 9.0)) - 0.5) * 0.5 * pres;
		rough = 0.95;
	} else if (k == 12 || k == 14) {
		float ph = UV.x * 6.2831 / (k == 12 ? 0.18 : 0.24);
		float onde = 1.0 - smoothstep(25.0, 90.0, dist);
		nm.x += cos(ph) * 0.55 * onde;
		ao *= 1.0 - (0.5 - 0.5 * sin(ph)) * 0.35 * onde;
		float coule = pz_vn(vec2(UV.x * 1.7, UV.y * 0.3) + ic.w * 40.0) * 0.6 + pz_vn(vec2(UV.x * 6.0, UV.y * 0.9)) * 0.4;
		float feuille = pz_hash(floor(vec2(UV.x / 0.9, UV.y / 2.4)) + floor(ic.w * 50.0));
		if (k == 12) {
			col *= (0.82 + 0.3 * feuille) * (0.9 + 0.2 * fin);
			float rou = smoothstep(0.52, 0.68, coule + (feuille - 0.5) * 0.22);
			col = mix(col, vec3(0.20, 0.085, 0.035) * (0.7 + 0.7 * fin), rou * 0.85);
			rough = mix(0.5, 0.9, rou);
		} else {
			col = vec3(0.19, 0.19, 0.18) * (0.78 + 0.22 * feuille + 0.25 * gros);
			col = mix(col, vec3(0.115, 0.12, 0.085), smoothstep(0.5, 0.75, coule) * 0.6);
			rough = 0.9;
		}
	} else if (k == 13) {
		col = vec3(0.235, 0.228, 0.208) * (0.78 + 0.3 * gros + 0.12 * fin);
		float banche = smoothstep(0.47, 0.5, abs(fract(uv.y / 0.9) - 0.5)) * mi;
		col *= 1.0 - banche * 0.22;
		col *= 1.0 - 0.45 * smoothstep(0.5, 0.8, pz_vn(vec2(uv.x * 1.6, uv.y * 0.22) + 11.0));
		col = mix(col, vec3(0.22, 0.10, 0.045), smoothstep(0.76, 0.84, pz_vn(vec2(uv.x * 3.0, uv.y * 0.7) + ic.w * 13.0)) * 0.6);
		rough = 0.93;
	} else {
		col *= 0.85 + 0.3 * fin;
	}

	// coulures sous les appuis et les corniches, pied humide verdi, terre rejaillie
	if (k <= 2 || k == 10 || k == 11 || k == 13) {
		float c = pz_vn(vec2(uv.x * 9.0, uv.y * 0.45)) * 0.65 + pz_vn(vec2(uv.x * 23.0, uv.y * 0.8)) * 0.35;
		col *= 1.0 - UV2.y * smoothstep(0.35, 0.8, c) * (k == 11 ? 0.12 : 0.42);
		float pied = 1.0 - smoothstep(0.0, 0.55, lp.y + (fin - 0.5) * 0.45);
		col = mix(col, col * vec3(0.55, 0.56, 0.42), pied * 0.8);
	}
	if (mouille > 0.0 && k != 6) {
		col *= mix(1.0, 0.62, mouille);
		rough = mix(rough, rough * 0.42, mouille);
	}
	vec3 n = normalize(NORMAL);
	vec3 T = normalize((VIEW_MATRIX * vec4(tw, 0.0)).xyz);
	vec3 B = normalize((VIEW_MATRIX * vec4(bw_, 0.0)).xyz);
	nm.xy *= k == 6 ? 1.0 : mi;
	NORMAL = normalize(T * nm.x + B * nm.y + n * max(nm.z, 0.2));
	ALBEDO = clamp(col, 0.0, 0.92) * lum;
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
