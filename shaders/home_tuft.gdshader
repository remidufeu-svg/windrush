shader_type spatial;
// Touffes d'herbe de lande de l'accueil (MultiMesh de home_coast.gd) : lames fines qui ploient
// au vent, couleur du sommet (sombre à la base, plus claire à la pointe) ternie, un peu de
// bruyère mauve et d'ajonc jaune selon la position. Pas de texture, pas d'alpha.
render_mode cull_disabled, diffuse_burley;

uniform float sway = 0.1;
uniform float sat = 0.9;

varying vec3 wpos;

float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	wpos = base;
	float k = COLOR.a;   // 0 au pied, 1 à la pointe
	float ph = TIME * 1.7 + base.x * 0.55 + base.z * 0.4;
	float g = 0.65 + 0.35 * sin(TIME * 0.31 + base.x * 0.07);
	VERTEX.x += (sin(ph) * 0.6 + sin(ph * 2.3 + 1.0) * 0.25) * sway * g * k * k;
	VERTEX.z += cos(ph * 0.8) * sway * 0.4 * g * k * k;
}

void fragment() {
	float r = h2(floor(wpos.xz * 0.9));
	vec3 c = COLOR.rgb;
	vec3 heather = vec3(0.40, 0.30, 0.36);
	vec3 gorse = vec3(0.56, 0.50, 0.20);
	float tip = smoothstep(0.55, 1.0, COLOR.a);
	c = mix(c, heather, step(0.86, r) * tip * 0.6);
	c = mix(c, gorse, step(0.95, r) * tip * 0.7);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, sat);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	// éclairage doux : la normale des lames est ramenée vers le haut
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.65));
	SPECULAR = 0.1;
}
