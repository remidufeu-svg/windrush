shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Phare P4 (tour blanche, lanterne rouge) : une seule matière opaque pour tout le lieu.
// COLOR.rgb = teinte, COLOR.a = matière / 10 :
// 0 granit taillé, 1 chaux blanche, 2 métal ou bois peint, 3 ardoise, 4 vitre sombre,
// 5 optique, 6 dallage, 7 moellons (murs lointains, fondations), 8 zinc, cuivre.
// UV = mètres sur la face (v = hauteur locale), UV2.x = occlusion, UV2.y = mètres sous la corniche.

#include "res://shaders/porz_common.gdshaderinc"

uniform sampler2D tex_enduit : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 slate_col : source_color = vec3(0.25, 0.27, 0.30);
uniform float lamp = 1.0;        // intensité du feu (monter la nuit)
uniform vec3 lamp_col : source_color = vec3(1.0, 0.86, 0.62);
uniform float usure = 1.0;       // coulures, rouille, enduit écaillé

varying vec3 wp;
varying vec3 wn;
varying vec3 wt;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 up = abs(wn.y) > 0.85 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	wt = normalize(cross(up, wn));
}

vec3 bump(vec3 n, vec3 t, vec3 tn, float k) {
	vec3 b = cross(n, t);
	return normalize(n + (t * tn.x + b * tn.y) * k);
}

