shader_type spatial;
render_mode blend_mix, depth_draw_opaque, depth_prepass_alpha, cull_disabled, unshaded;

// Sprite3D billboard cel-shaded con soporte de spritesheet (hframes/vframes) y recorte/tinte bajo agua 3D.
uniform sampler2D sprite_tex : source_color, filter_linear_mipmap;
uniform vec2 sheet_grid = vec2(4.0, 22.0);
uniform vec2 frame_coords = vec2(0.0, 0.0);
uniform bool flip_h = false;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform int water_depth = 0;
uniform bool submerged = false;
uniform float tilt_factor : hint_range(0.0, 1.0) = 0.72;

void vertex() {
	// Billboard Y-axis con ligera inclinacion hacia la camara para lectura nitida desde vista 45 deg
	vec3 cam_forward = normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 flat_forward = normalize(vec3(cam_forward.x, cam_forward.y * tilt_factor, cam_forward.z));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), flat_forward));
	vec3 up = normalize(cross(flat_forward, right));
	mat3 bb = mat3(right, up, flat_forward);
	VERTEX = bb * VERTEX;
	NORMAL = flat_forward;
}

void fragment() {
	vec2 f_uv = UV;
	if (flip_h) {
		f_uv.x = 1.0 - f_uv.x;
	}
	vec2 cell_size = 1.0 / max(sheet_grid, vec2(1.0));
	vec2 sheet_uv = (frame_coords + f_uv) * cell_size;

	vec4 tex = texture(sprite_tex, sheet_uv);
	if (tex.a < 0.15) {
		discard;
	}

	float local_y = UV.y; // 0 arriba, 1 abajo (pies)
	vec3 col = tex.rgb * tint_color.rgb;
	float out_alpha = tex.a * tint_color.a;

	if (submerged) {
		col = mix(col, vec3(0.08, 0.42, 0.68), 0.70);
		out_alpha *= 0.46;
	} else if (water_depth == 1) {
		if (local_y > 0.78) {
			col = mix(col, vec3(0.24, 0.68, 0.88), 0.48);
		}
	} else if (water_depth == 2) {
		if (local_y > 0.60) {
			if (local_y < 0.65) {
				col = mix(col, vec3(0.88, 0.97, 1.0), 0.82);
			} else {
				col = mix(col, vec3(0.14, 0.52, 0.78), 0.58);
			}
		}
	} else if (water_depth >= 3) {
		if (local_y > 0.46) {
			discard;
		} else if (local_y > 0.41) {
			col = mix(col, vec3(0.86, 0.98, 1.0), 0.85);
		}
	}

	col = mix(col, vec3(1.0, 0.96, 0.88), flash_amount * 0.75);
	ALBEDO = col;
	ALPHA = out_alpha;
}
