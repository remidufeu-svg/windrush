// Bretagne : granit des falaises, des affleurements et des gros rochers (26 déc., remi : « ce qui fait encore tache
// ce sont les textures de sol et de falaise »). Deux photos de paroi (tools/bretagne_matieres_tex.py), une lecture
// chacune : r clarté, g oxydation, b et a relief. roche_paroi en grand (blocs de 3 à 8 m, lisibles depuis l'eau),
// roche_bloc de près. Les mipmaps font la transition : plus de distance où la matière disparaît.
// À inclure après porz_common.gdshaderinc.
uniform sampler2D roche_bloc : filter_linear_mipmap, repeat_enable;
uniform sampler2D roche_paroi : filter_linear_mipmap, repeat_enable;
uniform float roche_uv_pres = 0.105;    // 9,5 m
uniform float roche_uv_loin = 0.027;    // 37 m
uniform float roche_nk = 1.15;          // relief

// lecture sur les trois plans, axe négligeable sauté : clarté et oxydation dans xy, pente ajoutée à g
vec2 br_tri(sampler2D t, vec3 p, vec3 bw, float sc, float k, inout vec3 g) {
	vec2 c = vec2(0.0);
	float w = 0.0;
	vec3 q = p * sc;
	vec2 dx = dFdx(q.xz); vec2 dy = dFdy(q.xz);
	vec2 hx = vec2(dFdx(q.y), dFdy(q.y));
	if (bw.x > 0.2) {
		vec4 s = textureGrad(t, vec2(q.z, -q.y), vec2(dx.y, -hx.x), vec2(dy.y, -hx.y));
		c += s.rg * bw.x; w += bw.x;
		g += vec3(0.0, s.a * 2.0 - 1.0, s.b * 2.0 - 1.0) * bw.x * k;
	}
	if (bw.z > 0.2) {
		vec4 s = textureGrad(t, vec2(q.x + 0.37, -q.y), vec2(dx.x, -hx.x), vec2(dy.x, -hx.y));
		c += s.rg * bw.z; w += bw.z;
		g += vec3(s.b * 2.0 - 1.0, s.a * 2.0 - 1.0, 0.0) * bw.z * k;
	}
	if (bw.y > 0.2) {
		vec4 s = textureGrad(t, q.xz + 0.19, dx, dy);
		c += s.rg * bw.y; w += bw.y;
		g += vec3(s.b * 2.0 - 1.0, 0.0, 1.0 - s.a * 2.0) * bw.y * k;
	}
	return c / max(w, 0.001);
}

// Granit teinté par bc (couleur du paysage). Mêmes sorties que pz_granite.
vec3 br_granite(vec3 p, vec3 n, vec3 bc, float tint, float dist, out vec3 nout, out float rough, out float cav) {
	// projection selon la vraie facette : la normale lissée du relief étirait la photo sur les marches raides
	vec3 fn = normalize(cross(dFdy(p), dFdx(p)));
	fn *= dot(fn, n) < 0.0 ? -1.0 : 1.0;
	vec3 bw = pz_bw(normalize(n + fn * 1.6));
	vec3 g = vec3(0.0);
	vec2 a = br_tri(roche_paroi, p, bw, roche_uv_loin, roche_nk, g);
	vec2 b = vec2(0.5);
	float pres = 1.0 - smoothstep(260.0, 420.0, dist);     // au-delà, un pixel couvre déjà le motif : rien à lire
	if (pres > 0.0) {
		vec3 g2 = vec3(0.0);
		b = mix(b, br_tri(roche_bloc, p, bw, roche_uv_pres, roche_nk, g2), pres);
		g += g2 * pres;
	}
	// de tout près, la même photo en petit : grain et fines fissures
	float fin = 1.0 - smoothstep(18.0, 50.0, dist);
	float gr = 1.0;
	if (fin > 0.0) gr = mix(1.0, 0.45 + 1.1 * br_tri(roche_bloc, p + 3.7, bw, roche_uv_pres * 5.3, roche_nk * 0.6 * fin, g).x, fin);
	nout = normalize(n + g);
	float big = pz_fbm(p.xz * 0.035 + p.y * 0.05);
	float cl = (0.25 + 1.5 * a.x) * (0.2 + 1.6 * b.x) * gr;
	cav = smoothstep(0.1, 0.75, cl);
	vec3 col = bc * cl * mix(0.82, 1.12, smoothstep(0.25, 0.75, big)) * (0.93 + 0.14 * tint);
	// oxydation : fissures et pans chauds, pans sains plus froids
	col *= mix(vec3(0.94, 0.98, 1.04), vec3(1.10, 0.98, 0.83), a.y * 0.6 + b.y * 0.4);
	// lichens gris clair et jaunes, surtout sur le dessus, en plaques qui suivent la photo
	float dry = smoothstep(2.5, 5.5, p.y + (big - 0.5) * 3.0);
	float up = smoothstep(-0.2, 0.8, n.y);
	float lk = smoothstep(0.52, 0.68, pz_vn(p.xz * 0.9 + p.y * 0.8) * 0.5 + b.x * 0.55);
	col = mix(col, lichen_col * (0.55 + 0.8 * b.x), lk * up * dry * 0.45);
	col = mix(col, lichen_or * (0.5 + 0.9 * b.x), smoothstep(0.70, 0.82, pz_vn(p.xz * 0.6 + p.y * 0.5 + 11.0)) * dry * 0.4);
	// pied : goémon, lichen noir (Verrucaria), roche mouillée ; limites déchiquetées par le relief de la photo
	float edge = (pz_vn(p.xz * 0.6) - 0.5) * 0.7 + (b.x - 0.5) * 0.9;
	float wrack = 1.0 - smoothstep(0.50, 0.95, p.y + edge);
	float verr = smoothstep(0.75, 1.05, p.y + edge) * (1.0 - smoothstep(1.4, 2.4, p.y + edge * 1.6));
	float wet = 1.0 - smoothstep(0.3, 1.5, p.y + edge);
	col = mix(col, col * 0.5, wet * 0.8);
	col = mix(col, vec3(0.055, 0.055, 0.05) * (0.5 + b.x), verr * 0.72);
	col = mix(col, wrack_col * (0.4 + 1.2 * b.x), wrack * 0.9);
	wet = max(wet, wrack);
	rough = clamp(mix(0.90 + (0.5 - b.x) * 0.2, 0.34, wet), 0.3, 1.0);
	return col;
}
