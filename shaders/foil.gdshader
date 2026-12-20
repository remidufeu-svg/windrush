shader_type spatial;
// Foil (Gear.foil_material) : aile en résine teintée translucide ou en carbone, mât carbone
// avec étiquette, pièces noires. Couleurs du joueur (CUSTOM, onglet FOIL) en uniforms.
// mode 0 : teinte unie (tint) ; 1 : aile (mask_tex R marbrure, G encre, B saumons clairs /
// bord de fuite sombre, A sergé) ; 2 : mât (R étiquette, G texte, B petits marquages, A fibres).
// La partie sous la surface est découpée (water_y, posé par Windsurfer pour chaque planche).
render_mode cull_back;

uniform sampler2D mask_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int mode = 0;
uniform vec4 tint : source_color = vec4(0.03, 0.03, 0.033, 1.0);
uniform vec4 col_main : source_color = vec4(0.12, 0.71, 0.69, 1.0);
uniform vec4 col_ink : source_color = vec4(0.04, 0.2, 0.23, 1.0);
uniform bool carbon = false;
uniform float rough = 0.3;
uniform float clear = 0.6;
uniform float translucent = 0.0;
instance uniform float water_y = -10000.0;

varying vec3 wpos;

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y < water_y) {
		discard;
	}
	vec3 c = tint.rgb;
	if (mode == 1) {
		vec4 m = texture(mask_tex, UV);
		if (carbon) {
			float k = 0.03 + 0.012 * step(0.5, m.a) + 0.024 * fract(m.a * 2.0);
			c = lin(vec3(k, k * 1.02, k * 1.08));
		} else {
			// résine : veines sombres, saumons et bord d'attaque plus clairs, bord de fuite carbone
			c = mix(col_main.rgb, col_main.rgb * 0.25, m.r);
			c = mix(c, mix(col_main.rgb, vec3(1.0), 0.55), clamp((m.b - 0.5) * 2.0, 0.0, 1.0));
			c = mix(c, lin(vec3(0.03, 0.05, 0.06)), clamp((0.5 - m.b) * 2.0, 0.0, 1.0));
		}
		c = mix(c, col_ink.rgb, m.g);
	} else if (mode == 2) {
		vec4 m = texture(mask_tex, UV);
		float f = 0.035 + 0.012 * m.a;
		c = lin(vec3(f, f * 1.05, f * 1.2));
		vec3 txt = lin(vec3(0.78, 0.79, 0.81));
		if (!carbon) {
			c = mix(c, col_main.rgb, m.r);
			txt = lin(vec3(0.03, 0.03, 0.035));
		}
		c = mix(c, txt, m.g);
		c = mix(c, lin(vec3(0.85, 0.86, 0.88)), m.b);
	}
	float wet = 1.0 - smoothstep(0.0, 0.14, wpos.y - water_y);
	ALBEDO = c * mix(1.0, 0.72, wet);
	ROUGHNESS = mix(rough, 0.06, wet);
	SPECULAR = 0.5;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = 0.12;
	// résine : un peu de lumière traverse l'aile (contre-jour teinté)
	BACKLIGHT = c * translucent;
}
