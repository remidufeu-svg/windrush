shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Fort en pleine mer : tout le lieu en une passe. COLOR.a = matière (voir fort.gd) :
// 0 moellons en assises, 0.1 pierre taillée, 0.2 ardoise, 0.3 bois gris, 0.4 bois peint, 0.5 dallage,
// 0.6 fer, 0.7 roche, 0.9 intérieur sombre. UV en mètres, UV2.x hauteur au-dessus de la roche, UV2.y tirage.

#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

uniform vec3 stone_warm : source_color = vec3(0.66, 0.55, 0.42);
uniform vec3 stone_grey : source_color = vec3(0.5, 0.48, 0.44);
uniform vec3 mortar_col : source_color = vec3(0.6, 0.55, 0.46);
uniform vec3 slate_col : source_color = vec3(0.23, 0.245, 0.27);
uniform vec3 lichen_jaune : source_color = vec3(0.66, 0.51, 0.22);
uniform vec3 grass_col : source_color = vec3(0.24, 0.27, 0.1);
// falaise CC0 (Poly Haven rock_face_03)
uniform sampler2D tex_rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rock : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_far = 110.0;   // relief des joints calculé jusqu'ici
uniform float course_h = 0.36;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Appareil en assises irrégulières. Renvoie : x hauteur du parement (m), y joint, zw identifiant de la pierre.
vec4 masonry(vec2 q) {
	float wob = (pz_vn(vec2(q.x * 0.35, q.y * 0.5)) - 0.5) * 0.14 + (pz_vn(q * 2.3) - 0.5) * 0.035;
	float yy = (q.y + wob) / course_h;
	float row = floor(yy);
	float fy = fract(yy);
	float bw = 0.5 + 0.45 * pz_hash(vec2(row, 7.0));
	float qx = q.x / bw + pz_hash(vec2(row, 3.0)) * 7.0;
	float cx = floor(qx);
	// joints montants décalés : largeur variable d'une pierre à l'autre
	float o0 = (pz_hash(vec2(cx, row)) - 0.5) * 0.5;
	float o1 = (pz_hash(vec2(cx + 1.0, row)) - 0.5) * 0.5;
	float fx = fract(qx);
	if (fx < o0) { cx -= 1.0; o1 = o0; o0 = (pz_hash(vec2(cx, row)) - 0.5) * 0.5; fx += 1.0; }
	else if (fx > 1.0 + o1) { cx += 1.0; o0 = o1; o1 = (pz_hash(vec2(cx + 1.0, row)) - 0.5) * 0.5; fx -= 1.0; }
	float dx = min(fx - o0, 1.0 + o1 - fx) * bw;
	float dy = min(fy, 1.0 - fy) * course_h;
	// coins arrondis
	float r = 0.06;
	vec2 k = max(vec2(r) - vec2(dx, dy), 0.0);
	float d = min(min(dx, dy), r) - max(length(k) - max(k.x, k.y), 0.0);
	float id = pz_hash(vec2(cx, row) + 13.0);
	float face = smoothstep(0.004, 0.045, d);
	float h = face * (0.02 + 0.018 * id) + face * (pz_vn(q * 7.0 + id * 40.0) - 0.5) * 0.016;
	return vec4(h, 1.0 - smoothstep(0.008, 0.024, d), cx, row);
}

vec3 bump(vec3 n, vec3 p, vec2 uv, vec3 h, float e) {
	// repère du mur tiré des dérivées des UV (en mètres)
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 d1 = dFdx(uv);
	vec2 d2 = dFdy(uv);
	float det = d1.x * d2.y - d2.x * d1.y;
	if (abs(det) < 1e-12) { return n; }
	vec3 t = normalize((dp1 * d2.y - dp2 * d1.y) / det);
	vec3 b = normalize((dp2 * d1.x - dp1 * d2.x) / det);
	return normalize(n - t * (h.y - h.x) / e - b * (h.z - h.x) / e);
}

