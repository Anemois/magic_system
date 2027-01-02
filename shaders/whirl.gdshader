shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A tornado: long ribbons that wind up a funnel, with air between them. Cut out, not
// blended, so it gets ink outlines like everything else. UV: along (0 is the foot) and
// across. UV2: which ribbon 0 to 1, and 1 for the narrow ones inside. INSTANCE_CUSTOM:
// x spin, y how solid (below 0 in the hands), z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying flat int state;
varying flat float key;
varying flat float solid;
varying float up;
varying float across;
varying float near;

void vertex() {
	float spin = INSTANCE_CUSTOM.x;
	float way = spin < 0.0 ? -1.0 : 1.0;
	solid = abs(INSTANCE_CUSTOM.y);
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	key = UV2.x * 23.0 + UV2.y * 7.0 + INSTANCE_CUSTOM.w;
	up = UV.x;
	across = UV.y * 2.0 - 1.0;
	float t = TIME + INSTANCE_CUSTOM.w;
	float luck = hash11(key);
	float a = UV2.x * TAU + way * (t * (3.6 + 1.1 * abs(spin)) * (1.0 + 0.5 * UV2.y) - up * TAU * (1.05 + 0.5 * luck));
	float r = (0.13 + 0.87 * pow(up, 1.4)) * mix(1.0, 0.50, UV2.y) * (1.0 + 0.10 * sin(t * 5.0 + up * 9.0 + key));
	float h = (0.055 + 0.050 * luck) * (0.55 + 0.6 * solid) * pow(sin(clamp(up * 0.97 + 0.02, 0.0, 1.0) * PI), 0.6) * mix(1.0, 0.7, UV2.y);
	vec3 out_ = vec3(cos(a), 0.0, sin(a));
	vec3 p = out_ * r + vec3(0.0, up * (0.96 + 0.08 * luck), 0.0);
	p += (out_ * 0.45 * r + vec3(0.0, 1.0, 0.0)) * across * h;
	float lean = up * up * 0.20;
	p.x += sin(t * 2.0 + up * 3.0) * lean;
	p.z += cos(t * 1.6 + up * 2.6) * lean;
	VERTEX = p;
	NORMAL = out_;
	// One in the hall opens up when you are in it. One in your hands is small and may be close.
	near = INSTANCE_CUSTOM.y < 0.0 ? 1.0 : smoothstep(2.2, 6.0, distance((MODEL_MATRIX * vec4(p, 1.0)).xyz, CAMERA_POSITION_WORLD));
}

void fragment() {
	float run = up * 5.0 - TIME * 1.4;
	float n = vnoise(vec2(run * 1.6 + key, across * 1.7 + key)) * 0.6 + vnoise(vec2(run * 5.0 + key, across * 4.0 - key)) * 0.4;
	float f = 1.0 - abs(across) + (n - 0.5) * 1.05 - (1.0 - near);
	if (f < 0.16) {
		discard;
	}
	float heat = f * 0.72 + across * 0.20 + (1.0 - up) * 0.12;
	vec3 c = tones(state, heat, 0.24, 0.52, 0.95);
	if (zaps(state)) {
		c = mix(c, HEART[state], step(abs(vnoise(vec2(run * 3.0, across * 3.0) + floor(TIME * 15.0) * 2.7) - 0.5), 0.035));
	}
	ALBEDO = c * (FRONT_FACING ? 1.0 : 0.62);
}
