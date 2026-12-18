// Річкова вода: дві прокручувані копії текстури (течія) + лід узимку. GLES2-сумісний.
shader_type spatial;
render_mode specular_schlick_ggx, cull_back;

uniform sampler2D tex : hint_albedo;
uniform sampler2D tex_ice : hint_albedo;
uniform vec4 tint : hint_color = vec4(1.0);
uniform float frozen = 0.0;
uniform float speed = 0.05;

void fragment() {
	vec2 uv1 = UV + vec2(0.0, TIME * speed);
	vec2 uv2 = UV * 1.37 + vec2(TIME * speed * 0.35, TIME * speed * 0.8);
	vec3 w = mix(texture(tex, uv1).rgb, texture(tex, uv2).rgb, 0.45);
	vec3 ice = texture(tex_ice, UV * 0.7).rgb * vec3(0.86, 0.94, 1.02);
	ALBEDO = mix(w, ice, frozen) * tint.rgb;
	ROUGHNESS = mix(0.22, 0.75, frozen);
	SPECULAR = 0.55;
}
