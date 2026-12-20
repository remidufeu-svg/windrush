// Port Gwen : détails du bord de mer, légers (aucune texture, seulement du bruit et des tests de hauteur).
//  - laisse de mer : cordon de varech sec sombre, coquilles et bois flotté en haut des plages ;
//  - flaques de marée basse sur les replats de granit : eau noire qui reflète le ciel.
// Inclus après porz_common.gdshaderinc (pz_hash, pz_vn, pz_fbm) par terrain_porz et porz_rock.

uniform float shore_fx = 1.0;     // 0 = coupé (mode sans effets)
uniform vec3 kelp_dark : source_color = vec3(0.045, 0.036, 0.022);
uniform vec3 kelp_dry : source_color = vec3(0.26, 0.2, 0.11);
uniform vec3 drift_col : source_color = vec3(0.62, 0.57, 0.49);
uniform vec3 pool_deep : source_color = vec3(0.02, 0.03, 0.024);

// Laisse de mer au point p (monde), normale n. gshare = part de galets (0 sable, 1 galets).
// Retourne la couverture 0..1 ; col = couleur, bump = inclinaison de normale (xz), rough, ao.
float sh_strand(vec3 p, vec3 n, float gshare, float cdist, out vec3 col, out vec2 bump, out float rough, out float ao) {
	col = vec3(0.0);
	bump = vec2(0.0);
	rough = 0.95;
	ao = 1.0;
	if (shore_fx < 0.5) return 0.0;
	// ligne de pleine mer : ondulation lente, bord irrégulier
	float wob = (pz_fbm(p.xz * 0.025 + 40.0) - 0.5) * 0.9 + (pz_vn(p.xz * 0.45) - 0.5) * 0.28 + (pz_vn(p.xz * 2.1 + 3.0) - 0.5) * 0.1;
	float hc = mix(1.5, 0.6, gshare) + wob;
	float d = p.y - hc;
	// cordon principal + laisses plus anciennes en dessous (marées précédentes), plus claires
	float mainb = smoothstep(-0.3, -0.07, d) * (1.0 - smoothstep(0.05, 0.28, d));
	float oldb = smoothstep(-1.1, -0.45, d) * (1.0 - smoothstep(-0.45, -0.12, d)) * 0.4;
	float band = max(mainb, oldb);
	float wide = smoothstep(-0.9, -0.3, d) * (1.0 - smoothstep(0.1, 0.5, d));
	if (wide < 0.01) return 0.0;
	// repère de la plage : u le long du rivage, v dans le sens de la pente
	// direction fixe (une direction qui varie dans l'espace ferait tourner la phase très vite)
	vec2 gd = vec2(0.83, 0.56);
	vec2 tg = vec2(-gd.y, gd.x);
	float u = dot(p.xz, tg);
	float v = dot(p.xz, gd);
	float fine = 1.0 - smoothstep(25.0, 90.0, cdist);
	// paquets de varech allongés le long du rivage (rapport 2 pour 1 seulement : jamais de rayures)
	float s1 = pz_vn(vec2(u * 0.9, v * 2.0) + 7.0);
	float s2 = pz_vn(vec2(u * 3.1, v * 6.5) + 13.0);
	float s3 = pz_vn(vec2(u * 9.0, v * 15.0) + 29.0);
	float strands = s1 * 0.5 + s2 * 0.32 + s3 * 0.18 * mix(0.4, 1.0, fine);
	float clump = smoothstep(0.42, 0.62, strands + (band - 0.5) * 0.4);
	float cov = band * clump;
	// halo : sable sali et humide sous et autour du cordon
	cov = max(cov, band * 0.28 * smoothstep(0.25, 0.5, s1));
	// brins épars autour du cordon (de près seulement)
	if (fine > 0.0) {
		float bits = smoothstep(0.7, 0.86, pz_vn(p.xz * 9.0) * 0.55 + pz_vn(vec2(u * 20.0, v * 8.0)) * 0.45) * fine;
		cov = max(cov, bits * mix(band, wide, 0.5) * 0.7);
	}
	// varech sec : brun-noir, tiges fauves, quelques lames olive
	float dry = smoothstep(0.35, 0.7, s2 * 0.6 + pz_vn(vec2(u * 6.0, v * 3.0)) * 0.4);
	col = mix(kelp_dark, kelp_dry, dry * 0.65) * (0.75 + 0.5 * s3);
	float stem = smoothstep(0.76, 0.84, pz_vn(vec2(u * 24.0, v * 6.0) + 3.0)) * fine;
	col = mix(col, vec3(0.4, 0.31, 0.17), stem * 0.8);
	col = mix(col, vec3(0.12, 0.11, 0.045), smoothstep(0.72, 0.9, pz_vn(p.xz * 1.3 + 21.0)) * 0.5);
	// coquilles et os de seiche clairs, rares
	float shell = smoothstep(0.92, 0.97, pz_vn(p.xz * 24.0 + 2.0)) * fine * wide;
	col = mix(col, vec3(0.5, 0.46, 0.4), shell * 0.6);
	cov = max(cov, shell * 0.8);
	// relief : brins qui dépassent du sable
	if (fine > 0.0) {
		float b0 = pz_vn(p.xz * 9.0);
		bump = vec2(pz_vn(p.xz * 9.0 + vec2(0.9, 0.0)) - b0, pz_vn(p.xz * 9.0 + vec2(0.0, 0.9)) - b0) * 1.1 * cov;
	}
	float ao_k = cov;
	// bois flotté : troncs et branches blanchis, un par cellule de 5 m avec une probabilité
	float drift = 0.0;
	float shade = 0.0;
	if (cdist < 150.0) {
		const float CS = 6.0;
		vec2 cell = floor(p.xz / CS);
		if (pz_hash(cell + 3.7) < 0.45 && wide > 0.05) {
			vec2 c = (cell + 0.3 + 0.4 * vec2(pz_hash(cell + 1.3), pz_hash(cell + 8.1))) * CS;
			float ang = (pz_hash(cell + 6.1) - 0.5) * 3.0 + 0.6;
			vec2 dir = vec2(cos(ang), sin(ang));
			float hl = 0.7 + 1.5 * pz_hash(cell + 4.4);
			float r0 = 0.06 + 0.1 * pz_hash(cell + 9.2);
			vec2 q = p.xz - c;
			float al = clamp(dot(q, dir), -hl, hl);
			vec2 dv = q - dir * al;
			float dd = length(dv);
			float rr = r0 * (1.0 - 0.35 * abs(al) / hl);
			drift = 1.0 - smoothstep(rr * 0.85, rr * 1.05, dd);
			// ombre de contact sur le sable
			shade = (1.0 - smoothstep(rr, rr * 2.8, dd)) * 0.5;
			vec2 pd = vec2(-dir.y, dir.x);
			float grain = 0.78 + 0.3 * pz_vn(vec2(dot(q, dir) * 12.0, dot(q, pd) * 38.0));
			float round_s = 0.6 + 0.4 * sqrt(max(1.0 - (dd / rr) * (dd / rr), 0.0));
			vec3 dc = drift_col * grain * round_s * mix(0.8, 1.15, pz_hash(cell + 2.2));
			col = mix(col, dc, drift);
			bump += dv / max(dd, 1e-3) * smoothstep(0.4, 1.0, dd / rr) * drift * 0.9;
			rough = mix(rough, 0.8, drift);
		}
	}
	ao = 1.0 - max(ao_k * 0.35, shade);
	return max(cov, drift);
}

