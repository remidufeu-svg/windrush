shader_type spatial;
// Embruns (16 déc., refonte réalisme) : chaque particule est une nappe d'eau étirée dans le sens
// de sa vitesse. Jeune, c'est une lame d'eau claire ; elle se déchire en filets le long de la
// vitesse, puis il ne reste que des gouttes nettes. Tout est calculé depuis assets/fx/spray_noise.png
// (R = fbm, G = distance au centre de goutte (Worley), B = graine par goutte, A = filets étirés) :
// aucune planche d'images. Bords nets (anti-aliasés par fwidth), pas de dégradés flous.
// Éclairage maison (light()) : diffusion vers l'avant = très lumineux à contre-jour, blanc au soleil,
// gris clair à l'ombre ; éclats spéculaires sur les gouttes.
// mist = 0 nappe ; 1 brume (bouffée très faible, visible de loin) ; 2 goutte isolée (petit quad).
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft_dist = 0.25;  // fondu au contact de l'eau (m)
uniform float mist = 0.0;
uniform float stretch = 1.0;     // allongement le long de la vitesse
// couleurs reprises de la mer (spray_fx.sync_env) : eau claire au cœur, écume blanche
uniform vec3 body_col : source_color = vec3(0.30, 0.50, 0.52);
uniform vec3 foam_c : source_color = vec3(0.92, 0.94, 0.95);
// fondu devant l'objectif (m) : invisible sous near_a, entière à near_b. near_cut > 0 : les nappes plus proches ne sont
// plus dessinées du tout (gerbes des dauphins, que la caméra traverse : des dizaines de nappes plein écran)
uniform float near_a = 0.7;
uniform float near_b = 3.0;
uniform float near_cut = 0.0;
uniform float sky_k = 1.0;       // clarté du ciel (0,55 tempête -> 1 soleil) : lumière diffuse ambiante

varying float v_seed;
varying float v_age;
varying float v_sl;
varying float v_cut;

void vertex() {
	// nappe face à la caméra, tournée autour de l'axe de la vitesse (particle_flag_align_y)
	vec3 axis_raw = MODEL_MATRIX[1].xyz;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec3 axis = axis_raw / max(length(axis_raw), 1e-5);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - center);
	vec3 side = cross(axis, to_cam);
	float sl = length(side);
	side = sl > 0.05 ? side / sl : normalize(cross(vec3(0.0, 1.0, 0.0), to_cam) + vec3(1e-4, 0.0, 0.0));
	vec3 up = sl > 0.05 ? axis : cross(to_cam, side);
	float st = mix(1.0, stretch, smoothstep(0.05, 0.4, sl));
	vec3 wp = center + side * VERTEX.x * sz + up * VERTEX.y * sz * st;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_cam, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(side, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	v_seed = fract(float(INSTANCE_ID) * 0.618034 + INSTANCE_CUSTOM.x * 0.137);
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_sl = sl;
	float cd = length(CAMERA_POSITION_WORLD - center);
	v_cut = near_cut > 0.0 ? smoothstep(near_cut, near_cut + 1.2, cd) : 1.0;
	if (v_cut <= 0.0) VERTEX = vec3(0.0);   // quad réduit à un point : aucun pixel
}

// bord net anti-aliasé : 1 si v > seuil, transition d'un pixel
// 22 déc. (remi : éclaboussures plates, aplats blancs découpés) : transition large et réglable,
// plus de découpe au couteau ; les bords se fondent (gradient d'opacité) et s'additionnent en volume
float edge(float v, float th) {
	float w = max(fwidth(v) * 1.8, 0.2);
	return smoothstep(th - w, th + w, v);
}
float edge_s(float v, float th, float soft) {
	float w = max(fwidth(v) * 1.8, soft);
	return smoothstep(th - w, th + w, v);
}

varying float v_drop;   // part "gouttes" du pixel (éclats et transparence)
varying float v_aer;
varying float v_dome;

