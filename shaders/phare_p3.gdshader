shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Phare P3 (tour carrée) : une seule matière pour tout le lieu.
// COLOR.rgb = teinte (linéaire), COLOR.a = (matière + 0,5) / 8 :
// 0 granit taillé, 1 moellons / pierre sèche, 2 ardoise, 3 enduit à la chaux, 4 métal peint, 5 bois peint, 6 végétal, 7 vitre.
// UV = mètres dans le plan de la face, UV2 = (hasard par pièce, salissure 0..1).

#include "res://shaders/porz_common.gdshaderinc"

uniform sampler2D gr_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gr_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mo_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mo_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ar_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ar_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;      // 0 jour, 1 nuit : fenêtres allumées
uniform float wear = 1.0;       // coulures, lichens
uniform float sea_y = 0.0;      // niveau moyen de la mer (monde)

varying vec3 wp;
varying vec3 on;
varying vec3 op;

// bruit de valeur 3D (pas d'étirement en biais sur les toits et les dalles)
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1130, 0.1377)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
float vn3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// relief : z recalculé, les normales compressées par Godot n'ont que deux canaux
vec3 nrm(sampler2D t, vec2 q) {
	vec2 a = texture(t, q).rg * 2.0 - 1.0;
	return vec3(a, sqrt(max(1.0 - dot(a, a), 0.0)));
}

