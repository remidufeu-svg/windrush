shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

// Épaves de thoniers en bois et vase autour (scripts/world/bretagne/epaves_bois.gd).
// COLOR : r occlusion, g peinture restante, b teinte de la planche, a matière et sens du fil
// (0 fer, 0.5 travers, 0.75 debout, 1 long). Algues et humidité suivent le niveau réel de la mer.

uniform sampler2D tex_grain : filter_linear_mipmap_anisotropic, repeat_enable;   // granit_pack : r relief, b grain
uniform float vase = 0.0;
uniform vec3 bois_gris : source_color = vec3(0.50, 0.47, 0.42);
uniform vec3 bois_brun : source_color = vec3(0.30, 0.22, 0.15);
uniform vec3 carene : source_color = vec3(0.34, 0.12, 0.08);
uniform vec3 rouille : source_color = vec3(0.36, 0.17, 0.08);
uniform vec3 algue : source_color = vec3(0.15, 0.20, 0.07);
uniform vec3 boue : source_color = vec3(0.23, 0.21, 0.17);
instance uniform vec3 peinture : source_color = vec3(0.1, 0.2, 0.3);
instance uniform float graine = 0.0;

varying vec3 lp;
varying vec3 ln;
varying vec3 wp;

float h3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float near = 1.0 - smoothstep(25.0, 120.0, length(CAMERA_POSITION_WORLD - wp));
	vec3 n = normalize(ln);
	vec3 col;
	float rough = 0.9;
	float ao = COLOR.r;
	if (vase > 0.5) {
		vec3 t = texture(tex_grain, wp.xz * 0.35).rgb;
		float g = vn(wp * 0.7) * 0.6 + vn(wp * 2.7) * 0.4;
		col = boue * (0.62 + 0.45 * g + 0.25 * t.r);
		// flaques et film d'eau dans les creux, goémon par plaques
		float eau = 1.0 - smoothstep(0.02, 0.30, wp.y + (g - 0.5) * 0.35);
		col *= mix(1.0, 0.62, eau);
		rough = mix(0.62, 0.16, eau);
		float go = smoothstep(0.58, 0.70, vn(wp * 0.9 + 30.0) * 0.6 + vn(wp * 5.0) * 0.4);
		col = mix(col, algue * (0.5 + 0.8 * t.b), go * 0.8);
		rough = mix(rough, 0.5, go);
		n = normalize(n + near * 0.5 * (1.0 - eau) * vec3(vn(wp * 6.0) - 0.5, 0.0, vn(wp * 6.0 + 9.0) - 0.5));
		ao = 1.0;
	} else if (COLOR.a < 0.25) {
		col = rouille * (0.45 + 0.9 * vn(lp * 9.0 + graine));
		rough = 0.85;
	} else {
		// fil du bois : bruit étiré dans le sens de la pièce
		vec3 e = COLOR.a > 0.87 ? vec3(26.0, 26.0, 0.9) : (COLOR.a > 0.62 ? vec3(26.0, 0.9, 26.0) : vec3(0.9, 26.0, 26.0));
		vec3 q = lp * e + COLOR.b * 57.0 + graine;
		float fil = mix(0.5, vn(q) * 0.6 + vn(q * 2.3) * 0.4, near);
		float fente = near * smoothstep(0.70, 0.82, vn(q * vec3(0.55) + 21.0));
		float grand = vn(lp * 0.6 + graine);
		float moyen = vn(lp * 2.4 + graine * 1.7);
		col = mix(bois_brun, bois_gris, smoothstep(0.2, 0.75, 0.5 * COLOR.b + 0.35 * grand + 0.35 * moyen));
		col *= (0.72 + 0.4 * COLOR.b) * (0.68 + 0.6 * fil);
		// peinture : écaillée par plaques, plus tenace sous le vent ; carène rouge sous la flottaison d'origine
		float ligne = smoothstep(1.98, 2.02, lp.y);
		vec3 pc = mix(carene, peinture, ligne) * (0.8 + 0.35 * moyen);
		float tient = smoothstep(0.44, 0.53, grand * 0.5 + moyen * 0.3 + 0.2 * vn(lp * vec3(9.0, 9.0, 2.0)) + 0.1 * (COLOR.b - 0.5) - 0.1 * (fil - 0.5));
		col = mix(col, pc, COLOR.g * tient * 0.85);
		rough = mix(rough, 0.72, COLOR.g * tient);
		col *= 1.0 - 0.75 * fente;
		// rouille des clous, en coulures
		float cl = smoothstep(0.70, 0.80, vn(vec3(lp.z * 3.2, lp.y * 0.5, lp.x * 3.2) + graine));
		col = mix(col, rouille * 0.9, cl * 0.45 * smoothstep(0.5, 1.0, COLOR.g + 0.3));
		n = normalize(n + near * 0.35 * (vec3(vn(q + 3.0), vn(q + 13.0), vn(q + 23.0)) - 0.5));
	}
	if (vase < 0.5) {
		// marnage : bois noirci et détrempé, algues, balanes
		float b = wp.y + (vn(wp * 1.7) - 0.5) * 0.6;
		float al = 1.0 - smoothstep(0.25, 0.85, b);
		col *= mix(1.0, 0.5, 1.0 - smoothstep(0.6, 1.5, b));
		col = mix(col, algue * (0.4 + 0.9 * vn(wp * 11.0)), al * 0.8);
		float bal = near * smoothstep(0.72, 0.80, vn(wp * 24.0)) * smoothstep(0.1, 0.5, b) * (1.0 - smoothstep(0.7, 1.1, b));
		col = mix(col, vec3(0.55, 0.53, 0.47), bal * 0.7);
		rough = mix(rough, 0.5, al);
		col *= mix(0.25, 1.0, ao);
	}
	ALBEDO = tune_col(max(col, vec3(0.0)) * cloud_light(wp.xz));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * n), 0.0)).xyz);
	ROUGHNESS = clamp(rough + tune_rough, 0.05, 1.0);
	SPECULAR = 0.35 * tune_spec;
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
}
