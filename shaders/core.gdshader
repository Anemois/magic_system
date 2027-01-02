shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The heart of a spell, a solid ball with its own weather: a churning sun, a pearl, a
// drop, a thunderhead. What licks, snaps and flies around it are other layers.
// INSTANCE_CUSTOM: x tail in radii, y power 0 to 1, z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying vec3 obj;
varying flat float power;
varying flat float seed;
varying flat int state;

void vertex() {
	float tail = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	obj = VERTEX;
	float t = TIME + seed;
	float n = vnoise3(VERTEX * 2.2 + vec3(0.0, -t * 1.6, t * 0.7)) - 0.5;
	float swell = burns(state) ? 0.26 : (state == 7 || state == 4 ? 0.42 : (state == 5 ? 0.20 : (state == 3 ? 0.0 : 0.04)));
	VERTEX *= 1.0 + n * swell;
	if (state == 3) {                            // the knot in the middle of the lightning
		VERTEX *= 0.38 + 0.12 * hash11(floor(TIME * 20.0) + seed);
	}
	float back = clamp(obj.z * 0.5 + 0.5, 0.0, 1.0);      // local +Z points away from travel
	VERTEX.xy *= 1.0 - 0.45 * back * min(tail, 1.0);
	VERTEX.z += back * back * tail;
	VERTEX *= mix(0.22, 1.0, smoothstep(0.5, 1.5, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // what circles you must not hide the fight
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = TIME + seed;
	vec3 c;
	if (burns(state)) {                          // bright cells between dark, sinking seams
		vec3 q = obj * 2.4 + vec3(0.0, -t * 1.1, 0.0);
		q += (vnoise3(obj * 3.0 + t * 0.9) - 0.5) * 1.5;
		float cells = abs(vnoise3(q) - 0.5) * 2.0;
		cells = cells * 0.65 + 0.35 * abs(vnoise3(q * 2.3 + 7.0) - 0.5) * 2.0;
		float heat = facing * (0.80 + 0.20 * power) + cells * 0.75 - 0.34;
		c = tones(state, heat, 0.10, 0.34, 0.88 - 0.12 * power);
	} else if (state == 0) {                     // a pearl: light far inside, slow bands, a clean rim
		float swirl = vnoise3(vec3(obj.x * 1.3, obj.y * 3.6 + sin(obj.x * 2.0 + t * 0.6) * 0.8, obj.z * 1.3) + t * 0.25);
		float heat = 0.20 + facing * facing * 0.52 + (swirl - 0.5) * 0.55;
		c = tones(0, heat, 0.20, 0.52, 0.86 - 0.14 * power);
		c = mix(c, BRIGHT[0] * 1.1, smoothstep(0.62, 0.70, 1.0 - facing));
	} else if (state == 5) {                     // a drop: dark inside, light on its skin
		float wave = vnoise3(obj * 2.6 + vec3(t * 0.9, -t * 1.3, 0.0));
		float heat = 0.62 - facing * 0.42 + (wave - 0.5) * 0.5;
		c = tones(5, heat, 0.26, 0.56, 0.97);
		c = mix(c, HEART[5], smoothstep(0.92, 0.94, dot(NORMAL, normalize(vec3(-0.45, 0.62, 0.64)))));
	} else if (state == 7) {                     // a thunderhead that lights up from inside
		float puffs = vnoise3(obj * 2.6 + vec3(0.0, -t * 0.4, 0.0));
		float heat = facing * 0.5 + (puffs - 0.4) * 0.7;
		c = tones(7, heat, 0.26, 0.66, 1.5);
		float beat = floor(t * 9.0);
		float inside = step(0.62, hash11(beat)) * smoothstep(0.42, 0.62, vnoise3(obj * 1.8 + beat * 3.1));
		c = mix(c, BRIGHT[7] * 1.15, inside);
	} else if (state == 3) {
		c = mix(BRIGHT[3], HEART[3], smoothstep(0.35, 0.40, facing));
	} else {                                     // steam
		float puffs = vnoise3(obj * 2.4 + vec3(0.0, -t * 0.8, 0.0));
		c = tones(4, facing * 0.55 + (puffs - 0.35) * 0.8, 0.10, 0.42, 1.4);
	}
	ALBEDO = c;
}
