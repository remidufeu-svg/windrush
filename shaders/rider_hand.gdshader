shader_type spatial;
render_mode cull_back;
// Mains procédurales (rider_hands.gd) : textures cuites (plis, ongles, lignes, veines),
// teinte de peau du perso (skin_mul / skin_lum repris du corps), mouillé, et lumière qui
// traverse les doigts (orm.b = finesse : bouts de doigts et bords plus translucides).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 skin_mul = vec3(1.0);
uniform float skin_lum = 0.0;
uniform vec3 skin_warm = vec3(1.03, 1.0, 0.965);
uniform float albedo_k = 0.88;
uniform float wet_x = 0.0;
uniform float sss = 0.35;   // plus fort, la diffusion floute les plis et le grain
uniform vec4 back_col : source_color = vec4(0.85, 0.25, 0.15, 1.0);
uniform float back_k = 0.22;

float shade(float s) {
	s = clamp(s, 0.0, 4.0);
	return s < 1.0 ? pow(s, 0.8) : 1.0 + 0.35 * (1.0 - exp(-(s - 1.0) * 1.5));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 orm = texture(orm_tex, UV).rgb;
	float lum = dot(a.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 sk = a.rgb * skin_mul * skin_warm;
	if (skin_lum > 0.0) {
		float x = lum / skin_lum;
		sk *= shade(x) / max(x, 0.001);
	}
	vec3 base = mix(a.rgb * mix(vec3(1.0), skin_mul, 0.35), sk, a.a);   // ongles (a < 1) moins teintés
	float wx = clamp(wet_x, 0.0, 1.0);
	ALBEDO = albedo_k * base * (1.0 - 0.06 * wx);
	ROUGHNESS = mix(orm.g, min(orm.g, 0.22), wx * 0.8);
	SPECULAR = mix(0.42, 0.55, wx);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.5;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	SSS_STRENGTH = sss * (0.4 + 0.6 * orm.b);
	BACKLIGHT = back_col.rgb * back_k * orm.b * dot(skin_mul, vec3(0.333));
}
