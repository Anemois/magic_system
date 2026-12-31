shader_type canvas_item;
// The air itself is pushed: a ring that bends the picture, and pulls its colours
// apart a little. Only shown while there is one.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 ring = vec4(0.5, 0.5, 0.0, 0.0);      // where, how wide, how strong
uniform float shape = 1.78;

void fragment() {
	vec2 d = (SCREEN_UV - ring.xy) * vec2(shape, 1.0);
	float r = length(d);
	float band = exp(-pow((r - ring.z) / (0.035 + ring.z * 0.16), 2.0)) * ring.w;
	vec2 off = d / max(r, 0.001) / vec2(shape, 1.0) * band * 0.045;
	COLOR = vec4(texture(screen, SCREEN_UV - off * 1.25).r, texture(screen, SCREEN_UV - off).g, texture(screen, SCREEN_UV - off * 0.75).b, 1.0);
	COLOR.rgb += band * 0.05;
}
