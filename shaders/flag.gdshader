shader_type spatial;
render_mode cull_disabled;
// Pavillon en tissu : ondulations qui partent de la drisse (UV.x = 0) vers le bout libre,
// légère retombée, plis plus sombres.
uniform vec4 col : source_color = vec4(1.0, 0.42, 0.04, 1.0);
uniform float phase = 0.0;
uniform float wave_amp = 0.11;
varying float v_fold;

void vertex() {
	float u = UV.x;
	float w = sin(u * 7.5 - TIME * 8.0 + phase) + 0.45 * sin(u * 13.0 - TIME * 13.5 + phase * 1.7 + UV.y * 2.0);
	VERTEX.z += w * wave_amp * u;
	VERTEX.y -= 0.06 * u * u;
	v_fold = cos(u * 7.5 - TIME * 8.0 + phase);
}

void fragment() {
	float shade = 0.82 + 0.18 * v_fold;
	ALBEDO = col.rgb * shade;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = col.rgb * 0.35;
}
