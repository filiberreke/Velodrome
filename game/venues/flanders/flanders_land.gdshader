// Fields and verges. The colours come from land.jpg, seen from above; the grain close by
// is made of noise, so the grass stays sharp under the wheels.
//   UV -> place on land.jpg     COLOR.r -> 1 = clean, 0 = trampled mud
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
uniform sampler2D land : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 metres = vec2(4800.0, 5200.0);
uniform float leaves = 0.0;

void fragment() {
	vec2 p = UV * metres;
	vec3 colour = texture(land, UV).rgb;
	float fine = texture(grain, p * 0.31).r;
	float rough = texture(grain, p.yx * 0.047 + 0.3).r;
	float close = clamp(1.0 - length(VERTEX) / 90.0, 0.0, 1.0);
	colour *= 1.0 + (fine - 0.42) * mix(0.5, 1.5, close) + (rough - 0.42) * 0.9;
	colour = mix(colour, vec3(0.20, 0.15, 0.085) * (0.7 + fine), (1.0 - COLOR.r) * (0.55 + 0.45 * rough));
	if (leaves > 0.5) colour = colour * (0.55 + 1.3 * texture(grain, p * 0.09).r) * vec3(0.95, 1.0, 0.85);
	colour = mix(vec3(dot(colour, vec3(0.3, 0.55, 0.15))), colour, 0.80) * vec3(0.90, 0.84, 0.86);
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
