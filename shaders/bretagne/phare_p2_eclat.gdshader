shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Éclat vu du large : billboard à taille écran minimale, k = force de l'instant.
uniform float k = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.92, 0.74);
void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = max(3.0, -c.z * 0.035);
	vec3 p = c + vec3(VERTEX.xy * s, 0.0) - normalize(c) * 2.0;
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float g = exp(-r * r * 22.0) * 1.6 + exp(-r * 5.0) * 0.45 + exp(-abs(q.y) * 40.0) * exp(-abs(q.x) * 4.5) * 0.35;
	ALBEDO = tint * g * k * (1.0 - smoothstep(0.7, 1.0, r));
}
