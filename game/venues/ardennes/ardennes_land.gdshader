// Fields, verges and woods of the Ardennes. As flanders_land.gdshader, plus snow: it lies
// thicker the higher you come, not on steep faces, and not where people have trampled.
//   UV -> place on land.jpg     COLOR.r -> 1 = clean, 0 = trampled mud
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
uniform sampler2D land : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 metres = vec2(3400.0, 6200.0);
uniform float leaves = 0.0;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
varying vec3 world;
varying vec3 up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 p = UV * metres;
	vec3 colour = texture(land, UV).rgb;
	float fine = texture(grain, p * 0.31).r;
	float rough = texture(grain, p.yx * 0.047 + 0.3).r;
	float close = clamp(1.0 - length(VERTEX) / 90.0, 0.0, 1.0);
	colour *= 1.0 + (fine - 0.42) * mix(0.5, 1.5, close) + (rough - 0.42) * 0.9;
	float mud = (1.0 - COLOR.r) * (0.55 + 0.45 * rough);
	colour = mix(colour, vec3(0.20, 0.15, 0.085) * (0.7 + fine), mud);
	if (leaves > 0.5) colour = colour * (0.45 + 1.5 * texture(grain, p * 0.09).r) * vec3(0.86, 1.0, 0.88);
	colour = mix(vec3(dot(colour, vec3(0.3, 0.55, 0.15))), colour, 0.80) * vec3(0.90, 0.86, 0.86);
	// A dusting in the valley, everything white on the plateau.
	float deep = snow * mix(0.62, 1.12, smoothstep(12.0, 95.0, world.y));
	float cover = smoothstep(0.52, 0.80, deep + (rough - 0.42) * 0.55 + (fine - 0.42) * 0.25 * close - mud * 0.55 - (1.0 - smoothstep(0.55, 0.92, up.y)) * 0.45);
	if (leaves > 0.5) cover = deep * smoothstep(0.30, 0.62, texture(grain, p * 0.09).r + 0.25 * up.y) * 0.8;
	vec3 white = mix(vec3(0.60, 0.67, 0.76), vec3(0.80, 0.84, 0.88), 0.35 + 0.65 * rough) * (0.94 + 0.12 * fine);
	ALBEDO = mix(colour, white, cover);
	ROUGHNESS = 1.0;
}
