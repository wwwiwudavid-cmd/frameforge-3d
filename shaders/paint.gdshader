shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// FrameForge paint surface.
// Every brush stroke is a tapered capsule in the part's local 3D space, so a
// stroke over a pole or a UV seam never stretches or breaks: the distance is
// measured in 3D, not in UV.

uniform vec4 base_color : source_color = vec4(0.33, 0.62, 0.92, 1.0);
uniform float hardness : hint_range(0.0, 1.0) = 0.9;
uniform int seg_count : hint_range(0, 96) = 0;
uniform vec3 seg_a[96];
uniform vec3 seg_b[96];
uniform vec2 seg_r[96];
uniform vec4 seg_col[96];

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 col = base_color.rgb;
	float soft_global = mix(0.55, 0.012, hardness);

	for (int i = 0; i < 96; i++) {
		if (i >= seg_count) {
			break;
		}
		vec3 pa = local_pos - seg_a[i];
		vec3 ba = seg_b[i] - seg_a[i];
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
		float d = length(pa - ba * h);
		float r = mix(seg_r[i].x, seg_r[i].y, h);
		float soft = max(r * soft_global, 0.006);
		float mask = 1.0 - smoothstep(r - soft, r + soft, d);
		col = mix(col, seg_col[i].rgb, mask * seg_col[i].a);
	}

	ALBEDO = col;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
}
