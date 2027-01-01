// Road surface of tour_road.gdshader after dark: the same setts and asphalt, in pools of light.
// Lanterns stand at every multiple of 30 m (berlin_city_route.gd, LANTERN_M) on both sides.
//   UV    -> metres along the road, metres from the middle
//   COLOR -> r: cobbles, g: half width / 12, b: dirt along the edges, a: centre line
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

uniform vec3 lantern : source_color = vec3(1.0, 0.76, 0.46);
uniform float power = 0.62;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform float snow : hint_range(0.0, 1.0) = 0.0; // Slush: white along the edges, dark where the wheels went.
uniform sampler2D cobbles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobbles_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

float cell(vec2 p) { return fract(sin(dot(floor(p), vec2(127.1, 311.7))) * 43758.5453); }
float blotch(vec2 p) {
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(cell(p), cell(p + vec2(1.0, 0.0)), f.x), mix(cell(p + vec2(0.0, 1.0)), cell(p + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float half_width = COLOR.g * 12.0;
	float side = abs(UV.y);
	float edge = smoothstep(half_width - 0.9, half_width, side);
	float patches = blotch(UV * vec2(0.16, 0.45));
	vec3 road = texture(asphalt, UV * 0.42).rgb * (0.80 + 0.30 * patches);
	// tar joints and old repairs
	float seam = smoothstep(0.035, 0.0, abs(abs(UV.y) - half_width * 0.52 - 0.05 * sin(UV.x * 0.3)));
	road *= 1.0 - 0.28 * seam * step(0.45, blotch(vec2(UV.x * 0.05, 3.0)));
	float dash = step(fract(UV.x / 4.5), 0.42) * smoothstep(0.075, 0.055, side) * step(0.5, COLOR.a);
	road = mix(road, vec3(0.62), dash * (0.65 + 0.3 * patches));

	vec2 at = UV / 2.56;
	vec3 stone = texture(cobbles, at.yx).rgb;
	// The crown is polished, the wheel tracks are muddy.
	float crown = smoothstep(1.3, 0.0, side);
	stone *= 0.82 + 0.34 * crown + 0.22 * patches;
	stone = mix(stone, vec3(0.30, 0.25, 0.17), COLOR.b * (0.75 * edge + 0.28 * smoothstep(0.35, 0.9, patches)));
	road = mix(road, vec3(0.26, 0.24, 0.20), 0.4 * edge);

	// Rain: everything darker and shining, with puddles along the low sides.
	float puddle = wet * smoothstep(0.62, 0.80, blotch(UV * vec2(0.23, 0.6) + 7.0) + 0.25 * edge - 0.2 * crown);
	ALBEDO = mix(road, stone, COLOR.r) * (1.0 - 0.42 * wet) * (1.0 - 0.35 * puddle);
	ROUGHNESS = mix(mix(0.93, 0.78 - 0.16 * crown, COLOR.r), mix(0.34, 0.06, puddle), wet);
	SPECULAR = mix(0.35, 0.62, wet);
	if (snow > 0.0) {
		float grit = texture(asphalt, UV * 0.23).r;
		float track = min(abs(side - half_width * 0.44), abs(side - 0.12) + 0.12);
		float lying = smoothstep(0.30, 0.62, 0.62 * smoothstep(0.10, 0.70, track) + 0.55 * edge + 0.42 * (patches - 0.5) + 0.5 * (grit - 0.42));
		vec3 slush = mix(vec3(0.50, 0.54, 0.60), vec3(0.74, 0.79, 0.85), 0.5 * edge + 0.5 * grit);
		ALBEDO = mix(ALBEDO, slush, lying * snow * 0.92);
		ROUGHNESS = mix(ROUGHNESS, 0.92, lying * snow);
	}
	float along = abs(fract(UV.x / 30.0 + 0.5) - 0.5) * 30.0;
	float pool = exp(-along * along / 70.0) * (0.62 + 0.38 * smoothstep(0.0, half_width, side));
	EMISSION = ALBEDO * lantern * power * (0.30 + pool);
	// In the rain the lamps lie on the road as well.
	EMISSION += lantern * wet * 0.16 * pool * (0.4 + puddle) * smoothstep(0.2, 0.9, side / half_width);
	NORMAL_MAP = texture(cobbles_normal, at.yx).rgb;
	NORMAL_MAP_DEPTH = 1.1 * COLOR.r * (1.0 - 0.9 * puddle);
}
