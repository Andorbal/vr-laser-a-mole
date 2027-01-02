// Expanding shockwave ring on a quad. Fx scales the quad up over the ring's
// life while `thickness` shrinks, so it reads as a wave thinning out.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 2.5;
uniform bool billboard = true;
instance uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float thickness = 0.2;

void vertex() {
	if (billboard) {
		mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		mat4 scale = mat4(
				vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
				vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
				vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
				vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * facing * scale;
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float x = (d - 0.78) / max(thickness * 0.5, 0.005);
	float ring = exp(-x * x);
	// Faint haze inside the ring, strongest just behind the wave front.
	float haze = smoothstep(0.0, 0.78, d) * step(d, 0.78) * 0.12;
	float edge = 1.0 - smoothstep(0.92, 1.0, d);
	vec3 col = tint.rgb * (ring + haze) + vec3(pow(ring, 4.0) * 0.45);
	ALBEDO = col * energy * tint.a * edge;
}
