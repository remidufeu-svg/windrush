shader_type canvas_item;
#include "res://shaders/transition.gdshaderinc"

// Changement d'écran : l'écran se floute, se désature, passe au bleu nuit et recule un peu
// (sortie), puis le nouvel écran est découvert par le balayage diagonal (entrée).
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float cover = 0.0;     // 0 rien, 1 écran entièrement couvert
uniform float reveal = 0.0;    // 0..1 progression du balayage d'entrée
uniform float darken = 0.7;
uniform float zoom = 0.035;
uniform float chroma = 0.0015; // aberration très légère, au plus fort de la couverture
uniform float time = 0.0;

void fragment() {
	float k = tr_k(SCREEN_UV);
	float a = cover * (1.0 - tr_mask(k, reveal));
	vec2 c = SCREEN_UV - 0.5;
	vec2 uv = 0.5 + c * (1.0 - zoom * a);
	float lod = a * 4.5;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod) * a;
	vec2 ca = c * chroma * a;
	vec3 col;
	col.r = textureLod(screen_tex, uv + ca, lod).r;
	col.g = textureLod(screen_tex, uv, lod).g;
	col.b = textureLod(screen_tex, uv - ca, lod).b;
	vec3 s = textureLod(screen_tex, uv + px, lod).rgb;
	s += textureLod(screen_tex, uv - px, lod).rgb;
	s += textureLod(screen_tex, uv + vec2(px.x, -px.y), lod).rgb;
	s += textureLod(screen_tex, uv + vec2(-px.x, px.y), lod).rgb;
	col = col * 0.4 + s * 0.15;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l), a * 0.8);
	col = mix(col, col * vec3(0.45, 0.58, 0.78), a * 0.65);
	col = mix(col, vec3(0.03, 0.05, 0.08), a * darken);
	col += TR_GLOW * tr_glow(k, reveal) * 0.7 * cover;
	float g = fract(sin(dot(FRAGCOORD.xy + vec2(time * 61.0, time * 17.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	col += g * 0.035 * a;
	COLOR = vec4(col, 1.0);
}
