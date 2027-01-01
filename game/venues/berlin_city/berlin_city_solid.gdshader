// Everything with a colour per vertex: walls, kerbs, statues, lamps. COLOR.a tells how much light a
// surface gives by itself: 1 = none, 0 = a lamp. Close to the ground the street lights help a little.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 street : source_color = vec3(1.0, 0.76, 0.48);
uniform float power = 0.42;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	float rough = texture(grain, world.xz * 0.13 + world.yy * 0.21).r;
	float given = 1.0 - COLOR.a;
	ALBEDO = COLOR.rgb * mix(0.86 + 0.28 * rough, 1.0, given);
	EMISSION = ALBEDO * (street * power * exp(-max(world.y, 0.0) / 9.0) * (1.0 - given) + given * 1.9);
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
