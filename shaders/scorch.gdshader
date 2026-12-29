shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

#include "toon_light.gdshaderinc"

instance uniform float age = 0.0;       // 0 fresh, 1 gone
instance uniform float seed = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.27, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float spikes = vnoise(vec2(a * 5.0 + seed, seed)) * 0.5 + vnoise(vec2(a * 13.0 - seed, 4.0)) * 0.25;
	float burn = 1.0 - smoothstep(0.42 + spikes * 0.6, 0.46 + spikes * 0.6, r);
	float glow_edge = burn * (1.0 - smoothstep(0.0, 0.13, abs(r - 0.30 - spikes * 0.5)));
	float ember = step(0.52 + age * 0.9, vnoise(p * 9.0 + seed)) * step(r, 0.75);
	float cool = 1.0 - smoothstep(0.0, 0.45, age);
	ALBEDO = vec3(0.03, 0.02, 0.06) + tint.rgb * (glow_edge * 2.2 + ember * 2.6) * cool;
	ALPHA = burn * 0.86 * (1.0 - smoothstep(0.75, 1.0, age));
}
