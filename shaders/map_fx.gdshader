shader_type canvas_item;

// Carte : post-effets plein écran posés sur la carte, sous les panneaux. Centre net ; vers les bords,
// aberration chromatique croissante, flou, vignettage vers le bleu nuit. Léger grain partout.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 1.0;        // ouverture de la carte 0..1
uniform float pulse = 0.0;         // pic pendant la transition
uniform float chroma = 0.011;      // aberration chromatique au bord
uniform float blur = 2.8;          // flou au bord (niveau de mipmap)
uniform float inner = 0.30;        // rayon net au centre (0 centre, 1 coin)
uniform float vignette = 0.62;
uniform float edge_tint = 0.35;    // voile bleu sur les bords (0 = couleurs d'origine)
uniform float grain = 0.04;
uniform float aspect = 1.78;
uniform float time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

vec4 tap(vec2 uv, float lod, vec2 px) {
	vec4 c = textureLod(screen_tex, uv, lod) * 0.36;
	c += textureLod(screen_tex, uv + vec2(px.x, px.y), lod) * 0.16;
	c += textureLod(screen_tex, uv + vec2(-px.x, px.y), lod) * 0.16;
	c += textureLod(screen_tex, uv + vec2(px.x, -px.y), lod) * 0.16;
	c += textureLod(screen_tex, uv + vec2(-px.x, -px.y), lod) * 0.16;
	return c;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - 0.5;
	float r = length(d * vec2(aspect, 1.0)) / length(vec2(aspect, 1.0) * 0.5);
	float e = smoothstep(inner, 1.0, r);
	float lod = e * e * blur + pulse * 2.5;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod) * 0.75;
	vec2 off = d * (chroma * e * 2.0 + pulse * 0.012);
	float cr = tap(uv + off, lod, px).r;
	float cg = tap(uv, lod, px).g;
	float cb = tap(uv - off, lod, px).b;
	vec3 c = vec3(cr, cg, cb);
	// bords : flou teinté et vignettage vers le bleu nuit (#050B14), pas vers le noir
	c = mix(c, c * vec3(0.62, 0.76, 1.0), e * edge_tint);
	c = mix(c, vec3(0.020, 0.043, 0.078), vignette * smoothstep(0.3, 1.1, r));
	c += (hash(floor(uv / SCREEN_PIXEL_SIZE) + fract(time * 7.0) * 61.0) - 0.5) * grain;
	COLOR = vec4(c, amount);
}
