shader_type spatial;
// Foil vu sous l'eau (plans à moitié sous l'eau du mode trailer) : copie dessinée après trailer_eau, seulement sous la ligne d'eau.
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_back, fog_disabled, shadows_disabled;

#include "res://shaders/trailer_eau_ligne.gdshaderinc"

uniform vec3 ligne = vec3(0.0);
uniform float tv = 0.0;
uniform float eau_y = 0.0;           // hauteur de l'eau au foil
uniform float jour = 1.0;
uniform vec3 soleil = vec3(0.0, 1.0, 0.0);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float nx = 2.0 * SCREEN_UV.x - 1.0;
	float sd = bord(nx, ligne, tv) - (1.0 - 2.0 * SCREEN_UV.y);
	float pr = eau_y + 0.03 * sin(wp.x * 7.0 + wp.z * 5.0 + tv * 5.0) - wp.y;
	if (sd < 0.004 || pr < 0.0) discard;
	vec3 n = normalize(wn);
	float l = 0.22 + 0.55 * max(n.y, 0.0) + 0.5 * max(dot(n, normalize(vec3(soleil.x, 1.0, soleil.z))), 0.0);
	float cau = pow(1.0 - abs(2.0 * vn(wp.xz * 9.0 + wp.y * 4.0 + tv * 1.3) - 1.0), 4.0);
	vec3 col = vec3(0.10, 0.30, 0.36) * l + vec3(0.25, 0.75, 0.80) * cau * (0.15 + 0.5 * max(n.y, 0.0));
	float fr = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	col += vec3(0.12, 0.50, 0.55) * fr;
	float dist = length(VERTEX);
	col = mix(vec3(0.008, 0.13, 0.19), col, exp(-dist * 0.10));
	ALBEDO = col * jour;
	ALPHA = smoothstep(0.004, 0.012, sd) * smoothstep(0.0, 0.03, pr) * exp(-max(dist - 4.0, 0.0) * 0.09);
}
