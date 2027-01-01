shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

// Béton des blockhaus en ruine (scripts/world/bretagne/bunkers.gd, maillages de tools/bunkers).
// COLOR : r occlusion, g cassure (granulats à nu), b proximité des fers (rouille), a matière (1 béton, 0 fer).
// Le coffrage suit le repère du bloc ; sable, algues et coulures suivent la verticale du monde.

uniform sampler2D tex_beton : filter_linear_mipmap_anisotropic, repeat_enable;   // rg normale, b clarté
uniform sampler2D tex_roche : filter_linear_mipmap_anisotropic, repeat_enable;   // granit_pack : r relief, b grain
uniform vec3 beton : source_color = vec3(0.66, 0.64, 0.59);
uniform vec3 beton_sale : source_color = vec3(0.47, 0.45, 0.41);
uniform vec3 mortier : source_color = vec3(0.64, 0.59, 0.51);
uniform vec3 rouille : source_color = vec3(0.40, 0.19, 0.08);
uniform vec3 algue : source_color = vec3(0.17, 0.21, 0.08);
uniform vec3 mousse : source_color = vec3(0.27, 0.29, 0.14);
uniform vec3 lichen : source_color = vec3(0.70, 0.69, 0.60);
uniform float tex_near = 60.0;
uniform float tex_far = 220.0;
instance uniform float sol = 0.0;        // hauteur du sol au pied (m, monde)
instance uniform float marin = 0.0;      // 1 : pied dans l'eau, bande d'algues

