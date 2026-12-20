shader_type canvas_item;
// Vignette d'un motif de voile (page CUSTOM) : silhouette de voile dessinée dans le
// rectangle, même décor procédural que la vraie voile (sail_design.gdshaderinc).
#include "res://shaders/sail_design.gdshaderinc"

uniform float mirror = 1.0;   // 1 = mât à droite (côté où les textes se lisent)

void fragment() {
	vec2 p = UV;
	if (mirror > 0.5) {
		p.x = 1.0 - p.x;
	}
	float top = 0.06;
	float xl = 0.24;
	// hauteur : 0 au point d'amure, 1 en tête ; bordure qui remonte vers le point d'écoute
	float vs = clamp((0.94 - p.y) / (0.94 - top), 0.0, 1.0);
	float w = mix(0.66, 0.05, pow(vs, 1.15)) + 0.07 * sin(3.14159 * vs);
	float u = (p.x - xl) / w;
	float yb = 0.94 - 0.13 * clamp(u, 0.0, 1.0);
	float v = (yb - p.y) / (yb - top);
	vec2 duv = fwidth(vec2(u, v));
	float inside = smoothstep(-duv.x, duv.x, u) * smoothstep(1.0 + duv.x, 1.0 - duv.x, u)
		* smoothstep(-duv.y, duv.y, v) * smoothstep(1.0 + duv.y, 1.0 - duv.y, v);
	vec4 a = sail_design(vec2(clamp(u, 0.0, 1.0), 1.0 - clamp(v, 0.0, 1.0)));
	vec4 col = vec4(a.rgb, mix(0.35, 1.0, a.a) * inside);
	// mât : trait clair le long du guindant
	float mx = abs(p.x - (xl - 0.012));
	float mast = (1.0 - smoothstep(0.008, 0.008 + fwidth(p.x) * 1.5, mx)) * step(top - 0.02, p.y) * step(p.y, 0.98);
	col = mix(col, vec4(0.85, 0.87, 0.9, 1.0), mast);
	COLOR = col;
}
