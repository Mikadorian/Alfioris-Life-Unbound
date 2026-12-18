// Водоспад: швидка прокрутка текстури вниз, світліша піна. GLES2-сумісний.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D tex : hint_albedo;
uniform float frozen = 0.0;

void fragment() {
	vec2 uv = vec2(UV.x, UV.y * 0.5 - TIME * 0.9);
	vec3 c = texture(tex, uv).rgb;
	c = mix(c * 1.5 + vec3(0.18, 0.22, 0.26), vec3(0.95, 0.97, 1.0), smoothstep(0.75, 1.0, UV.y));
	ALBEDO = mix(c, vec3(0.85, 0.92, 1.0), frozen);
}
