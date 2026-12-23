shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Semaphore : une seule matiere pour tout le batiment, tout en metres dans les UV (v vers le haut).
// COLOR.rgb = teinte (sRGB), COLOR.a = (genre + 0,5) / 16 :
// 0 granit taille, 1 moellons, 2 chaux sur moellons, 3 ardoise, 4 bois / metal peint, 5 vitre,
// 6 faitiere en terre cuite, 7 zinc / galva, 8 feuillage, 9 pavillon (anime), 10 dallage,
// 11 aerien radar (tourne), 12 feu, 13 cordage.
// UV2 = (occlusion, libre) ; vitre : position 0..1 dans la fenetre ;
// pavillon : distance au mat, phase ; radar : pivot x, z.

uniform sampler2D tex_rubble : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_rubble : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_paving : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_plaster : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 granite_col : source_color = vec3(0.60, 0.545, 0.50);
uniform vec3 slate_col : source_color = vec3(0.255, 0.28, 0.315);
uniform vec3 lichen_or : source_color = vec3(0.72, 0.52, 0.16);
uniform vec3 lichen_gr : source_color = vec3(0.66, 0.67, 0.58);
uniform float lamp = 0.05;      // eclairage interieur (0 jour .. 1 nuit)
uniform float wind = 1.0;       // force du vent sur les pavillons
uniform float radar_speed = 2.4;

varying flat float kind_v;
varying vec3 lp;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// normale en deux canaux (compression RGTC) : z reconstruit
vec3 unz(sampler2D t, vec2 p) {
	vec2 g = texture(t, p).rg * 2.0 - 1.0;
	return vec3(g, sqrt(max(1.0 - dot(g, g), 0.0)));
}
float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }

void vertex() {
	kind_v = floor(COLOR.a * 16.0);
	if (kind_v == 9.0) {
		float d = UV2.x;
		float w = d * 3.1 - TIME * (7.0 + 3.0 * wind) + mod(UV2.y, 100.0);
		float amp = min(d, 1.2) * 0.13 * wind;
		VERTEX += NORMAL * amp * (sin(w) + 0.4 * sin(w * 1.9 + VERTEX.y * 2.0));
		VERTEX.y -= d * d * 0.05 + 0.03 * sin(w * 0.7) * d;
		NORMAL = normalize(NORMAL - TANGENT * cos(w) * 0.45 * min(d, 1.0));
		if (UV2.y > 50.0) { NORMAL = -NORMAL; }      // verso
		VERTEX += NORMAL * 0.012;
	} else if (kind_v == 11.0) {
		float a = TIME * radar_speed;
		mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.xz = r * (VERTEX.xz - UV2) + UV2;
		NORMAL.xz = r * NORMAL.xz;
		TANGENT.xz = r * TANGENT.xz;
	} else if (kind_v == 8.0) {
		VERTEX.xz += 0.02 * wind * sin(TIME * 3.0 + VERTEX.xz * 4.0) * clamp(VERTEX.y, 0.0, 1.0);
	}
	lp = VERTEX;
}

