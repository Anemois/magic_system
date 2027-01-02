shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The shell of an explosion: a ball that jumps outwards, swells into lumps and is eaten
// away. You always see its far side behind whoever stands in it. Its near side is gone in
// a tenth of a second, so it never hides them. The mesh holds the ball twice:
// UV2.x 0 is the far side, drawn first, 1 the near side.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 0.6;
instance uniform float seed = 0.0;
instance uniform float magic = 1.0;

const float PULL = 0.045;

varying vec3 obj;
varying float lump;
varying float age;
varying flat float front;
varying float close;

float folds(vec3 p) {                        // round lumps with sharp valleys
	float a = 1.0 - abs(vnoise3(p) * 2.0 - 1.0);
	float b = 1.0 - abs(vnoise3(p * 2.1 + 5.0) * 2.0 - 1.0);
	return 1.0 - (a * a * 0.65 + b * b * 0.35);
}

void vertex() {
	int s = clamp(int(magic + 0.5), 0, 7);
	float t = progress * seconds;
	age = clamp((t - PULL) / (seconds - PULL), 0.0, 1.0);
	front = UV2.x;
	obj = VERTEX;
	float grow = t < PULL ? 0.0 : 0.30 + 0.70 * (1.0 - exp(-7.0 * age)) + 0.10 * age;
	lump = folds(VERTEX * 1.7 + seed + vec3(0.0, -age * 0.8, 0.0));
	float deep = s == 3 || s == 0 ? 0.05 : (s == 5 ? 0.35 : 0.55);
	VERTEX *= grow * (1.0 + (lump - 0.55) * deep) * (front > 0.5 ? 0.98 : 1.0);
	VERTEX.y += age * age * (burns(s) ? 0.35 : 0.0);
	close = smoothstep(2.0, 4.6, distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD));
}

void fragment() {
	int s = clamp(int(magic + 0.5), 0, 7);
	if ((front > 0.5) != FRONT_FACING || age <= 0.0) {
		discard;
	}
	float facing = abs(dot(NORMAL, VIEW));
	float rim = 1.0 - facing;
	float n = vnoise3(obj * 2.3 + vec3(seed, seed - age * 1.6, 0.0)) * 0.62 + vnoise3(obj * 5.2 + vec3(0.0, -age * 2.6, seed)) * 0.38;
	vec3 c;
	float a;
	if (burns(s)) {
		float eaten = front > 0.5 ? mix(0.15, 1.10, smoothstep(0.0, 0.15, age)) : mix(-0.10, 1.0, smoothstep(0.16, 0.92, age));
		float keep = n - eaten + 0.20 * lump;
		a = smoothstep(0.0, 0.02, keep);
		float heat = lump * 0.75 + (n - 0.5) * 0.5 + 0.60 * (1.0 - smoothstep(0.0, 0.45, age)) - 0.20 - 0.35 * smoothstep(0.35, 0.9, age);
		c = tones(s, heat, 0.18, 0.50, 0.92);
		c = mix(mix(BRIGHT[s], BODY[s], smoothstep(0.35, 0.8, age)), c, smoothstep(0.03, 0.07, keep));      // the edges of what is left still burn
		c *= mix(1.0, 0.75, smoothstep(0.4, 1.0, age));
	} else if (s == 5) {
		float eaten = front > 0.5 ? mix(0.25, 1.0, smoothstep(0.0, 0.35, age)) : mix(0.10, 1.0, smoothstep(0.1, 0.9, age));
		float keep = n - eaten + 0.15 * lump;
		a = smoothstep(0.0, 0.02, keep);
		c = tones(5, lump * 0.8 + rim * 0.25, 0.30, 0.62, 1.1);
		c = mix(HEART[5] * 0.8, c, smoothstep(0.02, 0.06, keep));
		a *= 0.80;
		c *= a;
	} else if (s == 4) {
		float keep = n - mix(0.35, 1.0, smoothstep(0.0, 0.9, age)) + 0.25 * rim;
		a = smoothstep(0.0, 0.25, keep) * 0.30 * (1.0 - age);
		c = BRIGHT[4] * 0.8 * a;
	} else {                                     // lightning and raw mana: the skin of a bubble
		float vein = abs(vnoise3(obj * 3.2 + floor(age * 9.0) * 3.7 + seed) - 0.5);
		float line = smoothstep(0.045, 0.02, vein) * (s == 0 ? 0.0 : 1.0);
		float fade = pow(1.0 - age, 2.0);
		c = (BODY[s] * pow(rim, 3.0) * 1.4 + BRIGHT[s] * smoothstep(0.86, 0.90, rim) + mix(BODY[s], HEART[s], line) * line * 0.9) * fade;
		a = 0.0;
	}
	ALBEDO = c * a * close * (burns(s) ? 1.0 : 0.0) + c * close * (burns(s) ? 0.0 : 1.0);
	ALPHA = a * close;
}
