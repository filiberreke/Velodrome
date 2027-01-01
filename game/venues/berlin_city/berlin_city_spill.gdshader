// The light of the club on its yard and on the road. UV = metres along the hall, and away from it.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform float beat = 5.15;

vec3 hue(float k) {
	k = mod(k, 5.0);
	return k < 1.0 ? vec3(1.0, 0.10, 0.52) : k < 2.0 ? vec3(0.10, 0.62, 1.0) : k < 3.0 ? vec3(0.48, 0.14, 1.0) : k < 4.0 ? vec3(0.12, 1.0, 0.42) : vec3(1.0, 0.42, 0.06);
}

void fragment() {
	float hit = exp(-fract(beat) * 2.4);
	float part = floor(beat / 8.0);
	vec3 light = vec3(0.0);
	for (int i = 0; i < 6; i++) { // One patch per window; it leans to the side its lamp swings to.
		float k = float(i);
		float middle = k * 8.0 + 4.0 + UV.y * 0.55 * sin(beat * 0.785398 + k * 1.7);
		float wide = 2.6 + UV.y * 0.20;
		float on = mod(k + floor(beat), 2.0) < 1.0 ? 0.6 + 0.4 * hit : 0.42;
		light += hue(k + part) * smoothstep(wide + 1.6, wide - 1.2, abs(UV.x - middle)) * on;
	}
	float ends = smoothstep(-6.0, -1.0, UV.x) * smoothstep(54.0, 49.0, UV.x);
	ALBEDO = light;
	ALPHA = 0.46 * exp(-UV.y / 15.0) * ends;
}
