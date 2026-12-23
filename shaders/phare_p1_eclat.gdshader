shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Halo de la lanterne face caméra : lueur fixe + éclat quand un pinceau passe sur le joueur.
uniform float night = 0.0;
uniform float turn_s = 12.0;
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.68);
varying float fl;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - c;
	float d = length(to);
	vec3 f = to / max(d, 0.001);
	float a = TIME * TAU / turn_s;
	vec3 lf = normalize(vec3(dot(f, normalize(MODEL_MATRIX[0].xyz)), 0.0, dot(f, normalize(MODEL_MATRIX[2].xyz))));
	float al = abs(dot(lf, vec3(sin(a), 0.0, cos(a))));
	fl = pow(al, 260.0) + 0.10 * pow(al, 14.0);
	// taille apparente mini au loin : le feu reste lisible à 2 km
	float size = (1.5 + 5.0 * fl) * clamp(d / 110.0, 1.0, 9.0);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 u = cross(f, r);
	vec3 p = c + f * 1.5 + (r * VERTEX.x + u * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float g = pow(max(1.0 - r, 0.0), 3.0);
	float core = 1.0 - smoothstep(0.05, 0.12, r);
	float rays = pow(max(1.0 - abs(q.y) * 9.0, 0.0), 2.0) * pow(max(1.0 - abs(q.x), 0.0), 3.0);
	ALBEDO = tint * night * (g * (0.28 + 2.6 * fl) + core * (0.6 + 5.0 * fl) + rays * fl * 2.0);
	ALPHA = 1.0;
}
