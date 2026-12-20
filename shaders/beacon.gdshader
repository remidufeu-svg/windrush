shader_type spatial;
// Balisage (scripts/world/beacon_kit.gd) : un seul maillage par balise, une seule texture.
// Sans texture : couleur par pièce (COLOR) + usure de peinture (soleil, coulures, éclats, algues
// à la flottaison). Avec une texture peinte par remi (assets/textures/beacons/<nom>.png,
// UV du gabarit) : la texture remplace les couleurs, l'usure reste légère.
// CUSTOM0 = (rugosité, métal, émission du feu, 0).
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float use_tex = 0.0;
uniform float wear = 1.0;
uniform float waterline = 0.0;     // altitude de la flottaison dans le repère local (-99 : pas d'algues)
uniform float seed = 0.0;
instance uniform float glow = 0.0; // feu : 0..1, posé par props.gd
// Rendu réaliste (17 déc.) : couleurs de balisage réel un peu passées, peinture écaillée sur les
// arêtes, rouille et coulures, salissures de flottaison, fientes sur les faces horizontales.
uniform float desat = 0.3;        // 0 = couleurs d'atlas pures, 1 = gris
uniform float tone = 0.72;          // luminosité des couleurs peintes
uniform float rust_amount = 0.55;
uniform float grime = 1.0;
uniform float rain_amount = 0.6;
uniform float bump = 0.02;          // relief de peau d'orange, écailles et rouille
uniform float detail_far = 55.0;   // m : au-delà, relief et textures fondus (coût nul au loin)
// PBR tuilables optionnels (assets/textures/beacons/pbr/*, posés par beacon_kit.gd) : triplanaires
uniform bool use_pbr = false;
uniform sampler2D rust_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_r : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mid_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_r : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float pbr_scale = 5.1;     // répétitions par mètre
varying vec3 lp;
varying vec3 lc;
varying vec3 lm;
varying vec3 wpos;

void vertex() {
	lp = VERTEX;
	lc = COLOR.rgb;
	lm = CUSTOM0.xyz;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h1(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), f.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return vn(p) * 0.55 + vn(p * 2.13 + 7.1) * 0.3 + vn(p * 4.7 + 3.3) * 0.15;
}

float h3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float f3(vec3 p) {
	return n3(p) * 0.55 + n3(p * 2.13 + 7.1) * 0.3 + n3(p * 4.7 + 3.3) * 0.15;
}
vec2 barn(vec2 uv) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float best = 0.0;
	float ring = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = vec2(h1(i + g), h1(i + g + 71.3));
			if (r.x < 0.35) continue;
			vec2 c = g + 0.25 + 0.5 * vec2(h1(i + g + 9.1), h1(i + g + 4.7));
			float rad = 0.12 + 0.18 * r.y * r.y;
			float d = length(f - c);
			best = max(best, smoothstep(rad, rad * 0.35, d));
			ring = max(ring, smoothstep(rad * 1.5, rad, d));
		}
	}
	return vec2(best, ring);
}

// moules : coquilles allongées, orientées au hasard, couvrant de plus en plus vers le bas
vec2 mussels(vec2 uv, float cover) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float body = 0.0;
	float rim = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = vec2(h1(i + g + 13.7), h1(i + g + 91.3));
			if (r.x > cover) continue;
			vec2 c = g + 0.2 + 0.6 * vec2(h1(i + g + 5.1), h1(i + g + 2.9));
			float a = r.y * 3.1416;
			vec2 d = f - c;
			vec2 q = vec2(d.x * cos(a) + d.y * sin(a), -d.x * sin(a) + d.y * cos(a));
			float e = length(q * vec2(0.62, 1.55) / (0.16 + 0.12 * h1(i + g + 33.0)));
			body = max(body, 1.0 - smoothstep(0.85, 1.0, e));
			rim = max(rim, 1.0 - smoothstep(0.55, 1.0, e));
		}
	}
	return vec2(body, rim);
}

vec3 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

