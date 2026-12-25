shader_type spatial;
// Ponts et carènes de slalom et freeride recolorés par le joueur (scripts/player/deck_design.gd).
// On garde la livrée d'origine (plis, carbone, courbes de niveau) et on déplace seulement la teinte
// de chaque zone : couleur = choisie x luminosité du pixel + un reste de la nuance d'origine.
// Une zone laissée d'origine (to = from) garde tout ce reste, donc identique au pixel près.
// mask_tex : poids des zones, R = deck_a, G = deck_b, B = deck_c, A = accent, reste = lettrage.

uniform sampler2D src_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D micro_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 from_col[5] : source_color;
uniform vec3 to_col[5] : source_color;
uniform float rough = 0.28;
uniform float spec = 0.55;
uniform float clear = 0.6;
uniform float clear_rough = 0.15;

const vec3 LUM = vec3(0.2126, 0.7152, 0.0722);
const float REST_KEEP = 0.15;   // nuance d'origine gardée dans une zone recolorée

void fragment() {
	vec3 src = texture(src_tex, UV).rgb;
	vec4 m = texture(mask_tex, UV);
	float ink = clamp(1.0 - m.r - m.g - m.b - m.a, 0.0, 1.0);
	vec3 from = from_col[0] * m.r + from_col[1] * m.g + from_col[2] * m.b + from_col[3] * m.a + from_col[4] * ink;
	vec3 to = to_col[0] * m.r + to_col[1] * m.g + to_col[2] * m.b + to_col[3] * m.a + to_col[4] * ink;
	float shade = clamp(dot(src, LUM) / max(dot(from, LUM), 0.004), 0.0, 1.8);
	vec3 rest = src - from * shade;
	float changed = smoothstep(0.0, 0.02, distance(from, to));
	ALBEDO = clamp(to * shade + rest * mix(1.0, REST_KEEP, changed), 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = spec;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = clear_rough;
	NORMAL_MAP = texture(micro_n, UV2).rgb;
	NORMAL_MAP_DEPTH = 1.0;
}
