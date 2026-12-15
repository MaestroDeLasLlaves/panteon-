shader_type canvas_item;

uniform int water_depth = 0; // 0=seco, 1=orilla(0-25%), 2=cintura(25-60%), 3=profundo(>60%)
uniform bool submerged = false;
uniform vec2 frame_v_range = vec2(0.0, 1.0); // (v_start, v_height) del frame actual

void fragment() {
	vec4 col = texture(TEXTURE, UV) * COLOR;
	if (col.a <= 0.01) {
		discard;
	}
	if (water_depth == 0) {
		COLOR = col;
	} else {
		float local_v = clamp((UV.y - frame_v_range.x) / max(frame_v_range.y, 0.0001), 0.0, 1.0);
		float wave = sin(UV.x * 48.0 + TIME * 5.0) * 0.015;

		if (submerged) {
			// Silueta oscura azulada bajo el agua
			vec3 deep_tint = mix(col.rgb, vec3(0.09, 0.24, 0.38), 0.76);
			COLOR = vec4(deep_tint, col.a * 0.65);
		} else if (water_depth == 1) {
			// Orilla (0-25%): pies visibles bajo agua translucida + linea de espuma
			float line_v = 0.77 + wave;
			if (local_v > line_v + 0.025) {
				vec3 sub_col = mix(col.rgb, vec3(0.32, 0.70, 0.78), 0.62);
				COLOR = vec4(sub_col, col.a * 0.85);
			} else if (local_v > line_v) {
				COLOR = vec4(mix(col.rgb, vec3(0.88, 0.98, 1.0), 0.75), col.a);
			} else {
				COLOR = col;
			}
		} else if (water_depth == 2) {
			// Vadeo medio (25-60%): corte a la cintura con espuma
			float line_v = 0.56 + wave;
			if (local_v > line_v + 0.08) {
				discard;
			} else if (local_v > line_v + 0.02) {
				vec3 waist_col = mix(col.rgb, vec3(0.22, 0.56, 0.70), 0.75);
				COLOR = vec4(waist_col, col.a * 0.55);
			} else if (local_v > line_v) {
				COLOR = vec4(vec3(0.90, 0.98, 1.0), col.a);
			} else {
				COLOR = col;
			}
		} else {
			// Aguas profundas (>60%): solo cabeza, hombros y brazadas sobre el agua
			float line_v = 0.68 + wave;
			if (local_v > line_v + 0.04) {
				discard;
			} else if (local_v > line_v) {
				COLOR = vec4(vec3(0.90, 0.98, 1.0), col.a);
			} else {
				COLOR = col;
			}
		}
	}
}
