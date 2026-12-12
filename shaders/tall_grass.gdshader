shader_type spatial;
render_mode diffuse_burley, cull_back;
// Hautes herbes de Hookoka : brins effilés, pied sombre, pointe claire, vertes ou jaunies
// par plaques (INSTANCE_CUSTOM.r), qui se couchent et ondulent sous l'alizé.

uniform vec3 base_col : source_color = vec3(0.08, 0.13, 0.04);
uniform vec3 green_col : source_color = vec3(0.3, 0.45, 0.14);
uniform vec3 dry_col : source_color = vec3(0.72, 0.64, 0.33);
uniform vec2 wind_to = vec2(-0.9, 0.4);
uniform float wind_k = 1.0;

varying float vh;
varying float dryv;

void vertex() {
	vh = UV.y;
	vec3 wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ph = INSTANCE_CUSTOM.g * 6.2831 + dot(wpos.xz, vec2(0.11, 0.07));
	float gust = 0.6 + 0.4 * sin(TIME * 0.9 + dot(wpos.xz, vec2(0.02, 0.015)));
	float bend = vh * vh * wind_k * (0.25 + 0.18 * sin(TIME * 3.1 + ph)) * gust;
	// courbure dans le sens du vent (repère monde -> objet)
	vec3 wdir = vec3(wind_to.x, 0.0, wind_to.y);
	vec3 od = (inverse(MODEL_MATRIX) * vec4(wdir, 0.0)).xyz;
	VERTEX += od * bend;
	VERTEX.y -= bend * 0.25;
	dryv = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec3 tip = mix(green_col, dry_col, smoothstep(0.35, 0.75, dryv));
	vec3 c = mix(base_col, tip, smoothstep(0.0, 0.85, vh));
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.5;
}
