shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Sparks that magic flings off all by itself: every one is born on it, flies its own arc,
// cools down and dies close by. Nothing is remembered; the time says where each one is.
// COLOR: luck. The columns of the transform are data: 0 how big the thing is, 1 how it
// moves, 2 x how many sparks, y how hard they fly, z the pattern (0 off a ball, 1 round a
// whirl, 2 up from an area, 3 off the crest of a wave), 3 where.
// INSTANCE_CUSTOM: x which way it turns, y how big the sparks are, z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying float age;
varying flat int state;
varying float across;

void vertex() {
	vec4 luck = COLOR;
	vec3 extent = MODEL_MATRIX[0].xyz;
	vec3 moves = MODEL_MATRIX[1].xyz;
	float amount = MODEL_MATRIX[2].x;
	float hard = MODEL_MATRIX[2].y;
	int kind = int(MODEL_MATRIX[2].z + 0.5);
	vec3 centre = MODEL_MATRIX[3].xyz;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	float seed = INSTANCE_CUSTOM.w;
	bool quick = state == 3 || state == 7;
	float life = (quick ? 0.20 : 0.42) + (quick ? 0.25 : 0.50) * luck.y;
	float clock = TIME / life + luck.x * 57.0 + seed;
	age = fract(clock);
	float t = age * life;
	float key = floor(clock) * 7.7 + luck.w * 313.0;
	float fall = state == 1 || state == 6 ? 3.5 : (state == 5 ? 9.0 : (state == 0 || state == 4 ? 0.0 : 5.0));
	vec3 way = any_way(key);
	vec3 from;
	vec3 v;
	float spin = INSTANCE_CUSTOM.x;
	if (kind == 1) {
		float a = hash11(key) * TAU;
		float u = hash11(key + 1.0);
		float r = extent.x * (0.16 + 0.84 * pow(u, 1.35));
		vec3 out_ = vec3(cos(a), 0.0, sin(a));
		from = centre + out_ * r + vec3(0.0, u * extent.y, 0.0);
		v = vec3(-out_.z, 0.0, out_.x) * sign(spin) * hard * 1.6 + out_ * hard * 0.5 + vec3(0.0, hard * 0.55, 0.0);
	} else if (kind == 2) {
		vec3 x = normalize(vec3(moves.x, 0.0, moves.z) + vec3(0.0001, 0.0, 0.0));      // which way it faces
		vec3 z = vec3(-x.z, 0.0, x.x);
		float a = hash11(key) * TAU;
		float r = sqrt(hash11(key + 1.0));
		from = centre + z * cos(a) * r * extent.x + x * sin(a) * r * extent.z + vec3(0.0, hash11(key + 2.0) * extent.y, 0.0);
		v = vec3(way.x * 0.5, 0.8 + 0.6 * luck.z, way.z * 0.5) * hard;
		moves = vec3(0.0);
	} else if (kind == 3) {
		vec3 f = normalize(moves);
		vec3 z = vec3(-f.z, 0.0, f.x);
		float x = hash11(key) * 2.0 - 1.0;
		from = centre + z * x * extent.x + vec3(0.0, sqrt(1.0 - x * x) * extent.y * 0.85, 0.0) - f * x * x * 0.7;
		v = f * hard * 0.8 + vec3(way.x * 0.4, 0.5 + 0.5 * luck.z, way.z * 0.4) * hard;
		moves *= 0.6;
	} else {
		vec3 round_ = normalize(cross(vec3(0.25, 1.0, 0.1), way) + 0.001) * sign(spin + 0.01);
		from = centre + way * extent.x * 0.85;
		v = (round_ * 0.9 + way * 0.55 + vec3(0.0, 0.45, 0.0)) * hard * (0.5 + 1.0 * luck.z * luck.z);
	}
	vec3 p = from - moves * t * 0.88 + v * t - vec3(0.0, 0.5 * fall * t * t, 0.0);      // left behind by what flies on
	vec3 now = v - vec3(0.0, fall * t, 0.0) + moves * 0.12;
	if (p.y < 0.02) {
		p.y = 0.02 + 0.3 * (0.02 - p.y);
		now.y = -now.y * 0.3;
	}
	vec3 eye = CAMERA_POSITION_WORLD - p;
	float near = INSTANCE_CUSTOM.y < 0.8 ? smoothstep(0.35, 1.4, length(eye)) : smoothstep(1.5, 5.0, length(eye));      // in your hands they may be close
	float s = step(luck.w, amount) * near * (1.0 - age * age) * smoothstep(0.0, 0.08, age) * (0.6 + 0.8 * luck.z) * INSTANCE_CUSTOM.y;
	float speed = max(length(now), 0.01);
	vec3 side = normalize(cross(now + vec3(0.0001, 0.0, 0.0), eye));
	p += (now / speed * VERTEX.y * (0.035 + 0.050 * min(speed, 9.0)) + side * VERTEX.x * 0.026) * s * max(1.0, length(eye) / 6.0);
	across = VERTEX.x * 2.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	ALBEDO = cooling(state, age);
}
