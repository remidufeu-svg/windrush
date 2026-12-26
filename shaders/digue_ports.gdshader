shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Bretagne : digue, quais, cales, pontons, pont en ruine. Un seul materiau.
// COLOR.rgb = teinte (0,5 = neutre pour la pierre), UV = metres le long de la face / hauteur,
// UV2.x = matiere : 0 pierre taillee (vraie geometrie), 1 mur au loin (appareil procedural),
// 2 dallage, 3 blocage de ruine, 4 metal peint, 5 bois, 6 feu (UV2.y = 1 vert, 2 rouge),
// 7 pierre peinte, 8 caoutchouc / cordage / plastique mat.
#include "res://shaders/porz_common.gdshaderinc"
uniform sampler2D tex_wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_wood : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float feux = 1.0;
varying vec3 wp;
varying vec3 wn;
varying flat float kindv;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	kindv = UV2.x;
}

// appareil de pierre : x = joint (1 dans le joint), y = teinte de la pierre ; g = pente du joint
vec2 assises(vec2 q, float rh, float lmin, float lvar, float jw, out vec2 g) {
	float row = floor(q.y / rh);
	float bl = lmin + lvar * pz_hash(vec2(row, 7.0));
	float qx = q.x / bl + pz_hash(vec2(row, 3.0));
	vec2 cell = vec2(floor(qx), row);
	vec2 f = vec2(fract(qx), fract(q.y / rh));
	vec2 d = vec2(min(f.x, 1.0 - f.x) * bl, min(f.y, 1.0 - f.y) * rh);
	vec2 s = vec2(f.x < 0.5 ? -1.0 : 1.0, f.y < 0.5 ? -1.0 : 1.0);
	g = s * (1.0 - smoothstep(vec2(jw * 0.4), vec2(jw * 2.6), d));
	return vec2(1.0 - smoothstep(jw * 0.5, jw * 1.5, min(d.x, d.y)), pz_hash(cell + 13.0));
}

