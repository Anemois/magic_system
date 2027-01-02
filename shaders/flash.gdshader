shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The first instants of an explosion. For a few hundredths of a second everything is drawn
// in and it goes dark; then a white heart with uneven rays that thin out at once.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 0.3;
instance uniform float seed = 0.0;
instance uniform float magic = 1.0;      // SpellBody.State
instance uniform float hold = 0.0;       // big ones stand still for a moment
instance uniform float soft = 0.0;       // 1 when flashes are switched off

const float PULL = 0.045;

varying vec2 at;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	size *= mix(0.15, 1.0, smoothstep(0.6, 4.0, distance(centre, CAMERA_POSITION_WORLD)));      // a blast in your face must not hide the fight
	at = UV * 2.0 - 1.0;
	POSITION = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(centre, 1.0)).xyz + vec3(at.x, -at.y, 0.25) * size, 1.0);
}

void fragment() {
	int s = clamp(int(magic + 0.5), 0, 7);
	float t = progress * seconds;
	float r = length(at);
	float turn = atan(at.y, at.x) / TAU;
	vec3 c = vec3(0.0);
	float a = 0.0;
	if (t < PULL) {                              // in
		float k = clamp(t / PULL, 0.05, 1.0);
		float cell = turn * 22.0 + seed;
		float line = abs(fract(cell) - 0.5) * 2.0;
		float luck = hash12(vec2(floor(cell), seed));
		float front = (1.0 - k) * (0.5 + 0.5 * luck);
		float dash = step(front, r) * (1.0 - smoothstep(front, front + 0.30, r)) * step(line, 0.30 * (r / 0.6));
		a = 0.62 * (1.0 - smoothstep(0.10, 0.75, r)) * k * (1.0 - soft);
		c = BRIGHT[s] * dash + HEART[s] * (1.0 - smoothstep(0.05 * k, 0.09 * k, r));
	} else {
		float k = clamp((t - PULL - hold) / (seconds - PULL - hold), 0.0, 1.0);
		float left = pow(1.0 - k, 1.6);
		float rays = 0.0;
		float inner = 0.0;
		for (int i = 0; i < 2; i++) {            // long thin ones between short wide ones
			float count = i == 0 ? 9.0 : 14.0;
			float cell = turn * count + seed * (1.0 + float(i));
			float luck = hash12(vec2(mod(floor(cell), count) + float(i) * 40.0, seed));
			float reach = (i == 0 ? 0.50 : 0.34) + 0.48 * luck * (i == 0 ? 1.0 : 0.6);
			reach *= 0.75 + 0.35 * (1.0 - left);
			float wide = (i == 0 ? 0.055 : 0.075) * left * max(1.0 - r / reach, 0.0);
			float off = abs(fract(cell) - 0.5) / count * TAU * r;
			rays = max(rays, step(off, wide));
			inner = max(inner, step(off, wide * 0.5) * step(r, reach * 0.7));
		}
		float ball = (burns(s) ? 0.30 : (s == 2 ? 0.24 : 0.19)) * left * left;
		c = mix(BRIGHT[s], HEART[s], inner) * rays;
		c = mix(c, HEART[s] * 1.15, (1.0 - smoothstep(ball, ball + 0.02, r)) * step(0.01, ball));
		c += (s == 2 ? vec3(0.30, 0.75, 1.25) : BODY[s]) * exp(-r * 5.0) * (1.0 - smoothstep(0.5, 1.0, r)) * left * 1.1;
		c *= 1.0 - 0.6 * soft;
	}
	ALBEDO = c;
	ALPHA = a;
}
