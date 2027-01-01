// A force-field bubble (the lab's boss hides inside one): a bright rim, a
// hexagon lattice with bands of light climbing it, and a flash when shot.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.17, 0.78);
uniform float hex_count = 26.0;
instance uniform float power = 1.0;
instance uniform float flash = 0.0;

varying vec3 local_dir;

void vertex() {
	local_dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(local_dir);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	vec2 uv = vec2(atan(d.x, -d.z), asin(clamp(d.y, -1.0, 1.0))) * (hex_count / 6.2831853);
	float edge = hex_edge(hex_coords(uv).xy);
	float fw = fwidth(edge);
	float line = 1.0 - smoothstep(0.0, 0.03 + fw * 1.5, edge);
	float pole_fade = 1.0 - smoothstep(0.7, 0.95, abs(d.y));
	float band = 0.5 + 0.5 * sin(d.y * 10.0 - TIME * 3.0);
	vec3 col = color * (rim * 1.5 + line * pole_fade * (0.16 + 0.3 * band) + 0.025);
	col += vec3(1.0, 0.9, 1.0) * flash * (line * pole_fade * 0.9 + rim * 1.2 + 0.05);
	ALBEDO = col * power;
}
