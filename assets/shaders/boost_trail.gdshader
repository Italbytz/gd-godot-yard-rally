shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 u_color : source_color = vec3(0.15, 0.88, 1.0);

void fragment() {
	// UV.x: 0.0 (tail) -> 1.0 (car exhaust), UV.y: 0.0..1.0 across ribbon width
	float center_mask = 1.0 - abs(UV.y * 2.0 - 1.0);
	center_mask = pow(clamp(center_mask, 0.0, 1.0), 1.4);
	float pulse = 0.82 + 0.18 * sin(UV.x * 18.0 - TIME * 24.0);
	float tail_fade = pow(clamp(UV.x, 0.0, 1.0), 1.35);

	vec3 col = mix(u_color, vec3(0.95, 1.0, 1.0), center_mask * 0.65) * pulse * 1.7;
	ALBEDO = col;
	ALPHA = clamp(tail_fade * center_mask * 0.9, 0.0, 0.95);
}
