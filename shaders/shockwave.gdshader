shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The blow runs out over the floor: a thin bright front with torn streaks behind it.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 0.5;
instance uniform float seed = 0.0;
instance uniform float magic = 1.0;
instance uniform float strength = 1.0;

const float PULL = 0.045;

void fragment() {
	int s = clamp(int(magic + 0.5), 0, 7);
	float t = clamp((progress * seconds - PULL) / (seconds - PULL), 0.0, 1.0);
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float front = 0.97 * (1.0 - pow(1.0 - t, 3.0));
	float n = vnoise(vec2((a + 3.2) * 14.0, seed)) * 0.6 + vnoise(vec2((a + 3.2) * 34.0, seed + 5.0)) * 0.4;
	front *= 0.955 + 0.09 * vnoise(vec2((a + 3.2) * (s == 2 ? 11.0 : 5.0), seed + 9.0));
	float back = front - (0.05 + 0.42 * n * n) * (1.0 - t);
	float band = smoothstep(back, back + 0.02, r) * smoothstep(front, front - 0.012, r);
	float line = smoothstep(front - 0.030 * (1.0 - t) - 0.006, front - 0.004, r) * smoothstep(front, front - 0.006, r);
	float left = pow(1.0 - t, 1.5) * step(0.001, t);
	ALBEDO = (BODY[s] * band * 0.9 + mix(BRIGHT[s], HEART[s], left) * line) * left * strength;
}
