// Light from the mana in the air (fx/air_glow.gd). Needs toon_light.gdshaderinc.
// A Gather is full from about 0.6 mana per square metre, so that is where the
// light turns clearly blue. More than that is brighter still.

global uniform sampler2D air_map : filter_linear, repeat_disable;
global uniform vec4 air_room;            // corner x and z, and one over the size
global uniform float air_shown;
global uniform vec4 air_pull_0;          // where somebody gathers: x, z, how far it has come, how strong
global uniform vec4 air_pull_1;

const vec3 MANA_BLUE = vec3(0.03, 0.20, 0.95);

float air_at(vec2 xz) {
	return texture(air_map, (xz - air_room.xy) * air_room.zw).r;
}

// How strongly it shows, 0 to 1. What lies everywhere hardly shows at all.
float air_level(float mana) {
	return smoothstep(0.40, 0.75, mana) * 0.5 + smoothstep(0.75, 1.35, mana) * 0.5;
}

// A ring of light that closes in on whoever gathers.
float air_ring(vec2 xz, vec4 pull) {
	float d = distance(xz, pull.xy);
	float at = 2.9 * (1.0 - pull.z) * (1.0 - pull.z * 0.5);
	return pull.w * (1.0 - pull.z * pull.z) * step(pull.z, 0.999) * exp(-pow((d - at) / 0.45, 2.0)) * step(d, 3.4);
}

// The floor: takes the life out of the stone where there is no mana, and returns
// the light where there is.
vec3 air_floor(inout vec3 c, vec2 xz, float gap) {
	if (air_shown < 0.5) {
		return vec3(0.0);
	}
	float mana = air_at(xz);
	float dead = 1.0 - smoothstep(0.08, 0.36, mana);
	c = mix(c, vec3(dot(c, vec3(0.33))) * 0.55, dead * 0.9);
	float level = air_level(mana);
	c *= mix(vec3(1.0), vec3(0.42, 0.58, 1.05), level * 0.85);          // blue stone, not white light on stone

	// It wells up through the seams, and in thin slow threads where there is a lot.
	vec2 q = xz * 0.42 + vec2(TIME * 0.035, -TIME * 0.025);
	vec2 w = q + 0.8 * vec2(vnoise(q * 1.3 + TIME * 0.05), vnoise(q * 1.3 + 17.0 - TIME * 0.04));
	float thread = 1.0 - smoothstep(0.0, 0.055, abs(vnoise(w * 2.1) - 0.5));
	float body = steps_of(clamp(level * 0.95 + 0.14 * (vnoise(xz * 0.7 + TIME * 0.06) - 0.5), 0.0, 1.0), 7.0);
	float seams = 1.0 - smoothstep(0.0, 0.045, gap);
	vec3 light = MANA_BLUE * body * (0.34 + 0.10 * sin(TIME * 0.9 + xz.x * 0.4 + xz.y * 0.3));
	light += vec3(0.05, 0.36, 1.5) * (seams * level * 0.65 + thread * thread * smoothstep(0.35, 1.0, level) * 0.6);
	float ring = air_ring(xz, air_pull_0) + air_ring(xz, air_pull_1);
	return light + vec3(0.10, 0.45, 1.6) * ring * 0.55;
}

// Everything that stands in it is lit from below.
vec3 air_from_below(vec3 at, vec3 n) {
	if (air_shown < 0.5 || at.y > 5.0) {
		return vec3(0.0);
	}
	float mana = air_at(at.xz + n.xz * 0.5);
	float level = air_level(mana);
	float facing = steps_of(clamp(0.55 - n.y * 0.45, 0.0, 1.0), 3.0);
	return MANA_BLUE * level * facing * exp(-max(at.y, 0.0) * 0.45) * 2.8;
}
