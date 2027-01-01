// Voile des planchistes IA : même décor procédural que la voile du joueur
// (sail_design.gdshaderinc, réglé par SailDesign.apply), sans copie d'écran ni translucidité
// calculée (bien moins cher que shaders/sail.gdshader). Remplace SailRig._mat_sail des IA.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/sail_design.gdshaderinc"

uniform vec3 back_tint : source_color = vec3(0.78, 0.76, 0.72);
uniform float rough = 0.4;

varying vec2 v_win;

#include "res://shaders/foot_shift.gdshaderinc"

void vertex() {
	VERTEX = foot_shifted(VERTEX);
	v_win = vec2(UV.x * 1000.0, UV.y * 1500.0);
}

void fragment() {
	vec4 a;
	if (w_on) {
		a = wave_alb(v_win);
		if (a.a < 0.03) {
			discard;     // fenêtre : pas de copie d'écran ici, on la perce
		}
	} else {
		a = sail_design_f(UV, FRONT_FACING);
		if (a.a < 0.03) {
			discard;     // fenêtre en monofilm : transparente comme sur la voile du joueur (20 déc.)
		}
	}
	// le monofilm clair laisse voir à travers : on le rend sombre et brillant (pas de copie d'écran)
	ALBEDO = a.rgb * mix(0.35, 1.0, a.a);
	ROUGHNESS = mix(0.14, rough, a.a);
	SPECULAR = mix(0.7, 0.5, a.a);
	// contre-jour : la toile laisse passer un peu de lumière
	BACKLIGHT = back_tint * 0.45 * a.rgb;
}
