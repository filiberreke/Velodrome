// Waving cloth; UV.x = 0 at the pole.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap;
void vertex() {
	float wave = sin(TIME * 5.0 + UV.x * 5.5 + MODEL_MATRIX[3].x * 1.7);
	VERTEX.z += wave * 0.13 * UV.x;
	VERTEX.y -= 0.10 * UV.x * UV.x;
}
void fragment() {
	ALBEDO = texture(cloth, UV).rgb * (0.90 + 0.12 * sin(TIME * 5.0 + UV.x * 5.5 + 1.2));
	ROUGHNESS = 0.9;
}
