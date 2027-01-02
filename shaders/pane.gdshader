shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// A shield: a round pane of coloured glass, like the window at the end of the hall.
// Its pieces fall out as it weakens. INSTANCE_CUSTOM: x how worn it is, y how fresh
// the last blow is, z 0 to 1 as it opens, w how often it was drawn together, plus a
// seed below 1.

#include "toon_light.gdshaderinc"

varying vec2 at;
varying flat float worn;
varying flat float struck;
varying flat float born;
varying flat float focus;
varying flat float seed;

void vertex() {
	worn = INSTANCE_CUSTOM.x;
	struck = INSTANCE_CUSTOM.y;
	born = INSTANCE_CUSTOM.z;
	focus = floor(INSTANCE_CUSTOM.w);
	seed = fract(INSTANCE_CUSTOM.w);
	at = VERTEX.xy;
	VERTEX.z += 0.20 * struck * exp(-dot(at, at) * 3.0);
}

float pick(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 40.0) * 43758.5453);
}

void fragment() {
	float r = length(at);
	if (r > born) {
		discard;
	}
	float ring = min(floor(r * 4.0), 3.0);
	float count = ring < 0.5 ? 1.0 : ring * 5.0 + 1.0;
	float turn = atan(at.y, at.x) / TAU + ring * 0.137 + seed;
	float cell = fract(turn) * count;
	float across = ring < 0.5 ? 1.0 : min(fract(cell), 1.0 - fract(cell)) / count * TAU * r;
	float along = min(fract(r * 4.0), 1.0 - fract(r * 4.0)) / 4.0;
	float line = ring < 0.5 && r < 0.12 ? 1.0 : min(across, along);
	float thin = 0.010 + 0.004 * focus;
	float lead = 1.0 - smoothstep(thin, thin * 1.9, line);
	vec2 id = vec2(ring, floor(cell));
	float gone = step(pick(id), worn * 1.05 - 0.03);
	vec3 hue = mix(vec3(0.30, 0.75, 1.5), vec3(1.05, 0.50, 1.7), clamp(focus / 2.0, 0.0, 1.0));
	hue = mix(hue, vec3(1.9, 1.25, 0.45), clamp(focus - 2.0, 0.0, 1.0));
	vec3 glass = mix(hue, hue.zxy * 0.9 + 0.1, 0.35 * step(0.6, pick(id + 3.0))) * (0.55 + 0.75 * pick(id + 7.0));
	float close = smoothstep(2.4, 1.2, -VERTEX.z);      // thin right before your eyes
	float pane = (0.20 + 0.11 * focus) * (1.0 - gone) * mix(1.0, 0.45, close);
	float rim = smoothstep(0.955, 0.985, r);
	float front = abs(r - (1.0 - struck) * 1.15);
	float wave = struck * (1.0 - smoothstep(0.010, 0.022, front));      // the blow runs outwards as a thin line,
	float lit = struck * (1.0 - smoothstep(0.05, 0.30, front));         // and the lead it passes lights up
	vec3 c = glass;
	c = mix(c, hue * 1.5, max(lead, rim));
	c = mix(c, hue * 1.2 + 1.3, clamp(wave + lit * max(lead, rim) + 0.35 * lit * (1.0 - gone), 0.0, 1.0));
	c = mix(c, vec3(1.7, 0.45, 0.25), 0.7 * smoothstep(0.6, 1.0, worn) * max(lead, rim));
	ALBEDO = c;
	ALPHA = clamp(max(max(pane, lead * mix(0.75, 0.22, gone) * mix(1.0, 0.7, close)), max(rim * 0.95, wave * 0.9)) + lit * (0.22 * (1.0 - gone) + 0.6 * lead), 0.0, 1.0);
}
