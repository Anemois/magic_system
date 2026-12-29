shader_type particles;
render_mode disable_velocity;
// Moves every particle in the game. Fx sends one particle at a time and packs
// its settings into the transform: x = (size, life, look), y = (gravity, drag,
// angle), z = (start scale, end scale, spin).

uniform bool along_speed = false;        // stretch along the direction of travel
uniform bool tumble = false;             // turn in 3D

void start() {
	USERDATA1 = vec4(TRANSFORM[0].xyz, 0.0);
	USERDATA2 = vec4(TRANSFORM[1].xyz, 0.0);
	USERDATA3 = vec4(TRANSFORM[2].xyz, float(NUMBER % 211u) * 1.37);
	TRANSFORM[0].xyz = vec3(0.0);
	TRANSFORM[1].xyz = vec3(0.0);
	TRANSFORM[2].xyz = vec3(0.0);
}

void process() {
	float age = USERDATA1.w + DELTA / max(USERDATA1.y, 0.01);
	USERDATA1.w = age;
	if (age >= 1.0) {
		ACTIVE = false;
	}
	float gravity = USERDATA2.x;
	VELOCITY.y += gravity * DELTA;
	VELOCITY *= exp(-USERDATA2.y * DELTA);
	if (tumble && gravity > -2.0) {      // pages drift
		VELOCITY.x += sin(TIME * 2.3 + USERDATA3.w) * 1.6 * DELTA;
		VELOCITY.z += cos(TIME * 1.9 + USERDATA3.w * 2.0) * 1.6 * DELTA;
	}
	vec3 p = TRANSFORM[3].xyz + VELOCITY * DELTA;
	if (p.y < 0.04 && VELOCITY.y < 0.0 && gravity < 0.0) {
		p.y = 0.04;
		VELOCITY = vec3(VELOCITY.x * 0.6, -VELOCITY.y * 0.4, VELOCITY.z * 0.6);
		USERDATA3.z *= 0.6;
	}
	TRANSFORM[3].xyz = p;

	float s = USERDATA1.x * mix(USERDATA3.x, USERDATA3.y, smoothstep(0.0, 1.0, age));
	s *= smoothstep(0.0, 0.08, age + 0.03) * (1.0 - smoothstep(0.82, 1.0, age));
	float a = USERDATA2.z + USERDATA3.z * age * USERDATA1.y;
	if (along_speed) {
		float v = length(VELOCITY);
		vec3 d = v > 0.05 ? VELOCITY / v : vec3(0.0, 1.0, 0.0);
		TRANSFORM[0].xyz = vec3(s * 0.075, 0.0, 0.0);
		TRANSFORM[1].xyz = d * s * (0.5 + min(v, 8.0) * 0.12);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, 1.0);
	} else if (tumble) {
		vec3 axis = normalize(vec3(sin(USERDATA3.w), cos(USERDATA3.w * 1.7), sin(USERDATA3.w * 2.3)) + 0.01);
		float c = cos(a);
		float n = sin(a);
		mat3 cross_part = mat3(vec3(0.0, axis.z, -axis.y), vec3(-axis.z, 0.0, axis.x), vec3(axis.y, -axis.x, 0.0));
		mat3 m = mat3(1.0) * c + outerProduct(axis, axis) * (1.0 - c) + cross_part * n;
		TRANSFORM[0].xyz = m[0] * s;
		TRANSFORM[1].xyz = m[1] * s;
		TRANSFORM[2].xyz = m[2] * s;
	} else {
		TRANSFORM[0].xyz = vec3(s, 0.0, 0.0);
		TRANSFORM[1].xyz = vec3(0.0, s, 0.0);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, s);
	}
	CUSTOM = vec4(a, age, USERDATA1.z, USERDATA3.w);
}
