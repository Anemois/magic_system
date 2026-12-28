shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_back;
// A magic shell: clear glass with a bright rim. Cracks spread as pressure builds.

#include "toon_light.gdshaderinc"

uniform vec3 calm : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 angry : source_color = vec3(1.0, 0.22, 0.12);

instance uniform float stress = 0.0;
instance uniform float clear = 1.0;     // fainter in flight, so the fire leads
instance uniform float born = 1.0;      // 0 to 1 as the shell closes

varying vec3 obj;

void vertex() {
	obj = VERTEX;
	float jitter = smoothstep(0.55, 1.0, stress);
	VERTEX *= 1.0 + jitter * 0.05 * sin(TIME * 71.0 + VERTEX.y * 9.0);
}

float crack(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash12(i + g), hash12(i + g + 17.0));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

void fragment() {
	if (obj.y > mix(-1.05, 1.05, born)) {
		discard;
	}
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float ring = 0.35 * smoothstep(0.52, 0.56, edge) + 0.9 * smoothstep(0.80, 0.84, edge);
	vec3 r = reflect(-VIEW, NORMAL);
	float glint = smoothstep(0.90, 0.92, dot(r, normalize(vec3(-0.5, 0.75, 0.45))));
	vec2 uv = vec2(atan(obj.z, obj.x) * 2.2, obj.y * 3.0);
	float lines = 1.0 - smoothstep(0.02, 0.05 + stress * 0.07, crack(uv));
	float broken = lines * step(hash12(floor(uv)), stress * 1.25);
	vec3 tint = mix(calm, angry, smoothstep(0.45, 0.95, stress));
	ALBEDO = (tint * (ring * 1.1 + 0.03) + vec3(1.0) * glint * 1.1) * clear + angry * broken * (1.0 + 4.0 * stress);
}