varying vec3 lp;
varying vec3 ln;
varying vec3 wp;
varying vec3 wn;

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
vec3 tri(sampler2D t, vec3 p, vec3 bw) {
	return texture(t, p.zy).rgb * bw.x + texture(t, p.xz).rgb * bw.y + texture(t, p.xy).rgb * bw.z;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(ln);
	float near = 1.0 - smoothstep(tex_near, tex_far, length(CAMERA_POSITION_WORLD - wp));
	float ao = COLOR.r;
	float hag = wp.y - sol;
	float cote = 1.0 - smoothstep(0.35, 0.8, abs(wn.y));
	float haut = smoothstep(0.45, 0.9, wn.y);
	float grand = vn(lp * 0.45);
	float moyen = vn(lp * 1.9 + 9.0);
	vec3 col;
	vec3 nrm = n;
	float rough = 0.93;
	if (COLOR.a < 0.5) {
		// fers à béton
		col = rouille * (0.45 + 0.8 * vn(lp * 30.0));
		rough = 0.85;
	} else {
		vec3 bw = pow(abs(n), vec3(6.0));
		bw /= bw.x + bw.y + bw.z;
		float casse = smoothstep(0.25, 0.7, COLOR.g + 0.35 * (moyen - 0.5));
		// planches de coffrage : 17 cm, une teinte par planche, bavure de laitance au joint
		float u = abs(n.x) > abs(n.z) ? lp.z : lp.x;
		float pl = lp.y / 0.17;
		float rang = floor(pl);
		float px = fwidth(pl);
		float vis = (1.0 - smoothstep(0.35, 1.0, px)) * (1.0 - smoothstep(0.5, 0.8, abs(n.y)));
		float bout = floor(u / 2.6 + h3(vec3(rang, 3.0, 1.0)));
		float joint = 1.0 - smoothstep(0.0, 0.09 + px, 0.5 - abs(fract(pl) - 0.5));
		col = mix(beton_sale, beton, 0.42 + 0.58 * smoothstep(0.2, 0.75, grand * 0.6 + moyen * 0.4));
		col *= 1.0 + vis * (0.16 * (h3(vec3(rang, bout, 7.0)) - 0.5) - 0.17 * joint * (0.4 + 0.6 * moyen));
		vec3 t = vec3(0.5);
		vec3 r = vec3(0.5);
		if (near > 0.0) {
			t = mix(t, tri(tex_beton, lp * 0.34, bw), near);
			r = mix(r, tri(tex_roche, lp * 0.8, bw), near);
			vec2 g = (t.rg * 2.0 - 1.0) * mix(0.9, 0.5, casse) * near;
			nrm = normalize(n + vec3(g.x * (bw.z + bw.y) , g.y * (bw.x + bw.z), g.x * bw.x + g.y * bw.y));
			nrm.y += vis * near * 0.25 * joint * sign(fract(pl) - 0.5);
			nrm = normalize(nrm);
		}
		col *= 0.62 + 0.76 * t.b;
		// cassure : mortier et galets à nu
		float cail = vn(lp * 17.0) * 0.6 + vn(lp * 37.0) * 0.4;
		vec3 brut = mortier * (0.55 + 0.55 * r.r + 0.35 * cail);
		brut = mix(brut, vec3(0.30, 0.29, 0.28) * (0.7 + 0.8 * vn(lp * 9.0)), smoothstep(0.56, 0.66, cail) * 0.7);
		col = mix(col, brut, casse);
		nrm = normalize(nrm + casse * near * 0.8 * (vec3(vn(lp * 17.0), vn(lp * 17.0 + 5.0), vn(lp * 17.0 + 11.0)) - 0.5));
		// coulures noires sous le toit, traînées de rouille sous les fers et l'embrasure
		vec3 cs = vec3(wp.x, wp.y * 0.12, wp.z);
		float coul = vn(cs * 2.6) * 0.6 + vn(cs * 8.0 + 3.0) * 0.4;
		col *= 1.0 - 0.45 * smoothstep(0.5, 0.76, coul) * cote * smoothstep(0.3, 2.2, hag);
		float ro = smoothstep(0.25, 0.95, COLOR.b + 0.5 * (vn(cs * 7.0 + 20.0) - 0.4)) * (0.35 + 0.65 * cote);
		col = mix(col, rouille * 1.25 * (0.6 + 0.6 * t.b), ro * 0.62);
		// lichens et mousse sur les dessus
		float li = smoothstep(0.58, 0.72, vn(lp * 1.4 + 40.0) * 0.55 + vn(lp * 7.0) * 0.45 + haut * 0.08);
		col = mix(col, lichen * (0.55 + 0.6 * t.b), li * 0.45 * smoothstep(0.5, 1.8, hag));
		float mo = haut * smoothstep(0.46, 0.66, vn(lp * 0.9 + 70.0) * 0.6 + vn(lp * 5.0 + 2.0) * 0.4);
		col = mix(col, mousse * (0.5 + 0.8 * r.r), mo * 0.7);
		// pied : béton humide, sable collé, mousse
		float pied = 1.0 - smoothstep(0.0, 0.9, hag + (moyen - 0.5) * 0.8);
		col = mix(col, col * vec3(0.66, 0.63, 0.58), pied * 0.8);
		col = mix(col, mousse * (0.45 + 0.6 * r.r), pied * cote * smoothstep(0.45, 0.7, vn(lp * 3.1 + 13.0)) * 0.55);
		// marnage : algues vertes puis bande noire, au niveau réel de la mer
		float bande = wp.y + (moyen - 0.5) * 0.7;
		float al = marin * (1.0 - smoothstep(0.5, 1.15, bande));
		col = mix(col, algue * (0.35 + 0.8 * r.r) * mix(0.55, 1.0, vn(lp * 2.3 + 31.0)), al * 0.85);
		col *= 1.0 - 0.35 * marin * smoothstep(0.9, 1.3, bande) * (1.0 - smoothstep(1.5, 2.2, bande));
		rough = mix(rough, 0.5, al);
	}
	col *= mix(0.30, 1.0, ao);
	ALBEDO = tune_col(max(col, vec3(0.0)) * cloud_light(wp.xz) * relief_objet(wp, max(dot(wn, relief_dir), 0.0), wn.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nrm), 0.0)).xyz);
	ROUGHNESS = clamp(rough + tune_rough, 0.05, 1.0);
	SPECULAR = 0.3 * tune_spec;
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.3;
}
