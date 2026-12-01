shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Wormhole tunnel: spiralling energy bands streaming past the camera.
// Opaque (it hides the sky completely, no overdraw), HDR for bloom.

uniform vec3 color_a : source_color = vec3(0.32, 0.08, 0.95);
uniform vec3 color_b : source_color = vec3(0.15, 0.85, 1.0);
uniform vec3 color_c : source_color = vec3(1.0, 0.3, 0.75);
uniform float energy = 0.75;
uniform float flow = 2.2;   // streak speed toward the viewer

varying vec3 lp;
varying float wz;

void vertex() {
	lp = VERTEX;
	wz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	float a = atan(lp.y, lp.x);
	float s1 = sin(a * 5.0 + wz * 0.11 + TIME * 3.0);
	float s2 = sin(a * 9.0 - wz * 0.07 - TIME * 4.7);
	float bands = smoothstep(0.2, 1.0, s1 * 0.6 + s2 * 0.4);
	float streak = pow(fract(wz * 0.035 + TIME * flow + sin(a * 3.0) * 0.15), 6.0);
	vec3 col = mix(color_a, color_b, 0.5 + 0.5 * s1);
	col = mix(col, color_c, smoothstep(0.6, 1.0, s2) * 0.6);
	float glow = 0.12 + bands * 0.9 + streak * 1.8;
	ALBEDO = col * energy * glow;
}
