shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Ice that goes off: great crystals with light in them jump out of one point, with thin
// needles between them, and stand for a moment. Then it shatters: they fly, tumble, lie
// where they fall and melt. Those that point at you stay short, so you see who is hit.
// COLOR: luck. UV2: which way each one goes. UV.x: up the crystal, UV.y: 1 for a great one.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 3.0;
instance uniform float force = 7.0;
instance uniform float seed = 0.0;
instance uniform float big = 1.0;
instance uniform float star = 1.0;       // how long the needles are while they stand, in metres

const float PULL = 0.045;
const float STANDS = 0.34;

varying vec3 world_n;
varying float fresh;
varying float up_;
varying float stands;

mat3 turned(vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	mat3 m = mat3(vec3(0.0, axis.z, -axis.y), vec3(-axis.z, 0.0, axis.x), vec3(axis.y, -axis.x, 0.0));
	return mat3(1.0) * c + outerProduct(axis, axis) * (1.0 - c) + m * s;
}

void vertex() {
	vec4 luck = COLOR;
	float now = progress * seconds;
	float a = UV2.x * TAU + seed;
	float up = UV2.y;
	float flat_ = sqrt(max(1.0 - up * up, 0.0));
	vec3 way = vec3(cos(a) * flat_, up, sin(a) * flat_);
	vec3 side = normalize(cross(way, vec3(0.13, 1.0, 0.21)));
	mat3 along = mat3(side, way, cross(side, way));      // the needle's own y points outwards
	vec3 from = MODEL_MATRIX[3].xyz;
	float late = 0.03 * luck.z;                  // one after the other, very fast
	float pop = smoothstep(PULL + late, PULL + late + 0.04, now);
	pop += 0.20 * sin(clamp((now - PULL - late) / 0.09, 0.0, 1.0) * PI);
	float great = UV.y;
	up_ = UV.x;
	float at_you = smoothstep(0.25, 0.85, dot(way, normalize(CAMERA_POSITION_WORLD - from)));
	float t = max(now - PULL - STANDS, 0.0);
	fresh = 1.0 - smoothstep(0.0, 0.25, now - PULL);
	vec3 v = way * force * (0.35 + 0.75 * luck.x) + vec3(0.0, 1.6 + 1.2 * luck.y, 0.0);
	float long = (great > 0.5 ? 0.80 + 0.40 * luck.w : 0.55 + 0.75 * luck.w) * mix(1.0, 0.30, at_you);
	vec3 home = from + way * star * 0.44 * long;
	float start = max(home.y, 0.05);
	float lands = (v.y + sqrt(v.y * v.y + 22.0 * start)) / 11.0;
	float fly = min(t, lands);
	float slide = max(t - lands, 0.0);
	vec3 p = home + v * fly;
	p.y = max(start + v.y * fly - 5.5 * fly * fly, 0.04);
	p.xz += v.xz * 0.13 * (1.0 - exp(-slide * 5.0));
	mat3 m = turned(normalize(vec3(luck.z - 0.5, luck.w, luck.y - 0.5) + 0.01), fly * (6.0 + 14.0 * luck.z)) * along;
	float flying = smoothstep(0.0, 0.07, t);
	stands = 1.0 - flying;
	vec3 shape = mix(vec3(great > 0.5 ? 3.4 + 1.6 * luck.y : 0.55, 3.9, great > 0.5 ? 3.4 + 1.6 * luck.y : 0.75) * star * vec3(mix(0.5, 1.0, long), long, mix(0.5, 1.0, long)), vec3(1.0) * big * (0.5 + 0.8 * luck.w), flying);
	shape *= pop * (1.0 - smoothstep(0.35 + 0.45 * luck.x, 0.75 + 0.25 * luck.x, progress));
	shape *= mix(0.12, 1.0, smoothstep(0.6, 3.0, distance(p, CAMERA_POSITION_WORLD)));
	p += m * (VERTEX * shape);
	world_n = m * NORMAL;
	NORMAL = (VIEW_MATRIX * vec4(world_n, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float lit = dot(normalize(world_n), normalize(vec3(0.35, 0.8, 0.45))) * 0.5 + 0.5;
	float heat = floor(lit * 3.0 + 0.3) / 3.0 * 0.60 + fresh * 0.22 + stands * (0.95 * (1.0 - up_) - 0.34);      // lit from the middle
	vec3 c = tones(2, heat, 0.20, 0.50, 1.00);
	vec3 r = reflect(-VIEW, NORMAL);
	float beam = dot(r, normalize(vec3(sin(TIME * 14.0), 0.7, cos(TIME * 14.0))));      // glints run over it
	c = mix(c, HEART[2] * 1.1, smoothstep(0.90, 0.92, beam));
	c = mix(c, HEART[2], stands * smoothstep(0.90, 0.97, up_) * 0.8);
	ALBEDO = c;
}
