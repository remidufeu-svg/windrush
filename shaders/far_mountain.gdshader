shader_type spatial;
render_mode diffuse_burley, fog_disabled;
// Montagne volcanique lointaine de Hookoka : pentes vertes, arêtes plus sombres, roche sur les
// pentes raides, bleuie par la distance (brume faite ici : le brouillard de profondeur du ciel
// l'effacerait complètement à 4-6 km).

uniform vec3 green_lo : source_color = vec3(0.2, 0.33, 0.12);
uniform vec3 green_hi : source_color = vec3(0.13, 0.24, 0.1);
uniform vec3 dry_col : source_color = vec3(0.5, 0.45, 0.26);
uniform vec3 rock_col : source_color = vec3(0.2, 0.19, 0.17);
uniform vec3 haze_col : source_color = vec3(0.55, 0.68, 0.82);
uniform float haze_dist = 9000.0;

varying vec3 wp;
varying vec3 wn;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float n = vnoise(wp.xz * 0.004) * 0.6 + vnoise(wp.xz * 0.02) * 0.4;
	// plaine côtière plus sèche, versants verts, sommets plus sombres (forêt humide)
	vec3 c = mix(dry_col, green_lo, smoothstep(30.0, 160.0, wp.y + n * 60.0));
	c = mix(c, green_hi, smoothstep(300.0, 800.0, wp.y));
	c *= 0.85 + 0.3 * n;
	// ravines et parois : roche sombre
	c = mix(c, rock_col, smoothstep(0.45, 0.75, slope) * 0.7);
	// brume de distance : vert-bleu, jamais complètement effacée
	float dist = length(CAMERA_POSITION_WORLD - wp);
	float hz = 1.0 - exp(-dist / haze_dist);
	hz *= 1.0 - 0.25 * smoothstep(200.0, 1100.0, wp.y);
	ALBEDO = mix(c, haze_col * 0.5, hz * 0.6);
	EMISSION = haze_col * 0.25 * hz;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