void fragment() {
	vec3 c = pow(lc, vec3(2.2));
	if (use_tex > 0.5) {
		c = texture(tex, UV).rgb;
	}
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(detail_far * 0.5, detail_far, dist);
	float ang = atan(lp.z, lp.x);
	vec2 cp = vec2((ang + 3.1416) * 1.3 + seed * 17.0, lp.y);
	float paint = 1.0 - clamp(lm.y, 0.0, 1.0);   // tôle peinte : pas d'usure sur le verre ni la pierre
	float w = wear * (lm.x < 0.9 ? 1.0 : 0.35) * (lm.z > 0.5 ? 0.0 : 1.0);
	// couleurs de balisage réel : un peu passées, jamais saturées à fond
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	float ds = desat * (lm.z > 0.5 ? 0.0 : 1.0);
	// jaune de balise (cardinales, spéciale) : franc et lumineux, à peine passé
	float yk = smoothstep(0.25, 0.5, min(c.r, c.g)) * (1.0 - smoothstep(0.02, 0.2, c.b)) * paint;
	ds *= mix(1.0, 0.1, yk);
	c = mix(c, vec3(lum * 0.45), ds) * mix(1.0, tone, ds / max(desat, 0.001));
	c = mix(c, c * vec3(1.12, 1.0, 0.7), yk * 0.5);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 bw = pow(abs(wn), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec3 tp = lp * pbr_scale + vec3(seed * 3.1, seed * 1.7, seed * 2.3);
	// courbure par pixel (arêtes arrondies, rebords) : sert d'amorce à l'écaillage
	float curv = length(fwidth(NORMAL)) / (length(fwidth(VERTEX)) + 1e-4);
	float edge = smoothstep(2.0, 9.0, curv);
	// maçonnerie (socle de tourelle sur rocher) : assises, joints, teinte par pierre ; rocher brut dessous
	float stone = (lm.x > 0.9 && lm.y < 0.1 && lm.z < 0.5) ? 1.0 : 0.0;
	float mortar = 0.0;
	float blk = 0.0;
	if (stone > 0.5) {
		float onrock = smoothstep(-0.45, -0.7, lp.y);
		float rr0 = max(length(lp.xz), 0.3);
		float course = floor((lp.y + 0.6) / 0.457);
		float u = ang * rr0 / 0.75 + fract(course * 0.5) * 1.0 + seed * 3.0;
		float vv = (lp.y + 0.6) / 0.457;
		vec2 bf = vec2(fract(u), fract(vv));
		vec2 bd = min(bf, 1.0 - bf) * vec2(0.75, 0.457);
		mortar = (1.0 - smoothstep(0.012, 0.03, min(bd.x, bd.y))) * (1.0 - onrock) * step(-0.55, lp.y) * step(lp.y, 2.75);
		blk = h1(vec2(floor(u), course) + seed);
		vec3 granite = mix(vec3(0.05, 0.047, 0.044), vec3(0.12, 0.105, 0.09), blk);
		granite = mix(granite, vec3(0.12, 0.08, 0.065), smoothstep(0.75, 1.0, blk) * 0.5);
		granite *= 0.85 + 0.3 * fbm(cp * 17.0);
		granite *= 0.8 + 0.4 * vn(vec2(u * 9.0, vv * 9.0));
		vec3 rockc = mix(vec3(0.035, 0.034, 0.032), vec3(0.1, 0.09, 0.08), fbm(vec2(lp.x, lp.z) * 2.2 + lp.y * 1.7));
		float spk = step(0.96, vn(vec2(lp.x, lp.z) * 18.0 + lp.y * 11.0)) * onrock;
		rockc = mix(rockc, vec3(0.4, 0.38, 0.34), spk * 0.6);
		granite = mix(granite, rockc, onrock);
		granite = mix(granite, vec3(0.06, 0.055, 0.05), mortar * 0.8);
		c = granite;
	}
	float fade = smoothstep(0.45, 0.85, f3(lp * vec3(1.4, 1.2, 1.4)));
	c = mix(c, mix(c, vec3(dot(c, vec3(0.33))), 0.35) * 1.12 + 0.02, fade * 0.4 * w);
	float st = n3(vec3(lp.x * 9.0, lp.y * 2.0 + seed, lp.z * 9.0)) * n3(vec3(lp.x * 23.0, lp.y * 4.5, lp.z * 23.0));
	float streak = smoothstep(0.32, 0.6, st);
	c = mix(c, c * vec3(0.55, 0.47, 0.4), streak * 0.4 * w);
	float scr = step(0.985, n3(lp * 60.0));
	float chip = smoothstep(0.82, 0.9, f3(lp * 9.0 + 4.0));
	c = mix(c, vec3(0.45, 0.4, 0.36), max(scr * 0.5, chip * 0.3) * w);
	// écailles de peinture : amorce grise sur les arêtes et en plaques, puis rouille
	float patch = f3(lp * vec3(5.0, 4.0, 5.0) + 11.0);
	float gate = smoothstep(0.5, 0.72, patch);
	float flake = smoothstep(0.62, 0.8, f3(lp * 22.0 + 2.0)) * (gate * 0.8 + edge * 0.9);
	float bare = flake * paint * w * rust_amount;
	// coulures de rouille : colonnes verticales fines qui partent des écailles
	float drip = smoothstep(0.6, 0.85, n3(vec3(lp.x * 26.0, lp.y * 1.1 + seed * 5.0, lp.z * 26.0)));
	float rmod = 1.0;
	if (use_pbr && near > 0.01) {
		vec3 mc = tri(mid_c, tp * 0.3, bw);
		rmod = mix(1.0, clamp((mc.r - mc.b) * 6.0 + 0.45, 0.35, 2.2), near);
	}
	float rust = clamp(rmod * bare * (0.55 + 0.45 * f3(lp * 14.0)) + rmod * drip * gate * 0.5 * paint * w * rust_amount, 0.0, 1.0);
	vec3 rust_col = mix(vec3(0.13, 0.055, 0.03), vec3(0.36, 0.16, 0.06), f3(lp * 31.0 + 9.0));
	float prim = clamp(bare * 1.3 - rust, 0.0, 1.0);      // amorce grise visible sous la peinture
	c = mix(c, vec3(0.09, 0.085, 0.08), prim * 0.55);
	float rough_add = 0.0;
	float rr = 0.7;
	float h = 0.0;
	if (use_pbr && near > 0.01) {
		vec3 rt = tri(rust_c, tp * 0.6, bw);
		rust_col = mix(rust_col, rt * vec3(0.75, 0.6, 0.5), 0.85 * near);
		rough_add = (tri(paint_r, tp, bw).r - 0.5) * 0.3 * near;
		rr = tri(rust_r, tp * 0.6, bw).r;
	}
	c = mix(c, rust_col, rust);
	// écoulements sombres de pluie : longues traînées verticales qui partent des rebords
	float rain = smoothstep(0.52, 0.78, n3(vec3(lp.x * 26.0 + seed, lp.y * 0.7, lp.z * 26.0)))
		* smoothstep(0.3, 0.65, f3(lp * vec3(2.2, 0.55, 2.2) + 31.0)) * (1.0 - smoothstep(0.55, 0.9, wn.y)) * paint;
	c *= 1.0 - rain * 0.5 * rain_amount;
	c = mix(c, c * vec3(0.9, 0.85, 0.8), rain * 0.3);
	// fientes et sel sur les faces tournées vers le ciel
	float up = smoothstep(0.82, 0.97, wn.y);
	float bird = up * smoothstep(0.8, 0.92, f3(lp * 11.0 + seed * 9.0)) * step(0.8, lp.y + 1.0);
	c = mix(c, vec3(0.62, 0.6, 0.55), bird * 0.4 * grime * w);
	float algae = 0.0;
	if (waterline > -50.0) {
		float wl = lp.y - waterline + (f3(lp * 3.0) - 0.5) * 0.18;
		algae = 1.0 - smoothstep(-0.05, 0.3, wl);
		float under = 1.0 - smoothstep(-0.45, -0.1, wl);
		vec3 alg = mix(vec3(0.16, 0.2, 0.08), vec3(0.24, 0.2, 0.1), n3(lp * 6.0));
		c = mix(c, alg, algae * 0.75 * wear);
		c = mix(c, c * 0.45, under * 0.6);
	}
	// ras de l'eau : vase brune, moules et balanes serrées, algues vertes et brunes en filaments,
	// puis sel séché et rouille de ruissellement au-dessus ; piloté par la hauteur h locale
	float wlb = 0.0;
	float mus = 0.0;
	if (wear > 0.0 && lm.z < 0.5 && lm.y < 0.5) {
		float hy = lp.y + (f3(lp * 3.0 + 5.0) - 0.5) * 0.16;
		float sv = 1.0 - smoothstep(0.45, 0.8, wn.y);
		float slime = smoothstep(-0.05, -0.45, hy);
		float zone = sv * smoothstep(-0.3, -0.05, hy) * (1.0 - smoothstep(0.12, 0.34, hy));
		float strands = sv * smoothstep(0.15, 0.5, hy) * (1.0 - smoothstep(0.55, 0.95, hy + (f3(lp * 2.0) - 0.5) * 0.3)) * smoothstep(0.6, 0.8, n3(vec3(lp.x * 14.0, lp.y * 8.0, lp.z * 14.0)));
		float salt = sv * smoothstep(0.5, 0.8, hy) * (1.0 - smoothstep(1.1, 1.7, hy)) * smoothstep(0.5, 0.75, f3(lp * 6.0 + 17.0));
		vec2 p2 = bw.y > 0.5 ? lp.xz : (bw.x > bw.z ? lp.zy : lp.xy);
		vec2 bb = barn(p2 * 26.0);
		float colony = smoothstep(0.35, 0.6, f3(lp * 4.0 + 2.0));
		mus = zone * (0.45 + 0.55 * colony);
		c = mix(c, vec3(0.045, 0.04, 0.03) * (0.8 + 0.5 * n3(lp * 8.0)), slime * 0.85 * grime);
		c = mix(c, c * 0.35, bb.y * mus * 0.7);
		c = mix(c, vec3(0.5, 0.48, 0.43), bb.x * mus * 0.8);
		c = mix(c, vec3(0.03, 0.035, 0.05), smoothstep(0.55, 0.75, f3(lp * 9.0 + 4.0)) * mus * 0.7);
		vec3 alg2 = mix(vec3(0.05, 0.1, 0.03), vec3(0.13, 0.1, 0.045), n3(lp * 7.0));
		c = mix(c, alg2, clamp(strands * 0.8 + zone * 0.2, 0.0, 1.0) * 0.7 * grime);
		c = mix(c, vec3(0.55, 0.53, 0.5), salt * 0.22 * grime);
		// vraie couche de moules : couverture progressive (rare vers +0,6 m, serrée à la flottaison)
		float cover = smoothstep(0.65, -0.05, hy) * sv;
		vec2 ms = mussels(p2 * 14.0, cover * 0.95);
		float msh = ms.x * step(0.001, cover);
		vec3 shell = mix(vec3(0.012, 0.016, 0.03), vec3(0.075, 0.085, 0.11), ms.y * n3(lp * 25.0));
		c = mix(c * mix(1.0, 0.25, cover), shell, msh * 0.92);
		mus = max(mus, msh);
		wlb = max(max(slime, mus), strands);
		rough_add += mus * 0.15;
	}
	c *= mix(1.0, 0.84 + 0.16 * f3(lp * 14.0), w);
	float lowk = smoothstep(1.7, -0.15, lp.y) * clamp(grime, 0.0, 1.0) * (lm.z > 0.5 ? 0.0 : 1.0) * (lm.y > 0.5 ? 0.0 : 1.0);
	c = mix(c, c * vec3(0.42, 0.45, 0.36), lowk * 0.85);
	// relief : peau d'orange de la peinture, bords d'écailles, grain de rouille
	if (near > 0.01 && bump > 0.0) {
		h = n3(lp * 24.0) * 0.3 + n3(lp * 60.0) * 0.12 - rust * 0.55 - prim * 0.35 + flake * 0.2 + mus * 1.5;
		if (stone > 0.5) {
			h = -mortar * 1.2 + (blk - 0.5) * 0.3 + vn(cp * vec2(40.0, 40.0)) * 0.4 + fbm(vec2(lp.x + lp.z * 0.7, lp.y + lp.z * 0.5) * 7.0) * 0.8;
		}
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhx = dFdx(h);
		float dhy = dFdy(h);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * near * 0.012 * grad / max(length(dpdx) + length(dpdy), 1e-4));
		if (use_pbr) {
			vec3 nm = tri(paint_n, tp, bw) * 2.0 - 1.0;
			vec3 rn = tri(rust_n, tp * 0.6, bw) * 2.0 - 1.0;
			NORMAL = normalize(NORMAL + vec3(nm.x, nm.y, 0.0) * 0.32 * near * (1.0 - rust) + vec3(rn.x, rn.y, 0.0) * 0.55 * near * rust);
		}
	}
	ALBEDO = c;
	ROUGHNESS = clamp(mix(lm.x, lm.x * 0.6 + rr * 0.5, rust) - prim * 0.15 * (1.0 - rust) + 0.3 * streak * w + 0.3 * algae + 0.12 * fade * w + rust * 0.1 + prim * 0.1 + rough_add + bird * 0.3 - rain * 0.12, 0.05, 1.0);
	METALLIC = max(lm.y * (1.0 - rust * 0.8), prim * (1.0 - rust) * 0.75) * (1.0 - algae);
	SPECULAR = 0.5 - 0.3 * algae - 0.25 * rust;
	EMISSION = vec3(c) * lm.z * glow * 9.0;
}
