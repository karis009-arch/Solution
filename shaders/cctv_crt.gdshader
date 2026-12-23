shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.18;
uniform float noise_intensity : hint_range(0.0, 1.0) = 0.07;
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.46;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.0016;
uniform float curvature : hint_range(0.0, 0.25) = 0.045;
uniform vec4 tint_color : source_color = vec4(0.90, 0.98, 0.95, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

vec2 barrel_uv(vec2 uv, float amt) {
	vec2 c = uv * 2.0 - 1.0;
	vec2 offset = c.yx * 0.55;
	c = c + c * (offset * offset) * amt * 3.0;
	return c * 0.5 + 0.5;
}

void fragment() {
	vec2 uv = barrel_uv(SCREEN_UV, curvature);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		// Horizontal glitch tearing when specimen moves or camera switches.
		float line_band = floor(uv.y * 42.0);
		float tear = (hash(vec2(line_band, floor(TIME * 20.0))) - 0.5) * 0.07 * glitch_strength;
		uv.x = clamp(uv.x + tear, 0.0, 1.0);

		// Subtle CRT chromatic aberration (3 fetches instead of 4; no mipmap rebuild on WebGL2!)
		float ca = chromatic_aberration + glitch_strength * 0.006;
		vec4 center_px = texture(screen_tex, uv);
		float r = texture(screen_tex, clamp(uv + vec2(ca, 0.0), 0.0, 1.0)).r;
		float b = texture(screen_tex, clamp(uv - vec2(ca, 0.0), 0.0, 1.0)).b;
		float a = center_px.a;
		vec3 base_rgb = vec3(r, center_px.g, b);

		// Scanlines
		float scan = sin(uv.y * 460.0 + TIME * 4.0) * 0.5 + 0.5;
		float scan_mask = mix(1.0, 1.0 - scanline_intensity, scan);

		// Static grain + interference snow
		float grain = (hash(uv * 512.0 + fract(TIME * 23.7)) - 0.5) * noise_intensity;
		float glitch_snow = (hash(uv * 220.0 + TIME * 50.0) - 0.25) * glitch_strength * 0.75;

		// Depth vignette
		vec2 centered = uv - vec2(0.5);
		float vig = 1.0 - dot(centered, centered) * vignette_strength * 2.15;
		vig = clamp(vig, 0.14, 1.0);

		vec3 col = base_rgb * tint_color.rgb * scan_mask * vig + vec3(grain + glitch_snow);
		COLOR = vec4(clamp(col, 0.0, 1.0), a);
	}
}
