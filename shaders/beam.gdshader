// Laser beam on a cylinder: white-hot core fading into a colored glow toward
// the silhouette. Looks right from any angle and in both eyes.
// With `slug` > 0 a bright pulse races from the muzzle to the target as the
// beam ages, and the beam crackles along its length.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float energy = 3.0;
uniform float core_power = 8.0;
uniform float glow_power = 1.6;
uniform float slug = 0.0;
instance uniform vec4 beam_color : source_color = vec4(0.0, 0.9, 1.0, 1.0);
instance uniform float age = 0.0; // 0 = just fired, 1 = gone.
instance uniform float beam_length = 1.0; // Meters, so the pulse keeps its size.

varying float along;

void vertex() {
	// The unit cylinder runs from the muzzle (y = -0.5) to the target (y = 0.5).
	along = VERTEX.y + 0.5;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float core = pow(facing, core_power);
	float glow = pow(facing, glow_power);
	float boost = 1.0;
	if (slug > 0.0) {
		float x = (along - age * 1.15) * beam_length;
		boost += slug * exp(-x * x * 1.6);
		boost *= 0.82 + 0.18 * sin(along * beam_length * 26.0 - TIME * 70.0);
	}
	ALBEDO = (beam_color.rgb * glow + vec3(core * 0.9)) * energy * beam_color.a * boost;
}
