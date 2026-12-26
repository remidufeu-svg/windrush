shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/cloud_shadow.gdshaderinc"
#include "res://shaders/map_tune.gdshaderinc"

// Pierre des lieux bretons (chapelle, calvaire, murets, menhirs) : un seul materiau.
// COLOR.rgb = teinte lineaire de la pierre ; COLOR.a = matiere :
//   1 granit, 0.93 granit maconne vu de loin (joints calcules), 0.75 ardoise, 0.5 mortier / terre, 0.3 bois peint ou metal, 0.1 vitrail.
// UV.x = occlusion, UV.y = hauteur au-dessus du sol (m), UV2 = decalage de texture propre a chaque pierre.
// tex_pack : R relief de roche, G croute de lichen, B grain de granit (CC0 Poly Haven + grain calcule).

uniform sampler2D tex_pack : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lichen_k = 1.0;      // quantite de lichen
uniform float tex_near = 45.0;     // detail plein jusqu'ici
uniform float tex_far = 170.0;     // plus aucune texture lue au-dela
uniform float roche_uv = 0.42;     // echelle du relief (1 / m)
uniform float grain_uv = 1.1;
uniform float relief_k = 0.9;
uniform vec3 lichen_gris : source_color = vec3(0.74, 0.74, 0.68);
uniform vec3 lichen_vert : source_color = vec3(0.56, 0.59, 0.45);
uniform vec3 lichen_or : source_color = vec3(0.70, 0.56, 0.28);
uniform vec3 mousse : source_color = vec3(0.24, 0.27, 0.12);

