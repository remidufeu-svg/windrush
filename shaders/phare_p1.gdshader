shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Phare P1 : une seule passe pour toute la tour. COLOR.rgb = teinte, COLOR.a x 10 = matière :
// 0 damier peint, 1 enduit peint, 2 béton, 3 fer peint, 4 cuivre, 5 bois, 6 lentille, 7 intérieur / vitre sombre.
// UV = mètres sur la face ; UV2 = (face continue 0..8, rang du damier).
#include "res://shaders/cloud_shadow.gdshaderinc"

uniform sampler2D tex_enduit : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // normale xy, luminance
uniform sampler2D tex_beton : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 white_col : source_color = vec3(0.90, 0.895, 0.87);
uniform vec3 black_col : source_color = vec3(0.17, 0.165, 0.16);
uniform vec3 beton_col : source_color = vec3(0.66, 0.61, 0.53);
uniform vec3 rust_col : source_color = vec3(0.40, 0.20, 0.09);
uniform float wear = 1.0;    // usure générale 0..1,5
uniform float night = 0.0;

varying vec3 op;
varying vec3 wp;
varying vec3 ln;
varying vec3 wn;

float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 1.7 + p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.07 + 7.1) * 0.27 + vn(p * 4.3 + 3.7) * 0.15 + vn(p * 9.1 + 1.3) * 0.08; }
// ligne de fissure : isovaleur d'un bruit déformé, d'épaisseur w (m)
float crack(vec2 p, float w, float aa) {
	vec2 q = p + (vec2(vn(p * 2.3), vn(p * 2.3 + 19.0)) - 0.5) * 0.5 + (vec2(vn(p * 11.0), vn(p * 11.0 + 5.0)) - 0.5) * 0.07;
	// distance à l'isovaleur = écart / pente du bruit (différences finies) : trait fin partout
	vec2 k = vec2(0.55, 0.85);
	float v = vn(q * k);
	vec2 g = vec2(vn((q + vec2(0.02, 0.0)) * k), vn((q + vec2(0.0, 0.02)) * k)) - v;
	float d = abs(v - 0.5) / max(length(g) / 0.02, 0.12);
	return (1.0 - smoothstep(w, w + aa + 0.004, d)) * smoothstep(0.12, 0.35, length(g) / 0.02);
}
// signal carré filtré (le damier ne scintille pas au loin)
float sq(float x, float w) {
	float a = abs(fract(x * 0.5 + 0.25) - 0.5) * 2.0 - 0.5;   // -0,5..0,5, change de signe à chaque entier
	return clamp(a / max(w, 1e-4) + 0.5, 0.0, 1.0);
}

