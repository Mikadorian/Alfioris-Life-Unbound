shader_type canvas_item;
// Логотип вступу: поява/зникнення «пікселями» від центру з сяючим краєм + відблиск, що пробігає по лого.
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform float shine_pos = -1.0;
uniform vec4 edge_color : hint_color = vec4(1.0, 0.82, 0.35, 1.0);
uniform vec2 blocks = vec2(160.0, 90.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 b = floor(UV * blocks);
	vec2 bc = (b + 0.5) / blocks;
	float radial = length((bc - 0.5) * vec2(1.0, 0.56)) / 0.57;
	float n = clamp(radial * 0.62 + hash(b) * 0.38, 0.0, 1.0);
	float r = reveal * 1.12;
	if (n > r) {
		c.a = 0.0;
	} else {
		float edge = 1.0 - smoothstep(0.0, 0.07, r - n);
		c.rgb = mix(c.rgb, edge_color.rgb * 1.6, edge * 0.85);
		c.a = max(c.a, edge * 0.9 * step(0.02, c.a + 0.3));
	}
	float d = (UV.x + UV.y * 0.45) - shine_pos;
	float s = exp(-d * d * 260.0) * c.a * smoothstep(0.08, 0.35, max(c.r, max(c.g, c.b)));
	c.rgb += vec3(1.0, 0.93, 0.72) * s * 0.55;
	COLOR = c;
}
