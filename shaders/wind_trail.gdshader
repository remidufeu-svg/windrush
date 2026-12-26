shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

// Filets de vent : longs traits tendus, à peine courbés, qui filent avec le vent.
// Adapté de « Dynamic Wind Trail With Loops » de dip (licence CC0, domaine public) :
// https://godotshaders.com/shader/dynamic-wind-trail-with-loops/
// Gardé : l'onde (wave) et la torsion (twist) le long du ruban, le fondu d'entrée et de sortie.
// Changé : pas de boucles (trop dessin animé), ruban tourné vers la caméra au lieu d'un tube, jamais
// plus fin qu'un pixel, un seul lot de particules, trait qui se dessine d'un bout à l'autre.
// UV.x = travers, UV.y = le long (0 = queue, 1 = tête).

uniform vec4 color : source_color = vec4(0.74, 0.80, 0.85, 0.17);
uniform float trail_len = 6.0;            // m
uniform float width = 0.022;              // m
uniform float wave_amplitude = 0.045;    // m : trait tendu, à peine courbé (0,24 : trop arrondi, remi 26 déc.)
uniform float wave_frequency = 2.6;
uniform float twist_amplitude = 0.03;
uniform float twist_frequency = 3.4;
uniform float time_scale = 2.4;

const float PX_MIN = 3.2;
varying float v_a;

vec3 trail_point(float y, float t, float s, float amp, vec3 o, vec3 ax, vec3 sx, vec3 up) {
	float wave = sin(y * wave_frequency + t + s * 6.28) * wave_amplitude;
	float twist = sin(y * twist_frequency - t * 0.7 + s * 17.0) * twist_amplitude;
	return o + ax * (y - 0.5) * trail_len * (0.65 + 0.7 * s) + (up * wave + sx * twist) * amp;
}

void vertex() {
	float s = fract(sin(float(INSTANCE_ID) * 78.233 + 3.7) * 43758.5453);
	float ph = INSTANCE_CUSTOM.y;         // 0..1 dans la vie du filet
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 ax = normalize(MODEL_MATRIX[1].xyz);
	vec3 sx = normalize(cross(ax, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(sx, ax);
	float t = TIME * time_scale;
	float amp = 0.6 + 1.1 * fract(s * 7.3);
	vec3 p = trail_point(UV.y, t, s, amp, o, ax, sx, up);
	vec3 p2 = trail_point(UV.y + 0.02, t, s, amp, o, ax, sx, up);
	vec3 to = CAMERA_POSITION_WORLD - p;
	float dist = max(length(to), 0.05);
	vec3 side = cross(normalize(p2 - p), to / dist);
	side /= max(length(side), 1.0e-3);
	// effilé aux deux bouts, plus plein vers la tête
	float bell = smoothstep(0.0, 0.7, UV.y) * smoothstep(1.0, 0.86, UV.y);
	float w0 = width * (0.25 + 0.75 * bell);
	float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(w0, px * PX_MIN);
	p += side * (UV.x - 0.5) * w;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	// le trait se dessine de la queue vers la tête, puis s'efface dans le même sens
	float draw = smoothstep(UV.y - 0.25, UV.y + 0.1, ph * 2.6) * (1.0 - smoothstep(UV.y - 0.1, UV.y + 0.45, ph * 2.6 - 1.15));
	v_a = bell * draw * pow(w0 / w, 0.6) * (0.5 + 0.5 * fract(s * 3.1));
	// vu dans son axe, un filet se tasse en petite boucle : on l'efface
	v_a *= smoothstep(0.25, 0.6, length(cross(ax, normalize(CAMERA_POSITION_WORLD - o))));
	v_a *= smoothstep(4.0, 15.0, dist) * (1.0 - smoothstep(38.0, 60.0, dist));
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = color.rgb;
	ALPHA = clamp(color.a * v_a * across * across * (3.0 - 2.0 * across) * 1.6, 0.0, 1.0);
}
