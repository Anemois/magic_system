shader_type canvas_item;
// One or two frames of pure ink and light on the biggest hits.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 dark : source_color = vec4(0.05, 0.02, 0.13, 1.0);
uniform vec4 bright : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform vec2 focus = vec2(0.5);

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	vec2 d = SCREEN_UV - focus;
	d.x *= 1.7;
	float a = atan(d.y, d.x);
	float ray = step(0.80, fract(sin(floor(a * 26.0) * 12.98) * 43758.5)) * smoothstep(0.16, 0.42, length(d));
	COLOR = mix(dark, bright, clamp(smoothstep(0.20, 0.24, l) - ray * 0.9, 0.0, 1.0));
}
