// House fronts of fronts.png after dark. Alpha of the drawing: 0 wall, half a window, 1 always lit.
// Which windows are lit is thrown per window and per house: COLOR.a is the number of the house.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
uniform sampler2D fronts : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 street : source_color = vec3(1.0, 0.76, 0.48);
uniform float power = 0.36;
uniform float awake : hint_range(0.0, 1.0) = 0.46; // Share of the windows with somebody at home.
uniform float bays = 16.0;
varying float high;

float dice(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec4 art = texture(fronts, UV);
	float glass = smoothstep(0.24, 0.42, art.a);
	float always = smoothstep(0.76, 0.94, art.a);
	vec2 number = floor(UV * bays) + vec2(floor(COLOR.a * 251.0 + 0.5), 0.0);
	float home = step(dice(number), awake);
	float mood = dice(number + 17.0);
	vec3 lamp = mix(vec3(1.0, 0.66, 0.32), vec3(1.0, 0.88, 0.70), mood);
	if (mood > 0.94) lamp = vec3(0.42, 0.60, 1.0) * (0.75 + 0.25 * sin(TIME * 7.0 + mood * 900.0) * sin(TIME * 3.1)); // Television.
	vec3 wall = art.rgb * COLOR.rgb;
	ALBEDO = mix(wall, vec3(0.012, 0.016, 0.026), glass * (1.0 - always));
	EMISSION = wall * street * power * exp(-max(high, 0.0) / 11.0) * (1.0 - glass);
	EMISSION += art.rgb * mix(glass * home * lamp * 0.95, vec3(1.05, 0.98, 0.88), always);
	ROUGHNESS = mix(0.92, 0.18, glass);
	SPECULAR = mix(0.2, 0.5, glass);
}
