// Dome pipes: dark metal with two neon stripes and energy pulses flowing
// up toward the core. UV.x wraps around the pipe, UV.y is meters along it,
// COLOR.r is a per-pipe random seed.
// Kills send a ripple of color racing through the pipes (see Dome.ripple),
// and the combo `heat` adds more and brighter pulses.
shader_type spatial;
render_mode shadows_disabled;

uniform vec3 metal_color : source_color = vec3(0.09, 0.09, 0.14);
uniform vec3 stripe_color : source_color = vec3(0.58, 0.3, 1.0);
uniform vec3 pulse_color : source_color = vec3(0.0, 0.9, 1.0);
uniform float pulse_speed = 2.2;
uniform float pulse_spacing = 3.5;
uniform float boost = 0.0;
uniform float danger = 0.0;
uniform float now = 0.0;
uniform float ripple_speed = 9.0;
uniform float ripple_life = 1.5;
uniform int ripple_count = 4;
uniform vec4 ripples[4]; // xyz = origin (dome space), w = start time.
uniform vec4 ripple_colors[4]; // rgb = linear color, a = strength.
global uniform float heat;

varying vec3 dome_pos;

void vertex() {
	dome_pos = VERTEX;
}

void fragment() {
	float around = UV.x;
	float along = UV.y;
	float seed = COLOR.r;
	float stripe = 1.0 - smoothstep(0.035, 0.07, abs(fract(around * 2.0) - 0.5));
	float s = (along - TIME * pulse_speed * (0.8 + 0.4 * seed)) / pulse_spacing + seed * 7.0;
	float pulse = pow(fract(s), 10.0);
	float rib = smoothstep(0.42, 0.5, abs(fract(along * 3.0) - 0.5));
	// The stripes run from violet to hot gold with the combo; danger overrides both.
	vec3 stripe_tint = mix(stripe_color, vec3(1.0, 0.6, 0.16), heat * 0.8);
	stripe_tint = mix(stripe_tint, vec3(1.0, 0.12, 0.2), clamp(danger, 0.0, 1.0));
	vec3 emis = stripe_tint * stripe * (0.9 + 2.0 * boost + 1.6 * heat);
	emis += pulse_color * pulse * (stripe * 4.0 + 0.5) * (1.0 + boost + heat);
	// Heat: a second, golden train of pulses fills the gaps.
	float pulse2 = pow(fract(s * 2.0 + 0.5), 8.0);
	emis += mix(pulse_color, vec3(1.0, 0.7, 0.25), 0.6) * pulse2 * (stripe * 3.0 + 0.4) * heat;
	for (int i = 0; i < ripple_count; i++) {
		float age = now - ripples[i].w;
		if (age >= 0.0 && age < ripple_life) {
			float x = distance(dome_pos, ripples[i].xyz) - age * ripple_speed;
			float wave = exp(-x * x * 1.3) + 0.35 * exp(-(x + 1.1) * (x + 1.1) * 0.9);
			emis += ripple_colors[i].rgb * wave * (1.0 - age / ripple_life) * ripple_colors[i].a * (stripe * 5.0 + 1.0);
		}
	}
	ALBEDO = metal_color * (1.0 - rib * 0.5);
	METALLIC = 0.85;
	ROUGHNESS = 0.28 + rib * 0.2;
	EMISSION = emis;
}
