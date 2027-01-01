shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Carte des ombres longues du relief (voir relief_light.gdshaderinc). Dessinée une seule fois quand le soleil
// change, par scripts/world/relief_light.gd : rien à calculer pendant la partie.
uniform sampler2D sol : filter_linear, repeat_disable;      // hauteur du sol (m)
uniform sampler2D objets : filter_linear, repeat_disable;   // dessus des arbres et des bâtiments (m), -100 = rien
uniform vec2 etendue = vec2(4000.0, 2500.0);                // m
uniform vec3 soleil = vec3(0.4, 0.6, 0.5);                  // vers le soleil
uniform float haut_max = 120.0;

void fragment() {
	vec2 uv = UV;
	float h = max(textureLod(sol, uv, 0.0).r, 0.0);
	float o = textureLod(objets, uv, 0.0).r;
	vec2 dir = normalize(soleil.xz + vec2(1e-5));
	float pente = max(soleil.y, 0.02) / max(length(soleil.xz), 0.02);
	// plafond d'ombre : on remonte vers le soleil, pas de 2 m puis de plus en plus longs
	float ct = -100.0;
	float co = -100.0;
	float t = 3.0;
	for (int i = 0; i < 360; i++) {
		if (haut_max - pente * t < h - 2.0) break;
		vec2 q = uv + dir * t / etendue;
		if (any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) break;
		ct = max(ct, textureLod(sol, q, 0.0).r - pente * t);
		co = max(co, textureLod(objets, q, 0.0).r - pente * t);
		t += 2.0 + t * 0.006;
	}
	// ciel visible : angle d'horizon dans 12 directions, jusqu'à 130 m
	float ciel = 0.0;
	for (int a = 0; a < 12; a++) {
		float an = (float(a) + 0.5) * 0.5235988;
		vec2 d = vec2(cos(an), sin(an));
		float s = 0.0;
		float r = 5.0;
		for (int i = 0; i < 9; i++) {
			s = max(s, (max(textureLod(sol, uv + d * r / etendue, 0.0).r, 0.0) - h) / r);
			r *= 1.5;
		}
		ciel += 1.0 / (1.0 + s * s);   // cos² de l'angle d'horizon
	}
	COLOR = vec4(ct, ciel / 12.0, co, o);
}
