shader_type spatial;
// Effet mouillé de la carène (19 déc., remi : la planche semblait posée sur l'eau). Matériau en
// surcouche (material_overlay) des maillages de la planche : sous la ligne de flottaison, la coque
// s'assombrit et brille (film d'eau) ; au-dessus, l'eau remonte en languettes irrégulières, et
// éclabousse davantage avec la vitesse. La mer est le plan tangent calculé par windsurfer.gd.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 sea = vec4(0.0);   // x : hauteur de la mer sous la planche, y/z : pentes en x/z, w : actif (0..1)
uniform vec2 sea_o = vec2(0.0); // x, z du point où la hauteur est donnée
uniform float spd = 0.0;        // vitesse (m/s)

varying vec3 wp;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float wl = sea.x + sea.y * (wp.x - sea_o.x) + sea.z * (wp.z - sea_o.y);
	float dy = wl - wp.y;   // > 0 : sous la surface
	float k = clamp(spd / 8.0, 0.0, 1.0);
	// languettes d'eau qui remontent le long de la coque (étirées vers l'arrière, mouvantes)
	float n = vn(vec2(wp.x * 7.0 + TIME * 0.6, wp.z * 2.2 - TIME * 1.4)) * 0.65 + vn(vec2(wp.x * 17.0, wp.z * 5.0 - TIME * 2.6)) * 0.35;
	float rise = 0.015 + (0.03 + 0.08 * k) * n;
	float wet = smoothstep(-rise, 0.004, dy);
	// liseré humide plus sombre juste au-dessus de la flottaison
	float band = smoothstep(-rise * 1.8, -rise * 0.2, dy) * (1.0 - wet);
	float a = clamp(wet * 0.62 + band * 0.22, 0.0, 0.7) * sea.w;
	// sous l'eau, la coque prend le bleu-vert de la mer (quelques cm de profondeur)
	float deep = smoothstep(0.0, 0.12, dy);
	ALBEDO = mix(vec3(0.02, 0.04, 0.045), vec3(0.015, 0.07, 0.075), deep);
	ALPHA = a;
	ROUGHNESS = mix(0.5, 0.05, wet);
	SPECULAR = 0.9;
	METALLIC = 0.0;
}
