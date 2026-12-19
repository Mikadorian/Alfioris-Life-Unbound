shader_type canvas_item;
// Земля 2D. Вода (маска water_mask.r): плитки води з арту автора (water_tiles, 4 кадри),
// що пливуть униз за течією й змінюють кадри; water_mask.g — тінь мостів/берегів з намальованої землі.
// Взимку flow = 0 — лишається намальований лід.
uniform sampler2D mask;
uniform sampler2D water;
uniform float flow = 1.0;
uniform vec2 tex_size = vec2(2560.0, 1680.0);
uniform float tile = 84.0;
uniform float frames = 4.0;
uniform float fps = 3.0;
uniform float speed = 20.0;

vec3 wsample(vec2 p, float f) {
	vec2 u = fract(p / tile);
	u = (floor(u * tile) + 0.5) / tile;       // піксель-арт: без розмиття
	return texture(water, vec2((u.x + f) / frames, u.y)).rgb;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (flow > 0.0) {
		vec4 m = texture(mask, UV);
		if (m.r > 0.5) {
			vec2 px = floor(UV * tex_size);
			float t = TIME * speed * flow;
			vec2 p = vec2(px.x + floor(sin(px.y * 0.05 + TIME * 1.1) * 1.5), px.y - t);
			float ft = TIME * fps;
			float f0 = mod(floor(ft), frames);
			float f1 = mod(f0 + 1.0, frames);
			float k = smoothstep(0.55, 1.0, fract(ft));
			vec3 w = mix(wsample(p, f0), wsample(p, f1), k);
			float shade = m.g * 1.5;
			c.rgb = w * shade;
		}
	}
	COLOR = c;
}
