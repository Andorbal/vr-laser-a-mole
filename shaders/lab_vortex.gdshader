// The swirl of light around a black hole (the lab's Arsenal prototype). Drawn
// on a camera-facing quad; a black sphere in the middle hides its centre.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color_a : source_color = vec3(0.58, 0.3, 1.0);
uniform vec3 color_b : source_color = vec3(0.0, 0.9, 1.0);
uniform float energy = 2.2;
uniform float hole = 0.26; // Radius of the dark middle, as a fraction of the quad.
instance uniform float power = 1.0;

void vertex() {
	mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 scale = mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * scale;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float twist = log(max(r, 0.02));
	// Three broad spiral arms winding inward, with finer streaks on top.
	float arms = 0.5 + 0.5 * sin(a * 3.0 + twist * 7.0 + TIME * 9.0);
	float fine = 0.5 + 0.5 * sin(a * 11.0 - twist * 13.0 - TIME * 5.0);
	float outside = smoothstep(hole, hole + 0.08, r);
	float fall = pow(max(1.0 - r, 0.0), 1.6);
	float x = (r - hole - 0.05) * 11.0;
	float rim = exp(-x * x); // The bright ring hugging the hole.
	vec3 col = mix(color_a, color_b, arms) * (arms * 0.85 + fine * 0.3) * fall * outside;
	col += vec3(1.0, 0.85, 1.0) * rim * 1.1;
	ALBEDO = col * energy * power;
}