void vertex() {
	op = VERTEX;
	on = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	int k = int(COLOR.a * 8.0);
	vec3 n = normalize(on);
	vec3 t = abs(n.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 b = cross(n, t);
	vec2 uv = vec2(UV.x, -UV.y);
	float rnd = UV2.x;
	float dirt = UV2.y * wear;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(60.0, 260.0, dist);
	float up = smoothstep(0.35, 0.85, n.y);
	float wall = 1.0 - smoothstep(0.35, 0.7, abs(n.y));
	vec3 col = COLOR.rgb;
	vec3 nm = vec3(0.0, 0.0, 1.0);
	float rough = 0.88;
	float spec = 0.4;
	float metal = 0.0;
	float ao = 1.0;
	float fine = vn3(op * 13.0) * 0.55 + vn3(op * 31.0) * 0.45;
	float big = vn3(op * 0.7) * 0.6 + vn3(op * 2.1 + 9.0) * 0.4;
	// coulures : bruit très étiré vers le bas
	float run = pz_vn(vec2(UV.x * 3.4 + 3.0, UV.y * 0.22)) * 0.6 + pz_vn(vec2(UV.x * 9.0, UV.y * 0.5)) * 0.4;
	float streak = smoothstep(0.5, 0.78, run) * wall;

	if (k == 0) {
		vec2 q = uv * 1.7 + rnd * vec2(7.3, 3.1);
		vec3 a = texture(gr_a, q).rgb;
		float l = dot(a, vec3(0.3, 0.59, 0.11)) / 0.216;
		col *= mix(1.0, clamp(l, 0.35, 1.9), 0.5 * near) * mix(vec3(1.0), a / 0.216 / max(l, 0.1), 0.6 * near);
		nm = nrm(gr_n, q);
		nm.xy *= 0.6 * near;
		col *= 0.78 + 0.44 * mix(big, fine, 0.45);
		rough = 0.86 + 0.1 * fine;
	} else if (k == 1) {
		vec2 q = uv / 2.4;
		vec3 a = texture(mo_a, q).rgb;
		float l = dot(a, vec3(0.3, 0.59, 0.11));
		col *= mix(vec3(1.0), clamp(mix(vec3(l), a, 0.5) / 0.23, 0.1, 1.9), 0.95 * wall);
		nm = nrm(mo_n, q);
		nm.xy *= 1.5 * wall;
		ao = mix(1.0, clamp(l * 5.0, 0.45, 1.0), wall);
		rough = 0.93;
	} else if (k == 2) {
		vec2 q = vec2(uv.x / 3.0, uv.y / 2.8);
		vec3 a = texture(ar_a, q).rgb;
		col *= clamp(a / 0.155, 0.3, 2.2);
		nm = nrm(ar_n, q);
		nm.xy *= 1.2;
		rough = 0.5 + 0.22 * fine;
		spec = 0.5;
	} else if (k == 3) {
		// chaux passée sur moellons : on devine les pierres, usure qui laisse voir le granit
		vec2 q = uv / 2.4;
		vec3 a = texture(mo_a, q).rgb;
		float l = dot(a, vec3(0.3, 0.59, 0.11));
		nm = nrm(mo_n, q);
		nm.xy *= 0.55;
		col *= 0.93 + 0.09 * fine;
		float worn = smoothstep(0.66, 0.84, big * 0.55 + run * 0.25 + dirt * 0.3 + (l - 0.2) * 0.5);
		col = mix(col, a * 0.95, worn * 0.8);
		col = mix(col, col * vec3(0.66, 0.66, 0.58), smoothstep(0.45, 0.8, big) * 0.3);
		rough = 0.9;
	} else if (k == 4) {
		float chip = smoothstep(0.7, 0.8, fine * 0.6 + big * 0.4 + dirt * 0.12);
		col = mix(col * (0.9 + 0.2 * fine), vec3(0.16, 0.07, 0.03) * (0.6 + 0.8 * fine), chip * 0.8);
		rough = mix(0.34 + 0.2 * fine, 0.85, chip);
		spec = 0.5;
	} else if (k == 5) {
		float ve = pz_vn(vec2(UV.x * 60.0 + rnd * 40.0, UV.y * 2.5));
		float chip = smoothstep(0.72, 0.84, ve * 0.45 + fine * 0.35 + big * 0.2 + dirt * 0.1);
		col = mix(col * (0.84 + 0.26 * ve), vec3(0.26, 0.24, 0.21), chip * 0.7);
		rough = 0.72;
	} else if (k == 6) {
		float g = pz_vn(op.xz * 1.1) * 0.35 + pz_vn(op.xz * 7.0) * 0.3 + mix(0.5, pz_vn(op.xz * vec2(38.0, 31.0)), near) * 0.35;
		col *= 0.5 + 0.95 * g;
		if (up > 0.9) { nm.xy = (vec2(pz_vn(op.xz * 26.0), pz_vn(op.zx * 24.0 + 7.0)) - 0.5) * 0.8 * near; }
		col = mix(col, vec3(0.2, 0.16, 0.075), smoothstep(0.55, 0.75, pz_vn(op.xz * 0.45 + 5.0)) * 0.55);
		rough = 0.95;
		spec = 0.2;
	} else {
		// vitre : sombre, reflète le ciel, léger voile de sel ; lumière chaude la nuit
		col = vec3(0.012, 0.016, 0.018) + vec3(0.03) * smoothstep(0.5, 0.9, fine);
		rough = 0.07 + 0.1 * fine;
		spec = 0.75;
		nm.xy = (vec2(pz_vn(UV * 2.0 + rnd * 9.0), pz_vn(UV * 2.3 + 4.0)) - 0.5) * 0.07;
		EMISSION = vec3(1.0, 0.56, 0.22) * night * step(0.5, rnd) * (1.1 + 0.5 * fine);
	}

	if (k <= 3) {
		// salissure noire (cyanobactéries) sous les corniches et le long des coulures
		float dk = clamp(streak * (0.18 + 0.75 * dirt) + dirt * 0.3 * big, 0.0, 0.85);
		col = mix(col, col * vec3(0.3, 0.29, 0.26), dk * (k == 3 ? 0.62 : 0.9));
		// lichens : gris clair partout, jaune (Xanthoria) sur les dessus et les arêtes au soleil
		float s1 = vn3(op * 1.7 + 3.0) * 0.4 + vn3(op * 9.0) * 0.35 + fine * 0.25;
		float s2 = vn3(op * 1.1 + 17.0) * 0.4 + vn3(op * 7.0 + 5.0) * 0.35 + fine * 0.25;
		float dry = smoothstep(1.8, 4.0, wp.y - sea_y);
		float lm = (k == 3 ? 0.0 : (k == 2 ? 0.45 : 0.8)) * wear * dry;
		col = mix(col, vec3(0.4, 0.4, 0.35), smoothstep(0.58, 0.68, s1) * lm * (0.25 + 0.3 * up));
		col = mix(col, vec3(0.42, 0.26, 0.05), smoothstep(0.62 - 0.03 * up, 0.72, s2) * lm * (0.25 + 0.4 * up));
	}
	if (k != 7) {
		// pied mouillé et algues sous 1,5 m
		float h = wp.y - sea_y + (big - 0.5) * 0.7;
		float wet = 1.0 - smoothstep(0.6, 2.0, h);
		col = mix(col, col * 0.4 + wet_rock * 0.25, wet * 0.9);
		col = mix(col, vec3(0.05, 0.05, 0.045), smoothstep(0.8, 1.1, h) * (1.0 - smoothstep(1.5, 2.1, h)) * 0.6);
		col = mix(col, vec3(0.036, 0.036, 0.013) * (0.6 + 0.9 * fine), (1.0 - smoothstep(0.5, 0.95, h)) * 0.9);
		rough = mix(rough, 0.3, wet);
	}
	nm.xy *= mix(1.0, 0.35, smoothstep(25.0, 110.0, dist));
	vec3 wn = normalize(t * nm.x + b * nm.y + n * max(nm.z, 0.15));
	if (!FRONT_FACING) { wn = -wn; }
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(wn, 0.0)).xyz);
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
}
