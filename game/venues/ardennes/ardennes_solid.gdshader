// Walls, roofs, fences and rocks: colour per vertex, or a texture times that colour. When it
// snows everything that faces the sky turns white; lit windows stay lit.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float glow = 0.0; // Warm colours in the texture give light of their own.
varying vec3 world;
varying vec3 up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
	COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
}

void fragment() {
	vec3 colour = texture(skin, UV).rgb * COLOR.rgb;
	float patchy = texture(grain, world.xz * 0.11).r;
	float cover = snow * smoothstep(0.42, 0.72, up.y + (patchy - 0.42) * 0.5 + 0.12 * smoothstep(20.0, 90.0, world.y));
	float warm = smoothstep(0.25, 0.45, colour.r - colour.b) * smoothstep(0.55, 0.75, colour.r) * step(up.y, 0.3);
	ALBEDO = mix(colour, vec3(0.74, 0.79, 0.85) * (0.92 + 0.2 * patchy), cover);
	EMISSION = colour * warm * glow;
	ROUGHNESS = 0.9;
	SPECULAR = 0.3;
}
