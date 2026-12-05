shader_type spatial;
// LANEBREAK — objective shield dome: bright fresnel rim, almost clear in the middle (no flat disc).
render_mode unshaded, cull_back, depth_draw_never, blend_add, fog_disabled;   // fog on an additive surface paints it solid white at range
uniform vec4 col : source_color = vec4(0.3, 0.8, 1.0, 0.9);
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	float bands = 0.5 + 0.5 * sin(UV.y * 90.0 + TIME * 1.5);
	ALBEDO = col.rgb * (0.06 + rim * 0.9 + bands * 0.03) * col.a;
	ALPHA = 1.0;
}
