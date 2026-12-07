shader_type spatial;
// The neon glow that a wall casts on the floor beside it, on the Compatibility renderer
// (levels/wall.gd). UV.y runs from the foot of the wall (0) to the end of the glow (1).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.129412, 0.576471, 1.0);
uniform float strength = 0.5;

void fragment() {
	float fade = 1.0 - clamp(UV.y, 0.0, 1.0);
	ALBEDO = color * strength * fade * fade;
}
