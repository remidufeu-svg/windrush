shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

// Château perché (chateau.gd) : maçonnerie de granit pierre par pierre, une seule passe.
// UV en mètres (u = longueur du mur, v = hauteur). COLOR.r = occlusion (1 = dégagé),
// COLOR.g = hasard propre à l'élément, COLOR.b = part d'ocre, COLOR.a = matière :
// 0 pierre de taille, 0,2 moellons, 0,4 bloc taillé seul, 0,6 blocage (coeur du mur, dessus),
// 0,8 végétal, 1 intérieur noir.
// Chaque pierre lit la photo du granit du jeu à un endroit différent : aucun motif répété.

uniform sampler2D tex_granite : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_granite : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone_grey : source_color = vec3(0.63, 0.61, 0.565);
uniform vec3 stone_warm : source_color = vec3(0.655, 0.60, 0.495);
uniform vec3 stone_dark : source_color = vec3(0.49, 0.475, 0.445);
uniform vec3 stone_pale : source_color = vec3(0.77, 0.75, 0.70);
uniform vec3 mortar_col : source_color = vec3(0.60, 0.575, 0.52);
uniform vec3 lichen_grey : source_color = vec3(0.66, 0.66, 0.58);
uniform vec3 lichen_gold : source_color = vec3(0.69, 0.60, 0.34);
uniform vec3 moss_col : source_color = vec3(0.24, 0.27, 0.13);
uniform vec3 leaf_a : source_color = vec3(0.10, 0.165, 0.06);
uniform vec3 leaf_b : source_color = vec3(0.23, 0.30, 0.11);
uniform float relief = 0.85;

varying vec3 op;
varying vec3 on;

float h1(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
vec2 h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return vn(p) * 0.53 + vn(p * 2.07 + 5.3) * 0.29 + vn(p * 4.31 + 1.7) * 0.18;
}

void vertex() {
	op = VERTEX;
	on = NORMAL;
}

