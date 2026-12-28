// Woods on the other side of the valley: crowns of a few triangles, with the light and the
// speckle of leaves, so that together they look like a wood.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled, cull_back;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
varying vec3 place;
varying float tint;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = MODEL_MATRIX[3].xyz;
	place = world;
	tint = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 437.585);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float a = texture(grain, place.xy * 0.13 + place.z * 0.09).r;
	float b = texture(grain, place.zy * 0.31 + place.x * 0.07).r;
	float leaf = a * 0.55 + b * 0.45;
	vec3 colour = COLOR.rgb * mix(0.74, 1.30, tint) * (0.30 + 1.65 * leaf);
	colour = mix(colour, colour * vec3(1.22, 1.02, 0.72), step(0.8, tint) * 0.7);
	float cover = snow * smoothstep(0.34, 0.60, leaf + 0.12 * NORMAL.y);
	ALBEDO = mix(colour, vec3(0.70, 0.76, 0.83), cover * 0.85);
	ROUGHNESS = 1.0;
}
