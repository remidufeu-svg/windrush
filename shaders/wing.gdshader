shader_type spatial;
// Aile SHOTSAIL : masques (R graphismes, G accent, B coutures/trame) recolorés par la palette CUSTOM.
render_mode cull_disabled;
uniform sampler2D mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 col_base : source_color = vec3(0.95);
uniform vec3 col_toile : source_color = vec3(0.95);
uniform vec3 col_second : source_color = vec3(0.12);
uniform vec3 col_accent : source_color = vec3(1.0, 0.33, 0.08);
uniform bool is_canopy = false;

float grid_line(vec2 p, float w) {
	vec2 f = abs(fract(p) - 0.5);
	vec2 fw = fwidth(p);
	vec2 g = smoothstep(vec2(0.5) - w - fw, vec2(0.5) - w, f);
	return max(g.x, g.y) * clamp(1.0 - max(fw.x, fw.y) * 2.0, 0.0, 1.0);
}

void fragment() {
	vec4 m = texture(mask, UV);
	vec3 c = mix(col_base, col_second, m.r);
	c = mix(c, col_accent, m.g);
	c *= 1.0 - 0.13 * m.b;
	float rough = 0.55;
	if (is_canopy) {
		// ripstop : quadrillage fin (6 mm) en relief léger
		vec2 rp = UV * vec2(3.7, 2.25) / 0.006;
		float g = grid_line(rp, 0.06);
		c *= 1.0 - 0.05 * g;
		rough = 0.5 + 0.1 * g;
		NORMAL_MAP = vec3(0.5 + 0.08 * dFdx(g), 0.5 + 0.08 * dFdy(g), 1.0);
		if (!FRONT_FACING) {
			// face strut : on voit l'impression par transparence, adoucie
			c = mix(c, col_toile, 0.4) * 0.92;
		}
		BACKLIGHT = c * 0.45;
	} else {
		rough = 0.42 + 0.1 * m.b;
		SPECULAR = 0.45;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
