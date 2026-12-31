shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
// One mark on the floor's memory. Red is burnt, green is frost, blue is charge. It
// covers what was there, so fire takes frost away and frost puts embers out.

#include "toon_light.gdshaderinc"

varying vec4 what;                       // the vertex colour: three amounts and how strongly

void vertex() {
	what = COLOR;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float s = floor(what.a * 255.0 + 0.5) * 0.37 + dot(what.rgb, vec3(3.1, 5.7, 9.3));
	float jag = vnoise(vec2(a * 3.0 + s, s)) * 0.30 + vnoise(vec2(a * 9.0 - s, 4.0)) * 0.16;
	float k = 1.0 - smoothstep(0.25 + jag * 0.5, 0.62 + jag, r);
	k *= what.a;
	COLOR = vec4(what.rgb * k, k);
}
