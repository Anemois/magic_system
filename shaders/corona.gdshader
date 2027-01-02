shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// What surrounds a heart: flames that lick upwards, cold light, a halo. A square that
// faces you, three radii to each side. The columns of the transform are data:
// 0 x the radius; 1 which way its flames go, and how much. INSTANCE_CUSTOM: x 1 when
// there is no ball in the middle, y power 0 to 1, z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

const float WIDE = 3.0;

varying vec2 at;
varying flat float power;
varying flat float seed;
varying flat int state;
varying flat float tall;
varying flat float closed;

void vertex() {
	float radius = MODEL_MATRIX[0].x;
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 lean = MODEL_MATRIX[1].xyz;
	closed = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	vec3 eye = CAMERA_POSITION_WORLD - centre;
	float far = length(eye);
	eye /= far;
	radius *= mix(0.22, 1.0, smoothstep(0.5, 1.5, far));
	vec3 up = lean - eye * dot(lean, eye);       // what is left of it when you look along it
	tall = length(up);
	up = tall > 0.05 ? up / tall : INV_VIEW_MATRIX[1].xyz;
	vec3 side = normalize(cross(up, eye));
	at = (UV * 2.0 - 1.0) * WIDE;
	at.y = -at.y;
	vec3 p = centre + (side * at.x + up * at.y) * radius + eye * radius * (burns(state) ? 1.0 : -0.2);      // flames lick over the edge of their ball
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

float flames(vec2 p, float t, float more) {
	float h = max(p.y, 0.0);
	float long = 1.0 + (0.45 + 0.75 * power) * tall;
	vec2 q = vec2(p.x * (1.0 + 0.28 * h), p.y / (p.y > 0.0 ? long : 1.0));
	q.x += (vnoise(vec2(p.y * 1.3 - t * 2.6, seed)) - 0.5) * 0.45 * h;
	float n = vnoise(vec2(p.x * 2.0 + seed, p.y * 1.25 - t * 3.6)) * 0.62 + vnoise(vec2(p.x * 4.6 - seed, p.y * 2.7 - t * 6.0)) * 0.38;
	return 1.16 + more - length(q) + (n - 0.5) * (0.62 + 0.55 * h) - 1.5 * smoothstep(1.9, WIDE, p.y);      // no flat tips at the edge of the square
}

void fragment() {
	float r = length(at);
	float t = TIME * (0.8 + 0.5 * power) + seed;
	vec3 c = vec3(0.0);
	float a = 0.0;
	float halo = exp(-max(r - 0.9, 0.0) * 1.9) * smoothstep(WIDE, WIDE * 0.55, r);
	if (burns(state)) {
		float f = flames(at, t, 0.16 * power);
		float open = r + 0.5 * (vnoise(at * 2.6 + vec2(seed, -t * 3.0)) - 0.5);
		a = smoothstep(0.0, 0.03, f) * max(closed, smoothstep(0.80, 0.84, open));
		c = mix(DEEP[state] * 1.5, BODY[state], smoothstep(0.13, 0.16, f));
		c = mix(c, BRIGHT[state], smoothstep(0.36, 0.40, f));
		c = mix(c, HEART[state], closed * smoothstep(0.78, 0.82, f));
		c = c * a + BODY[state] * halo * (0.16 + 0.22 * power) * (1.0 - a) * smoothstep(0.6, 1.0, r);
	} else if (state == 2) {                     // cold light, and rays that turn slowly
		float turn = atan(at.y, at.x) + TIME * 0.12;
		float rays = pow(abs(cos(turn * 3.0)), 60.0) * 0.8 + pow(abs(cos(turn * 3.0 + 0.9)), 90.0) * 0.4 * power;
		float blink = 0.55 + 0.45 * sin(TIME * 2.1 + seed);
		c = BODY[2] * halo * (0.30 + 0.25 * power) + BRIGHT[2] * rays * blink * exp(-r * 1.25) * smoothstep(0.7, 1.2, r) * (0.5 + 0.6 * power);
	} else if (state == 3) {                     // the air glows where the lightning has just been
		float beat = floor(TIME * 15.0) + seed;
		float side = vnoise(vec2(atan(at.y, at.x) * 1.4 + beat * 5.3, beat));
		halo = exp(-max(r - 0.4, 0.0) * 1.7) * smoothstep(WIDE, WIDE * 0.5, r);
		c = BODY[3] * halo * (0.16 + 0.26 * power) * (0.6 + 0.4 * hash11(beat)) * (0.45 + 1.1 * side);
	} else if (state == 7) {                     // rags of cloud
		float n = vnoise(at * 1.5 + vec2(seed, -t * 0.8)) * 0.6 + vnoise(at * 3.4 - vec2(seed, t * 1.3)) * 0.4;
		float f = 1.32 - r + (n - 0.5) * 1.1;
		a = smoothstep(0.0, 0.05, f) * 0.9;
		float beat = floor(TIME * 9.0) + seed;
		c = mix(DEEP[7], BODY[7] * 0.7, smoothstep(0.22, 0.26, f)) * a + BODY[7] * halo * step(0.7, hash11(beat)) * 0.5;
	} else if (state == 4) {
		float n = vnoise(at * 1.4 + vec2(seed, -t * 1.6)) * 0.6 + vnoise(at * 3.0 + vec2(-seed, -t * 2.6)) * 0.4;
		float f = 1.45 - length(vec2(at.x, at.y * 0.8)) + (n - 0.5) * 1.5;
		a = smoothstep(0.1, 0.35, f) * 0.35;
		c = BRIGHT[4] * 0.75 * a;
	} else {
		float calm = 0.85 + 0.15 * sin(TIME * 1.7 + seed);
		c = BODY[state] * halo * (0.26 + 0.34 * power) * calm;
	}
	ALBEDO = c;
	ALPHA = a;
}