void fragment() {
	vec3 n = normalize(wn);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = pz_near(wp, CAMERA_POSITION_WORLD);
	vec3 col = COLOR.rgb;
	vec3 nrm = n;
	float rough = 0.85;
	float ao = 1.0;
	float metal = 0.0;
	vec3 emi = vec3(0.0);
	int kind = int(kindv + 0.5);
	bool stone = kind <= 3 || kind == 7;
	if (stone) {
		vec3 tint = COLOR.rgb * 2.3;
		vec3 gp = kind == 0 ? wp + vec3(UV.x, 0.0, UV.y) : wp;
		col = pz_granite(gp, n, kind == 2 ? near * 0.4 : near, 0.5, nrm, rough, ao);
		float wetk = 1.0 - smoothstep(0.9, 2.1, wp.y);
		if (kind == 1 || kind == 2) {
			vec2 g;
			bool top = kind == 2;
			vec2 a = top ? assises(UV, 0.85, 0.8, 0.9, 0.022, g) : assises(UV, 0.52, 0.8, 0.8, 0.03, g);
			float fade = 1.0 - smoothstep(60.0, 420.0, dist);
			tint *= mix(1.0, 0.78 + 0.44 * a.y, max(fade, 0.35));
			col *= mix(1.0, top ? 0.36 : 0.42, a.x * fade);
			if (dist < 160.0) {
				vec3 up = top ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
				vec3 t = normalize(cross(up, n) + vec3(1e-4));
				nrm = normalize(nrm + (t * g.x + cross(n, t) * g.y) * 0.28 * (1.0 - dist / 160.0));
			}
			if (top) {
				// mousse et herbe rase dans les joints, dalles usees au milieu
				float gr = smoothstep(0.5, 0.75, pz_vn(wp.xz * 0.7) * 0.6 + pz_vn(wp.xz * 5.0) * 0.4 + a.x * 0.22);
				col = mix(col, vec3(0.17, 0.19, 0.085), gr * 0.7 * smoothstep(1.8, 2.6, wp.y));
				// flaques fines
				float pud = smoothstep(0.62, 0.74, pz_fbm(wp.xz * 0.22 + 4.0) + 0.12 * pz_vn(wp.xz * 2.0)) * step(0.9, n.y);
				col *= 1.0 - 0.45 * pud;
				rough = mix(rough, 0.16, pud);
				nrm = normalize(mix(nrm, n, pud * 0.9));
			}
		} else if (kind == 3) {
			// blocage : moellons noyes dans la terre et la chaux
			float c = pz_vn(wp.xz * 2.6 + wp.y * 2.1) * 0.55 + pz_vn(wp.zy * 6.0 + wp.x * 5.0) * 0.45;
			tint *= 0.5 + 0.75 * c;
			nrm = normalize(nrm + (vec3(pz_vn(wp.xz * 5.0), pz_vn(wp.zy * 5.0), pz_vn(wp.xy * 5.0)) - 0.5) * 1.1);
			col = mix(col, vec3(0.3, 0.27, 0.21), 0.35 * (1.0 - wetk));
			float gr = smoothstep(0.45, 0.7, n.y) * smoothstep(0.42, 0.62, pz_vn(wp.xz * 1.1)) * smoothstep(2.2, 3.4, wp.y);
			col = mix(col, vec3(0.16, 0.2, 0.07) * (0.6 + c), gr * 0.85);
		}
		col *= mix(tint, vec3(dot(tint, vec3(0.333))), wetk * 0.7);
		// coulures sombres sous le couronnement, trainees de lichen
		float vert = 1.0 - smoothstep(0.25, 0.6, abs(n.y));
		float sx = wp.x * abs(n.z) + wp.z * abs(n.x);
		float st = smoothstep(0.52, 0.8, pz_vn(vec2(sx * 1.7, wp.y * 0.22)) * 0.65 + pz_vn(vec2(sx * 6.0, wp.y * 0.5)) * 0.35);
		col *= 1.0 - 0.42 * st * vert * (1.0 - wetk);
		float li = smoothstep(0.62, 0.78, pz_vn(vec2(sx, wp.y) * 1.3 + 7.0) * 0.55 + pz_vn(vec2(sx, wp.y) * 6.0) * 0.45);
		col = mix(col, vec3(0.58, 0.49, 0.26), li * vert * 0.4 * smoothstep(2.4, 3.6, wp.y));
		// algues vertes sur les marches et les cales
		float slime = smoothstep(0.35, 0.8, n.y) * (1.0 - smoothstep(0.9, 1.7, wp.y + pz_vn(wp.xz * 1.5) * 0.7));
		col = mix(col, vec3(0.10, 0.15, 0.035), slime * 0.6);
		if (kind == 7) {
			float ch = pz_vn(vec2(sx * 2.2, wp.y * 2.2)) * 0.5 + pz_vn(vec2(sx * 9.0, wp.y * 8.0)) * 0.5;
			float keep = smoothstep(0.24, 0.34, ch + smoothstep(1.5, 5.0, wp.y) * 0.12);
			vec3 pc = COLOR.rgb * (0.86 + 0.16 * pz_vn(vec2(sx * 3.0, wp.y * 0.4)));
			col = mix(col, pc, keep * 0.94);
			rough = mix(rough, 0.62, keep);
			nrm = normalize(mix(nrm, n, keep * 0.72));
			ao = mix(ao, 1.0, keep * 0.7);
		}
	} else if (kind == 4) {
		vec3 bw = pz_bw(n);
		vec3 r = near > 0.0 ? pz_tri(tex_rust, wp, bw, 0.6) : vec3(0.5);
		float ru = smoothstep(0.12, 0.42, r.r - r.b) * near;
		col *= 0.88 + 0.2 * pz_vn(wp.xz * 3.0 + wp.y * 2.0);
		float low = 1.0 - smoothstep(1.0, 3.0, wp.y);
		col = mix(col, r * vec3(0.55, 0.42, 0.36), clamp(ru * (0.55 + low * 0.45), 0.0, 1.0));
		col = mix(col, vec3(0.05, 0.05, 0.03), 1.0 - smoothstep(0.4, 1.2, wp.y));
		rough = mix(0.42, 0.9, ru);
	} else if (kind == 5) {
		vec2 q = UV;
		vec3 w = texture(tex_wood, q * 0.5).rgb;
		float l = dot(w, vec3(0.3, 0.59, 0.11));
		float pl = pz_hash(vec2(floor(q.x / 0.14), floor(q.y * 0.3)));
		col *= mix(1.0, (l / 0.24) * (0.8 + 0.4 * pl), 0.85);
		float gap = smoothstep(0.42, 0.5, abs(fract(q.x / 0.14) - 0.5));
		col *= 1.0 - 0.75 * gap * near;
		col = mix(col, vec3(0.055, 0.06, 0.03), 1.0 - smoothstep(0.3, 1.5, wp.y - 0.25 * step(0.9, n.y) * 6.0));
		rough = 0.85;
	} else if (kind == 6) {
		float per = UV2.y < 1.5 ? 2.5 : 4.0;
		float on = smoothstep(0.0, 0.08, fract(TIME / per)) * (1.0 - smoothstep(0.3, 0.42, fract(TIME / per)));
		vec3 lc = UV2.y < 1.5 ? vec3(0.05, 0.9, 0.35) : vec3(1.0, 0.06, 0.04);
		col = lc * 0.35;
		emi = lc * (0.35 + 3.2 * on) * feux;
		rough = 0.12;
	} else {
		col *= 0.8 + 0.35 * pz_vn(wp.xz * 6.0 + wp.y * 9.0);
		col = mix(col, col * 0.4 + vec3(0.02, 0.025, 0.01), 1.0 - smoothstep(0.2, 1.2, wp.y));
		rough = 0.75;
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = ao;
	EMISSION = emi;
	SPECULAR = 0.4;
}
