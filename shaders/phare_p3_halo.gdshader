shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Éclat vu de loin : très fort quand le faisceau passe sur la caméra, faible sinon.
uniform float night = 0.0;
varying float k;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - c;
	float d = length(to);
	vec2 ax = normalize(MODEL_MATRIX[2].xz);
	float hit = pow(abs(dot(ax, normalize(to.xz + vec2(1e-4)))), 220.0);
	k = night * (0.16 + hit) * (1.0 - smoothstep(2500.0, 5000.0, d));
	float s = (1.6 + d * 0.012) * (0.55 + 1.3 * hit);
	vec3 p = c + normalize(to) * 2.2 + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float g = pow(max(1.0 - r, 0.0), 3.0) * 1.3 + exp(-r * r * 60.0) * 3.0;
	g += exp(-abs(q.y) * 45.0) * pow(max(1.0 - abs(q.x), 0.0), 3.0) * 0.5;
	ALBEDO = vec3(1.0, 0.92, 0.75) * g * k;
}
