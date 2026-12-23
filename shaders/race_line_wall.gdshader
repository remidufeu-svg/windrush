shader_type spatial;
// Rideau de lumière de la ligne de départ / d'arrivée : voile translucide entre les deux bouées,
// dégradé vertical, filets de lumière qui montent, bords lumineux aux extrémités.
// Départ : rouge (procédure) puis bleu. Arrivée : bandeau damier noir et blanc en haut.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform vec3 col : source_color = vec3(0.95, 0.1, 0.08);
uniform float finish = 0.0;      // 1 : arrivée (damier)
uniform float half_len = 44.0;   // demi-longueur de la ligne (m)
uniform float wall_h = 10.0;      // hauteur du quad (m)
uniform float base_y = 1.8;      // hauteur de l'eau dans le quad depuis son bas (m)
uniform float strength = 0.3;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

varying vec2 w_uv;
varying float v_cam;

void vertex() {
	w_uv = UV;
	v_cam = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float u = (w_uv.x - 0.5) * 2.0 * half_len;      // le long de la ligne, 0 au centre
	float y = (1.0 - w_uv.y) * wall_h - base_y;      // hauteur au-dessus du niveau moyen de la mer
	float t = TIME;
	float yn = clamp(y / (wall_h - base_y), 0.0, 1.0);

	// fondu avec la mer (pas de coupure nette là où les vagues traversent le rideau)
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 vw = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vw.xyz /= vw.w;
	float soft = clamp((VERTEX.z - vw.z) * 0.8, 0.0, 1.0);
	float top = wall_h - base_y;

	// dégradé : fort près de l'eau, léger plus haut
	float g = pow(1.0 - yn, 2.0);
	float a = 0.03 + 0.45 * g;
	// filets verticaux lents
	float cell = u / 2.6;
	float cid = floor(cell);
	float cx = fract(cell);
	float rib = sin(cx * 3.14159);
	rib = rib * rib;
	a *= mix(0.8, 1.0, rib);
	// étincelles qui montent le long du rideau
	float sp = fract(y * 0.5 - t * (0.35 + 0.2 * hash(vec2(cid, 3.0))) + hash(vec2(cid, 7.0)));
	float spark = smoothstep(0.0, 0.03, sp) * exp(-sp * 14.0) * pow(rib, 3.0);
	a += spark * 0.35 * (1.0 - yn);

	// bords : montants lumineux aux deux bouées, fondu vers le centre
	float e = 1.0 - clamp((half_len - abs(u)) / 2.6, 0.0, 1.0);
	float edge = pow(e, 3.0);
	a += edge * 0.4 * (1.0 - yn * 0.6);
	a *= 1.0 - smoothstep(half_len - 0.4, half_len + 0.2, abs(u));
	// ourlet clair à la base (ligne de flottaison)
	float foot = exp(-abs(y) * 4.0);
	a += foot * 0.3;

	vec3 c = col * (1.0 + 0.9 * g);
	c = mix(c, vec3(1.0), clamp(spark * 0.6 + foot * 0.25 + edge * 0.35, 0.0, 1.0));

	if (finish > 0.5) {
		// bandeau damier en haut du rideau : deux rangées de carrés de 1,1 m
		float bh = 0.8;
		float by = (y - (top - bh));
		float band = step(0.0, by) * (1.0 - step(bh, by));
		vec2 ck = floor(vec2(u / 0.4, by / 0.4));
		float chk = mod(ck.x + ck.y, 2.0);
		vec3 cc = mix(vec3(0.02, 0.03, 0.06), vec3(1.0), chk);
		float ba = 0.6 * band * (1.0 - smoothstep(half_len - 0.4, half_len + 0.2, abs(u)));
		// liseré bleu autour du bandeau
		float rim = smoothstep(-0.06, 0.0, by) * (1.0 - smoothstep(0.0, 0.06, by))
			+ smoothstep(bh - 0.05, bh, by) * (1.0 - smoothstep(bh, bh + 0.06, by));
		c = mix(c, cc, ba);
		c = mix(c, col * 1.6, clamp(rim, 0.0, 1.0) * (1.0 - band * 0.0));
		a = max(a * (1.0 - band * 0.6), ba + rim * 0.4);
	}

	ALBEDO = c;
	// discret : visible de près, il s'efface avec la distance (la ligne sur l'eau reste lisible)
	float near_k = 1.0 - 0.8 * smoothstep(90.0, 320.0, v_cam);
	ALPHA = clamp(a * strength, 0.0, 0.4) * soft * smoothstep(1.0, 6.0, v_cam) * near_k;
}
