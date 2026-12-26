shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Bretagne : pontons en bois des deux ports (scripts/world/bretagne/pontons.gd). Un seul materiau.
// La texture porte 13 planches horizontales : chaque planche, poutre ou pieu lit UNE rangee.
// COLOR.rgb = teinte. UV2.x = matiere : 0 plancher vu de loin, 1 poutre, 2 pieu rond, 3 metal,
// 4 cordage / plastique, 5 verre de lanterne, 6 planche du platelage (MultiMesh). UV2.y = rangee.
// UV : x = le long du fil (en largeurs de tuile), y = en travers (0..1) ;
// plancher 0 et planche 6 : x = metres depuis l'axe du ponton.
// Planche 6 : INSTANCE_CUSTOM = (numero de planche, longueur en m, usure 0..1, 0).
uniform sampler2D tex_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail = 68.0;         // m : au-dela, le plancher simple remplace les planches une a une
instance uniform float heave = 0.0;  // amarres : le bout cote bateau (COLOR.a = 0) suit la houle
varying vec3 wp;
varying flat float kindv;
varying flat vec3 inst;

const float TILE = 1.8;              // m couverts par la texture
const float ROW0 = 0.0391;           // premier joint de la texture
const float ROWS = 13.0;

float h1(float x) {
	x = fract(x * 0.1031);
	x *= x + 33.33;
	x *= x + x;
	return fract(x);
}
float h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	kindv = UV2.x;
	inst = vec3(UV2.y, 0.0, 0.0);
	if (UV2.x > 5.5) {
		inst = INSTANCE_CUSTOM.xyz;
		UV.x *= INSTANCE_CUSTOM.y;
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += heave * (1.0 - COLOR.a);
}

void fragment() {
	int kind = int(kindv + 0.5);
	float dist = length(CAMERA_POSITION_WORLD - wp);
	vec3 col = COLOR.rgb;
	float rough = 0.6;
	float metal = 0.0;
	if (kind <= 2 || kind == 6) {
		bool deck = kind == 0 || kind == 6;
		float num = kind == 0 ? floor(UV.y) : inst.x;
		float across = kind == 0 ? fract(UV.y) : UV.y;
		float along = deck ? UV.x / TILE + h1(num + 3.0) : UV.x;
		float row = deck ? mod(num, ROWS) : num;
		vec2 q = vec2(along, ROW0 + (row + mix(0.06, 0.94, clamp(across, 0.0, 1.0))) / ROWS);
		vec2 cont = vec2((deck ? UV.x / TILE : UV.x), UV.y / ROWS);
		vec2 gx = dFdx(cont);
		vec2 gy = dFdy(cont);
		vec3 w = textureGrad(tex_c, q, gx, gy).rgb;
		// bois expose : miel gris, chaque planche a sa teinte ; quelques planches neuves ou tres grises
		float a = h1(num * 1.7 + 11.0);
		float g = dot(w, vec3(0.3, 0.59, 0.11));
		vec3 tint = mix(vec3(1.12, 1.0, 0.86), vec3(1.0, 1.0, 1.0), a);
		if (deck) {
			tint *= 0.8 + 0.45 * h1(num * 3.1 + 5.0);
			tint = mix(tint, tint * vec3(1.2, 1.04, 0.84), step(0.86, a));
		}
		col *= mix(vec3(g) * vec3(1.06, 1.0, 0.9), w, 0.45) * tint * 2.75;
		NORMAL_MAP = textureGrad(tex_n, q, gx, gy).rgb;
		NORMAL_MAP_DEPTH = 1.1;
		rough = 0.86 - 0.25 * g;
		if (deck) {
			// passage au milieu : bois poli, plus clair ; mousse discrete vers les rives
			float worn = 1.0 - smoothstep(0.3, 1.3, abs(UV.x));
			col *= 0.92 + 0.16 * worn;
			float moss = smoothstep(0.56, 0.8, vn(wp.xz * 0.45) * 0.6 + vn(wp.xz * 3.1) * 0.4);
			col = mix(col, vec3(0.085, 0.1, 0.045), moss * 0.32 * (1.0 - worn * 0.7));
		}
		if (kind == 6) {
			// deux clous par appui, coulure de rouille
			if (dist < 14.0) {
				vec2 nd = vec2(abs(abs(UV.x) - (inst.y * 0.5 - 0.24)), (abs(across - 0.5) - 0.27) * 0.145);
				float nail = 1.0 - smoothstep(0.006, 0.009, length(nd));
				float run = (1.0 - smoothstep(0.004, 0.016, abs(nd.y))) * (1.0 - smoothstep(0.0, 0.07, nd.x));
				col = mix(col, col * vec3(0.62, 0.5, 0.42), run * 0.6 * (1.0 - smoothstep(9.0, 14.0, dist)));
				col = mix(col, vec3(0.06, 0.05, 0.045), nail);
			}
		} else if (kind == 0) {
			// de pres : le fond sombre entre les planches ; de loin : joints dessines
			float gap = smoothstep(0.44, 0.5, abs(across - 0.5));
			float px = fwidth(UV.y);
			col *= 1.0 - 0.7 * gap * (1.0 - smoothstep(0.15, 0.6, px)) - 0.1 * smoothstep(0.15, 0.6, px);
			col *= mix(0.12, 1.0, smoothstep(detail - 8.0, detail, dist));
		}
		// maree : zone mouillee sombre, algues, puis balanes
		float lvl = wp.y + (vn(vec2(wp.x + wp.z, wp.y) * 3.0) - 0.5) * 0.3;
		float wet = 1.0 - smoothstep(0.45, 1.0, lvl);
		col *= 1.0 - 0.52 * wet;
		rough = mix(rough, 0.34, wet);
		float alg = 1.0 - smoothstep(0.1, 0.5, lvl);
		col = mix(col, vec3(0.03, 0.042, 0.014) * (0.6 + 0.8 * vn(wp.xz * 9.0 + wp.y * 14.0)), alg * 0.85);
		if (kind == 2) {
			float bar = smoothstep(0.6, 0.72, vn(vec2(wp.x * 21.0 + wp.z * 17.0, wp.y * 24.0))) * (1.0 - smoothstep(0.0, 0.35, lvl));
			col = mix(col, vec3(0.34, 0.33, 0.29), bar * 0.6);
		}
	} else if (kind == 3) {
		metal = 0.6;
		rough = 0.45;
		float ru = smoothstep(0.55, 0.75, vn(wp.xz * 7.0 + wp.y * 5.0));
		col = mix(col, vec3(0.2, 0.095, 0.045), ru * 0.6);
		metal *= 1.0 - ru;
		rough = mix(rough, 0.9, ru);
	} else if (kind == 5) {
		rough = 0.15;
	} else {
		rough = 0.75;
		// torons du cordage
		col *= 0.78 + 0.35 * smoothstep(0.2, 0.8, abs(fract(UV.x * 14.0 + UV.y * 2.0) - 0.5) * 2.0);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
}
