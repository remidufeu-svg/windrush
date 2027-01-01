shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

// Phare P5 (ile du Port) : tout le bati en une passe.
// COLOR.rgb = teinte sRGB, COLOR.a = matiere ((k + 0,5) / 10) :
//  0 granit taille (pierres modelees)   1 ardoise   2 maconnerie peinte (fut)   3 enduit a la chaux
//  4 peinture sur bois ou metal   5 vitre   6 granit appareille en shader (LOD, fondations)
//  7 optique allumee   8 mortier
// UV = metres (u a droite, v vers le haut vus de dehors). UV2.x = ombre de contact et salissure, UV2.y = alea par piece.
// TANGENT = sens de u : relief calcule ici, sans tangentes generees.

#include "res://shaders/porz_common.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"

uniform sampler2D p5_granit : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p5_pierre_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p5_enduit_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D p5_taches : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float feu = 1.0;        // 0 = feu eteint
uniform float feu_force = 2.4;  // emission de l'optique
uniform float eclat = 0.0;      // 0..1 : un pinceau passe sur la camera (phares.gd)
uniform float age = 1.0;        // 0 = neuf, 1 = patine marine

varying vec3 wp;
varying vec3 wn;
varying vec3 wt;
varying float ly;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT.xyz, 0.0)).xyz);
	ly = VERTEX.y;
}

vec3 nm(sampler2D t, vec2 uv) {
	vec3 v = texture(t, vec2(uv.x, -uv.y)).rgb * 2.0 - 1.0;
	return v;
}
// appareil de pierre : x = distance au joint (m), y = alea de la pierre, zw = pente du joint
vec4 blocks(vec2 uv, float rh, float len) {
	float row = floor(uv.y / rh);
	float bl = len * (0.8 + 0.4 * pz_hash(vec2(row, 7.0)));
	float qx = uv.x / bl + pz_hash(vec2(row, 3.0)) * 5.0;
	vec2 f = vec2(fract(qx), fract(uv.y / rh));
	vec2 e = vec2(min(f.x, 1.0 - f.x) * bl, min(f.y, 1.0 - f.y) * rh);
	vec2 g = e.x < e.y ? vec2(f.x < 0.5 ? -1.0 : 1.0, 0.0) : vec2(0.0, f.y < 0.5 ? -1.0 : 1.0);
	return vec4(min(e.x, e.y), pz_hash(vec2(floor(qx), row)), g);
}

