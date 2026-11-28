shader_type spatial;
// The dark patch where a tyre meets the ground. The sun's shadow is too
// coarse to reach right in under a wheel, and without this a plane standing
// on the runway looks as if it is hovering just above it.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

instance uniform float strength = 0.6;

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	ALBEDO = vec3(0.02, 0.03, 0.07);
	ALPHA = strength * smoothstep(1.0, 0.1, dot(from_middle, from_middle));
}
