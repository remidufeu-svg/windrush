// Ombres longues du relief : falaises, collines, arbres et maisons, à toute distance (les ombres du moteur
// s'arrêtent à 48 m et le terrain n'en projette pas). Une seule lecture d'une carte calculée une fois par
// position du soleil (scripts/world/relief_light.gd, shaders/relief_bake.gdshader).
// Carte : r = hauteur (m) sous laquelle le relief cache le soleil, g = part de ciel visible du sol,
// b = même chose que r pour les arbres et les bâtiments, a = hauteur du dessus de ces objets.
// Le facteur rendu est le rapport (lumière reçue) / (lumière du moteur, sans ces ombres) : une face déjà à
// l'ombre n'est pas assombrie deux fois, et l'ombre prend la teinte du ciel.
global uniform sampler2D relief_map;
global uniform vec4 relief_rect;    // x0, z0, largeur, hauteur (m)
global uniform vec3 relief_sun;     // lumière directe (linéaire)
global uniform vec3 relief_amb;     // lumière du ciel (linéaire)
global uniform vec3 relief_dir;     // vers le soleil
global uniform float relief_force;      // 0 = coupé (réglage « relief_light »), rien n'est lu

vec4 relief_lu(vec2 xz) {
	vec2 uv = (xz - relief_rect.xy) / relief_rect.zw;
	vec2 e = abs(uv - 0.5);
	return max(e.x, e.y) < 0.499 ? textureLod(relief_map, uv, 0.0) : vec4(-100.0, 1.0, -100.0, -100.0);
}

// Part du soleil cachée, pour la mer ; objets compris. Trois lectures en travers du soleil : sur l'eau lisse le bord
// d'une ombre de falaise, tombée de loin, se lisait comme un trait droit.
float relief_ombre(vec3 p) {
	if (relief_force <= 0.001) return 0.0;
	vec2 t = normalize(vec2(-relief_dir.z, relief_dir.x) + vec2(1e-5, 0.0)) * 7.0;
	vec4 m = relief_lu(p.xz);
	vec3 r = smoothstep(-0.3, 4.0, vec3(relief_lu(p.xz - t).r, m.r, relief_lu(p.xz + t).r) - p.y);
	return max(dot(r, vec3(0.3, 0.4, 0.3)), 0.8 * smoothstep(0.0, 2.0, m.b - p.y)) * relief_force;
}

// ny = normale.y : une face verticale ou un dessous reçoit aussi le soleil renvoyé par le sol ou l'eau devant elle.
const vec3 RELIEF_REBOND = vec3(0.22, 0.20, 0.16);   // couleur moyenne de ce qui renvoie (sable, herbe, mer claire)
vec3 relief_fac(float ombre, float ciel, float ndl, float ny) {
	vec3 d = relief_sun * ndl;
	vec3 reb = relief_sun * RELIEF_REBOND * (relief_dir.y * (0.5 - 0.5 * ny) * (1.0 - ombre));
	return mix(vec3(1.0), (relief_amb * ciel + reb + d * (1.0 - ombre)) / (relief_amb + d), relief_force);
}

// Sol, roches et buissons : dist = distance à la caméra. Les ombres des arbres et des maisons prennent le relais
// de celles du moteur entre 32 et 48 m (distance réduite par relief_light.gd). w = ce qui reste du reflet du soleil.
vec4 relief_sol4(vec3 p, vec3 n, float dist) {
	if (relief_force <= 0.001) return vec4(1.0);
	vec4 m = relief_lu(p.xz);
	float s = max(smoothstep(-0.3, 1.5, m.r - p.y), 0.85 * smoothstep(0.0, 1.5, m.b - p.y) * smoothstep(32.0, 48.0, dist));
	float ciel = mix(1.0, m.g, 0.75) * (1.0 - 0.4 * smoothstep(0.5, 4.0, m.a - p.y));
	return vec4(relief_fac(s, ciel, max(dot(n, relief_dir), 0.0), n.y), 1.0 - 0.9 * s * relief_force);
}
vec3 relief_sol(vec3 p, vec3 n, float dist) {
	return relief_sol4(p, n, dist).rgb;
}

// Arbres et bâtiments : seulement l'ombre du relief (leur propre silhouette est dans la carte des objets).
vec3 relief_objet(vec3 p, float ndl, float ny) {
	if (relief_force <= 0.001) return vec3(1.0);
	return relief_fac(smoothstep(-0.5, 2.5, relief_lu(p.xz).r - p.y), 1.0, ndl, ny);
}
