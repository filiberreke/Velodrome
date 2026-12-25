// Falling water: streaks that run down, white where they break, frayed along the sides.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float snow : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float fast = texture(grain, vec2(UV.x * 1.3, UV.y * 0.55 - TIME * 0.62)).r;
	float slow = texture(grain, vec2(UV.x * 0.6 + 0.3, UV.y * 0.30 - TIME * 0.38)).r;
	float foam = clamp((fast * 0.6 + slow * 0.6 - 0.25) * 1.9, 0.0, 1.0);
	float edge = abs(UV.x - 0.5) * 2.0;
	if (edge > 0.80 + 0.35 * fast) discard;
	ALBEDO = mix(vec3(0.42, 0.56, 0.62), vec3(0.93, 0.97, 1.0), foam);
	EMISSION = ALBEDO * 0.30; // It always catches some light.
	ROUGHNESS = 0.4;
}
