shader_type canvas_item;
// Земля 2D: течія води (маска water_mask) — мальовані брижі й листя пливуть униз за течією,
// плюс легкі відблиски. Взимку flow = 0 (лід).
uniform sampler2D mask;
uniform float flow = 1.0;
uniform vec2 tex_size = vec2(2560.0, 1680.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (flow > 0.0) {
		float m = texture(mask, UV).r;
		if (m > 0.5) {
			vec2 px = floor(UV * tex_size);
			float t = TIME * 22.0 * flow;
			vec2 sp = vec2(px.x + floor(sin(px.y * 0.045 + TIME * 1.3) * 1.5), mod(px.y - t, tex_size.y));
			vec2 suv = (floor(sp) + 0.5) / tex_size;
			if (texture(mask, suv).r > 0.5) {
				c = texture(TEXTURE, suv);
			}
			float s = sin(px.x * 0.35 + px.y * 0.06 - TIME * 2.6) * sin(px.y * 0.13 + TIME * 1.7 + px.x * 0.02);
			c.rgb += vec3(0.06, 0.09, 0.11) * step(0.9, s);
		}
	}
	COLOR = c;
}