void fragment() {
	int kind = int(COLOR.a * 10.0 + 0.5);
	vec3 n = normalize(wn);
	vec3 t = normalize(wt);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	float fine = 1.0 - smoothstep(25.0, 110.0, dist);
	vec3 col = COLOR.rgb;
	vec3 nrm = n;
	float rough = 0.8;
	float spec = 0.4;
	float metal = 0.0;
	float cav = 1.0;
	float d = UV2.y;
	vec3 em = vec3(0.0);
	vec2 uv = UV;
	if (kind == 0 || kind == 7 || kind == 6) {
		vec3 tint = COLOR.rgb * 2.0;
		col = pz_granite(wp, n, near, 0.5, nrm, rough, cav);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(lum) * vec3(1.05, 1.0, 0.95), 0.6) * tint * 1.75;
		if (kind == 7) {
			// moellons irréguliers à joints de mortier
			float rh = 0.32;
			float row = floor(uv.y / rh + 0.35 * (pz_vn(uv * 0.7) - 0.5));
			float bw = 0.4 + 0.5 * pz_hash(vec2(row, 7.0));
			float qx = uv.x / bw + pz_hash(vec2(row, 3.0));
			vec2 cell = vec2(floor(qx), row);
			vec2 f = vec2(fract(qx), fract(uv.y / rh + 0.35 * (pz_vn(uv * 0.7) - 0.5)));
			float jd = min(min(f.x, 1.0 - f.x) * bw, min(f.y, 1.0 - f.y) * rh);
			float joint = 1.0 - smoothstep(0.01, 0.05, jd);
			col *= 0.7 + 0.5 * pz_hash(cell + 13.0);
			col = mix(col, col * 0.45, joint * near * 0.8);
		} else if (kind == 6) {
			// herbe rase et sable dans les creux du dallage
			float g = smoothstep(0.5, 0.75, pz_fbm(wp.xz * 0.9));
			col = mix(col, vec3(0.20, 0.20, 0.10), g * 0.45);
		}
		// jus gris sous les corniches
		col *= 1.0 - 0.25 * exp(-d * 1.2) * step(0.0, d);
	} else if (kind == 1) {
		float big = pz_fbm(uv * vec2(0.45, 0.35) + 3.0);
		float mid = pz_vn(uv * 2.3);
		float strk = pz_vn(vec2(uv.x * 7.0, uv.y * 0.35)) * 0.6 + pz_vn(vec2(uv.x * 19.0, uv.y * 0.8)) * 0.4 * fine + 0.2 * (1.0 - fine);
		col *= 0.93 + 0.1 * big + 0.03 * mid;
		// appareil de pierre qui transparaît sous la chaux
		float rh = 0.46;
		float row = floor(uv.y / rh);
		float qx = uv.x / 0.95 + 0.5 * mod(row, 2.0) + 0.2 * pz_hash(vec2(row, 1.0));
		vec2 cell = vec2(floor(qx), row);
		vec2 f = vec2(fract(qx) * 0.95, fract(uv.y / rh) * rh);
		float jd = min(min(f.x, 0.95 - f.x), min(f.y, rh - f.y));
		float joint = (1.0 - smoothstep(0.004, 0.022, jd)) * fine;
		col *= 0.975 + 0.04 * pz_hash(cell);
		col *= 1.0 - joint * 0.13 * smoothstep(0.35, 0.6, mid * 0.5 + big * 0.5);
		// coulures sous la galerie, les corniches et les appuis
		float dd = max(d, 0.0);
		float grime = smoothstep(0.35, 0.8, strk) * exp(-dd * 0.42) * usure;
		col = mix(col, col * vec3(0.60, 0.585, 0.53), grime * 0.8);
		// rouille : filets rares et étroits
		float rx = pz_vn(vec2(uv.x * 5.3 + 7.0, 0.5 + uv.y * 0.06));
		float rst = smoothstep(0.78, 0.92, rx) * exp(-dd * 0.6) * (0.5 + 0.5 * strk) * usure;
		col = mix(col, vec3(0.50, 0.27, 0.12), rst * 0.62);
		// pied de tour : verdissement et salissures d'embruns
		float low = 1.0 - smoothstep(0.3, 3.6, uv.y + (big - 0.5) * 2.5);
		col = mix(col, col * vec3(0.66, 0.68, 0.54), low * (0.4 + 0.45 * mid) * usure);
		float north = smoothstep(0.2, 0.9, -n.z);
		col = mix(col, col * vec3(0.84, 0.87, 0.78), north * smoothstep(0.45, 0.7, big) * 0.6 * usure);
		// enduit écaillé : pierre grise à nu, liseré clair
		float fl = pz_fbm(uv * 1.7 + 21.0) + 0.10 * low + 0.05 * exp(-dd * 2.0);
		float hole = smoothstep(0.735, 0.75, fl) * usure;
		float rim = smoothstep(0.71, 0.735, fl) * (1.0 - hole) * usure;
		vec3 bare = vec3(0.43, 0.40, 0.36) * (0.75 + 0.5 * pz_vn(uv * 14.0));
		col = mix(col, bare, hole * 0.85);
		col = mix(col, col * 0.93, rim);
		rough = mix(0.78, 0.93, hole);
		if (near > 0.0) {
			vec3 e = texture(tex_enduit, uv * 0.45).rgb * 2.0 - 1.0;
			vec3 e2 = texture(tex_enduit, uv * 0.13 + 0.3).rgb * 2.0 - 1.0;
			float k = 1.0 - smoothstep(5.0, 40.0, dist);
			nrm = bump(n, t, e * 0.5 * k + e2 * 0.7, near * 0.55 * mix(0.3, 1.0, k));
		}
	} else if (kind == 2) {
		float m1 = pz_fbm(uv * 1.3 + 5.0);
		float m2 = pz_vn(uv * 23.0) * fine;
		// peinture cuite par le soleil sur le dessus
		col = mix(col, col * 1.25 + 0.025, smoothstep(0.2, 0.9, n.y) * 0.5 * m1);
		col *= 0.88 + 0.22 * m1;
		float r = smoothstep(0.66, 0.74, m1 + 0.12 * (m2 - 0.4)) * usure;
		col = mix(col, vec3(0.27, 0.13, 0.07) * (0.7 + 0.6 * m2), r * 0.7);
		float str = smoothstep(0.6, 0.85, pz_vn(vec2(uv.x * 9.0, uv.y * 0.7)));
		col *= 1.0 - 0.16 * str * usure;
		rough = mix(0.42 + 0.15 * m1, 0.9, r);
		spec = 0.5;
		vec3 e = texture(tex_enduit, uv * 0.8).rgb * 2.0 - 1.0;
		nrm = bump(n, t, e, near * 0.22);
	} else if (kind == 3) {
		float rh = 0.21;
		float row = floor(uv.y / rh);
		float qx = uv.x / 0.24 + 0.5 * mod(row, 2.0);
		float tile = pz_hash(vec2(floor(qx), row));
		float gap = 1.0 - smoothstep(0.0, 0.05, min(fract(qx), 1.0 - fract(qx)));
		col = slate_col * (0.78 + 0.45 * mix(0.5, tile, 1.0 - smoothstep(60.0, 200.0, dist)));
		col = mix(col, slate_col * vec3(1.15, 1.02, 0.95), step(0.86, tile) * 0.6);
		col *= 1.0 - gap * 0.55 * fine;
		vec2 lp = wp.xz * 2.6 + wp.y * vec2(1.3, 0.9);
		float lk = smoothstep(0.56, 0.72, pz_fbm(lp) * 0.62 + pz_vn(lp * 9.0) * 0.38);
		col = mix(col, vec3(0.40, 0.39, 0.29), lk * 0.6);
		nrm = bump(n, t, vec3(tile - 0.5, pz_hash(vec2(row, floor(qx))) - 0.5, 1.0), 0.09 * fine);
		rough = 0.5 + 0.25 * lk;
	} else if (kind == 4) {
		// vitre ancienne : reflet de ciel légèrement ondulé, intérieur sombre, rideau clair
		col = vec3(0.022, 0.028, 0.034);
		float w = pz_vn(uv * 3.0);
		nrm = bump(n, t, vec3(w - 0.5, pz_vn(uv * 2.6 + 9.0) - 0.5, 1.0), 0.05);
		rough = 0.06;
		spec = 0.8;
	} else if (kind == 5) {
		// lentille de Fresnel : anneaux de verre verdâtre, feu à éclats (2 éclats, 6 s)
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float fr = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.0);
		col = mix(COLOR.rgb, vec3(0.75, 0.86, 0.80), 0.35 * fr);
		rough = 0.08;
		spec = 1.0;
		float ph = mod(TIME, 6.0);
		float fl = exp(-pow((ph - 1.0) * 5.0, 2.0)) + exp(-pow((ph - 2.2) * 5.0, 2.0));
		em = lamp_col * lamp * (0.12 + 3.0 * fl) * (0.4 + 0.6 * clamp(dot(n, v), 0.0, 1.0));
	} else {
		// zinc patiné, cuivre
		float m1 = pz_fbm(uv * 2.0);
		col *= 0.8 + 0.4 * m1;
		rough = 0.45 + 0.25 * m1;
		metal = 0.55;
	}
	float ao = UV2.x;
	if (d >= 0.0 && kind != 5) { ao *= mix(0.62, 1.0, smoothstep(0.0, 0.55, d)); }
	ALBEDO = col * mix(1.0, ao, 0.45);
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = em;
	AO = ao * cav;
	AO_LIGHT_AFFECT = 0.25;
}