void fragment() {
	float kind = COLOR.a;
	float occ = COLOR.r;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float px = max(length(dx), length(dy));   // mètres par pixel
	vec3 col;
	vec3 tn = vec3(0.0, 0.0, 1.0);
	float rough = 0.9;
	float cav = 1.0;
	float spec = 0.35;
	if (kind > 0.9) {
		col = vec3(0.012, 0.011, 0.01);
		rough = 1.0;
		spec = 0.0;
	} else if (kind > 0.7) {
		col = mix(leaf_a, leaf_b, COLOR.g) * (0.55 + 0.45 * occ);
		rough = 0.6;
		spec = 0.3;
	} else {
		vec2 cell;
		float d;          // distance au joint (m)
		vec2 gr = vec2(0.0);
		float jw;         // demi-largeur du joint
		float cs = 0.36;  // taille d'une assise, pour l'effacement au loin
		// tracé à la main : les assises ondulent un peu
		vec2 q = UV + (vec2(vn(UV * 1.7), vn(UV * 1.7 + 9.0)) - 0.5) * (kind < 0.1 ? 0.03 : 0.055);
		if (kind > 0.5) {
			// blocage : pierres irrégulières noyées dans le mortier
			vec2 g = q / 0.42;
			vec2 ig = floor(g);
			float f1 = 9.0;
			float f2 = 9.0;
			vec2 best = vec2(0.0);
			vec2 bv = vec2(0.0);
			for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
				vec2 c = ig + vec2(float(i), float(j));
				vec2 v = c + 0.12 + 0.76 * h2(c) - g;
				float dd = length(v);
				if (dd < f1) { f2 = f1; f1 = dd; best = c; bv = v; }
				else if (dd < f2) { f2 = dd; }
			}
			d = (f2 - f1) * 0.21;
			cell = best;
			gr = -bv / max(f1, 0.01);
			jw = 0.022;
		} else if (kind > 0.3) {
			cell = vec2(COLOR.g * 311.0, COLOR.g * 97.0);
			d = 1.0;
			jw = 0.01;
		} else {
			bool ash = kind < 0.1;
			float rh = ash ? 0.36 : 0.235;
			cs = rh;
			jw = ash ? 0.011 : 0.02;
			float v = q.y / rh;
			float r = floor(v);
			float b0 = (h1(vec2(r, 1.7)) - 0.5) * 0.34;
			float b1 = (h1(vec2(r + 1.0, 1.7)) - 0.5) * 0.34;
			if (v - r < b0) { b1 = b0; r -= 1.0; b0 = (h1(vec2(r, 1.7)) - 0.5) * 0.34; }
			else if (v - r > 1.0 + b1) { b0 = b1; r += 1.0; b1 = (h1(vec2(r + 1.0, 1.7)) - 0.5) * 0.34; }
			float ya = r + b0;
			float yb = r + 1.0 + b1;
			float bw = rh * (ash ? mix(1.05, 2.1, h1(vec2(r, 5.1))) : mix(1.0, 2.0, h1(vec2(r, 5.1))));
			float u = q.x / bw + h1(vec2(r, 3.3)) * 7.0;
			float c = floor(u);
			float a0 = (h1(vec2(c, r)) - 0.5) * 0.6;
			float a1 = (h1(vec2(c + 1.0, r)) - 0.5) * 0.6;
			if (u - c < a0) { a1 = a0; c -= 1.0; a0 = (h1(vec2(c, r)) - 0.5) * 0.6; }
			else if (u - c > 1.0 + a1) { a0 = a1; c += 1.0; a1 = (h1(vec2(c + 1.0, r)) - 0.5) * 0.6; }
			cell = vec2(c, r) + 0.5;
			float dl = (u - c - a0) * bw;
			float dr = (c + 1.0 + a1 - u) * bw;
			float db = (v - ya) * rh;
			float dt = (yb - v) * rh;
			vec2 e = vec2(min(dl, dr), min(db, dt));
			// coins arrondis par l'usure
			float cr = (ash ? 0.035 : 0.07) * (0.5 + h1(cell + 2.0));
			vec2 k = max(vec2(cr) - e, vec2(0.0));
			d = (k.x > 0.0 && k.y > 0.0) ? cr - length(k) : min(e.x, e.y);
			gr = (e.x < e.y) ? vec2(dl < dr ? -1.0 : 1.0, 0.0) : vec2(0.0, db < dt ? -1.0 : 1.0);
			if (k.x > 0.0 && k.y > 0.0) gr = normalize(k) * vec2(dl < dr ? -1.0 : 1.0, db < dt ? -1.0 : 1.0);
		}
		vec2 hs = h2(cell + 0.37);
		float hh = h1(cell + 4.1);
		float vis = 1.0 - smoothstep(cs * 0.35, cs * 1.1, px);     // pierres lisibles
		float jvis = 1.0 - smoothstep(0.03, 0.14, px);             // joints lisibles
		// une photo différente pour chaque pierre
		float ts = 0.95;
		vec2 tuv = (UV + hs * 17.0) * ts;
		if (hs.x > 0.5) tuv = vec2(-tuv.x, tuv.y);
		vec3 tex = textureGrad(tex_granite, tuv, dx * ts, dy * ts).rgb;
		float tl = dot(tex, vec3(0.299, 0.587, 0.114));
		// teinte : gris chaud, ocre, sombre, quelques blocs très clairs
		float zone = fbm(UV * 0.16 + 3.0);
		float warm = clamp(smoothstep(0.35, 0.75, hs.y * 0.6 + zone * 0.55) * 0.8 + COLOR.b * 0.9, 0.0, 1.0);
		vec3 base = mix(stone_grey, stone_warm, warm);
		base = mix(base, stone_dark, smoothstep(0.62, 1.0, hh) * 0.75 * vis);
		base = mix(base, stone_pale, step(0.93, hs.x) * 0.7 * vis);
		base *= mix(1.0, 0.86 + 0.28 * h1(cell + 8.8), vis);
		col = base * mix(1.0, clamp(tl / 0.36, 0.42, 1.55), 0.8);
		cav = mix(1.0, smoothstep(0.05, 0.42, tl) * 0.35 + 0.65, 0.8);
		// grain (relief de la photo) et bombé de chaque pierre
		if (px < 0.12) {
			vec3 nt = textureGrad(nrm_granite, tuv, dx * ts, dy * ts).rgb * 2.0 - 1.0;
			if (hs.x > 0.5) nt.x = -nt.x;
			tn.xy += nt.xy * (kind > 0.3 ? 0.6 : 0.95) * (1.0 - smoothstep(0.04, 0.12, px));
		}
		tn.xy += (hs - 0.5) * 0.16 * vis;
		float round_w = kind < 0.1 ? 0.045 : 0.085;
		tn.xy += gr * (1.0 - smoothstep(jw * 0.6, jw + round_w, d)) * (0.35 + 0.65 * vn(UV * 1.3 + 50.0)) * 0.85 * jvis;
		// joints creusés : mortier usé, ombre au fond, épaufrures
		float chip = (vn(UV * 9.0) * 0.6 + vn(UV * 27.0) * 0.4) * 0.03 * (0.4 + hh);
		float joint = (1.0 - smoothstep(jw + chip - 0.004 - px * 0.5, jw + chip + 0.010 + px * 0.5, d)) * jvis;
		float deep = smoothstep(0.45, 0.8, vn(UV * 0.9 + 21.0));     // joints vidés par endroits
		col = mix(col, mortar_col * (0.75 + 0.5 * tl) * mix(0.92, 0.6, deep), joint * 0.7);
		cav *= mix(1.0, mix(0.9, 0.68, deep), joint);
		rough = mix(0.86, 0.97, joint) + (0.4 - tl) * 0.2;
		// salissures : larges nuages, coulures sous les saillies, pied verdi
		float side = 1.0 - smoothstep(0.4, 0.8, abs(on.y));
		float cloud = fbm(op.xz * 0.21 + vec2(op.y * 0.17, -op.y * 0.11));
		col *= mix(0.78, 1.14, smoothstep(0.28, 0.72, cloud));
		float st = vn(vec2(UV.x * 2.3, op.y * 0.13)) * 0.6 + vn(vec2(UV.x * 7.0, op.y * 0.35)) * 0.4;
		col *= 1.0 - 0.38 * smoothstep(0.52, 0.8, st) * side * (0.45 + 0.55 * (1.0 - occ));
		// croûte noire en semis et mouchetures : la pierre n'est jamais propre
		float sp = vn(UV * 17.0 + 3.0) * 0.6 + vn(UV * 41.0) * 0.4;
		col *= 1.0 - 0.34 * smoothstep(0.56, 0.74, sp) * smoothstep(0.35, 0.65, fbm(UV * 0.6 + 90.0)) * (1.0 - smoothstep(0.02, 0.09, px));
		// lichens : gris-clair en rosettes, or sur les hauts et les faces au vent
		float lk = vn(UV * 3.1 + hs * 0.6) * 0.55 + vn(UV * 11.0) * 0.45;
		float hi = smoothstep(4.0, 20.0, op.y);
		float top = smoothstep(0.4, 0.8, on.y);
		float lz = smoothstep(0.42, 0.62, fbm(UV * 0.35 + 40.0));
		col = mix(col, lichen_grey * (0.75 + 0.5 * tl), smoothstep(0.55, 0.68, lk) * (0.25 + 0.5 * lz + 0.3 * top) * 0.62);
		float gz = fbm(UV * 0.27 + 71.0) + 0.16 * hi + 0.14 * top + COLOR.b * 0.10;
		col = mix(col, lichen_gold * (0.7 + 0.6 * tl), smoothstep(0.56, 0.74, gz) * smoothstep(0.42, 0.62, lk) * 0.42);
		// mousse : pied des murs et dessus plats
		float mo = fbm(UV * 0.8 + 13.0);
		float foot = (1.0 - smoothstep(0.2, 2.6, op.y + (mo - 0.5) * 3.0)) * side;
		col = mix(col, moss_col * (0.6 + 0.8 * tl), clamp(foot * 0.55 + top * smoothstep(0.42, 0.62, mo) * 0.75, 0.0, 0.8));
		// trous de boulin et pierres tombées
		if (kind < 0.3 && h1(cell + 31.0) > 0.994) {
			float ho = smoothstep(0.045, 0.045 + 0.012 + px, d) * vis;
			col *= 1.0 - 0.93 * ho;
			cav *= 1.0 - 0.8 * ho;
			tn.xy *= 1.0 - ho;
		}
		col *= mix(0.42, 1.0, occ);
		spec = 0.32 * cav;
	}
	// repère tangent tiré des UV : marche pour tous les murs, sans tangentes stockées
	vec3 n = normalize(NORMAL);
	if (kind < 0.7) {
		vec3 px3 = dFdx(VERTEX);
		vec3 py3 = dFdy(VERTEX);
		float det = dx.x * dy.y - dy.x * dx.y;
		if (abs(det) > 1e-12) {
			float sg = sign(det);
			vec3 t = (px3 * dy.y - py3 * dx.y) * sg;
			vec3 b = (py3 * dx.x - px3 * dy.x) * sg;
			t = normalize(t - n * dot(n, t));
			b = normalize(b - n * dot(n, b));
			n = normalize(n + (t * tn.x + b * tn.y) * relief);
		}
	}
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = n;
	ALBEDO = tune_col(col * cloud_light(wp.xz));
	ROUGHNESS = clamp(rough + tune_rough, 0.05, 1.0);
	SPECULAR = spec * tune_spec;
	AO = occ * cav;
	AO_LIGHT_AFFECT = 0.35;
}