void fragment() {
	int k = int(COLOR.a * 10.0);
	// lanterne vitrée tout autour : la tôle verte côté terre est percée entre des montants (la porte de
	// service reste pleine), sinon le feu ne se verrait ni du port ni de la grande plage
	if (k == 4) {
		vec3 lo = wp - NODE_POSITION_WORLD;
		float lr = length(lo.xz);
		float la = abs(atan(lo.x, lo.z));      // 0 = porte, côté terre ; pi = large
		if (lo.y > 42.42 && lo.y < 43.98 && lr > 1.5 && lr < 1.8 && la > 0.3 && la < 1.86) {
			float mt = abs(fract((la - 0.3) / 0.39) - 0.5);
			if (mt < 0.44) { discard; }
		}
	}
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(35.0, 130.0, dist);
	float mid = 1.0 - smoothstep(140.0, 420.0, dist);
	float occ = UV2.x;
	float rnd = UV2.y;
	vec3 n = normalize(wn);
	vec3 tb = vec3(0.0);   // relief en espace tangent (xy)
	vec3 col = tint;
	float rough = 0.85;
	float spec = 0.35;
	vec3 emi = vec3(0.0);
	// salissures communes : grandes taches et coulures verticales
	float hz = wp.x * 0.83 + wp.z * 1.13;
	float big = pz_vn(vec2(hz * 0.35, wp.y * 0.22)) * 0.65 + pz_vn(vec2(hz * 1.1, wp.y * 0.6) + 17.0) * 0.35;
	float run = pz_vn(vec2(UV.x * 3.4, UV.y * 0.16)) * 0.6 + pz_vn(vec2(UV.x * 9.0, UV.y * 0.33) + 5.0) * 0.4;
	float vert = 1.0 - smoothstep(0.35, 0.7, abs(n.y));
	float stain = 0.5;
	if (near > 0.0) stain = mix(0.5, clamp((texture(p5_taches, UV * 0.21).r - 0.48) * 6.0 + 0.5, 0.0, 1.0), near);

	if (k == 0 || k == 6 || k == 8) {
		float jt = 0.0;
		if (k == 6) {
			vec4 b = blocks(UV, 0.4, 0.86);
			jt = (1.0 - smoothstep(0.008, 0.04, b.x)) * mid;
			tb.xy += b.zw * jt * 0.6;
			rnd = b.y;
			col *= mix(1.0, 0.76 + 0.46 * rnd, mid);
		}
		vec2 guv = UV * 1.5 + rnd * 7.3;
		if (near > 0.0) {
			vec3 g = texture(p5_granit, guv).rgb;
			vec3 g2 = texture(p5_granit, UV * 0.37 + rnd * 3.1).rgb;
			g = (g * 0.75 + g2 * 0.25) / vec3(0.43, 0.34, 0.26);
			g = mix(vec3(dot(g, vec3(0.333))), g, 0.35);
			col *= mix(vec3(1.0), clamp(g, 0.35, 1.9), near * (k == 8 ? 0.35 : 0.7));
			vec3 r = nm(p5_pierre_n, UV * 0.55 + rnd * 3.7);
			tb.xy += r.xy * near * (k == 8 ? 0.25 : 0.55);
			col *= mix(1.0, 0.82 + 0.36 * clamp(r.y * 1.5 + 0.5, 0.0, 1.0), near);
		}
		// patine : noircissement des coulures, lichen gris et orange (Xanthoria) sur les faces au vent
		col *= mix(1.0, mix(0.62, 1.08, smoothstep(0.25, 0.7, big)), age);
		col *= 1.0 - 0.3 * age * vert * smoothstep(0.55, 0.85, run) * mix(1.0, 0.4, occ);
		float lp = pz_vn(wp.xz * 5.0 + wp.y * 4.3) * 0.55 + pz_vn(vec2(hz, wp.y) * 13.0) * 0.45;
		float up = smoothstep(-0.1, 0.8, n.y);
		col = mix(col, vec3(0.5, 0.5, 0.42), smoothstep(0.58, 0.72, lp) * (0.18 + 0.4 * up) * age);
		float lo = pz_vn(wp.xz * 2.3 + wp.y * 1.9 + 31.0) * 0.6 + pz_vn(vec2(hz, wp.y) * 9.0 + 3.0) * 0.4;
		col = mix(col, vec3(0.50, 0.30, 0.06), smoothstep(0.66, 0.78, lo) * (0.2 + 0.5 * up) * age);
		// mousse au ras du sol
		float mo = (1.0 - smoothstep(0.0, 1.3, ly + (big - 0.5) * 1.6)) * step(-0.2, ly);
		col = mix(col, vec3(0.085, 0.1, 0.045), mo * 0.45 * age);
		col = mix(col, vec3(0.3, 0.28, 0.24), jt * 0.6);
		rough = 0.9;
		spec = 0.3;
	} else if (k == 1) {
		// ardoise : reflet doux, chaque ardoise a sa teinte, lichen par plaques
		float ro = rnd;
		if (occ < 0.0) {
			vec2 q = vec2(UV.x / 0.3 + 0.5 * floor(UV.y / 0.27), UV.y / 0.27);
			ro = mix(0.5, pz_hash(floor(q)), mid);
			col *= mix(1.0, 0.72 + 0.28 * smoothstep(0.0, 0.2, fract(q.y)), mid);
			occ = 1.0;
		}
		col *= 0.72 + 0.56 * ro;
		col = mix(col, col * vec3(1.12, 0.98, 0.86), step(0.82, fract(ro * 7.7)));
		if (near > 0.0) {
			vec3 r = nm(p5_pierre_n, UV * 0.9 + ro * 5.0);
			tb.xy += r.xy * 0.28 * near;
			col *= mix(1.0, 0.8 + 0.4 * stain, near);
		}
		float lp = pz_vn(UV * 2.2 + 9.0) * 0.5 + pz_vn(UV * 9.0) * 0.5;
		col = mix(col, vec3(0.36, 0.35, 0.24), smoothstep(0.6, 0.74, lp) * smoothstep(0.4, 0.7, big) * 0.6 * age);
		rough = 0.5 + 0.2 * fract(ro * 3.3);
		spec = 0.5;
	} else if (k == 2 || k == 3) {
		float bare = 0.0;
		if (k == 2) {
			// pierres devinees sous des couches de peinture
			vec4 b = blocks(UV, 0.42, 0.8);
			float jt = (1.0 - smoothstep(0.0, 0.05, b.x)) * mid;
			tb.xy += b.zw * jt * 0.3;
			tb.xy += (vec2(pz_hash(vec2(b.y, 1.0)), pz_hash(vec2(b.y, 2.0))) - 0.5) * 0.09 * mid;
			col *= 1.0 - 0.1 * jt;
			col *= mix(1.0, 0.955 + 0.07 * b.y, mid);
			// peinture ecaillee en bas du fut
			float hgt = smoothstep(19.0, 11.5, ly);
			float pe = pz_vn(UV * 2.1) * 0.5 + pz_vn(UV * 7.0 + 3.0) * 0.32 + pz_vn(UV * 21.0) * 0.18;
			bare = smoothstep(0.735, 0.75, pe + hgt * 0.09 - 0.035 + 0.04 * (1.0 - smoothstep(0.0, 0.05, b.x))) * mid * age;
		}
		if (near > 0.0) {
			tb.xy += nm(p5_enduit_n, UV * 0.8).xy * (k == 3 ? 1.0 : 0.8) * near;
			tb.xy += nm(p5_pierre_n, UV * 0.23).xy * 0.10 * near;
		}
		float dirt = smoothstep(0.42, 0.9, run + (1.0 - occ) * 0.55 + (big - 0.5) * 0.25);
		col = mix(col, vec3(0.36, 0.34, 0.28), dirt * age * (0.12 + 0.75 * (1.0 - occ)));
		col *= mix(1.0, 0.93 + 0.1 * stain, age);
		// voile vert des algues d'air, au pied et sur les faces sombres
		float foot = k == 2 ? smoothstep(17.0, 11.8, ly) * 0.5 : smoothstep(1.4, 0.0, ly);
		col = mix(col, vec3(0.30, 0.33, 0.22), clamp(foot * smoothstep(0.35, 0.8, big), 0.0, 1.0) * 0.55 * age);
		// rouille : quelques coulures nettes sous la corniche
		if (k == 2) {
			float rl = step(0.80, pz_hash(vec2(floor(UV.x * 2.6), 4.0)));
			float rx = abs(fract(UV.x * 2.6) - 0.5);
			float ru = rl * (1.0 - smoothstep(0.02, 0.2, rx + 0.08 * (pz_vn(UV * vec2(9.0, 1.2)) - 0.3)));
			col = mix(col, vec3(0.33, 0.15, 0.055), ru * smoothstep(30.0, 39.4, ly + 5.0 * pz_hash(vec2(floor(UV.x * 2.6), 9.0))) * 0.42 * age);
		}
		col = mix(col, vec3(0.30, 0.27, 0.23) * (0.7 + 0.6 * stain), bare);
		rough = 0.78;
		spec = 0.35;
	} else if (k == 4) {
		float w = pz_vn(vec2(hz * 2.0, wp.y * 1.4)) * 0.6 + pz_vn(vec2(hz, wp.y) * 11.0) * 0.4;
		col *= 0.86 + 0.24 * w;
		col = mix(col, col * 0.55 + vec3(0.05, 0.045, 0.035), (1.0 - occ) * 0.6 * age);
		col = mix(col, vec3(0.62, 0.66, 0.6) * (0.4 + dot(col, vec3(0.6))), smoothstep(0.5, 0.95, run) * 0.16 * vert * age);
		float ec = pz_vn(UV * 24.0) * 0.55 + pz_vn(UV * 7.0) * 0.45;
		col = mix(col, vec3(0.20, 0.085, 0.035), smoothstep(0.76, 0.82, ec) * near * 0.75 * age);
		if (near > 0.0) tb.xy += nm(p5_enduit_n, UV * 1.6).xy * 0.3 * near;
		rough = 0.42 + 0.2 * w;
		spec = 0.5;
	} else if (k == 5) {
		// vitre : interieur sombre, rideau clair en haut selon la fenetre, legere ondulation
		float cur = step(0.45, rnd) * smoothstep(0.0, 0.02, UV.y - 0.55 - 0.3 * rnd);
		col = mix(vec3(0.012, 0.016, 0.02), vec3(0.2, 0.19, 0.17), cur * 0.55);
		tb.xy += vec2(pz_vn(UV * 3.0 + rnd * 9.0) - 0.5, pz_vn(UV * 3.0 + 40.0 + rnd) - 0.5) * 0.05;
		rough = 0.06;
		spec = 0.75;
	} else if (k == 7) {
		// optique tournante : lueur fixe, eclat donne par phares.gd
		col = vec3(0.55, 0.62, 0.6);
		float cr = abs(fract(UV.y / 0.115) - 0.5) * 2.0;      // couronnes de prismes
		float fc = pow(max(dot(n, normalize(CAMERA_POSITION_WORLD - wp)), 0.0), 1.5);
		emi = vec3(1.0, 0.86, 0.56) * (0.15 + eclat * feu) * feu_force * (0.12 + 0.88 * fc) * (0.25 + 0.75 * cr) * step(0.001, feu);
		rough = 0.08;
		spec = 0.8;
	}
	float sc = mix(1.0, 0.62 + 0.38 * smoothstep(0.0, 1.0, occ), k == 1 ? 0.4 : 1.0);
	vec3 t = normalize(wt - n * dot(wt, n));
	vec3 bt = cross(n, t);
	vec3 nn = normalize(n + t * tb.x + bt * tb.y);
	ALBEDO = clamp(col, 0.0, 0.92) * sc * cloud_light(wp.xz) * relief_objet(wp, max(dot(wn, relief_dir), 0.0), wn.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = mix(0.5, 1.0, clamp(occ, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.2;
	EMISSION = emi;
}
