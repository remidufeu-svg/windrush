shader_type spatial;
render_mode diffuse_burley;
// Rochers low poly (Props) : facettes plates (couleur de sommet), teinte propre à chaque bloc
// (couleur d'instance) proche de la falaise, pied mouillé sombre et algues au ras de l'eau.

uniform vec3 algae : source_color = vec3(0.16, 0.15, 0.08);

varying vec3 wp;
varying vec3 tint;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = INSTANCE_CUSTOM.rgb;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 c = COLOR.rgb * tint;
	float h = wp.y + (hash(floor(wp.xz * 1.3)) - 0.5) * 0.35;
	// roche mouillée sous ~1,2 m, algues brunes au ras de l'eau, fond qui bleuit sous l'eau
	float wet = 1.0 - smoothstep(0.2, 1.4, h);
	c *= mix(1.0, 0.55, wet);
	c = mix(c, algae * (0.8 + 0.4 * COLOR.r / max(tint.r, 0.01)), (1.0 - smoothstep(-0.4, 0.35, h)) * 0.8);
	c = mix(c, vec3(0.05, 0.1, 0.1), smoothstep(-0.5, -2.5, h) * 0.7);
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.35, wet);
}
