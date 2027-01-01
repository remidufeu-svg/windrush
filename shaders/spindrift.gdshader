shader_type spatial;
// Embruns arrachés aux crêtes par la tempête : bouffées translucides étirées dans le vent, mangées par un bruit.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.80, 0.84, 0.86);
varying float v_id;
varying vec4 v_col;
void vertex() {
	v_id = INSTANCE_CUSTOM.x + float(INSTANCE_ID % 17) * 0.137;
	v_col = COLOR;
	// face à la caméra, couché dans le sens de la vitesse projetée
	vec3 vel = MODEL_MATRIX[1].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 pos = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - pos);
	vec3 along = vel - to_cam * dot(vel, to_cam);
	along = length(along) > 0.01 ? normalize(along) : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(along, to_cam));
	vec3 w = pos + (side * VERTEX.x + along * VERTEX.y * 3.2) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = 1.0 - smoothstep(0.0, 1.0, length(c));
	float n = texture(noise_tex, UV * vec2(0.42, 0.20) + v_id).r * 0.65 + texture(noise_tex, UV * vec2(1.3, 0.5) + v_id * 3.1).r * 0.35;
	float a = r * smoothstep(0.36, 0.72, n);
	// à moins de 5 m de la caméra : rien, sinon l'écran entier blanchit
	a *= smoothstep(4.0, 11.0, length(VERTEX));
	ALBEDO = tint;
	ALPHA = a * v_col.a * 0.62;
}
