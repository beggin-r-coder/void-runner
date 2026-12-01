shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Portal disc: a swirling vortex drawn on a quad.

uniform vec3 color_a : source_color = vec3(0.55, 0.2, 1.0);
uniform vec3 color_b : source_color = vec3(0.2, 0.95, 1.0);
uniform float energy = 2.4;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = 0.5 + 0.5 * sin(a * 4.0 + r * 9.0 - TIME * 5.0);
	float rim = smoothstep(1.0, 0.86, r) * smoothstep(0.55, 0.95, r);
	float core = smoothstep(0.7, 0.0, r);
	float m = smoothstep(1.0, 0.9, r);
	vec3 col = mix(color_a, color_b, swirl) * (swirl * 0.8 * m + rim * 1.5) + vec3(0.9, 0.95, 1.0) * core * 0.9;
	ALBEDO = col * energy;
}
