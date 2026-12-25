// Spruce: tiers of needles with a ragged lower edge. COLOR.rgb is the shade of a tier;
// UV.y runs from the trunk (0) to the tips (1), UV.x around the tree.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
varying float high;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	high = world.y;
	float reach = clamp(VERTEX.y * 0.05, 0.0, 1.0);
	VERTEX.x += sin(TIME * 0.9 + world.x * 0.3 + world.z * 0.2) * 0.10 * reach * reach;
}
void fragment() {
	float comb = texture(grain, vec2(UV.x * 3.0, UV.y * 0.35)).r;
	float teeth = abs(fract(UV.x * 26.0 + comb * 0.7) - 0.5) * 2.0;
	if (UV.y > 0.70 + 0.30 * teeth) discard;
	vec3 needles = COLOR.rgb * (0.70 + 0.75 * comb);
	float cover = snow * smoothstep(0.30, 0.62, comb + 0.24 * (1.0 - UV.y) + 0.16 * smoothstep(20.0, 95.0, high)) * (FRONT_FACING ? 1.0 : 0.15);
	ALBEDO = mix(needles, vec3(0.72, 0.78, 0.85), cover);
	EMISSION = ALBEDO * 0.06;
	ROUGHNESS = 1.0;
}
