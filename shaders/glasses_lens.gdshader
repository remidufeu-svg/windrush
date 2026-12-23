shader_type spatial;
render_mode cull_disabled;
// Verres des lunettes PAOLO (rider_acc.gd). Miroir irisé multicouche : la teinte vient d'une vraie
// formule de couche mince (interférences selon l'angle), glisse de col_a vers col_b, et le verre
// reflète le monde : ciel du jeu (réflexion du moteur) modulé par un spot de planche calculé dans
// le shader (horizon, mer qui scintille, plage, nuages), qui tourne avec la tête et la caméra.
// UV = position dans le verre (0..1), UV2.x = 0 au centre -> 1 au bord, UV2.y = côté.

uniform vec4 col_a : source_color = vec4(0.1, 0.85, 0.45, 1.0);
uniform vec4 col_b : source_color = vec4(0.45, 0.2, 0.9, 1.0);
uniform float mirror = 1.0;
uniform float scene_k = 0.85;       // présence du paysage réfléchi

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
float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15;
}

// luminance relative du paysage dans la direction r (monde), 1 = ciel moyen
float scene(vec3 r) {
	float az = atan(r.x, r.z);
	float el = r.y;
	// ciel : plus clair vers l'horizon, nuages étirés
	float c = smoothstep(0.42, 0.72, fbm(r.xz / max(el + 0.18, 0.08) * 1.3 + 11.0));
	float sky = mix(1.25, 0.62, smoothstep(0.0, 0.75, el)) + 0.55 * c * smoothstep(0.02, 0.2, el);
	// côte basse à l'horizon
	float land = 0.018 + 0.045 * fbm(vec2(az * 2.2, 1.0)) * smoothstep(0.25, 0.7, vnoise(vec2(az * 0.9 + 4.0, 7.0)));
	sky = mix(0.42, sky, smoothstep(land, land + 0.012, el));
	// mer : sombre, rides qui scintillent, écume du bord
	// vraie projection sur le plan d'eau : rides serrées au loin, larges à nos pieds
	vec2 wp = r.xz / max(-el, 0.05);
	float near = smoothstep(0.03, 0.22, -el);
	wp = wp * 3.2 + vec2(TIME * 0.25, TIME * 0.4);
	float rip = mix(0.52, vnoise(wp * vec2(1.0, 2.2)) * 0.6 + vnoise(wp * vec2(2.7, 5.1) + 3.0) * 0.4, near);
	float sea = 0.62 + 0.42 * smoothstep(0.45, 0.8, rip) + 0.22 * smoothstep(-0.12, 0.0, el);
	return mix(sea, sky, smoothstep(-0.012, 0.004, el));
}

void fragment() {
	vec3 n = NORMAL;
	if (!FRONT_FACING) {
		// côté oeil : verre teinté sombre
		ALBEDO = vec3(0.02, 0.022, 0.025);
		ROUGHNESS = 0.12;
		SPECULAR = 0.5;
		METALLIC = 0.0;
		NORMAL = -n;
	} else {
		float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
		vec3 vw = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 r = reflect(-vw, normalize(nw));
		float sc = mix(1.0, scene(normalize(r)), scene_k);
		// position dans le dégradé : du haut nez vers le bas tempe, glisse avec l'angle
		float g = clamp(0.62 * (1.0 - UV.y) + 0.42 * UV.x - 0.16 + 0.75 * (1.0 - ndv), 0.0, 1.0);
		// interférence : ordre qui varie avec cos de l'angle réfracté dans la couche
		float ct = sqrt(1.0 - (1.0 - ndv * ndv) / 1.9);
		float ph = 6.2832 * (1.15 + 0.55 * g) * ct;
		vec3 iri = 0.5 + 0.5 * cos(vec3(ph) * vec3(0.86, 1.0, 1.19) + vec3(0.0, 0.5, 1.1));
		vec3 film = mix(col_a.rgb, col_b.rgb, smoothstep(0.18, 0.88, g));
		// l'irisation décale la teinte sans jamais assombrir le film
		film = mix(film, max(film, iri * vec3(0.40, 0.62, 0.62)) * (0.75 + 0.45 * iri), 0.40 * mirror);
		float edge = smoothstep(0.90, 1.0, UV2.x);
		// voile de sel et traces de doigts : la réflexion se trouble par endroits
		float smear = smoothstep(0.55, 0.85, fbm(UV * vec2(5.0, 9.0) + UV2.y * 3.0));
		float fres = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
		if (mirror > 0.5) {
			ALBEDO = clamp(mix(film, vec3(1.0), fres * 0.7) * sc * 1.05, 0.0, 1.0) * (1.0 - 0.45 * edge);
			// part diffuse du revêtement : le film garde sa couleur même face à une mer sombre
			METALLIC = 0.62;
			ROUGHNESS = 0.045 + 0.10 * smear;
			SPECULAR = 0.7;
		} else {
			ALBEDO = mix(film * 0.6, vec3(0.16) * sc, 0.35 + 0.4 * fres) * (1.0 - 0.3 * edge);
			METALLIC = 0.55;
			ROUGHNESS = 0.05 + 0.08 * smear;
			SPECULAR = 0.8;
		}
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.02;
		AO = 1.0 - 0.5 * edge;
	}
}
