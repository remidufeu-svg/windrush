shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Phare P2 (tour de pierre sur sa roche) : un seul matériau pour tout l'opaque.
// UV2.x = matière : 0 roche brute, 1 pierre de taille (blocs modelés), 2 appareil réglé (joints calculés, UV en m),
//   3 moellons, 4 ardoise (UV en m), 5 peinture / bois, 6 métal peint noir, 7 vitre, 8 panneau solaire, 9 optique.
// UV2.y = graine de la pièce (0..1) ou intensité de patine rouille (matière 2).
// COLOR.rgb = teinte, COLOR.a = occlusion modelée. Hauteurs d'eau en repère monde (mer = y 0).
#include "res://shaders/cloud_shadow.gdshaderinc"

uniform sampler2D rock_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rub_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rub_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slate_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slate_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;      // piloté par phare_p2_feu.gd : fenêtres et optique allumées

varying vec3 lp;
varying vec3 ln;
varying vec3 wp;

float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.55 + vn(p * 2.1 + 7.0) * 0.3 + vn(p * 4.3 + 3.0) * 0.15; }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 tri(sampler2D t, vec3 p, vec3 b, float s) {
	return texture(t, p.zy * s).rgb * b.x + texture(t, p.xz * s).rgb * b.y + texture(t, p.xy * s).rgb * b.z;
}
vec3 tri_n(sampler2D t, vec3 p, vec3 n, vec3 b, float s, float k) {
	vec2 x = (texture(t, p.zy * s).rg * 2.0 - 1.0) * k;
	vec2 y = (texture(t, p.xz * s).rg * 2.0 - 1.0) * k;
	vec2 z = (texture(t, p.xy * s).rg * 2.0 - 1.0) * k;
	return normalize(n + vec3(0.0, -x.y, x.x) * b.x + vec3(y.x, 0.0, -y.y) * b.y + vec3(z.x, -z.y, 0.0) * b.z);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	float seed = UV2.y;
	vec3 n0 = normalize(ln);
	vec3 n = n0;
	vec3 col = COLOR.rgb;
	float ao = COLOR.a;
	float rough = 0.9;
	float metal = 0.0;
	float spec = 0.35;
	vec3 emi = vec3(0.0);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(60.0, 220.0, dist);
	vec3 b = pow(abs(n0), vec3(4.0));
	b /= b.x + b.y + b.z;
	float hy = wp.y;
	float side = 1.0 - smoothstep(0.35, 0.8, abs(n0.y));
	// repère plan des murs (u horizontal, y)
	bool ax = abs(n0.x) > abs(n0.z);
	vec2 q = vec2(ax ? lp.z : lp.x, lp.y);
	if (abs(n0.y) > 0.7) q = lp.xz;
	vec3 T = ax ? vec3(0, 0, 1) : vec3(1, 0, 0);
	float hu = fbm(vec2(lp.x + lp.z * 0.8, lp.y * 0.9) * 0.55);

	if (kind == 0) {
		vec3 t1 = tri(rock_d, lp, b, 0.17);
		vec3 t2 = tri(rock_d, lp.zxy + 13.0, b.zxy, 0.046);
		float l = lum(t1) * 0.6 + lum(t2) * 0.4;
		float k = clamp(l / 0.27, 0.35, 1.9);
		float big = fbm(lp.xz * 0.16 + lp.y * 0.21);
		float zone = hy + (big - 0.5) * 7.0 + (seed - 0.5) * 3.0;
		vec3 pale = mix(vec3(0.36, 0.31, 0.26), vec3(0.42, 0.335, 0.255), big);
		vec3 mid = mix(vec3(0.155, 0.098, 0.06), vec3(0.245, 0.142, 0.07), fbm(lp.zy * 0.7));
		vec3 low = vec3(0.075, 0.062, 0.05);
		col = mix(low, mid, smoothstep(1.6, 4.6, zone));
		col = mix(col, pale, smoothstep(5.4, 8.8, zone + n0.y * 1.8));
		col *= k * (0.85 + 0.3 * seed);
		n = tri_n(rock_n, lp, n0, b, 0.17, 1.15 * near);
		n = normalize(n + (tri_n(rock_n, lp.zxy, n0.zxy, b.zxy, 0.6, 0.6 * near).yzx - n0) * 0.6);
		// fissures fines : crêtes de bruit étirées selon les diaclases, coupées par endroits
		vec2 fq = vec2(dot(lp, vec3(0.62, 0.35, 0.70)), dot(lp, vec3(-0.25, 0.93, -0.20)));
		float c1 = abs(fbm(fq * vec2(0.55, 1.5)) - 0.5);
		float c2 = abs(fbm(fq.yx * vec2(0.4, 1.1) + 21.0) - 0.5);
		float ck = (1.0 - smoothstep(0.0, 0.022, min(c1, c2))) * smoothstep(0.4, 0.6, vn(fq * 0.6 + 8.0)) * near;
		col *= 1.0 - 0.72 * ck;
		// coulures d'oxyde et d'eau sur les flancs
		float st = vn(vec2((lp.x + lp.z) * 2.3, lp.y * 0.22)) * 0.6 + vn(vec2((lp.x - lp.z) * 6.0, lp.y * 0.5)) * 0.4;
		col = mix(col, col * vec3(0.55, 0.45, 0.38), smoothstep(0.55, 0.8, st) * side * 0.7);
		// lichens jaunes et gris, fientes sur le dessus
		float up = smoothstep(0.35, 0.85, n.y) * smoothstep(5.0, 8.0, hy);
		float li = smoothstep(0.6, 0.72, vn(lp.xz * 2.1 + lp.y) * 0.55 + vn(lp.xz * 8.0) * 0.45);
		col = mix(col, vec3(0.52, 0.36, 0.09), li * up * 0.65);
		float gu = smoothstep(0.62, 0.8, vn(lp.xz * 0.9 + 31.0) * 0.6 + vn(lp.xz * 5.5) * 0.4);
		col = mix(col, vec3(0.66, 0.65, 0.61), gu * up * 0.55);
		// laisse : lichen noir, algues brunes, balanes ; mouillé brillant
		float e = (vn(lp.xz * 0.5) - 0.5) * 1.6 + (vn(lp.xz * 3.0 + lp.y) - 0.5) * 0.7;
		float wet = 1.0 - smoothstep(1.2, 3.2, hy + e);
		float alg = 1.0 - smoothstep(0.5, 1.3, hy + e);
		float bal = (1.0 - smoothstep(0.0, 0.35, abs(hy + e - 1.55))) * smoothstep(0.45, 0.7, vn(lp.xz * 9.0 + lp.y * 7.0));
		col = mix(col, col * 0.5, wet);
		col = mix(col, vec3(0.055, 0.05, 0.018) * (0.6 + 0.9 * vn(lp.xz * 7.0 + lp.y * 5.0)), alg * 0.9);
		col = mix(col, vec3(0.42, 0.40, 0.36), bal * 0.4);
		rough = mix(0.93, 0.38, wet);
		ao *= mix(0.6, 1.0, smoothstep(0.35, 1.0, k));
	} else if (kind == 1 || kind == 2) {
		// granit taillé
		float pat = 0.0;
		vec3 t = tri(rock_d, lp + seed * 17.0, b, 0.55);
		float l = clamp(lum(t) / 0.27, 0.5, 1.6);
		n = tri_n(rock_n, lp + seed * 17.0, n0, b, 0.55, 0.55 * near);
		if (kind == 2) {
			pat = seed;
			vec2 w = UV;
			float rh = 0.315;
			float row = floor(w.y / rh);
			float bw = 0.62 + 0.3 * h1(vec2(row, 5.0));
			float x = w.x / bw + h1(vec2(row, 9.0)) * 3.0 + mod(row, 2.0) * 0.5;
			vec2 cell = vec2(floor(x), row);
			vec2 f = vec2(fract(x) * bw, fract(w.y / rh) * rh);
			vec2 e2 = min(f, vec2(bw, rh) - f);
			float aa = fwidth(w.y) + 0.001;
			float fade = 1.0 - smoothstep(0.10, 0.28, aa);
			float jd = min(e2.x, e2.y);
			float joint = (1.0 - smoothstep(0.010, 0.022 + aa, jd)) * fade;
			// arête adoucie : normale penchée vers le joint
			vec2 bev = vec2(f.x < bw * 0.5 ? -1.0 : 1.0, f.y < rh * 0.5 ? -1.0 : 1.0) * (1.0 - smoothstep(0.0, 0.045, e2)) * fade * near;
			vec3 TT = normalize(dFdx(lp) * dFdy(UV.y) - dFdy(lp) * dFdx(UV.y) + 1e-9);
			TT *= sign(dot(TT, dFdx(lp) * dFdx(UV.x) + dFdy(lp) * dFdy(UV.x)) + 1e-12);
			n = normalize(n + TT * bev.x * 0.55 + vec3(0, 1, 0) * bev.y * 0.55);
			float c = h1(cell);
			col *= mix(1.0, 0.66 + 0.68 * c, max(fade, 0.35));
			col = mix(col, col * vec3(1.12, 0.96, 0.82), h1(cell + 4.0) * fade);
			seed = c;
			// patine d'oxyde : ocre rouge sur la face exposée, bande plus sombre sous la ligne de scellements
			float py = lp.y;
			float band = smoothstep(12.6, 14.6, py + (hu - 0.5) * 2.5) * (1.0 - smoothstep(16.35, 16.5, py + (vn(vec2(w.x * 2.0, 1.0)) - 0.5) * 0.25));
			vec3 rust = mix(vec3(0.37, 0.165, 0.068), vec3(0.185, 0.045, 0.026), band);
			float rk = pat * (0.5 + 0.5 * smoothstep(0.25, 0.6, hu + band * 0.35)) * (0.55 + 0.55 * c + band * 0.3);
			rk *= 1.0 - 0.45 * smoothstep(16.4, 16.6, py);
			col = mix(col, rust * (0.75 + 0.5 * c), clamp(rk * 1.12, 0.0, 0.95));
			col = mix(col, vec3(0.40, 0.36, 0.31) * mix(1.0, 0.7, band * pat), joint * 0.62);
			l = mix(l, 1.0, joint);
			ao *= 1.0 - 0.25 * joint;
		} else {
			col *= 0.74 + 0.52 * seed;
		}
		col *= l;
		// coulures sous corniches et appuis, noircissement du pied, lichens en tête
		float st = vn(vec2((q.x + 3.0) * 3.1, lp.y * 0.16)) * 0.6 + vn(vec2(q.x * 9.0, lp.y * 0.35)) * 0.4;
		float sk = smoothstep(0.52, 0.78, st) * side;
		col = mix(col, col * vec3(0.55, 0.50, 0.46), sk * 0.75);
		float tp = smoothstep(17.5, 20.5, lp.y) * (1.0 - smoothstep(22.2, 22.8, lp.y));
		col = mix(col, vec3(0.30, 0.13, 0.055) * l, smoothstep(0.55, 0.7, vn(vec2(q.x * 2.7, lp.y * 0.12 + 5.0))) * tp * side * 0.7);
		col = mix(col, col * vec3(0.62, 0.62, 0.58), (1.0 - smoothstep(0.0, 4.5, lp.y + (hu - 0.5) * 3.0)) * 0.6);
		float li = smoothstep(0.62, 0.74, vn(q * 2.6 + seed) * 0.4 + vn(q * 9.0) * 0.35 + vn(q * 27.0) * 0.25);
		col = mix(col, vec3(0.50, 0.38, 0.13), li * smoothstep(0.3, 0.9, n0.y) * 0.6);
		col = mix(col, vec3(0.46, 0.46, 0.41), li * side * 0.30);
		float wet = 1.0 - smoothstep(0.8, 2.6, hy + (hu - 0.5) * 1.5);
		col = mix(col, vec3(0.05, 0.05, 0.03), wet * 0.8);
		rough = mix(0.9, 0.42, wet);
	} else if (kind == 3) {
		vec2 uv = vec2(q.x, -q.y);
		if (abs(n0.y) > 0.7) { uv = lp.xz; T = vec3(1, 0, 0); }
		uv = uv * 0.42 + seed;
		vec3 t = texture(rub_d, uv).rgb;
		vec3 m = texture(rub_n, uv).rgb * 2.0 - 1.0;
		vec3 B = abs(n0.y) > 0.7 ? vec3(0, 0, -1) : vec3(0, 1, 0);
		n = normalize(n0 + (T * m.x + B * m.y) * 1.2 * max(near, 0.25));
		float l = lum(t);
		// granit gris beige : la photo garde son relief, sa teinte est ramenée
		col = mix(t * 0.72, col * clamp(l / 0.36, 0.3, 1.7), 0.78);
		col *= 0.8 + 0.4 * fbm(q * 0.35 + 3.0);
		col = mix(col, vec3(0.40, 0.41, 0.35), smoothstep(0.6, 0.75, vn(q * 1.9) * 0.5 + vn(q * 7.0) * 0.5) * 0.45);
		float wet = 1.0 - smoothstep(0.8, 2.6, hy + (hu - 0.5) * 1.5);
		col = mix(col, vec3(0.05, 0.05, 0.03), wet * 0.8);
		float st = vn(vec2(q.x * 3.7, lp.y * 0.25));
		col *= 1.0 - 0.3 * smoothstep(0.55, 0.8, st) * side;
		rough = mix(0.93, 0.45, wet);
	} else if (kind == 4) {
		vec2 uv = UV * 0.34;
		vec3 t = texture(slate_d, uv).rgb;
		vec3 m = texture(slate_n, uv).rgb * 2.0 - 1.0;
		n = normalize(n0 + (T * m.x + vec3(0, 1, 0) * m.y) * 1.1 * near);
		col = mix(vec3(lum(t)), t, 0.5) * vec3(0.60, 0.66, 0.76);
		col *= 0.75 + 0.5 * fbm(UV * 0.5);
		float li = smoothstep(0.55, 0.78, fbm(UV * 0.8 + 4.0) * 0.45 + vn(UV * 9.0) * 0.3 + vn(UV * 23.0) * 0.25);
		col = mix(col, vec3(0.42, 0.29, 0.07) * (0.7 + 0.6 * lum(t) / 0.4), li * 0.85);
		rough = mix(0.5, 0.85, li);
		spec = 0.5;
	} else if (kind == 5) {
		float w = vn(q * vec2(9.0, 1.3)) * 0.6 + vn(q * 14.0) * 0.4;
		col *= 0.8 + 0.28 * w;
		col = mix(col, vec3(0.30, 0.17, 0.09), smoothstep(0.72, 0.86, vn(q * vec2(6.0, 1.5) + seed * 9.0)) * 0.45);
		rough = 0.62;
	} else if (kind == 6) {
		float r = smoothstep(0.58, 0.8, vn(vec2(lp.x + lp.z, lp.y * 0.5) * 3.0) * 0.4 + vn(vec2(lp.x - lp.z, lp.y * 0.6) * 11.0) * 0.3 + vn(vec2(lp.x + lp.z, lp.y) * 31.0) * 0.3);
		col = mix(col, vec3(0.21, 0.095, 0.045), r * 0.55);
		rough = mix(0.42, 0.85, r);
		spec = 0.5;
	} else if (kind == 7) {
		col = vec3(0.02, 0.028, 0.034);
		rough = 0.07;
		spec = 0.75;
		emi = vec3(1.0, 0.62, 0.27) * night * step(0.5, seed) * 1.5;
	} else if (kind == 8) {
		vec2 g = fract(UV * 6.0);
		float gl = step(0.93, max(g.x, g.y));
		col = mix(vec3(0.012, 0.022, 0.07), vec3(0.25, 0.27, 0.3), gl * near);
		rough = 0.16;
		spec = 0.7;
	} else {
		col = vec3(0.55, 0.62, 0.60);
		rough = 0.08;
		spec = 0.9;
		emi = vec3(0.16, 0.18, 0.17) * (1.0 - night) + vec3(1.0, 0.88, 0.62) * night * 5.0;
	}
	ALBEDO = col * cloud_light(wp.xz);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = emi;
}