// Flaques sur les replats de granit : coverage 0..1 ; base = couleur de la roche au point,
// col = couleur de l'eau (fond sombre algué, eau claire sur le bord) ; rim = bord humide.
float sh_pool(vec3 p, vec3 n, vec3 base, out vec3 col, out float rim) {
	col = base;
	rim = 0.0;
	if (shore_fx < 0.5) return 0.0;
	float flat_k = smoothstep(0.9, 0.965, n.y);
	float hk = smoothstep(0.2, 0.5, p.y) * (1.0 - smoothstep(3.0, 3.8, p.y));
	if (flat_k * hk < 0.01) return 0.0;
	float f = pz_fbm(p.xz * 0.62 + 31.0) * 0.75 + pz_vn(p.xz * 2.2 + 9.0) * 0.25;
	const float THR = 0.375;
	float aa = 0.016;
	float pool = (1.0 - smoothstep(THR - aa, THR + aa, f)) * flat_k * hk;
	float dep = clamp((THR - f) / 0.1, 0.0, 1.0);
	rim = clamp((1.0 - smoothstep(THR, THR + 0.07, f)) * flat_k * hk - pool, 0.0, 1.0);
	// fond : roche sombre mêlée d'algues ; plus profond = presque noir
	vec3 floorc = mix(base * 0.45, vec3(0.05, 0.065, 0.032), 0.45 + 0.4 * pz_vn(p.xz * 3.0));
	col = mix(floorc, pool_deep, smoothstep(0.08, 0.7, dep));
	return pool;
}