void vertex() {
	op = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int kind = int(COLOR.a * 10.0 + 0.5);
	vec3 n = normalize(wn);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float near = 1.0 - smoothstep(35.0, 130.0, dist);
	float mid = 1.0 - smoothstep(150.0, 600.0, dist);
	vec3 col = COLOR.rgb;
	float rough = 0.8;
	float metal = 0.0;
	float spec = 0.4;
	float ao = 1.0;
	vec2 bump = vec2(0.0);
	vec3 emi = vec3(0.0);
	vec2 uv = UV;
	float px = max(length(fwidth(uv)), 0.0005);
	float side = 1.0 - smoothstep(0.4, 0.8, abs(n.y));

	if (kind <= 2) {
		float big = fbm(uv * 0.45 + 3.0);
		float med = fbm(uv * 1.9 + 11.0);
		vec3 te = mix(vec3(0.5), texture(tex_enduit, uv * 0.42).rgb, mid);
		// enduit taloché : photo à deux échelles, contraste relevé (la source est très douce)
		vec3 tf = texture(tex_enduit, uv * 1.37 + 0.4).rgb;
		te = mix(vec3(0.5), clamp((te - 0.5) * 2.2 + (tf - 0.5) * 2.6 * near + 0.5, 0.0, 1.0), mid);
		vec3 tb = mix(vec3(0.5), texture(tex_beton, uv * 0.36 + 0.3).rgb, mid);
		// béton nu : banches horizontales, coulures de rouille et de chaux
		vec3 bet = beton_col * (0.62 + 0.76 * tb.b) * (0.85 + 0.3 * big);
		bet = mix(bet, bet * vec3(1.05, 0.88, 0.62), smoothstep(0.45, 0.75, med) * 0.45);
		float bare = 1.0;
		float edge = 0.0;
		vec2 nb = (tb.rg - 0.5) * 1.6;
		vec2 ne = (te.rg - 0.5) * 1.3;
		bump = nb;
		rough = 0.9;
		if (kind < 2) {
			// peinture : damier filtré à bords faits à la main, ou teinte unie
			float wv = (vn(vec2(uv.x * 2.2, UV2.y * 3.0)) - 0.5) * 0.022 * mid;
			float blk = 0.0;
			float under = 0.0;
			if (kind == 0) {
				float r = UV2.y + wv;
				float s = UV2.x + (vn(vec2(uv.y * 2.6, floor(UV2.x + 0.5))) - 0.5) * 0.012 * mid;
				float ws = fwidth(UV2.x);
				if (ws > 0.5) ws = 0.02;
				float a = sq(s, ws * 0.7);
				float b = sq(r, fwidth(UV2.y) * 0.7);
				blk = mix(a, 1.0 - a, b);
				under = 1.0 - smoothstep(-0.012, 0.012, r + (vn(uv * vec2(9.0, 3.0)) - 0.5) * 0.02);
				if (UV2.y > 2.0 || op.y > 5.3) under = 0.0;
				float fx = fract(s);
				edge = 1.0 - smoothstep(0.0, 0.035, min(fx, 1.0 - fx));
			} else {
				blk = 1.0 - smoothstep(0.1, 0.3, col.g);
			}
			// rang plus ou moins passé, repeint par endroits
			float tile = h21(floor(UV2 + 0.001) + 3.0);
			vec3 wc = white_col * (0.93 + 0.07 * tile) * mix(0.84, 1.10, te.b) * (0.95 + 0.08 * big);
			vec3 bc = black_col * (0.75 + 0.5 * tile) * mix(0.75, 1.25, te.b) * (0.75 + 0.55 * med);
			bc = mix(bc, vec3(dot(bc, vec3(0.33))) * vec3(1.15, 1.05, 0.92) * 1.5, smoothstep(0.5, 0.8, big) * 0.5 * wear);
			vec3 paint = mix(wc, bc, blk);
			// banches : lignes de reprise fines tous les 55 cm, à moitié effacées par la peinture
			float lv = uv.y / 0.55 + (vn(vec2(uv.x * 0.7, floor(uv.y / 0.55))) - 0.5) * 0.08;
			float line = 1.0 - smoothstep(0.004, 0.012 + px * 1.5, abs(fract(lv) - 0.5) * 0.55);
			line *= smoothstep(0.35, 0.6, vn(vec2(uv.x * 1.3, floor(lv) * 5.0))) * near * side;
			paint *= 1.0 - 0.28 * line;
			// fissures fines, rouille et noir qui en coulent
			float cm = smoothstep(0.48, 0.62, vn(uv * 0.5 + 31.0));
			float cr = crack(uv, 0.0015, px * 1.2) * cm * mix(1.0, 0.0, smoothstep(25.0, 90.0, dist)) * side;
			paint *= 1.0 - 0.65 * cr * wear;
			// écailles : au bord des arêtes, le long des fissures et par plaques
			float ch = fbm(uv * 5.5) * 0.62 + vn(uv * 23.0) * 0.2 + te.b * 0.18;
			float thr = 0.735 - 0.13 * edge - 0.05 * smoothstep(0.55, 0.8, big) - 0.09 * (1.0 - smoothstep(1.3, 2.6, op.y)) * step(float(kind), 0.5);
			float chip = smoothstep(thr, thr + 0.02 + px, ch) * wear * mix(0.5, 1.0, near);
			float rim = smoothstep(thr - 0.025, thr, ch) * (1.0 - chip);
			vec3 sub = mix(bet * 0.95, white_col * 0.78, blk * step(0.45, h21(floor(uv * 1.3))));
			paint *= 1.0 - 0.18 * rim * near;
			bare = max(under, clamp(chip, 0.0, 1.0));
			col = mix(paint, mix(sub, bet, under), bare);
			bump = mix(ne * 0.9, nb, bare);
			bump += vec2(0.0, 0.25) * line + vec2(0.1, 0.05) * cr;
			rough = mix(mix(0.62, 0.5, blk) + 0.2 * (te.b - 0.5), 0.92, bare);
			spec = 0.42;
			// coulures verticales sous la galerie, les appuis et le bord du soubassement
			float s1 = vn(vec2(uv.x * 7.0, uv.y * 0.22)) * 0.6 + vn(vec2(uv.x * 23.0, uv.y * 0.5)) * 0.4;
			float drop = kind == 0 ? max(1.0 - smoothstep(0.0, 4.5, 13.9 - op.y), (1.0 - smoothstep(0.0, 2.2, 5.28 - op.y)) * step(op.y, 5.29)) : 0.8;
			float run = smoothstep(0.52, 0.78, s1) * (0.25 + 0.75 * drop) * side * wear;
			col = mix(col, mix(col * vec3(0.55, 0.53, 0.47), vec3(0.24, 0.23, 0.21), blk * 0.7), run * 0.55);
			// rouille sous les scellements
			float rr = smoothstep(0.7, 0.86, vn(vec2(uv.x * 4.3 + 40.0, uv.y * 0.35))) * smoothstep(0.35, 0.7, vn(vec2(uv.x * 19.0, uv.y * 1.3)));
			col = mix(col, rust_col * (0.7 + 0.5 * med), rr * drop * side * 0.6 * wear);
			// fientes sur les corniches et la dalle noire
			if (kind == 1) {
				float gu = smoothstep(0.66, 0.74, vn(vec2(uv.x * 6.0, uv.y * 0.8 + 9.0)) * 0.6 + vn(vec2(uv.x * 21.0, uv.y * 3.0)) * 0.4);
				col = mix(col, vec3(0.72, 0.72, 0.68), gu * 0.8 * blk);
			}
		} else {
			// dessus de béton : fientes, lichen jaune, flaques sombres
			float top = smoothstep(0.7, 0.95, n.y);
			float gu = smoothstep(0.62, 0.72, fbm(op.xz * 2.6 + 5.0)) * top;
			col = bet * mix(vec3(1.0), COLOR.rgb / vec3(0.42, 0.38, 0.31), 0.6);
			col = mix(col, vec3(0.70, 0.70, 0.65), gu * 0.7);
			col = mix(col, vec3(0.50, 0.36, 0.09), smoothstep(0.66, 0.76, fbm(op.xz * 3.3 + 21.0)) * top * 0.6);
			col = mix(col, col * 0.5, smoothstep(0.55, 0.7, fbm(op.xz * 1.1)) * top * 0.6);
			rough = mix(0.9, 0.55, smoothstep(0.55, 0.7, fbm(op.xz * 1.1)) * top);
		}
		// pied mouillé : embruns, ocre, lichen noir, balanes, goémon
		float e1 = (vn(uv * 1.3 + 5.0) - 0.5) * 0.5 + (vn(uv * 6.0) - 0.5) * 0.22;
		float y = op.y + e1;
		float damp = 1.0 - smoothstep(0.9, 2.6, y);
		float ocre = smoothstep(0.35, 0.75, y) * (1.0 - smoothstep(0.75, 1.35, y));
		float verr = 1.0 - smoothstep(0.42, 0.72, y);
		float weed = 1.0 - smoothstep(-0.02, 0.22, y);
		col = mix(col, col * vec3(0.72, 0.70, 0.64), damp * 0.75);
		col = mix(col, vec3(0.30, 0.215, 0.075) * (0.6 + 0.9 * tb.b), ocre * 0.55 * smoothstep(0.35, 0.62, med));
		col = mix(col, vec3(0.055, 0.052, 0.045) * (0.6 + 0.9 * tb.b), verr * 0.9);
		vec2 bq = uv * 19.0 + (vec2(vn(uv * 7.0), vn(uv * 7.0 + 8.0)) - 0.5) * 2.4; vec2 bi = floor(bq);
		vec2 bo = vec2(h21(bi + 1.0), h21(bi + 9.0)) * 0.5 + 0.25;
		float bd = length(fract(bq) - bo);
		float br = 0.10 + 0.22 * h21(bi + 4.0) * h21(bi + 6.0) + 0.06;
		float bmask = step(0.62, h21(bi + 2.0) * 0.45 + vn(uv * 2.6 + 17.0) * 0.75) * smoothstep(0.02, 0.2, y) * (1.0 - smoothstep(0.55, 0.85, y));
		float barn = (1.0 - smoothstep(br * 0.8, br, bd)) * bmask;
		float hole = 1.0 - smoothstep(br * 0.22, br * 0.32, bd);
		float bn = 1.0 - smoothstep(6.0, 30.0, dist);
		barn = mix(bmask * 0.12, barn, bn);
		col = mix(col, vec3(0.36, 0.34, 0.285) * (0.7 + 0.5 * h21(bi)) * (1.0 - 0.7 * hole * bn), barn * 0.8);
		bump += (fract(bq) - bo) / max(br, 0.01) * barn * bn * 0.6;
		float fr = vn(vec2(uv.x * 9.0, uv.y * 1.6)) * 0.6 + vn(vec2(uv.x * 31.0, uv.y * 4.0)) * 0.4;
		col = mix(col, mix(vec3(0.03, 0.026, 0.010), vec3(0.15, 0.115, 0.03), fr * fr), weed);
		col = mix(col, vec3(0.09, 0.14, 0.03), weed * smoothstep(0.62, 0.8, vn(uv * 2.1 + 14.0)) * 0.7);
		rough = mix(rough, 0.38, max(damp * 0.6, weed * 0.9));
		bump += vec2(fr - 0.5, 0.2) * weed * 0.9;
		// occlusion douce sous la corniche, au pied du fût
		if (kind == 0) {
			ao *= mix(0.62, 1.0, smoothstep(0.0, 0.55, 13.85 - op.y));
			if (op.y > 5.27) ao *= mix(0.7, 1.0, smoothstep(0.0, 0.5, op.y - 5.27));
		}
	} else if (kind == 3) {
		// fer peint : brillant, cloques et rouille aux pieds, sel
		vec2 hq = vec2(op.x + op.z * 0.8, op.z - op.x * 0.6);
		float a = fbm(hq * 9.0 + op.y * vec2(8.0, -7.0)) * 0.55 + fbm(hq * 26.0 + op.y * vec2(3.0, 21.0)) * 0.45;
		float dr = vn(vec2((op.x + op.z) * 24.0, op.y * 1.4 + (op.x - op.z) * 9.0));
		float sea = 1.0 - smoothstep(1.0, 5.0, op.y);
		float ru = smoothstep(0.64 - 0.18 * sea, 0.74 - 0.14 * sea, a) * wear;
		ru = max(ru, smoothstep(0.62, 0.95, dr) * smoothstep(0.42, 0.62, a) * 0.5 * wear);
		col *= 0.85 + 0.35 * vn(op.xy * 5.0 + op.z * 3.0);
		col = mix(col, vec3(dot(col, vec3(0.33))) + 0.03, 0.16);
		vec3 rc = rust_col * mix(vec3(0.55, 0.5, 0.45), vec3(1.25, 1.1, 0.95), fbm(op.xz * 30.0 + op.y * 25.0));
		col = mix(col, rc, ru * mix(0.6, 0.95, near));
		rough = mix(0.42, 0.92, ru);
		spec = 0.5;
		float w = 1.0 - smoothstep(0.1, 0.8, op.y);
		col = mix(col, vec3(0.035, 0.03, 0.018), w * 0.85);
	} else if (kind == 4) {
		// cuivre : brun chaud, vert-de-gris en coulures claires depuis le sommet
		float r = length(op.xz);
		float an = atan(op.x, op.z) * 6.0;
		float st = vn(vec2(an * 2.2, r * 1.1)) * 0.55 + vn(vec2(an * 7.0, r * 2.4 + 4.0)) * 0.45;
		float v = smoothstep(0.40, 0.66, st) * 0.85;
		v = max(v, smoothstep(0.95, 1.2, r) * smoothstep(0.35, 0.6, vn(op.xz * 7.0)) * 0.9);
		col *= 0.75 + 0.6 * vn(op.xz * 9.0 + op.y * 5.0);
		vec3 vg = mix(vec3(0.22, 0.31, 0.25), vec3(0.45, 0.52, 0.42), vn(op.xz * 13.0 + 2.0));
		col = mix(col, vg, v);
		col = mix(col, vec3(0.62, 0.63, 0.57), smoothstep(0.74, 0.82, vn(vec2(an * 5.0 + 9.0, r * 2.0))) * 0.5);
		metal = mix(0.45, 0.0, v);
		rough = mix(0.5, 0.85, v);
	} else if (kind == 5) {
		// bois goudronné : fil vertical, gerces, bas couvert d'algues
		float g = vn(vec2(UV.x * 40.0 + UV.y * 0.0, op.y * 1.3)) * 0.6 + vn(vec2((op.x + op.z) * 90.0, op.y * 3.0)) * 0.4;
		col = mix(col * 0.6, vec3(0.23, 0.20, 0.165), smoothstep(0.35, 0.85, g) * 0.7);
		col *= 1.0 - 0.7 * smoothstep(0.78, 0.84, vn(vec2((op.x + op.z) * 26.0, op.y * 0.7)));
		float w = 1.0 - smoothstep(0.2, 1.0, op.y + vn(op.xy * 4.0) * 0.4);
		col = mix(col, vec3(0.05, 0.055, 0.02), w * 0.85);
		rough = mix(0.88, 0.4, w);
	} else if (kind == 6) {
		// lentille : verre vert pâle très brillant, s'allume la nuit
		float gr = abs(fract((op.y - 16.1) * 10.7) - 0.5);
		col = COLOR.rgb * mix(0.10, 0.42, smoothstep(0.05, 0.4, gr));
		rough = 0.06;
		spec = 1.0;
		metal = 0.55;
		float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
		emi = vec3(1.0, 0.86, 0.58) * night * (3.5 - 2.0 * f) + COLOR.rgb * 0.05;
	} else {
		rough = 0.12;
		spec = 0.7;
		if (op.y > 15.9 && op.y < 18.0) { rough = 0.7; emi = vec3(1.0, 0.82, 0.52) * night * 0.35 * COLOR.rgb; }
	}
	if (kind == 3 && op.y > 15.9 && op.y < 17.7) {
		// montants éclairés de l'intérieur
		emi = col * vec3(1.0, 0.8, 0.5) * night * 0.5 * clamp(-dot(normalize(op.xz), normalize(ln).xz), 0.0, 1.0);
	}
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 t = abs(n.y) > 0.95 ? vec3(1.0, 0.0, 0.0) : normalize(cross(up, n));
	vec3 b = cross(n, t);
	vec3 nn = normalize(n + (t * bump.x + b * bump.y) * near);
	ALBEDO = col * cloud_light(wp.xz) * relief_objet(wp, max(dot(wn, relief_dir), 0.0), wn.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emi;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
