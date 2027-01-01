shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Carte des ombres longues du relief (voir relief_light.gdshaderinc). Dessinée une seule fois quand le soleil
// change, par scripts/world/relief_light.gd : rien à calculer pendant la partie.
uniform sampler2D sol : filter_linear, repeat_disable;      // hauteur du sol (m)
uniform sampler2D objets : filter_linear, repeat_disable;   // dessus des arbres et des bâtiments (m), -100 = rien
uniform vec2 etendue = vec2(4000.0, 2500.0);                // m
uniform vec3 soleil = vec3(0.4, 0.6, 0.5);                  // vers le soleil
uniform float haut_max = 120.0;

const float MER = 4.0;   // m, la même dans relief_light.gdshaderinc

// Hauteur sous laquelle le soleil est caché par le sol (x) et par les objets (y) ; pas de 2 m puis de plus en plus longs.
vec2 plafond(vec2 uv, float h, vec2 dir, float pente) {
	vec2 c = vec2(-100.0);
	float t = 3.0;
	for (int i = 0; i < 360; i++) {
		if (haut_max - pente * t < h - 2.0) break;
		vec2 q = uv + dir * t / etendue;
		if (any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) break;
		c = max(c, vec2(textureLod(sol, q, 0.0).r, textureLod(objets, q, 0.0).r) - pente * t);
		t += 2.0 + t * 0.006;
	}
	return c;
}

void fragment() {
	vec2 uv = UV;
	float h = max(textureLod(sol, uv, 0.0).r, 0.0);
	float o = textureLod(objets, uv, 0.0).r;
	vec2 dir = normalize(soleil.xz + vec2(1e-5));
	float pente = max(soleil.y, 0.02) / max(length(soleil.xz), 0.02);
	// plafond d'ombre : on remonte vers le soleil
	vec2 c = plafond(uv, h, dir, pente);
	float ct = c.x;
	float co = c.y;
	// sur la mer, le bord de l'ombre d'une falaise, tombée de loin, se lisait comme un trait droit : trois relevés en
	// travers du soleil, rangés en un seul nombre que la mer relit par smoothstep(0, MER, r) (relief_ombre)
	if (h <= 0.0) {
		vec2 tr = vec2(-dir.y, dir.x) * 7.0 / etendue;
		vec3 v = smoothstep(-0.3, 4.0, vec3(plafond(uv - tr, 0.0, dir, pente).x, ct, plafond(uv + tr, 0.0, dir, pente).x));
		float s = dot(v, vec3(0.3, 0.4, 0.3));
		ct = s <= 0.001 ? 0.0 : (s >= 0.999 ? max(ct, MER) : MER * (0.5 - sin(asin(1.0 - 2.0 * s) / 3.0)));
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
