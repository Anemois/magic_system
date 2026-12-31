shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Snow, embers, sparks and rain, whichever magic is strongest in the hall. Every
// flake is worked out here from its own luck, so the processor does nothing. They
// fill a box that moves with the camera. INSTANCE_CUSTOM: four numbers of luck.

#include "toon_light.gdshaderinc"

global uniform vec4 storm;               // how much fire, ice, charge and water, 0 to 1
global uniform vec4 storm_drift;         // how far the wind has carried things
global uniform vec4 blast_wind;

const vec3 BOX = vec3(19.0, 8.0, 21.0);

varying flat int kind;
varying flat float bright;
varying flat float turn;

void vertex() {
	vec4 luck = INSTANCE_CUSTOM;
	vec4 bias = 0.45 + 0.55 * fract(luck * vec4(7.1, 11.3, 5.7, 9.9) + luck.wxyz * 3.0);
	vec4 score = storm * bias * vec4(1.0, 1.0, 0.8, 1.0);
	kind = 0;
	float most = score.x;
	if (score.y > most) { kind = 1; most = score.y; }
	if (score.z > most) { kind = 2; most = score.z; }
	if (score.w > most) { kind = 3; most = score.w; }
	float there = smoothstep(luck.w * 0.62, luck.w * 0.62 + 0.10, most);

	float t = TIME * (0.6 + 0.8 * luck.x) + luck.y * 50.0;
	vec3 p = luck.xyz * BOX + fract(luck.w * vec3(13.7, 31.1, 7.3)) * BOX;
	float size = 0.0;
	vec3 stretch = vec3(0.0);
	bright = 1.0;
	if (kind == 0) {                         // embers rise and swirl
		p += storm_drift.xyz * 0.5 + vec3(sin(t * 1.7) * 0.7, TIME * (0.8 + 1.7 * luck.z), cos(t * 1.3) * 0.7);
		size = 0.018 + 0.030 * luck.x * luck.x;
		bright = 0.4 + 0.6 * step(0.35, vnoise(vec2(t * 4.0, luck.z * 90.0)));
		stretch = vec3(sin(t * 1.7), 1.6 + luck.z, cos(t * 1.3)) * 0.05;
	} else if (kind == 1) {                  // snow drives with the wind
		p += storm_drift.xyz + vec3(sin(t * 1.1) * 0.6, -TIME * (0.9 + 1.3 * luck.z), cos(t * 0.9) * 0.6);
		size = 0.022 + 0.040 * luck.x * luck.x;
	} else if (kind == 2) {                  // sparks jump from place to place
		float hop = floor(TIME * (5.0 + 6.0 * luck.x) + luck.y * 9.0);
		p += vec3(hash12(vec2(hop, luck.x * 99.0)), hash12(vec2(hop, luck.y * 99.0)), hash12(vec2(hop, luck.z * 99.0))) * BOX;
		stretch = (vec3(hash12(vec2(hop, 3.0 + luck.x)), hash12(vec2(hop, 5.0 + luck.y)), hash12(vec2(hop, 7.0 + luck.z))) - 0.5) * 0.42;
		size = 0.013;
		there *= step(0.70, hash12(vec2(hop, luck.w * 50.0)));
	} else {                                 // rain
		p += storm_drift.xyz * 0.4 + vec3(0.0, -TIME * (9.0 + 3.0 * luck.z), 0.0);
		size = 0.009;
		stretch = vec3(0.0, -0.42, 0.0);
	}
	p = mod(p - CAMERA_POSITION_WORLD, BOX) - BOX * 0.5 + CAMERA_POSITION_WORLD;
	vec3 push = p - blast_wind.xyz;
	p += normalize(push + 0.001) * blast_wind.w * 1.6 * exp(-dot(push, push) * 0.03);
	if (p.y < 0.03 || p.y > 11.0 || abs(p.x) > 13.0 || abs(p.z) > 24.0) {
		there = 0.0;
	}
	vec4 seen = VIEW_MATRIX * vec4(p, 1.0);
	there *= kind == 1 ? smoothstep(0.7, 2.2, -seen.z) : smoothstep(1.4, 4.2, -seen.z);
	turn = t;
	if (kind == 1) {
		float a = t * 1.3;
		seen.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size * there * 2.0;
	} else {
		vec3 along = (VIEW_MATRIX * vec4(stretch, 0.0)).xyz;
		vec2 way = length(along.xy) > 0.0001 ? normalize(along.xy) : vec2(0.0, 1.0);
		seen.xyz += along * VERTEX.y * there;
		seen.xy += (vec2(-way.y, way.x) * VERTEX.x + way * VERTEX.y) * size * there;
	}
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (kind == 1) {
		float a = atan(p.y, p.x);
		float star = 0.55 + 0.45 * pow(abs(cos(a * 3.0)), 3.0);
		ALBEDO = vec3(0.85, 1.05, 1.25) * 1.25;
		ALPHA = 1.0 - smoothstep(star * 0.9, star, r);
	} else {
		float d = abs(p.x) + abs(p.y) * (kind == 0 ? 1.0 : 0.6);
		ALPHA = 1.0 - smoothstep(0.8, 1.0, d);
		ALBEDO = kind == 0 ? mix(vec3(3.4, 0.75, 0.10), vec3(4.6, 2.4, 0.7), step(d, 0.45)) * bright : (kind == 2 ? vec3(2.6, 1.9, 4.6) : vec3(0.45, 0.8, 1.25));
	}
}
