// The bear with two jobs: fur while he eats, bronze while he works. `bronze` 0..1. The rest is the
// light of berlin_city_solid.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec3 street : source_color = vec3(1.0, 0.76, 0.48);
uniform float power = 0.42;
uniform float bronze : hint_range(0.0, 1.0) = 0.0;
varying vec3 world;
varying vec3 spot;
varying vec3 up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	spot = VERTEX;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	float rough = texture(grain, spot.xy * 0.31 + spot.zz * vec2(0.23, 0.37)).r;
	float light = dot(COLOR.rgb, vec3(0.3, 0.6, 0.1));
	// Rain has turned him green where it runs, and passers-by keep his edges shiny.
	vec3 metal = mix(vec3(0.20, 0.125, 0.045), vec3(0.09, 0.27, 0.21), smoothstep(0.30, 0.62, rough + 0.20 * up.y)) * (0.80 + 1.6 * light);
	ALBEDO = mix(COLOR.rgb * (0.86 + 0.28 * rough), metal, bronze);
	// Two lamps at his feet, once he stands on his stone.
	float below = bronze * (0.55 + 0.75 * max(0.0, -up.y)) * exp(-max(world.y - 1.0, 0.0) / 2.6);
	EMISSION = ALBEDO * street * (power * exp(-max(world.y, 0.0) / 9.0) * mix(3.0, 1.4, bronze) + 1.5 * below);
	ROUGHNESS = mix(0.92, 0.34, bronze);
	SPECULAR = mix(0.22, 0.85, bronze);
}
