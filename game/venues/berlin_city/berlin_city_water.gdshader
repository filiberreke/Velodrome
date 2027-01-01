// The Spree at night: black, with the lights of the city drawn out over small waves.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float wave = texture(grain, world.xz * vec2(0.09, 0.021) + vec2(TIME * 0.006, TIME * 0.011)).r - texture(grain, world.xz * vec2(0.05, 0.033) - vec2(TIME * 0.008, 0.0)).r;
	float streak = smoothstep(0.02, 0.13, wave);
	float bank = exp(-min(abs(world.x - 1072.0), abs(world.x - 1142.0)) / 17.0);
	float column = 0.5 + 0.5 * sin(world.z * 0.209 + sin(world.z * 0.07) * 2.0);
	ALBEDO = vec3(0.010, 0.018, 0.030);
	EMISSION = vec3(0.010, 0.016, 0.034) + streak * (vec3(1.0, 0.62, 0.28) * bank * pow(column, 3.0) * 0.55 + vec3(0.10, 0.12, 0.22) * 0.35);
	EMISSION += (vec3(1.0) - COLOR.rgb) * (0.35 + 0.9 * streak); // A pond with lamps: what is missing from white, glows.
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
