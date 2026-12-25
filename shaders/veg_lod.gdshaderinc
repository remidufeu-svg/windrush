// Passage d'un niveau de détail à l'autre, arbre par arbre, par tramage (scripts/world/veg_lod.gd).
// Le fondu du moteur (VISIBILITY_RANGE_FADE_SELF) passe tout l'arbre en transparence : plus de profondeur
// écrite, donc troncs vus à travers les buissons et teintes qui sautent. Ici l'arbre reste opaque : chaque
// pixel montre soit l'ancien niveau, soit le nouveau, jamais les deux ni aucun.
// INSTANCE_CUSTOM = début (centre, demi-bande), fin (centre, demi-bande), en m ; 0 = pas de limite.
varying flat vec2 lod_k;   // x : part apparue (début), y : part effacée (fin)

vec2 lod_weights(vec4 r, vec3 org, vec3 cam) {
	float d = distance(org, cam);
	return vec2(
		r.x > 0.0 ? clamp((d - r.x) / max(2.0 * r.y, 0.01) + 0.5, 0.0, 1.0) : 1.0,
		r.z > 0.0 ? clamp((d - r.z) / max(2.0 * r.w, 0.01) + 0.5, 0.0, 1.0) : 0.0);
}

bool lod_hidden(vec2 k, vec2 px) {
	if (k.x >= 1.0 && k.y <= 0.0) {
		return false;
	}
	float n = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
	return n >= k.x || n < k.y;
}