varying vec3 lp;
varying vec3 ln;
varying vec3 wp;
varying vec2 seed;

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
	vec3 c = vec3(0.0);
	float w = 0.0;
	if (bw.x > 0.1) { c += texture(t, p.zy).rgb * bw.x; w += bw.x; }
	if (bw.y > 0.1) { c += texture(t, p.xz).rgb * bw.y; w += bw.y; }
	if (bw.z > 0.1) { c += texture(t, p.xy).rgb * bw.z; w += bw.z; }
	return c / max(w, 0.001);
}
vec3 tri_n(sampler2D t, vec3 p, vec3 n, vec3 bw, float k) {
	vec3 a = vec3(0.0);
	if (bw.x > 0.1) { vec2 x = texture(t, p.zy).rg * 2.0 - 1.0; a += vec3(0.0, x.y, x.x) * bw.x; }
	if (bw.y > 0.1) { vec2 y = texture(t, p.xz).rg * 2.0 - 1.0; a += vec3(y.x, 0.0, y.y) * bw.y; }
	if (bw.z > 0.1) { vec2 z = texture(t, p.xy).rg * 2.0 - 1.0; a += vec3(z.x, z.y, 0.0) * bw.z; }
	return normalize(n + a * k);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	seed = UV2;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(ln);
	float kind = COLOR.a;
	float ao = UV.x;
	float hag = UV.y;
	vec3 col = COLOR.rgb;
	float near = 1.0 - smoothstep(tex_near, tex_far, length(CAMERA_POSITION_WORLD - wp));
	vec3 bw = pow(abs(n), vec3(5.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 sp = lp + vec3(seed.x, seed.x * 0.7 + seed.y, seed.y);
	vec3 nrm = n;
	float rough = 0.9;
	float spec = 0.35;
	if (kind > 0.88) {
		// --- granit
		float big = vn(lp * 0.55);
		float mid = vn(lp * 2.3 + 7.0);
		col *= 0.82 + 0.36 * big;
		float crust = 0.18 + 0.36 * vn(lp * 9.0);
		if (kind < 0.965) {
			// LOD : assises et pierres calculees, estompees quand le pixel devient trop gros
			vec2 q = vec2(abs(n.x) > abs(n.z) ? lp.z : lp.x, lp.y) / vec2(0.72, 0.335);
			float row = floor(q.y);
			q.x += h3(vec3(row, 5.0, 1.0));
			vec2 c = vec2(floor(q.x), row);
			vec2 f = abs(fract(q) - 0.5) * vec2(0.72, 0.335);
			vec2 px = fwidth(q) * vec2(0.72, 0.335);
			float jx = smoothstep(0.36 - 0.03 - px.x, 0.36, f.x) * min(1.0, 0.05 / max(px.x, 0.001));
			float jy = smoothstep(0.1675 - 0.03 - px.y, 0.1675, f.y) * min(1.0, 0.05 / max(px.y, 0.001));
			float vis = 1.0 - smoothstep(0.12, 0.3, px.y);
			col *= mix(0.86, (0.72 + 0.5 * h3(vec3(c, 2.0))) * (1.0 - 0.6 * max(jx, jy)), vis);
		}
		float relief = 0.5;
		if (near > 0.0) {
			vec3 r = tri(tex_pack, sp * roche_uv, bw);
			vec3 g = tri(tex_pack, sp * grain_uv, bw);
			relief = mix(0.5, r.r, near);
			crust = mix(crust, max(r.g, g.g), near);
			col *= mix(1.0, (0.50 + 1.0 * r.r) * (0.35 + 1.3 * g.b), near);
			nrm = tri_n(tex_nrm, sp * roche_uv, n, bw, relief_k * near);
			nrm = normalize(nrm + (tri_n(tex_nrm, sp * grain_uv, n, bw, 0.55 * near) - n));
		}
		// coulures sombres sous les corniches et sur les faces verticales
		float side = 1.0 - smoothstep(0.4, 0.85, abs(n.y));
		float st = vn(vec3(lp.x * 3.7, lp.y * 0.22, lp.z * 3.7)) * 0.65 + vn(vec3(lp.x * 11.0, lp.y * 0.5, lp.z * 11.0)) * 0.35;
		col *= 1.0 - 0.42 * smoothstep(0.52, 0.78, st) * side;
		// lichens : gris clair partout, vert de mer en hauteur, or sur les dessus et vers le large
		float up = smoothstep(0.15, 0.85, n.y);
		float dry = smoothstep(0.1, 0.9, hag);
		float a = smoothstep(0.50, 0.68, mid * 0.6 + big * 0.4 + up * 0.10) * smoothstep(0.12, 0.6, crust);
		col = mix(col, lichen_gris * (0.62 + 0.4 * relief), a * dry * 0.72 * lichen_k);
		float b = smoothstep(0.56, 0.74, vn(lp * 1.3 + 31.0) * 0.7 + vn(lp * 5.0) * 0.3 + up * 0.08) * smoothstep(0.1, 0.5, crust);
		col = mix(col, lichen_vert * (0.6 + 0.5 * relief), b * smoothstep(0.6, 3.0, hag) * 0.6 * lichen_k);
		float o = smoothstep(0.62, 0.76, vn(lp * 1.7 + 77.0) * 0.55 + vn(lp * 6.5 + 3.0) * 0.45 + up * 0.13 - n.z * 0.03);
		o *= smoothstep(0.15, 0.55, crust);
		col = mix(col, lichen_or * (0.6 + 0.5 * relief), o * smoothstep(0.3, 1.4, hag) * 0.75 * lichen_k);
		// pied humide et mousse
		float foot = 1.0 - smoothstep(0.0, 0.75, hag + (mid - 0.5) * 0.7);
		col = mix(col, col * 0.55, foot * 0.7);
		col = mix(col, mousse * 1.1 * (0.6 + 0.8 * relief), foot * smoothstep(0.35, 0.65, vn(lp * 4.0 + 13.0)) * 0.6);
		rough = 0.86 + 0.1 * (0.5 - relief);
		ao *= mix(1.0, 0.65 + 0.6 * relief, near);
	} else if (kind > 0.62) {
		// --- ardoise
		float r = 0.5;
		if (near > 0.0) {
			vec3 t = tri(tex_pack, sp * vec3(0.8, 0.8, 0.8), bw);
			r = mix(0.5, t.r, near);
			nrm = tri_n(tex_nrm, sp * 0.8, n, bw, 0.32 * near);
		}
		col *= 0.65 + 0.7 * r;
		float m = vn(lp * 1.1 + 5.0) * 0.6 + vn(lp * 5.5) * 0.4;
		float l = smoothstep(0.60, 0.74, m) * (0.4 + 0.6 * vn(lp * 24.0));
		col = mix(col, lichen_gris * 0.7, l * 0.5 * lichen_k);
		float o = smoothstep(0.64, 0.76, vn(lp * 0.9 + 50.0) * 0.45 + vn(lp * 9.0 + 9.0) * 0.55) * (0.3 + 0.7 * vn(lp * 31.0));
		col = mix(col, lichen_or * 0.75, o * 0.55 * lichen_k);
		float mo = smoothstep(0.55, 0.75, vn(lp * vec3(1.2, 0.5, 1.2) + 90.0)) * (1.0 - smoothstep(0.5, 0.85, ao));
		col = mix(col, mousse, mo * 0.8);
		rough = 0.52 + 0.3 * (1.0 - r);
		spec = 0.5;
	} else if (kind > 0.4) {
		// --- mortier maigre, terre
		col *= 0.7 + 0.5 * vn(lp * 14.0);
		rough = 0.97;
	} else if (kind > 0.2) {
		// --- bois peint delave, bronze, fer
		float g = vn(vec3(lp.x * 40.0, lp.y * 2.2, lp.z * 40.0));
		col *= 0.62 + 0.6 * g;
		col = mix(col, vec3(0.16, 0.14, 0.12), smoothstep(0.62, 0.85, vn(vec3(lp.x * 22.0, lp.y * 1.4, lp.z * 22.0))) * 0.6);
		rough = 0.72;
	} else {
		// --- vitrail sombre, plombs en losange
		vec2 q = vec2((lp.x + lp.z) * 7.0, lp.y * 7.0);
		vec2 d = abs(fract(vec2(q.x + q.y * 0.7, q.x - q.y * 0.7)) - 0.5);
		float lead = smoothstep(0.44, 0.47, max(d.x, d.y));
		vec2 id = floor(vec2(q.x + q.y * 0.7, q.x - q.y * 0.7));
		float hh = h3(vec3(id, 3.0));
		col = mix(col, vec3(0.05, 0.09, 0.15), step(0.5, hh) * 0.6);
		col = mix(col, vec3(0.14, 0.05, 0.03), step(0.86, hh) * 0.6);
		nrm = normalize(n + (vec3(hh, h3(vec3(id, 8.0)), h3(vec3(id, 5.0))) - 0.5) * 0.12 * near);
		col = mix(col, vec3(0.05), lead * near);
		rough = mix(0.12, 0.6, lead * near);
		spec = 0.6;
	}
	col = max(col, vec3(0.0)) * mix(0.42, 1.0, ao);
	ALBEDO = tune_col(col * cloud_light(wp.xz));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nrm), 0.0)).xyz);
	ROUGHNESS = clamp(rough + tune_rough, 0.05, 1.0);
	SPECULAR = spec * tune_spec;
	AO = clamp(ao, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
}
