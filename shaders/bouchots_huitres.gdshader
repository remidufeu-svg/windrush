shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Bretagne : bouchots, tables a huitres, pics, chaland. Un seul materiau.
// COLOR.rgb = teinte, COLOR.a = occlusion, UV = metres, UV2.x = matiere :
// 0 bois rond, 1 bout de bois (cernes, UV depuis le coeur), 2 manchon de moules, 3 coquille de moule, 4 cordage,
// 5 fer a beton rouille, 6 poche a huitres (maille), 7 peinture jaune, 8 fanion (UV.x = distance au baton),
// 9 aluminium, 10 goemon, 11 plastique mat. UV2.y = hasard par piece.
#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"
uniform sampler2D tex_bois : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_bois : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float inst_fixe = -1.0;  // >= 0 : hasard impose (supports qui bougent)
uniform float tide = 0.0;   // niveau de la mer
varying vec3 wp;
varying flat float kindv;
varying flat float rnd;
varying flat float inst;

void vertex() {
	kindv = UV2.x;
	rnd = UV2.y;
	vec3 o = MODEL_MATRIX[3].xyz;
	inst = inst_fixe >= 0.0 ? inst_fixe : pz_hash(floor(o.xz * 3.0));
	if (UV2.x > 7.5 && UV2.x < 8.5) {
		float k = UV.x;
		VERTEX.z += sin(TIME * 7.0 - k * 9.0 + inst * 6.0) * 0.09 * k * 2.0;
		VERTEX.y += sin(TIME * 5.0 - k * 6.0 + inst * 9.0) * 0.03 * k * 2.0 - k * k * 0.25;
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// moules serrees : cellules allongees ; x = bord de cellule, y = hasard, zw = pente
vec4 moules(vec2 q) {
	q *= vec2(26.0, 17.0);
	vec2 c = floor(q);
	float d1 = 9.0; float d2 = 9.0; vec2 best = vec2(0.0); vec2 id = c;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = c + vec2(float(i), float(j));
		vec2 r = g + 0.2 + 0.6 * vec2(pz_hash(g), pz_hash(g + 31.7)) - q;
		float d = dot(r, r);
		if (d < d1) { d2 = d1; d1 = d; best = r; id = g; } else if (d < d2) d2 = d;
	}
	return vec4(sqrt(d2) - sqrt(d1), pz_hash(id + 5.0), -best);
}

void fragment() {
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(18.0, 70.0, dist);
	int kind = int(kindv + 0.5);
	vec3 col = COLOR.rgb;
	float h = wp.y - tide;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float nk = 0.0;
	float rough = 0.85;
	float metal = 0.0;
	float spec = 0.4;
	float ao = COLOR.a;
	float edge = (pz_vn(vec2(wp.x * 5.0 + wp.z * 5.0, wp.y * 2.0)) - 0.5) * 0.45 + (inst - 0.5) * 0.25;
	if (kind <= 1) {
		vec2 q = UV * vec2(1.15, 0.85) + vec2(inst * 7.0, inst * 3.0 + rnd);
		float l = texture(tex_bois, q).r;
		float fib = pz_vn(vec2(UV.x * 55.0, UV.y * 2.2 + inst * 20.0));
		if (kind == 1) {
			float r = length(UV);
			float a = atan(UV.y, UV.x);
			l = 0.42 + 0.22 * sin(r * 260.0 + pz_vn(UV * 30.0) * 5.0);
			float fis = pz_vn(vec2(a * 2.6 + inst * 9.0, 2.0));
			l *= mix(0.25, 1.0, smoothstep(0.18, 0.34, fis + 0.12 - r * 0.6));
			fib = 0.5;
		} else {
			nm = texture(nrm_bois, q).rgb;
			nk = 1.5 * near;
		}
		l = mix(0.5, l, mix(0.55, 1.0, near));
		// bois delave, gris argente en haut ; brun vers le bas
		col *= 0.42 + 1.1 * l + 0.22 * (fib - 0.5);
		vec3 gris = vec3(dot(col, vec3(0.333))) * vec3(1.06, 1.02, 0.95);
		col = mix(col, gris, 0.55 * smoothstep(0.9, 2.0, h + edge));
		// fientes au sommet
		float gu = smoothstep(0.62, 0.8, pz_vn(vec2(UV.x * 14.0 + inst * 40.0, UV.y * 1.3))) * smoothstep(0.35, 0.0, COLOR.a < 0.0 ? 1.0 : (1.0 - rnd) * 2.0);
		col = mix(col, vec3(0.62, 0.61, 0.56), gu * 0.55 * smoothstep(1.2, 1.7, h));
		// ceinture de balanes puis algue verte et bois noir mouille
		float wet = 1.0 - smoothstep(0.75, 1.15, h + edge);
		float bal = smoothstep(0.6, 0.72, pz_vn(UV * 75.0 + inst * 9.0)) * smoothstep(0.45, 0.6, pz_vn(UV * 7.0 + inst * 5.0) + 0.1) * smoothstep(1.45, 1.1, h + edge) * smoothstep(0.35, 0.6, h);
		col = mix(col, vec3(0.045, 0.043, 0.03) + col * 0.22, wet * 0.9);
		float ver = smoothstep(0.42, 0.66, pz_vn(vec2(UV.x * 9.0 + inst * 11.0, UV.y * 3.0))) * smoothstep(1.35, 0.8, h + edge);
		col = mix(col, vec3(0.075, 0.105, 0.025) * (0.6 + l), ver * 0.7);
		col = mix(col, vec3(0.5, 0.49, 0.43), bal * mix(0.25, 0.85, near));
		rough = mix(0.9, 0.42, wet);
	} else if (kind == 2) {
		vec4 m = moules(UV);
		float inn = smoothstep(0.0, 0.28, m.x);
		vec3 c = mix(vec3(0.018, 0.022, 0.034), vec3(0.055, 0.06, 0.078), m.y);
		c = mix(c, vec3(0.11, 0.085, 0.05), step(0.86, m.y) * 0.7);
		col = mix(vec3(0.035, 0.037, 0.042), c * mix(0.25, 1.0, inn), near);
		// paquets : zones brunes de byssus et vase
		col = mix(col, vec3(0.06, 0.055, 0.035), 0.55 * smoothstep(0.45, 0.75, pz_vn(UV * 5.0 + inst * 7.0)));
		nm = vec3(0.5 + m.zw * 0.55, 1.0);
		nk = 0.9 * near;
		rough = mix(0.55, 0.3, inn * near);
		ao *= mix(0.6, 1.0, inn);
		spec = 0.5;
	} else if (kind == 3) {
		// stries de croissance, umbo use nacre, un peu de balanes
		float st = 0.5 + 0.5 * sin(UV.y * 60.0 + rnd * 6.0);
		col = mix(vec3(0.016, 0.02, 0.034), vec3(0.05, 0.055, 0.085), rnd) * (0.8 + 0.35 * st);
		col = mix(col, vec3(0.12, 0.09, 0.05), step(0.85, fract(rnd * 7.3)) * 0.6);
		col = mix(col, vec3(0.25, 0.25, 0.3), smoothstep(0.75, 1.0, UV.y) * 0.4);
		rough = 0.27;
		spec = 0.55;
	} else if (kind == 4) {
		col *= 0.55 + 0.7 * smoothstep(0.2, 0.8, fract(UV.x * 34.0 + UV.y * 22.0));
		col = mix(col, vec3(0.05, 0.055, 0.025), 0.65 * smoothstep(1.2, 0.5, h + edge));
		rough = 0.9;
	} else if (kind == 5) {
		float r = pz_vn(wp.xz * 21.0 + wp.y * 33.0) * 0.6 + pz_vn(wp.xz * 70.0 + wp.y * 50.0) * 0.4;
		col = mix(vec3(0.085, 0.04, 0.02), vec3(0.27, 0.125, 0.05), r);
		float al = smoothstep(0.4, 0.62, pz_vn(wp.xz * 9.0 + wp.y * 7.0) + (0.3 - h) * 0.5);
		col = mix(col, vec3(0.05, 0.06, 0.02), al * 0.8);
		rough = 0.88;
	} else if (kind == 6) {
		// maille losange en plastique noir, huitres grises derriere
		vec2 q = UV * 62.0;
		vec2 e = abs(fract(vec2(q.x + q.y, q.x - q.y)) - 0.5);
		float fil = smoothstep(0.3, 0.4, max(e.x, e.y));
		float fd = 1.0 - smoothstep(4.0, 13.0, dist);
		vec2 hq = UV * vec2(11.0, 13.0) + rnd * 17.0;
		float hu = pz_vn(hq) * 0.6 + pz_vn(hq * 2.7) * 0.4;
		vec3 oy = mix(vec3(0.05, 0.05, 0.042), vec3(0.23, 0.215, 0.17), smoothstep(0.35, 0.75, hu));
		vec3 pl = vec3(0.035, 0.037, 0.036);
		col = mix(mix(pl, oy, 0.34), mix(oy, pl, fil), fd);
		// goemon et limon poses dessus
		float al = smoothstep(0.52, 0.72, pz_vn(wp.xz * 2.3 + 3.0) * 0.55 + pz_vn(wp.xz * 9.0) * 0.45 + (rnd - 0.5) * 0.35);
		col = mix(col, mix(vec3(0.085, 0.115, 0.03), vec3(0.09, 0.07, 0.03), step(0.6, rnd)) * (0.6 + 0.7 * hu), al * 0.85);
		nm = vec3(0.5 + (pz_vn(hq + vec2(0.35, 0.0)) - pz_vn(hq)) * 0.9, 0.5 + (pz_vn(hq + vec2(0.0, 0.35)) - pz_vn(hq)) * 0.9, 1.0);
		nk = 1.3 * near;
		rough = 0.5;
	} else if (kind == 7) {
		float us = smoothstep(0.36, 0.5, pz_vn(UV * vec2(24.0, 9.0) + inst * 9.0));
		col = mix(vec3(0.2, 0.18, 0.15), col, us);
		rough = 0.65;
	} else if (kind == 8) {
		col *= 0.85 + 0.2 * pz_vn(UV * 22.0);
		rough = 0.8;
	} else if (kind == 9) {
		float r = pz_vn(wp.xz * 1.7 + wp.y * 3.0) * 0.5 + pz_vn(vec2(wp.x * 14.0 + wp.z * 9.0, wp.y * 5.0)) * 0.5;
		col *= 0.75 + 0.4 * r;
		col = mix(col, vec3(0.09, 0.085, 0.05), smoothstep(0.32, 0.05, h) * 0.8);
		col = mix(col, vec3(0.16, 0.14, 0.1), smoothstep(0.55, 0.8, pz_vn(wp.xz * 3.1 + 8.0)) * 0.5);
		metal = 0.55;
		rough = 0.42 + 0.3 * r;
	} else if (kind == 10) {
		col *= 0.6 + 0.8 * pz_vn(UV * vec2(40.0, 9.0));
		rough = 0.35;
	} else {
		col *= 0.8 + 0.3 * pz_vn(UV * 9.0);
		rough = 0.6;
	}
	// tout ce qui vient d'etre mouille par le clapot
	float lap = 1.0 - smoothstep(0.05, 0.4, h + edge * 0.5);
	col *= 1.0 - 0.35 * lap;
	rough = mix(rough, 0.25, lap * 0.7);
	ALBEDO = col * cloud_light(wp.xz);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nk;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
}
