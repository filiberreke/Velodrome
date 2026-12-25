// Leaf clusters on cards, swaying a little. COLOR.rgb is the shade of each card.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D leaves : source_color, filter_linear_mipmap;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float reach = clamp(VERTEX.y * 0.12, 0.0, 1.0);
	VERTEX.x += sin(TIME * 1.1 + world.x * 0.35 + world.z * 0.2) * 0.07 * reach;
	VERTEX.z += sin(TIME * 1.4 + world.z * 0.4) * 0.05 * reach;
}
void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = leaf.rgb * COLOR.rgb;
	EMISSION = ALBEDO * 0.10;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 1.0;
}
