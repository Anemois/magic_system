shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// A whole shower of sparks in one mesh. Every spark finds its own way from its luck
// and the time, falls, and slides over the floor. NORMAL is the way it goes, COLOR
// holds four numbers of luck.

instance uniform vec4 tint = vec4(3.0, 1.6, 0.5, 1.0);
instance uniform vec4 lean = vec4(0.0, 1.0, 0.0, 0.3);     // where they go, and how much together
instance uniform float progress = 0.0;
instance uniform float seconds = 1.5;
instance uniform float force = 9.0;
instance uniform float fall = 9.0;
instance uniform float seed = 0.0;
instance uniform float big = 1.0;

varying flat float fresh;

void vertex() {
	vec4 luck = COLOR;
	float t = progress * seconds;
	float age = t / (seconds * (0.30 + 0.70 * luck.y));
	float a = seed;
	vec3 way = vec3(NORMAL.x * cos(a) - NORMAL.z * sin(a), NORMAL.y, NORMAL.x * sin(a) + NORMAL.z * cos(a));
	way = normalize(way + lean.xyz * lean.w);
	float fast = force * (0.18 + 0.82 * luck.x * luck.x);
	float held = exp(-1.5 * t);
	vec3 p = MODEL_MATRIX[3].xyz + way * (0.08 + fast * (1.0 - held) / 1.5) - vec3(0.0, 0.5 * fall * t * t, 0.0);
	vec3 v = way * fast * held - vec3(0.0, fall * t, 0.0);
	if (p.y < 0.03) {
		p.y = 0.03;
		v.y = 0.0;
	}
	float speed = max(length(v), 0.05);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	float near = smoothstep(0.8, 4.0, length(eye));      // no needles in your eyes
	float s = big * (0.5 + 0.9 * luck.z) * near * step(age, 1.0) * (1.0 - age * age);
	vec3 side = normalize(cross(v / speed + vec3(0.0001, 0.0, 0.0), eye));
	p += (v / speed * VERTEX.y * (0.08 + min(speed, 11.0) * 0.045) + side * VERTEX.x * 0.045) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	fresh = (1.0 - 0.6 * smoothstep(0.2, 1.0, age)) * (0.75 + 0.25 * sin(luck.w * 40.0 + t * 50.0));
}

void fragment() {
	ALBEDO = tint.rgb * fresh;
}
