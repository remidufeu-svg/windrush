shader_type spatial;
// Granit des blocs de l'accueil (home_coast.gd). Tout est procédural dans l'espace monde (aucune
// couture) ; la normal map de roche ne donne que le grain fin. Pied mouillé, bande d'algues,
// mousse du ressac à la hauteur de la mer (sea_y, posé par home_coast.set_sea).
render_mode cull_back;
#include "res://shaders/home_common.gdshaderinc"

uniform float sea_y = 0.0;
uniform sampler2D nrm_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tint_k = 1.0;
uniform float sat = 0.9;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n0 = normalize(wn);
	float up = clamp(n0.y, 0.0, 1.0);
	vec3 col = hc_granite(wp, up) * tint_k;
	float hh = wp.y - sea_y;
	// pied mouillé et bande d'algues brun-vert terne dans la zone des marées
	float wet = 1.0 - smoothstep(0.05, 1.0, hh + 0.25 * hc_vn3(wp * 3.0));
	float alg = smoothstep(-0.2, 0.15, hh) * (1.0 - smoothstep(0.35, 0.8, hh + 0.2 * hc_vn3(wp * 4.0 + 3.0)));
	col = mix(col, vec3(0.23, 0.25, 0.17) * (0.7 + 0.6 * hc_vn3(wp * 14.0)), alg * 0.45);
	col *= mix(1.0, 0.55, wet * 0.8);
	float foam = hc_foam(wp, hh, TIME);
	col = mix(col, vec3(0.86, 0.88, 0.87), foam * 0.6);
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, sat);
	ALBEDO = col;
	// grain fin : normal map de roche en projection triplanaire (bruit seulement, pas de motif)
	vec3 w = pow(abs(n0), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 ax = texture(nrm_tex, wp.zy * 0.45).xy * 2.0 - 1.0;
	vec2 ay = texture(nrm_tex, wp.xz * 0.45).xy * 2.0 - 1.0;
	vec2 az = texture(nrm_tex, wp.xy * 0.45).xy * 2.0 - 1.0;
	vec3 nw = n0 + 0.55 * (vec3(0.0, ax.y, ax.x) * w.x + vec3(ay.x, 0.0, ay.y) * w.y + vec3(az.x, az.y, 0.0) * w.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	ROUGHNESS = clamp(mix(0.88, 0.4, wet * 0.8) + foam * 0.1, 0.3, 0.95);
	SPECULAR = 0.3;
}