void fragment() {
	int kind = int(COLOR.a * 10.0 + 0.5);
	vec3 n = normalize(wn);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	float rel = 1.0 - smoothstep(relief_far * 0.45, relief_far, dist);
	vec3 col = COLOR.rgb;
	vec3 nrm = n;
	float rough = 0.88;
	float cav = 1.0;
	float spec = 0.35;
	vec3 geo = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	if (kind == 7) {
		// roche : granit du jeu, réchauffé, joints noirs, lichens, gazon ras et criste sur le haut
		// facettes franches : la normale du triangle domine de près, la normale lissée au loin
		vec3 fn = normalize(cross(dFdy(wp), dFdx(wp)));
		fn *= sign(dot(fn, n));
		n = normalize(mix(n, fn, 0.65));
		vec3 gcol = pz_granite(wp, n, near, 0.5, nrm, rough, cav);
		vec3 bw = pz_bw(n);
		float pa = pz_fbm(wp.xz * 0.16 + wp.y * 0.22);
		// photo de falaise à deux échelles, la grande tournée pour casser la répétition
		vec3 pr = vec3(wp.x * 0.8 + wp.z * 0.6, wp.y, wp.z * 0.8 - wp.x * 0.6);
		vec3 ph = pz_tri(tex_rock, pr + 3.0, pz_bw(vec3(n.x * 0.8 + n.z * 0.6, n.y, n.z * 0.8 - n.x * 0.6)), 0.052);
		if (near > 0.0) {
			float ln = dot(pz_tri(tex_rock, wp, bw, 0.21), vec3(0.299, 0.587, 0.114));
			float lf = dot(pz_tri(tex_rock, wp + 1.7, bw, 0.83), vec3(0.299, 0.587, 0.114));
			ph *= mix(1.0, clamp(pow(ln / 0.16, 1.7), 0.22, 1.9) * clamp(pow(lf / 0.16, 1.2), 0.5, 1.6), near);
		}
		float pl = dot(ph, vec3(0.299, 0.587, 0.114));
		ph = mix(vec3(pl), ph, 0.72) * mix(vec3(0.62, 0.65, 0.65), vec3(1.2, 1.1, 0.88), smoothstep(0.32, 0.6, pa));
		float dryk = smoothstep(1.4, 4.2, wp.y + (pa - 0.5) * 3.5);
		col = mix(gcol * clamp(pl / 0.17, 0.45, 1.7) * 0.8, ph, dryk);
		rough = mix(rough, 0.93, dryk);
		cav = clamp(pl / 0.15, 0.3, 1.0);
		if (near > 0.0) { nrm = normalize(mix(n, pz_tri_n(nrm_rock, wp, n, bw, 0.21, 2.6), near)); } else { nrm = n; }
		float crk = COLOR.g;
		col *= mix(1.0, 0.22, smoothstep(0.15, 0.9, crk));
		cav *= 1.0 - 0.6 * crk;
		float side = 1.0 - smoothstep(0.4, 0.85, n.y);
		col *= 1.0 - 0.3 * side * smoothstep(0.45, 0.75, pz_vn(vec2((wp.x + wp.z) * 1.6, wp.y * 0.22)));
		float yl = smoothstep(0.62, 0.74, pz_vn(wp.xz * 1.1 + wp.y * 0.8) * 0.4 + pz_vn(wp.xz * 5.0 + wp.y * 3.0) * 0.35 + pz_vn(wp.xz * 19.0 + wp.y * 13.0) * 0.25) * smoothstep(3.5, 6.0, wp.y) * smoothstep(0.2, 0.7, n.y);
		col = mix(col, lichen_jaune * (0.7 + 0.5 * cav), yl * 0.5);
		float gr = smoothstep(7.0, 8.6, wp.y + (pa - 0.5) * 3.0) * smoothstep(0.72, 0.9, n.y) * smoothstep(0.42, 0.56, pz_fbm(wp.xz * 0.55 + 4.0));
		float gt = pz_vn(wp.xz * 9.0) * 0.6 + pz_vn(wp.xz * 31.0) * 0.4;
		col = mix(col, mix(grass_col * 0.6, grass_col * 1.35, gt), gr * 0.9);
		rough = mix(rough, 0.97, gr);
	} else if (kind <= 1) {
		// pierre : base commune, photo du granit en grain
		float big = pz_fbm(wp.xz * 0.09 + wp.y * 0.12);
		float id;
		float jt = 0.0;
		vec3 base;
		if (kind == 0) {
			vec4 m = masonry(UV);
			id = pz_hash(m.zw + 41.0);
			float id2 = pz_hash(m.zw + 5.3);
			jt = m.y;
			base = mix(stone_warm, stone_grey, smoothstep(0.35, 0.85, id2 * 0.6 + big * 0.55));
			base *= mix(1.0, 0.7 + 0.56 * id, 1.0 - 0.5 * smoothstep(120.0, 420.0, dist));
			base = mix(base, base * vec3(1.12, 0.93, 0.78), step(0.86, id2) * 0.8);     // pierres rousses
			if (rel > 0.0) {
				float e = max(0.006, dist * 0.0007);
				vec3 h = vec3(m.x, masonry(UV + vec2(e, 0.0)).x, masonry(UV + vec2(0.0, e)).x);
				nrm = bump(n, wp, UV, h * rel * 1.15, e);
			}
			// joints creux : mortier clair par endroits, vide et noir ailleurs
			float mo = smoothstep(0.38, 0.6, pz_vn(UV * 0.7 + 3.0));
			base = mix(base, mix(base * 0.3, mortar_col * 0.85, mo), jt * mix(0.35, 0.85, rel) * (1.0 - smoothstep(150.0, 380.0, dist)));
			cav *= 1.0 - 0.45 * jt * rel;
		} else {
			id = UV2.y;
			base = mix(stone_warm, stone_grey, 0.25 + 0.5 * id) * 1.08;
		}
		col = base * COLOR.rgb;
		if (near > 0.0) {
			vec3 bw = pz_bw(n);
			vec3 sp = wp + vec3(id * 7.0, id * 3.0, id * 5.0) * float(kind == 1);
			float l = dot(pz_tri(tex_granite, sp, bw, 0.34), vec3(0.299, 0.587, 0.114));
			col *= mix(1.0, clamp(l / 0.36, 0.62, 1.38), near * 0.85);
			nrm = normalize(nrm + (pz_tri_n(nrm_granite, sp, n, bw, 0.34, 0.9) - n) * near);
			cav *= mix(1.0, mix(0.7, 1.0, smoothstep(0.12, 0.45, l)), near);
		}
		float up = smoothstep(0.45, 0.85, n.y);
		float g = up > 0.3 ? pz_vn(wp.xz * 5.0) : pz_vn(UV * 5.0);
		// salissures : coulures sombres sous le cordon et les corniches, pied humide et verdi
		float ly = wp.y;
		float sv = pz_vn(vec2(UV.x * 1.9, UV.y * 0.11)) * 0.6 + pz_vn(vec2(UV.x * 6.5, UV.y * 0.23)) * 0.4;
		float vert = 1.0 - smoothstep(0.4, 0.7, abs(n.y));
		float streak = smoothstep(0.5, 0.78, sv) * vert * float(kind == 0);
		col *= 1.0 - 0.42 * streak;
		col *= mix(vec3(1.0), vec3(0.8, 0.8, 0.78), smoothstep(0.42, 0.7, big) * 0.7);
		float damp = 1.0 - smoothstep(0.2, 3.6, UV2.x + (big - 0.5) * 3.5 + (g - 0.5));
		col = mix(col, col * vec3(0.5, 0.52, 0.42), damp * 0.8);
		// embruns : noircissement et algues au ras de l'eau (altitude monde)
		float sea = 1.0 - smoothstep(1.2, 4.8, ly + (big - 0.5) * 2.5);
		col = mix(col, vec3(0.075, 0.075, 0.06), sea * 0.75);
		rough = mix(rough, 0.5, sea * 0.7);
		// lichens : gris clair partout, jaune d'or sur les dessus et les parties hautes
		float lg = smoothstep(0.6, 0.72, pz_vn(UV * 0.7 + 9.0) * 0.45 + pz_vn(UV * 5.0 + 3.0) * 0.3 + pz_vn(UV * 17.0) * 0.25) * (1.0 - damp);
		col = mix(col, vec3(0.55, 0.53, 0.45), lg * 0.4);
		float ln = up > 0.3 ? pz_vn(wp.xz * 0.8) * 0.5 + pz_vn(wp.xz * 4.5) * 0.3 + pz_vn(wp.xz * 15.0) * 0.2 : pz_vn(UV * 0.8) * 0.5 + pz_vn(UV * 4.5) * 0.3 + pz_vn(UV * 15.0) * 0.2;
		float ly2 = smoothstep(mix(0.68, 0.47, up), mix(0.76, 0.62, up), ln) * smoothstep(9.0, 15.0, ly);
		col = mix(col, lichen_jaune * (0.75 + 0.5 * g), ly2 * mix(0.45, 0.7, up));
	} else if (kind == 2) {
		// ardoise : rangs de 0,24 m, pureau irrégulier ; versants mangés de lichen jaune comme sur la photo
		float row = floor(UV.y / 0.24);
		float qx = UV.x / 0.2 + 0.5 * mod(row, 2.0) + 0.2 * pz_hash(vec2(row, 2.0));
		vec2 id = vec2(floor(qx), row);
		float hs = pz_hash(id);
		vec2 f = vec2(fract(qx), fract(UV.y / 0.24));
		float gap = 1.0 - smoothstep(0.02, 0.09, min(f.x, 1.0 - f.x));
		float lip = smoothstep(0.0, 0.14, f.y);
		float fd = 1.0 - smoothstep(60.0, 170.0, dist);
		col = slate_col * COLOR.rgb * (0.8 + 0.42 * hs * mix(0.4, 1.0, fd));
		col *= mix(1.0, (1.0 - 0.55 * gap) * mix(0.5, 1.0, lip), fd);
		nrm = normalize(n + (vec3(pz_hash(id + 3.0), 0.5, pz_hash(id + 8.0)) - 0.5) * 0.16 * fd);
		float lm = pz_vn(UV * vec2(0.32, 0.5) + 2.0) * 0.5 + pz_vn(UV * 1.7) * 0.28 + pz_vn(UV * 7.0) * 0.22;
		float amt = UV2.y < 0.12 ? 0.0 : (UV2.y < 0.3 ? 0.06 : 0.12);
		float lk = smoothstep(0.34 + amt, 0.52 + amt, lm);
		vec3 lc = mix(lichen_jaune, vec3(0.5, 0.45, 0.2), pz_vn(UV * 0.9 + 7.0) * 0.7) * (0.72 + 0.5 * pz_vn(UV * 11.0));
		col = mix(col, lc * mix(1.0, 0.65 + 0.35 * lip, fd), lk * 0.88);
		col = mix(col, vec3(0.5, 0.5, 0.46), smoothstep(0.7, 0.78, pz_vn(UV * 2.6 + 30.0)) * 0.35);
		rough = mix(0.5, 0.93, lk);
	} else if (kind == 3 || kind == 4) {
		float gr = pz_vn(vec2((wp.x + wp.z) * 38.0, wp.y * 2.2)) * 0.6 + pz_vn(vec2((wp.x - wp.z) * 11.0, wp.y * 9.0)) * 0.4;
		if (kind == 3) {
			col = COLOR.rgb * vec3(0.33, 0.3, 0.255) * (0.45 + 0.4 * UV2.y + 0.6 * gr);
			rough = 0.9;
		} else {
			col = COLOR.rgb * (0.78 + 0.3 * gr) * (0.9 + 0.2 * UV2.y);
			float chip = smoothstep(0.74, 0.8, pz_vn(wp.xy * vec2(9.0, 4.0)) * 0.5 + pz_vn(wp.xy * 31.0) * 0.5);
			col = mix(col, vec3(0.32, 0.27, 0.22), chip * 0.75);
			rough = 0.62;
		}
	} else if (kind == 5) {
		// terre-plein : dalles, herbe rase dans les joints
		vec2 q = wp.xz.yx * vec2(1.0, 1.0);
		float row = floor(q.y / 0.8);
		float bw = 0.8 + 0.6 * pz_hash(vec2(row, 1.0));
		float qx = q.x / bw + pz_hash(vec2(row, 4.0));
		vec2 id = vec2(floor(qx), row);
		vec2 f = vec2(fract(qx), fract(q.y / 0.8));
		float d = min(min(f.x, 1.0 - f.x) * bw, min(f.y, 1.0 - f.y) * 0.8);
		float wd = pz_fbm(wp.xz * 0.35);
		float jw = 0.02 + 0.1 * smoothstep(0.45, 0.7, wd);
		float j = 1.0 - smoothstep(jw, jw + 0.03, d + (pz_vn(wp.xz * 9.0) - 0.5) * 0.05);
		col = mix(stone_grey, stone_warm, 0.35) * (0.78 + 0.35 * pz_hash(id)) * COLOR.rgb;
		float l = dot(pz_tri(tex_granite, wp, vec3(0.0, 1.0, 0.0), 0.34), vec3(0.299, 0.587, 0.114));
		col *= mix(1.0, clamp(l / 0.36, 0.65, 1.35), near * 0.8);
		nrm = normalize(mix(n, pz_tri_n(nrm_rock, wp, n, vec3(0.0, 1.0, 0.0), 0.5, 0.8), near));
		cav *= 1.0 - 0.4 * j;
		vec3 veg = mix(grass_col * 0.6, grass_col * 1.3, pz_vn(wp.xz * 21.0));
		col = mix(col, mix(col * 0.4, veg, smoothstep(0.35, 0.55, wd)), j * 0.9);
		col = mix(col, veg, smoothstep(0.62, 0.72, wd + (pz_vn(wp.xz * 5.0) - 0.5) * 0.12) * 0.85);
		rough = 0.93;
	} else if (kind == 6) {
		float r = pz_vn(wp.xy * 9.0 + wp.z * 7.0);
		col = mix(vec3(0.045, 0.045, 0.05), vec3(0.2, 0.1, 0.05), smoothstep(0.45, 0.8, r));
		rough = 0.6 + 0.3 * r;
		spec = 0.5;
	} else {
		col = vec3(0.012, 0.012, 0.014);
		rough = 0.4;
	}
	ALBEDO = tune_col(col * cloud_light(wp.xz) * relief_objet(wp, max(dot(wn, relief_dir), 0.0), wn.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = clamp(rough + tune_rough, 0.02, 1.0);
	AO = cav;
	AO_LIGHT_AFFECT = 0.35;
	SPECULAR = spec * tune_spec;
}
