shader_type spatial;
// Peinture de bateau (ferry_model.gd) : teinte unie salie par le sel et la pluie ; sur la coque (hull = 1), carène
// antifouling, liseré blanc et coulures de rouille près de la flottaison.
uniform vec3 base : source_color = vec3(0.8);
uniform float rough = 0.4;
uniform float hull = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float u = lp.z + lp.x * 0.35;
	float streak = texture(noise_tex, vec2(u * 0.11, lp.y * 0.012)).r;
	float blotch = texture(noise_tex, vec2(u * 0.031, lp.y * 0.07 + lp.x * 0.04)).g;
	vec3 c = base;
	float r = rough;
	if (hull > 0.5) {
		float aa = max(fwidth(lp.y), 0.01);
		c = mix(c, vec3(0.72, 0.73, 0.72), smoothstep(2.42 - aa, 2.42, lp.y) * (1.0 - smoothstep(2.62, 2.62 + aa, lp.y)));
		float low = 1.0 - smoothstep(0.35 - aa, 0.35, lp.y);
		c = mix(c, vec3(0.2, 0.035, 0.025), low);
		// bande mouillée et rouille au-dessus de la flottaison
		float wet = 1.0 - smoothstep(0.35, 1.3, lp.y + (blotch - 0.5) * 0.8);
		c *= mix(1.0, 0.72, wet);
		r = mix(r, 0.16, wet);
		float rust = smoothstep(0.62, 0.8, streak) * (1.0 - smoothstep(0.6, 2.3, lp.y));
		c = mix(c, vec3(0.2, 0.085, 0.035), rust * 0.18);
	}
	c *= 0.9 + 0.16 * blotch;
	c = mix(c, c * vec3(0.72, 0.7, 0.64), smoothstep(0.55, 0.85, streak) * 0.3);
	ALBEDO = c;
	ROUGHNESS = clamp(r + (blotch - 0.5) * 0.2, 0.08, 1.0);
	SPECULAR = 0.5;
}
