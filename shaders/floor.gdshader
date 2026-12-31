shader_type spatial;
// Polished stone. Reflections are faked per light as tall streaks that break
// on every slab, which costs far less than real reflections.

#include "toon_light.gdshaderinc"
#include "scars.gdshaderinc"

uniform vec3 stone_a : source_color = vec3(0.43, 0.38, 0.50);
uniform vec3 stone_b : source_color = vec3(0.54, 0.47, 0.57);
uniform vec3 seam : source_color = vec3(0.13, 0.09, 0.20);
uniform vec3 inlay : source_color = vec3(0.74, 0.49, 0.2);
uniform vec3 sky_tint : source_color = vec3(0.30, 0.36, 0.72);
uniform float fill = 0.16;
uniform float gloss = 1.0;

// In a duel the floor glows where there is mana in the air.
global uniform sampler2D air_map : filter_linear, repeat_disable;
global uniform vec4 air_room;            // corner x and z, and one over the size
global uniform float air_shown;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / vec2(1.5, 1.0);
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 cell = floor(p);
	vec2 f = abs(fract(p) - 0.5) * vec2(1.5, 1.0);
	float edge = min(0.75 - f.x, 0.5 - f.y);
	float h = hash12(cell + 7.0);

	vec3 c = mix(stone_a, stone_b, steps_of(h, 4.0));
	c *= 0.93 + 0.14 * step(0.62, vnoise(world_pos.xz * vec2(1.3, 4.0) + h * 40.0));
	float aa = fwidth(edge) + 0.004;
	c = mix(seam, c, smoothstep(0.012, 0.012 + aa, edge));

	// Brass lines run down the hall and circle its middle.
	float round_floor = length(world_pos.xz);
	float line = min(abs(abs(world_pos.x) - 6.9), min(abs(round_floor - 5.2), abs(round_floor - 4.7)));
	// A twelve-pointed star is set into the middle of the hall.
	float a = atan(world_pos.z, world_pos.x) / TAU * 12.0;
	float spike = 4.7 * (1.0 - abs(fract(a) - 0.5) * 1.5);
	float star = 1.0 - smoothstep(spike, spike + 0.05, round_floor);
	c = mix(c, mix(stone_b, inlay, 0.35) * (mod(floor(a), 2.0) < 1.0 ? 0.75 : 1.05), star * 0.8);
	float brass = 1.0 - smoothstep(0.045, 0.045 + fwidth(line) + 0.002, line);
	c = mix(c, inlay, brass);

	vec3 glow = scarred(c, scars_at(world_pos.xz), world_pos.xz, edge);
	ALBEDO = c;
	SPECULAR = 0.0;
	ROUGHNESS = 0.3;
	EMISSION = c * sky_tint * fill + glow;
	if (air_shown > 0.0) {
		float mana = texture(air_map, (world_pos.xz - air_room.xy) * air_room.zw).r;
		float bands = floor(clamp(mana * 1.1, 0.0, 2.0) * 6.0 + 0.5 * vnoise(world_pos.xz * 1.7 + TIME * 0.12)) / 6.0;
		EMISSION += vec3(0.16, 0.42, 0.95) * bands * bands * 0.15 * air_shown * smoothstep(0.0, 0.05, edge);
	}

	vec2 tilt = (vec2(hash12(cell), hash12(cell + 31.0)) - 0.5) * 0.075;
	vec3 n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += toon_diffuse(NORMAL, LIGHT, ATTENUATION, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR);
	if (!LIGHT_IS_DIRECTIONAL) {
		vec3 h = normalize(LIGHT + VIEW);
		vec3 side = normalize(cross(VIEW, NORMAL));
		vec3 along = cross(NORMAL, side);
		float nh = max(dot(NORMAL, h), 0.05);
		float a = dot(h, side) / nh / 0.085;
		float b = dot(h, along) / nh / 0.20;
		float streak = exp(-(a * a + b * b));
		streak = 0.55 * smoothstep(0.18, 0.26, streak) + 0.45 * smoothstep(0.6, 0.68, streak);
		SPECULAR_LIGHT += LIGHT_COLOR * streak * sqrt(ATTENUATION) * 0.05 * gloss;
	}
}
