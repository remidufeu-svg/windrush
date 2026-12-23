shader_type spatial;
// Gouttes et filaments d'eau : transparents et réfractifs (on voit la scène déformée à travers),
// liseré clair et petit reflet. Les filaments (streak > 0) sont étirés dans le sens de la
// vitesse (axe Y de la particule) et tournés vers la caméra ; les gouttes sont des billes.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float streak = 0.0;      // 0 goutte ronde, 1 filament étiré
uniform float refract_k = 0.035;
uniform vec3 tint : source_color = vec3(0.86, 0.94, 0.97);
uniform vec3 sky_col : source_color = vec3(0.82, 0.88, 0.92);

varying float v_seed;
varying float v_cd;   // distance caméra : fondu des gouttes qui frôlent l'objectif

void vertex() {
	vec3 axis = normalize(MODEL_MATRIX[1].xyz + vec3(0.0, 1e-4, 0.0));
	float len = length(MODEL_MATRIX[1].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
	vec3 side;
	vec3 up;
	if (streak > 0.5) {
		// filament : allongé le long de la vitesse, face à la caméra autour de cet axe
		side = normalize(cross(axis, to_cam) + vec3(1e-4, 0.0, 0.0));
		up = axis;
	} else {
		side = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam) + vec3(1e-4, 0.0, 0.0));
		up = cross(to_cam, side);
	}
	vec3 wp = center + side * VERTEX.x * len + up * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	v_seed = fract(float(INSTANCE_ID) * 0.618034);
	v_cd = distance(CAMERA_POSITION_WORLD, center);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r;
	if (streak > 0.5) {
		// goutte qui s'étire : tête ronde en bas, queue effilée et un peu cassée en haut
		float y = q.y * 0.5 + 0.5;            // 0 tête, 1 queue
		float w = mix(1.0, 0.18, smoothstep(0.0, 1.0, y));
		w *= 0.75 + 0.25 * sin(y * 17.0 + v_seed * 40.0);
		r = length(vec2(q.x / max(w, 0.05), (y < 0.15 ? (0.15 - y) / 0.15 : 0.0)));
		r = max(r, abs(q.y) > 0.97 ? 1.0 : 0.0);
	} else {
		r = length(q);
	}
	float mask = 1.0 - smoothstep(0.78, 1.0, r);
	if (mask <= 0.001) discard;
	float rr = clamp(r, 0.0, 0.999);
	vec3 n = normalize(vec3(q.x, q.y * 0.35, sqrt(1.0 - rr * rr)));
	vec2 off = n.xy * refract_k;
	vec3 bg = textureLod(screen_tex, SCREEN_UV - off, 1.0).rgb;
	float rim = pow(1.0 - n.z, 2.5);
	float spec = pow(max(dot(n, normalize(vec3(-0.45, 0.6, 0.65))), 0.0), 28.0);
	vec3 col = bg * tint * 1.08 + sky_col * rim * 0.55 + vec3(1.0) * spec * 0.9;
	// plus visibles : gouttes blanchies (eau aérée), bord plus net
	col = mix(col, vec3(0.93, 0.96, 0.98), 0.22);
	ALBEDO = col;
	ALPHA = mask * COLOR.a * mix(0.6, 0.95, rim) * smoothstep(0.6, 2.5, v_cd);
}
