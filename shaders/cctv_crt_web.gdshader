shader_type canvas_item;
// Lightweight WebGL2 / Mobile CRT overlay: NO hint_screen_texture backbuffer copy!
// Preserves scanlines, vignette, subtle film grain, and glitch tear bands via alpha blend.

uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.14;
uniform float noise_intensity : hint_range(0.0, 1.0) = 0.035;
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.42;
uniform vec4 tint_color : source_color = vec4(0.90, 0.98, 0.95, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5);
	float vig = clamp(dot(centered, centered) * vignette_strength * 2.3, 0.0, 0.78);

	// Crisp CRT scanlines via dark alpha modulation
	float scan = sin(uv.y * 420.0 + TIME * 3.0) * 0.5 + 0.5;
	float scan_a = scan * scanline_intensity * 0.45;

	// Cheap static grain & glitch tear bars
	float line_band = floor(uv.y * 36.0);
	float tear = step(0.86, hash(vec2(line_band, floor(TIME * 16.0)))) * glitch_strength;
	float grain = (hash(uv * 240.0 + fract(TIME * 17.3)) - 0.5) * noise_intensity;

	float snow = tear * 0.42 + max(grain, 0.0) * 1.4;
	float dark_a = clamp(vig + scan_a, 0.0, 0.85);
	float out_a = clamp(dark_a + snow, 0.0, 0.88);
	vec3 out_col = mix(vec3(0.0), tint_color.rgb, clamp(snow / max(out_a, 0.001), 0.0, 1.0));
	COLOR = vec4(out_col, out_a);
}
