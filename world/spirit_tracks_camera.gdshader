shader_type canvas_item;
// Post-procesado estilo Zelda: Spirit Tracks — tilt-shift diorama, calidez toon, rayos solares y viñeta.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float tilt_blur_strength : hint_range(0.0, 2.5) = 1.15;
uniform float warmth : hint_range(-1.0, 1.0) = 0.12;
uniform float saturation : hint_range(0.5, 1.6) = 1.16;
uniform float sunbeams : hint_range(0.0, 0.35) = 0.10;
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.24;

void fragment() {
	vec2 uv = SCREEN_UV;

	// Tilt-shift diorama suave en bordes superior e inferior
	float edge_dist = abs(uv.y - 0.52) * 2.0;
	float blur_amt = smoothstep(0.58, 1.0, edge_dist) * tilt_blur_strength;
	vec2 px = vec2(0.0014, 0.0022) * blur_amt;

	vec3 col = texture(screen_texture, uv).rgb;
	if (blur_amt > 0.01) {
		vec3 b1 = texture(screen_texture, uv + vec2(px.x, 0.0)).rgb;
		vec3 b2 = texture(screen_texture, uv - vec2(px.x, 0.0)).rgb;
		vec3 b3 = texture(screen_texture, uv + vec2(0.0, px.y)).rgb;
		vec3 b4 = texture(screen_texture, uv - vec2(0.0, px.y)).rgb;
		col = mix(col, (col + b1 + b2 + b3 + b4) * 0.2, clamp(blur_amt * 0.65, 0.0, 0.85));
	}

	// Realce de saturacion y calidez cel-shaded
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, saturation);
	col.r += warmth * 0.055;
	col.g += warmth * 0.030;
	col.b -= warmth * 0.035;

	// Rayos de sol diagonales suaves
	float ray = sin((uv.x * 7.5 - uv.y * 4.5) + TIME * 0.28) * 0.5 + 0.5;
	float ray_mask = smoothstep(0.65, 1.0, ray) * (1.0 - uv.y) * sunbeams;
	col += vec3(1.0, 0.90, 0.62) * ray_mask;

	// Viñeta cinematografica sutil
	vec2 d = (uv - vec2(0.5)) * vec2(1.0, 1.15);
	float vig = 1.0 - smoothstep(0.48, 0.96, length(d)) * vignette_strength;
	col *= vig;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
