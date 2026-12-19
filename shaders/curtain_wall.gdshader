shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Mobile-friendly procedural glass curtain-wall shader for mid-rise and high-rise facades.
// UV.x = horizontal coordinate in window bays (integer count across wall width)
// UV.y = vertical coordinate in stories (integer count across wall height)
// COLOR.rgb = base glass tint; COLOR.a = spandrel brightness/style weight (0.0..1.0)

uniform vec3 mullion_color : source_color = vec3(0.90, 0.92, 0.95);
uniform vec3 spandrel_color : source_color = vec3(0.93, 0.94, 0.96);
uniform vec3 sky_tint : source_color = vec3(0.76, 0.90, 0.98);
uniform float mullion_width : hint_range(0.02, 0.20) = 0.085;
uniform float spandrel_height : hint_range(0.08, 0.35) = 0.21;
uniform float glass_roughness : hint_range(0.05, 0.50) = 0.14;
uniform float glass_metallic : hint_range(0.0, 0.50) = 0.16;
uniform float is_abandoned : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 cell_id = floor(UV);
	vec2 f = fract(UV);

	// Analytic anti-aliasing keeps mullions crisp at close-up and shimmer-free when zoomed out
	vec2 fw = max(fwidth(UV), vec2(0.002));

	// Vertical mullions along left & right edges of each bay
	float half_m = mullion_width * 0.5;
	float edge_x = min(f.x, 1.0 - f.x);
	float v_mullion = 1.0 - smoothstep(half_m - fw.x, half_m + fw.x, edge_x);

	// Horizontal floor slab spandrel at the bottom of each story + thin top transom rail
	float h_spandrel = 1.0 - smoothstep(spandrel_height - fw.y, spandrel_height + fw.y, f.y);
	float top_rail = smoothstep(1.0 - 0.045 - fw.y, 1.0 - 0.045 + fw.y, f.y);
	float frame_mask = clamp(max(max(v_mullion, h_spandrel), top_rail), 0.0, 1.0);

	// Subtle per-pane interior variation and sky reflection gradient
	float pane_rand = hash21(cell_id);
	float pane_v = clamp((f.y - spandrel_height) / max(0.01, 1.0 - spandrel_height - 0.045), 0.0, 1.0);

	vec3 base_glass = COLOR.rgb;
	// Subtle vertical sky reflection (brighter near top of each glass pane)
	vec3 glass_col = mix(base_glass * 0.88, mix(base_glass, sky_tint, 0.44), pow(pane_v, 0.85));
	// Gentle interior brightness variation per office bay
	glass_col *= mix(0.91, 1.07, pane_rand);
	// Soft recessed frame shadow right beneath the top rail
	float top_shadow = smoothstep(0.84, 1.0, pane_v) * 0.14;
	glass_col *= (1.0 - top_shadow);

	// Subtle Fresnel sky sheen on glancing camera angles
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.0);
	glass_col = mix(glass_col, sky_tint, fresnel * 0.26 * (1.0 - is_abandoned));

	// Frame color blends slightly darker mullions with crisp bright floor spandrels
	vec3 frame_col = mix(mullion_color, spandrel_color, h_spandrel);
	// Crisp bottom bevel shadow on the spandrel band
	float spandrel_lip = smoothstep(spandrel_height - 0.045, spandrel_height, f.y) * h_spandrel;
	frame_col *= mix(1.0, 0.90, spandrel_lip);

	if (is_abandoned > 0.5) {
		float g_lum = dot(glass_col, vec3(0.299, 0.587, 0.114));
		glass_col = mix(glass_col, vec3(g_lum), 0.72) * 0.62;
		frame_col *= 0.72;
	}

	ALBEDO = mix(glass_col, frame_col, frame_mask);
	float active_glass = (1.0 - frame_mask) * (1.0 - is_abandoned);
	ROUGHNESS = mix(0.88, glass_roughness, active_glass);
	METALLIC = mix(0.0, glass_metallic, active_glass);
	SPECULAR = mix(0.16, 0.70, active_glass);
}
