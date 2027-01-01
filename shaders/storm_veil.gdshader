shader_type spatial;
// STORM : ce qui remplit l'air. Un seul lot de panneaux (MultiMesh), placés par scripts/world/storm_fx.gd :
// rideaux de pluie hauts et inclinés (INSTANCE_CUSTOM.y = 1) et nappes d'embruns basses qui rasent les crêtes (0).
// INSTANCE_CUSTOM : x tirage, y genre, z opacité ; l'échelle du panneau est dans sa matrice.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_buf : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(0.68, 0.72, 0.74);
uniform float time_s = 0.0;
varying vec3 v_k;
varying float v_d;
varying float v_slant;
varying vec3 v_w;      // hauteur de l'eau sous le panneau : à gauche, au milieu, à droite (m, depuis son centre)
varying float v_h;
void vertex() {
	v_k = INSTANCE_CUSTOM.xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 sz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 to = CAMERA_POSITION_WORLD - o;
	v_d = length(to);
	v_w = COLOR.rgb * 60.0 - 30.0;
	v_h = sz.y;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(to.x, 0.0, to.z) + vec3(1e-3, 0.0, 0.0)));
	// le vent couche la pluie : inclinaison vue de la caméra
	v_slant = dot(side, normalize(MODEL_MATRIX[2].xyz));
	VERTEX = o + side * VERTEX.x * sz.x + vec3(0.0, 1.0, 0.0) * VERTEX.y * sz.y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 u = vec2(UV.x - 0.5, 0.5 - UV.y);
	float a;
	if (v_k.y > 0.5) {
		// rideau : filets fins couchés par le vent, par paquets, qui tombent vite
		vec2 q = vec2(u.x - u.y * 0.55 * v_slant, u.y);
		float pack = texture(noise_tex, vec2(q.x * 0.26 + v_k.x, q.y * 0.14 + time_s * 0.05)).r;
		float fil = texture(noise_tex, vec2(q.x * 5.0 + v_k.x * 3.1, q.y * 0.5 + time_s * 0.6)).r;
		a = smoothstep(0.22, 0.75, pack) * (0.75 + 0.35 * fil);
		a *= smoothstep(0.5, 0.12, abs(u.x)) * smoothstep(0.5, 0.2, u.y) * smoothstep(-0.5, -0.3, u.y);
	} else {
		// nappe : volutes arrachées qui défilent dans le vent, plus denses près de l'eau
		float s = time_s * 0.16 * v_slant;
		float n = texture(noise_tex, vec2(u.x * 0.55 - s + v_k.x, u.y * 0.6 + v_k.x * 2.3)).r * 0.6
			+ texture(noise_tex, vec2(u.x * 1.8 - s * 1.9 + v_k.x * 5.0, u.y * 1.7 - time_s * 0.03)).r * 0.4;
		a = smoothstep(0.20 + 0.34 * clamp(u.y + 0.3, 0.0, 1.0), 0.72, n);
		a *= smoothstep(0.5, 0.15, abs(u.x)) * smoothstep(0.5, 0.05, u.y) * smoothstep(-0.5, -0.4, u.y);
	}
	// fondu au-dessus de l'eau : la mer est dessinée en transparence, elle n'est pas dans la profondeur lue plus bas
	float s2 = u.x * 2.0;
	float wl = v_w.y + 0.5 * s2 * (v_w.z - v_w.x) + 0.5 * s2 * s2 * (v_w.z + v_w.x - 2.0 * v_w.y);
	a *= smoothstep(0.0, v_k.y > 0.5 ? 14.0 : 4.0, u.y * v_h - wl);
	// puis contre le planchiste et la côte, et près de la caméra
	float z = texture(depth_buf, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	a *= smoothstep(0.0, 9.0, VERTEX.z - vp.z / vp.w);
	a *= smoothstep(12.0, 32.0, v_d);
	ALBEDO = tint * mix(1.0, 0.66, v_k.y);   // la pluie est plus sombre que l'embrun
	ALPHA = clamp(a * v_k.z, 0.0, 0.6);
}
