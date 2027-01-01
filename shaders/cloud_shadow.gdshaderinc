// Ombres des nuages reçues par la mer, les terrains et les rochers.
// La carte est rendue par scripts/world/cloud_shadow.gd (uniforms globaux déclarés dans
// project.godot, section [shader_globals]). cloud_shadow_k vaut 0 si les ombres sont coupées
// (réglage "cloud_shadows") ou si le soleil est caché : la lecture est alors sautée.
// Usage : ALBEDO *= cloud_light(wp.xz);   (wp = position monde en m)

#include "res://shaders/relief_light.gdshaderinc"

global uniform sampler2D cloud_shadow_map;
global uniform vec4 cloud_shadow_rect;   // x0, z0, largeur, hauteur (m)
global uniform float cloud_shadow_k;     // part de la lumière directe (0 = pas d'ombre)

// Occultation 0..1 du soleil par les nuages au point xz (m).
float cloud_shadow(vec2 xz) {
	if (cloud_shadow_k <= 0.001) return 0.0;
	vec2 uv = (xz - cloud_shadow_rect.xy) / cloud_shadow_rect.zw;
	vec2 e = abs(uv - 0.5) * 2.0;
	float inside = 1.0 - smoothstep(0.82, 1.0, max(e.x, e.y));
	return textureLod(cloud_shadow_map, clamp(uv, 0.0, 1.0), 0.0).r * inside;
}

// Facteur à appliquer à la couleur (1 = plein soleil).
float cloud_light(vec2 xz) {
	return 1.0 - cloud_shadow_k * cloud_shadow(xz);
}
