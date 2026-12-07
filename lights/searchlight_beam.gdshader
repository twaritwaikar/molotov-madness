shader_type spatial;
// A searchlight's beam through the air, on the Compatibility renderer, which has no
// volumetric fog (lights/rotating_lights.gd). The mesh is a cone around the Y axis with its
// tip at +beam_length / 2; the beam fades towards the cone's rim and its far end.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.08, 0.05);
uniform float strength = 1.2;
uniform float beam_length = 16.0;
// Higher values narrow the bright core of the beam.
uniform float core = 2.0;

varying float along;

void vertex() {
	along = 0.5 - VERTEX.y / beam_length;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fade = smoothstep(0.0, 0.1, along) * pow(1.0 - clamp(along, 0.0, 1.0), 1.5);
	ALBEDO = color * strength * pow(facing, core) * fade;
}
