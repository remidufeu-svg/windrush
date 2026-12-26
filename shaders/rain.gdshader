shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

// Pluie : un filet par particule, tourné vers la caméra. Deux défauts de l'ancienne version corrigés :
// - filets plus fins qu'un pixel, donc hachés en pointillés : ici jamais moins de PX_MIN pixels de
//   large, et l'opacité baisse d'autant (même quantité de lumière, trait continu) ;
// - filets alignés sur la chute seule : ici sur la vitesse VUE par la caméra (chute, vent, course).

uniform vec4 tint : source_color = vec4(0.80, 0.84, 0.88, 0.27);
uniform vec3 cam_vel = vec3(0.0);
uniform vec2 wind_off = vec2(0.0);        // défilement des rideaux de pluie (m)
uniform float fall_speed = 10.0;
uniform float width = 0.0045;             // m
uniform float shutter = 0.05;            // s : longueur du filet = vitesse vue x obturation

const float PX_MIN = 2.0;
varying float v_a;

float curtain(vec2 p) {
	return 0.5 + 0.25 * sin(p.x * 0.23 + 1.7 * sin(p.y * 0.11)) + 0.25 * sin(p.y * 0.31 - 1.3 * sin(p.x * 0.17));
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	vec3 rel = normalize(MODEL_MATRIX[1].xyz) * fall_speed - cam_vel;
	float sp = max(length(rel), 0.1);
	vec3 ax = rel / sp;
	vec3 to = CAMERA_POSITION_WORLD - org;
	float dist = max(length(to), 0.05);
	vec3 side = cross(ax, to / dist);
	side /= max(length(side), 1.0e-3);
	float h1 = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(width, px * PX_MIN);
	float len = clamp(sp * shutter, 0.35, 1.2) * (0.7 + 0.6 * h1);
	VERTEX = org + side * (UV.x - 0.5) * w + ax * (UV.y - 0.5) * len;
	VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// s'efface contre l'objectif et au loin ; densité inégale, en rideaux poussés par le vent
	v_a = pow(width / w, 0.55) * smoothstep(1.5, 6.0, dist) * (1.0 - smoothstep(20.0, 32.0, dist));
	v_a *= mix(0.35, 1.25, curtain(org.xz - wind_off)) * (0.55 + 0.45 * h1) * COLOR.a;
}

void fragment() {
	// plein au milieu, fondu aux deux bouts et sur les bords
	float along = smoothstep(0.0, 0.45, UV.y) * smoothstep(1.0, 0.7, UV.y);
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = tint.rgb;
	ALPHA = clamp(tint.a * v_a * along * across * 2.2, 0.0, 1.0);
}