void fragment() {
	int k = int(kind_v + 0.5);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec2 q = vec2(UV.x, -UV.y);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(60.0, 220.0, dist);
	vec3 nm = vec3(0.0, 0.0, 1.0);
	vec3 col = tint;
	float rough = 0.85;
	float metal = 0.0;
	float ao = (k == 5 || k == 9 || k == 11) ? 1.0 : UV2.x;
	float spec = 0.4;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = smoothstep(0.35, 0.85, wn.y);
	float big = vn(UV * 0.45 + 3.0);
	float mid = vn(UV * 2.3 + 17.0);

	if (k == 0) {
		// granit taille : grain feldspath / mica, lichens sur le dessus, coulures
		vec3 g = texture(tex_grain, q * 0.9).rgb;
		float l = lum(g);
		col = granite_col * tint * 1.95 * mix(1.0, clamp(l / 0.42, 0.45, 1.6), 0.85);
		col *= 0.84 + 0.32 * vn(UV * 7.0 + tint.r * 90.0);
		nm = unz(nrm_grain, q * 0.9);
		nm.xy *= 0.9 * near;
		col = mix(col, lichen_gr * 0.75, smoothstep(0.62, 0.74, mid) * (0.25 + 0.45 * up));
		col = mix(col, lichen_or * 0.8, smoothstep(0.76, 0.86, vn(UV * 5.0 + 41.0)) * (0.2 + 0.5 * up));
		rough = 0.86;
	} else if (k == 1) {
		vec3 g = texture(tex_rubble, q * 0.42).rgb;
		float l = lum(g);
		col = mix(g, vec3(l) * granite_col * 2.2, 0.72) * tint * 1.6;
		nm = unz(nrm_rubble, q * 0.42);
		nm.xy *= 1.5 * near;
		ao *= mix(1.0, smoothstep(0.02, 0.3, l), 0.6 * near);
		col = mix(col, lichen_gr * 0.7, smoothstep(0.66, 0.78, mid) * 0.5);
		col = mix(col, lichen_or * 0.75, smoothstep(0.78, 0.88, vn(UV * 3.7 + 9.0)) * 0.55);
		float damp = 1.0 - smoothstep(-0.2, 0.9, lp.y + (big - 0.5));
		col = mix(col, col * vec3(0.62, 0.68, 0.5), damp * 0.6);
		rough = 0.92;
	} else if (k == 2) {
		// chaux epaisse : on devine les moellons dessous, cloques et coulures
		vec3 a = unz(nrm_rubble, q * 0.42);
		vec3 b = unz(nrm_plaster, q * 0.55);
		nm = vec3((a.xy * 0.42 + b.xy * 0.4) * near, 1.0);
		float st = texture(tex_rubble, q * 0.42).g;
		col *= 0.95 + 0.07 * big;
		col *= mix(1.0, 0.9 + 0.13 * smoothstep(0.03, 0.4, st), near);
		float run = vn(vec2(UV.x * 5.5, UV.y * 0.35)) * 0.65 + vn(vec2(UV.x * 17.0, UV.y * 0.7)) * 0.35;
		col = mix(col, col * vec3(0.72, 0.71, 0.66), smoothstep(0.52, 0.85, run) * 0.55);
		col = mix(col, col * vec3(0.80, 0.72, 0.58), smoothstep(0.66, 0.9, vn(UV * 0.9 + 60.0)) * 0.3);
		float damp = 1.0 - smoothstep(0.35, 1.7, lp.y + (mid - 0.5) * 1.2);
		col = mix(col, col * vec3(0.62, 0.66, 0.52), damp * 0.65);
		col = mix(col, col * 0.55, (1.0 - ao) * 0.5);
		rough = 0.93;
		spec = 0.25;
	} else if (k == 3) {
		// ardoises : rangs alignes sur la geometrie (0,2 m), decales d'un rang a l'autre
		float row = floor(UV.y / 0.2 + 0.001);
		float x = UV.x / 0.21 + 0.5 * mod(row, 2.0) + 0.16 * h2(vec2(row, 5.0));
		float c = floor(x);
		vec2 f = vec2(fract(x), fract(UV.y / 0.2 + 0.001));
		float r1 = h2(vec2(c, row));
		float r2 = h2(vec2(c + 31.0, row));
		vec3 g = texture(tex_grain, vec2(UV.x * 0.4 + r1, UV.y * 1.7 + r2)).rgb;
		col = slate_col * tint * (0.62 + 0.75 * r1);
		col = mix(col, col * vec3(1.18, 1.0, 0.86), step(0.84, r2) * 0.8);
		col = mix(col, vec3(0.25, 0.255, 0.255), step(0.955, r1) * 0.7);
		col *= mix(1.0, 0.72 + 0.65 * lum(g), near);
		float aa = fwidth(x);
		float gap = 1.0 - smoothstep(0.02, 0.05 + aa, min(f.x, 1.0 - f.x));
		col *= 1.0 - 0.72 * gap * (1.0 - smoothstep(0.25, 0.8, aa));
		col *= mix(1.0, 0.72 + 0.28 * smoothstep(0.0, 0.16, f.y), near);
		nm = vec3((r1 - 0.5) * 0.16, (r2 - 0.5) * 0.12, 1.0);
		nm.xy += (texture(nrm_grain, UV * vec2(0.5, 1.3) + r1).rg * 2.0 - 1.0) * 0.3;
		nm.xy *= near;
		float li = smoothstep(0.6, 0.72, vn(UV * 1.1 + 5.0) * 0.45 + vn(UV * 6.0) * 0.3 + vn(UV * 19.0) * 0.25);
		col = mix(col, lichen_gr * 0.5, li * 0.36);
		col = mix(col, lichen_or * 0.7, smoothstep(0.7, 0.8, vn(UV * 1.1 + 77.0) * 0.55 + vn(UV * 9.0 + 3.0) * 0.45) * 0.5);
		rough = 0.5 + 0.2 * r2 + 0.25 * li;
		spec = 0.5;
	} else if (k == 5) {
		// vitre : petite piece derriere, rideaux clairs, reflet du ciel
		vec3 v = normalize(-VIEW);
		vec3 d = vec3(dot(v, TANGENT), dot(v, BINORMAL), max(-dot(v, NORMAL), 0.12));
		vec2 w = UV2 + d.xy / d.z * vec2(0.55, 0.45) * 0.9;
		float room = 0.5 + 0.5 * smoothstep(1.4, -0.2, w.y);
		vec2 bw = abs(w - 0.5);
		float side = smoothstep(0.55, 1.4, max(bw.x, bw.y));
		col = mix(vec3(0.05, 0.048, 0.045), vec3(0.018), side) * room;
		vec2 cw = UV2 + d.xy / d.z * 0.05;
		float edge = min(cw.x, 1.0 - cw.x);
		float fold = 0.72 + 0.28 * sin(cw.x * 95.0 + 2.0 * sin(cw.y * 5.0));
		float cur = step(edge, 0.17 + 0.09 * smoothstep(0.35, 1.0, cw.y) + 0.05 * COLOR.r) * COLOR.g;
		col = mix(col, vec3(0.42, 0.41, 0.37) * fold, cur);
		EMISSION = vec3(1.0, 0.62, 0.28) * lamp * (0.16 * (1.0 - side) + 0.22 * cur * fold) * COLOR.b;
		nm = vec3((vn(UV * 1.6) - 0.5) * 0.035, (vn(UV * 1.4 + 9.0) - 0.5) * 0.035, 1.0);
		rough = 0.04;
		spec = 0.75;
	} else if (k == 6) {
		col *= 0.75 + 0.5 * h2(floor(vec2(UV.x / 0.4, 3.0)));
		col = mix(col, lichen_gr * 0.7, smoothstep(0.55, 0.7, mid) * 0.6);
		nm = unz(nrm_grain, q * 1.5);
		nm.xy *= 0.6 * near;
	} else if (k == 7) {
		col *= 0.8 + 0.35 * vn(UV * 6.0);
		metal = 0.55;
		rough = 0.5 + 0.2 * mid;
	} else if (k == 8) {
		// fleurs (teinte bleue ou rose) : petits fleurons ; feuilles : nervure et bord plus clair
		if (COLOR.g < max(COLOR.r, COLOR.b)) {
			vec2 fq = UV * 48.0;
			fq.x += 0.5 * mod(floor(fq.y), 2.0);
			vec2 fi = floor(fq);
			vec2 ff = fract(fq) - 0.5;
			float pet = 1.0 - smoothstep(0.12, 0.5, length(ff + (vec2(h2(fi), h2(fi + 7.0)) - 0.5) * 0.7));
			col = mix(col * 0.55, col * (0.8 + 0.4 * h2(fi + 3.0)), mix(0.8, pet, near));
			nm = vec3(ff * -0.9 * near, 1.0);
		} else {
			col *= 0.6 + 0.7 * vn(lp.xz * 9.0 + lp.y * 7.0);
		}
		rough = 0.7;
		BACKLIGHT = col * 0.35;
	} else if (k == 9) {
		col *= 0.92 + 0.08 * sin(UV.x * 900.0) * near;
		rough = 0.85;
		BACKLIGHT = col * 0.5;
	} else if (k == 10) {
		vec3 g = texture(tex_paving, UV * 0.36).rgb;
		float l = lum(g);
		float jt = smoothstep(0.05, 0.14, l);
		col = granite_col * (0.35 + 1.5 * l) * tint * 1.5;
		col = mix(vec3(0.075, 0.085, 0.04), col, jt);
		col *= 0.8 + 0.4 * big;
		vec3 a = unz(nrm_grain, UV * 0.8);
		nm = vec3(a.xy * 0.7 * near, 1.0);
		col = mix(col, lichen_gr * 0.7, smoothstep(0.62, 0.76, mid) * 0.4 * jt);
		rough = 0.9;
	} else if (k == 12) {
		EMISSION = tint * 1.5;
		rough = 0.2;
	} else {
		// peintures : ecaillage et salissure, cordages
		float chip = smoothstep(0.8, 0.86, vn(UV * 9.0) * 0.6 + vn(UV * 31.0) * 0.4);
		col *= 0.86 + 0.22 * vn(UV * vec2(3.0, 0.8) + 4.0);
		if (k == 4) {
			col = mix(col, vec3(0.3, 0.27, 0.23), chip * near * 0.8);
			nm = vec3((vn(UV * vec2(60.0, 3.0)) - 0.5) * 0.12 * near, 0.0, 1.0);
			rough = 0.6;
		}
	}
	ALBEDO = clamp(col, 0.0, 0.9);
	NORMAL = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
}
