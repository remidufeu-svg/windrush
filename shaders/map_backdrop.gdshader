shader_type canvas_item;

// Carte : le jeu derrière se floute, se désature et passe au bleu nuit pendant l'ouverture.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;

void fragment() {
	float lod = amount * 4.5;
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod);
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.4;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb * 0.15;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb * 0.15;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), amount * 0.8);
	c = mix(c, c * vec3(0.45, 0.58, 0.78), amount * 0.65);
	COLOR = vec4(c, 1.0);
}
