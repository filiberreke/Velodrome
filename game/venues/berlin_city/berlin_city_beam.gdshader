// Searchlights on the roof of the club. Every corner starts at the foot of its lamp; COLOR.a tells
// which lamp. The strip always turns its flat side to the camera.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float beat = 5.15;

void vertex() {
	float k = COLOR.a * 4.0;
	float a = beat * 0.19635 + k * 2.1;
	vec3 d = normalize(vec3(0.62 * sin(a), 1.0, 0.62 * cos(a * 2.0 + k)));
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 side = normalize(cross(d, eye - VERTEX));
	VERTEX += d * 150.0 * UV.y + side * (UV.x * 2.0 - 1.0) * (0.45 + 6.5 * UV.y);
}

void fragment() {
	float x = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ALPHA = x * x * (3.0 - 2.0 * x) * pow(1.0 - UV.y, 1.7) * 0.42;
}
