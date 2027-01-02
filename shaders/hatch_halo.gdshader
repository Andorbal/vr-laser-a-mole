// Beacon behind a hatch with a target in it (drawn with a MultiMesh of quads):
// a soft glow around the rim, with a ring that keeps pulsing outward. Motion
// and brightness are what the edge of your vision picks up, so this is what
// says "over here" for a bot you are not looking at.
// Instance COLOR: rgb = linear color, a = strength.
// INSTANCE_CUSTOM: r = pulse phase, 0 (at the rim) to 1 (faded out at the edge),
// g = pulse strength.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float inner = 0.47; // Radius of the hatch's flange, as a fraction of the quad.
uniform float energy = 1.2;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float out01 = clamp((r - inner) / (1.0 - inner), 0.0, 1.0);
	float fade = 1.0 - out01;
	float glow = fade * fade * fade * 0.55;
	float phase = custom.r;
	float d = (out01 - phase) * 7.0;
	float pulse = exp(-d * d) * (1.0 - phase) * fade * custom.g;
	// The middle is left dark: it would show through the open hatch.
	float ring_mask = smoothstep(inner * 0.8, inner, r) * step(r, 1.0);
	ALBEDO = COLOR.rgb * (glow + pulse * 0.9) * energy * COLOR.a * ring_mask;
}