void fragment() {
	// 23 déc. : jamais de nappe plein cadre collée à l'objectif (flash blanc) : fondu avant 3 m.
	// 1er janv. : calculé en premier, une nappe invisible couvrait tout l'écran et coûtait quand même ses lectures.
	float near_k = smoothstep(near_a, near_b, -VERTEX.z) * v_cut;
	if (near_k < 0.01) discard;
	float age = v_age;
	vec2 q = UV * 2.0 - 1.0;          // y < 0 : bord d'attaque (sens de la vitesse)
	vec2 o = vec2(v_seed, fract(v_seed * 7.31));
	float alpha = 0.0;
	float h = 0.0;      // relief (normale)
	float aer = 1.0;    // 0 eau claire (couleur de la mer, transparente) -> 1 écume / goutte blanche
	float drop = 0.0;   // part de gouttes (éclats)
	float dome = 0.0;
	if (mist > 1.5) {
		// goutte isolée : disque net, un peu étiré le long de la vitesse, dôme pour la lumière
		float r = length(vec2(q.x * 1.5, q.y * 0.55));
		float r0 = mix(0.55, 0.8, fract(v_seed * 9.1));
		alpha = (1.0 - smoothstep(r0 * 0.15, r0, r)) * 0.78;
		h = clamp(1.0 - r / r0, 0.0, 1.0);
		drop = 1.0;
		aer = 0.6 + 0.3 * h;
	} else if (mist > 0.5) {
		// brume : très faible, déchirée (pas de boule), elle se dilue vite
		float n1 = texture(noise_tex, UV * 0.5 + o).r;
		float n2 = texture(noise_tex, UV * 1.3 + o.yx * 2.0 + vec2(0.0, age * 0.2)).r;
		float r = length(q);
		float dens = (1.0 - r) * 0.9 + (n1 - 0.5) * 0.8 + (n2 - 0.5) * 0.4 - age * 0.35;
		alpha = smoothstep(0.0, 0.6, dens) * 0.3;
		h = dens;
		aer = 1.0;
	} else {
		// ---- nappe -> filets -> gouttes ----
		float tear = smoothstep(0.0, 0.75, age);
		float lead = clamp(0.5 - q.y * 0.5, 0.0, 1.0);          // 1 au bord d'attaque
		// largeur propre à chaque nappe (lame fine ou petite gerbe), miroir aléatoire
		float thin = mix(0.3, 0.85, fract(v_seed * 13.7));
		if (fract(v_seed * 5.3) > 0.5) q.x = -q.x;
		float wq = mix(0.5, 1.0, lead) * thin;
		float r = length(vec2(q.x / wq, q.y));
		float env = 1.0 - r;                                      // enveloppe en goutte d'eau
		// hors de l'enveloppe élargie, rien ne peut être dessiné : on sort avant les lectures
		if (env < -0.7) discard;
		// bruits : contour fbm, filets étirés le long de y, gouttes (Worley) à deux échelles
		vec4 nz = texture(noise_tex, UV * vec2(0.5, 0.7) + o + vec2(0.0, age * 0.15));
		float n1 = nz.r;
		float fil = texture(noise_tex, UV * vec2(5.0, 0.3) + o.yx * 3.0 - vec2(0.0, age * 0.3)).a;
		vec4 c1 = texture(noise_tex, UV * vec2(0.9, 1.1) + o * 1.7);
		vec4 c2 = texture(noise_tex, UV * vec2(2.6, 3.0) + o.yx * 2.3 + vec2(0.37, 0.11));
		// 1) lame d'eau pleine : contour net, elle rétrécit vite en vieillissant
		float sheet_f = env * 0.85 + (n1 - 0.5) * 1.1 - 0.1 - tear * 1.0;
		float sheet = edge_s(sheet_f, 0.0, 0.3);
		// trous dans la lame (elle se perce avant de se déchirer) : cellules Worley évidées
		float hole_r = 0.05 + 0.2 * smoothstep(0.05, 0.7, age);
		float hole = (1.0 - edge_s(c1.g, hole_r, 0.14)) * step(0.35, fract(c1.b * 2.7 + 0.2)) * 0.75;
		sheet *= 1.0 - hole;
		// rim : bord de la lame (eau fine aérée = blanche), intérieur plus clair (eau transparente)
		float rim = 1.0 - smoothstep(0.0, 0.22, sheet_f) * (1.0 - smoothstep(0.02, 0.12, c1.g - hole_r));
		float n_fine = c2.r;                                      // bruit fin déjà lu (échelle 2,6x3)
		// 2) filets : crêtes du bruit étiré, seulement dans l'enveloppe, s'effilochent vers l'arrière
		float fil_f = fil * (0.55 + 0.45 * lead) + (env + (n1 - 0.5) * 0.5) * 0.6 - 0.25 - tear * 0.35;
		float fils = edge_s(fil_f, 0.42, 0.22) * smoothstep(-0.4, 0.05, env + (n1 - 0.5) * 0.6);
		// 3) gouttes : disques nets aux centres des cellules ; plus présentes en vieillissant
		float rad1 = mix(0.12, 0.22, fract(c1.b * 7.0)) * (0.7 + 0.5 * smoothstep(0.1, 0.8, age));
		float rad2 = mix(0.1, 0.18, fract(c2.b * 5.0)) * (0.6 + 0.5 * smoothstep(0.2, 0.9, age));
		float keep1 = step(0.25 + 0.3 * tear, fract(c1.b * 3.1 + 0.5));   // toutes les cellules n'ont pas de goutte
		float keep2 = step(0.45, fract(c2.b * 4.3));
		float d1 = (1.0 - edge_s(c1.g, rad1, 0.1)) * keep1;
		float d2 = (1.0 - edge_s(c2.g, rad2, 0.1)) * keep2;
		float in_env = smoothstep(-0.4, 0.0, env + (n1 - 0.5) * 0.8);
		float drops = max(d1, d2 * 0.9) * in_env * smoothstep(0.03, 0.3, age);
		// densité : forte au centre de la nappe, elle s'éclaircit vers les bords (gradient d'opacité)
		float dens = smoothstep(-0.25, 0.7, env + (n1 - 0.5) * 0.5);
		float gran = mix(0.3, 1.0, smoothstep(0.25, 0.7, c2.r) * (0.6 + 0.4 * c1.r));
		float sheet_a = sheet * gran * mix(0.26, 0.52, rim) * (0.35 + 0.65 * dens) * (1.0 - 0.6 * smoothstep(0.3, 0.9, age));
		float fils_a = fils * 0.58 * (0.4 + 0.6 * dens);
		float drops_a = drops * 0.65;
		alpha = 1.0 - (1.0 - sheet_a) * (1.0 - fils_a) * (1.0 - drops_a);
		if (alpha < 0.012) discard;
		dome = dens;
		// relief : lame plate aux bords arrondis, filets en cylindres, gouttes en dômes
		float h_sheet = clamp(sheet_f * 2.5, 0.0, 1.0) * 0.5;
		float h_fil = clamp((fil_f - 0.42) * 4.0, 0.0, 1.0) * 0.8;
		float h_d1 = clamp(1.0 - c1.g / max(rad1, 0.01), 0.0, 1.0) * keep1;
		float h_d2 = clamp(1.0 - c2.g / max(rad2, 0.01), 0.0, 1.0) * keep2;
		h = max(max(h_sheet, h_fil), max(h_d1, h_d2 * 0.8));
		drop = clamp(drops / max(alpha, 1e-3), 0.0, 1.0);
		// cœur de lame jeune = eau claire ; filets et gouttes = eau aérée blanche
		float core = sheet * (1.0 - rim) * (1.0 - 0.6 * tear) * (1.0 - drop);
		aer = clamp(1.0 - core * 0.85 + fils * 0.3, 0.15, 1.0);
	}
	// fondu au contact de l'eau : la nappe se mêle à la surface au lieu de la couper
	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zd, 1.0);
	float scene_z = -vp.z / vp.w;
	alpha *= clamp((scene_z + VERTEX.z) / soft_dist, 0.0, 1.0);
	alpha *= near_k;
	if (alpha < 0.01) discard;
	// volume : normale en dôme (lisse, sans facettes de pixel) + un peu de relief du bruit
	float rq = clamp(length(q), 0.0, 1.0);
	vec2 dn = q * (0.55 + 0.4 * (1.0 - dome)) * smoothstep(0.0, 1.0, rq + 0.15);
	float gx = dFdx(h);
	float gy = dFdy(h);
	vec3 nm = normalize(vec3(dn.x - gx * 0.8, -dn.y + gy * 0.8, 1.0 - 0.35 * rq));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	// eau claire au cœur (couleur de la mer, laisse voir derrière), écume/gouttes blanches
	ALBEDO = mix(body_col, foam_c, aer) * (0.78 + 0.22 * (1.0 - dome));
	ROUGHNESS = mist > 0.5 && mist < 1.5 ? 0.95 : mix(0.35, 0.12, drop);
	SPECULAR = 0.5;
	// l'écume renvoie la lumière du ciel de tous côtés : petit relevé ambiant (gris clair à l'ombre,
	// jamais gris foncé), proportionnel à la clarté du ciel
	EMISSION = ALBEDO * (0.06 + 0.07 * aer) * sky_k;
	ALPHA = clamp(alpha * mix(0.7, 1.0, aer), 0.0, 1.0) * COLOR.a;
	v_drop = drop;
	v_dome = dome;
	v_aer = aer;
}

void light() {
	// diffusion vers l'avant : l'eau fine est très lumineuse quand le soleil est derrière elle
	float back = clamp(-dot(VIEW, LIGHT), 0.0, 1.0);
	float fwd = 0.12 + 0.5 * pow(back, 2.0) + 0.9 * pow(back, 8.0);
	// diffusion "enveloppée" : pas de face sombre (gouttes et lames diffusent dans tous les sens)
	float wrap = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0) * 0.5;
	float k = wrap * 0.8 + fwd * mix(0.9, 0.6, v_aer);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * k * (0.5 + 0.12 * v_dome);
	// éclats du soleil sur les gouttes et les filets (une partie seulement scintille)
	vec3 hv = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, hv), 0.0, 1.0);
	float glint = pow(nh, 90.0) * (0.5 + 1.5 * v_drop);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * glint * 0.6;
}
