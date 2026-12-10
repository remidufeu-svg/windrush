shader_type spatial;
render_mode cull_disabled;
// Planchiste Meshy : textures d'origine + détail ajouté en jeu (grain du néoprène, pores de la
// peau, variations de teinte et d'humidité) pour casser l'aspect lisse du modèle.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform float detail_scale = 340.0;    // grain fin (en UV : ~5 mm sur le corps)
uniform float detail_strength = 0.9;
uniform float wet = 0.55;
uniform float wrinkle = 0.05;           // plis larges              // combinaison mouillée : plus brillante, par plaques

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float grain(vec2 q) {
	return vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.1) * 0.4;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 orm = texture(orm_tex, UV).rgb;
	// peau (visage, mains, pieds) : grain plus fin et plus discret que le néoprène
	float skin = smoothstep(0.06, 0.16, a.r - a.b) * smoothstep(0.15, 0.3, a.r);
	vec2 q = UV * detail_scale * mix(1.0, 1.8, skin);
	// le grain s'efface quand il devient plus fin que le pixel (pas de scintillement)
	float fade = 1.0 - smoothstep(0.35, 1.1, length(fwidth(q)));
	float h0 = grain(q);
	float e = 0.35;
	vec2 dg = vec2(grain(q + vec2(e, 0.0)) - h0, grain(q + vec2(0.0, e)) - h0) / e;
	dg *= fade * detail_strength * mix(0.16, 0.07, skin);
	// variations plus larges : usure, plis, plaques plus ou moins mouillées
	float m = vnoise(UV * 38.0) * 0.6 + vnoise(UV * 95.0 + 3.3) * 0.4;
	ALBEDO = a.rgb * (0.88 + 0.22 * m) * (1.0 - 0.07 * (h0 - 0.5) * fade);
	float wet_k = wet * (1.0 - 0.6 * skin) * smoothstep(0.3, 0.7, m);
	ROUGHNESS = clamp(mix(orm.g, orm.g * 0.45, wet_k) + 0.1 * (h0 - 0.5) * fade, 0.06, 1.0);
	METALLIC = orm.b;
	SPECULAR = 0.5;
	// plis et irrégularités du néoprène (quelques cm), visibles même de loin
	vec2 w = UV * 60.0;
	float w0 = vnoise(w) + 0.5 * vnoise(w * 2.1 + 4.7);
	vec2 dw = vec2(vnoise(w + vec2(0.3, 0.0)) + 0.5 * vnoise((w + vec2(0.3, 0.0)) * 2.1 + 4.7) - w0,
			vnoise(w + vec2(0.0, 0.3)) + 0.5 * vnoise((w + vec2(0.0, 0.3)) * 2.1 + 4.7) - w0) / 0.3;
	dw *= wrinkle * (1.0 - 0.7 * skin);
	vec3 nm = texture(normal_tex, UV).rgb;
	nm.xy -= dg + dw;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.0;
}
