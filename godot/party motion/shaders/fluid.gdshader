// Slow domain-warped "fluid" background shared by every screen.
// Two layers of warped value noise give the marbled look; colors come from
// the four palette uniforms so each screen can tint it.
shader_type canvas_item;

uniform vec4 color_a : source_color = vec4(0.07, 0.48, 0.54, 1.0);
uniform vec4 color_b : source_color = vec4(0.14, 0.71, 0.65, 1.0);
uniform vec4 color_c : source_color = vec4(0.54, 0.42, 0.94, 1.0);
uniform vec4 color_d : source_color = vec4(1.0, 0.36, 0.54, 1.0);
uniform float speed = 0.05;
uniform float zoom = 1.6;
// 0 = full color, 1 = black. Gameplay dims the fluid so players stay readable.
uniform float dim : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;
uniform float aspect_ratio = 1.7778;

// Sine-free hash (Dave Hoskins): stays smooth at any coordinate, no blocky precision loss.
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	// Rotate each octave so the noise grid never lines up into visible squares.
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = turn * p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * vec2(aspect_ratio, 1.0) * zoom + vec2(seed);
	float s = TIME * speed;
	vec2 q = vec2(fbm(uv + vec2(0.0, s)), fbm(uv + vec2(5.2, 1.3) - s));
	vec2 w = vec2(fbm(uv + 2.2 * q + vec2(1.7, 9.2) + s * 1.4), fbm(uv + 2.2 * q + vec2(8.3, 2.8) - s * 1.1));
	float f = fbm(uv + 2.6 * w);
	vec3 col = mix(color_a.rgb, color_b.rgb, smoothstep(0.15, 0.85, f));
	col = mix(col, color_c.rgb, smoothstep(0.35, 0.95, length(q) * 0.85) * 0.85);
	col = mix(col, color_d.rgb, smoothstep(0.62, 0.98, w.y) * 0.75);
	col += pow(smoothstep(0.55, 0.95, f), 3.0) * 0.18;
	COLOR = vec4(col * (1.0 - dim), 1.0);
}
