// A stream of the Ardennes: brown as tea where it is deep, bright over the pebbles, white
// where it falls. UV.x runs across (-1..1), UV.y downstream in metres; COLOR.r = falling
// water, COLOR.g = what the lemonade factory lets go, COLOR.b = under the ground, where only lamps are.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float snow : hint_range(0.0, 1.0) = 0.0;

float speckle(vec2 p) { return clamp((texture(grain, p).r - 0.32) / 0.13, 0.0, 1.0); }

void fragment() {
	float white = COLOR.r;
	float pace = mix(0.10, 0.55, white);
	float a = speckle(vec2(UV.x * 0.80, UV.y * 0.034 - TIME * pace * 0.35));
	float b = speckle(vec2(UV.x * 1.45 + 0.37, UV.y * 0.065 - TIME * pace * 0.6));
	float c = speckle(vec2(UV.x * 2.90 + 0.10, UV.y * 0.13 - TIME * pace));
	float shore = smoothstep(0.45, 1.0, abs(UV.x));
	vec3 water = mix(vec3(0.075, 0.080, 0.050), vec3(0.30, 0.235, 0.135), shore * (0.6 + 0.6 * c));
	water = mix(water, vec3(0.95, 0.38, 0.05), COLOR.g * (0.55 + 0.35 * b));
	// The sky lies on it when you look along it, and the current draws lines in that.
	float glance = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	water = mix(water, vec3(0.62, 0.74, 0.80), clamp(glance * (0.12 + 1.0 * smoothstep(0.25, 0.85, a * 0.55 + c * 0.45)), 0.0, 0.85));
	water = mix(water, vec3(0.95, 0.42, 0.08), COLOR.g * 0.40);
	float foam = white * mix(0.35, 1.0, smoothstep(0.20, 0.62, a * 0.3 + b * 0.35 + c * 0.35 + white * 0.08));
	foam = max(foam, shore * smoothstep(0.62, 0.95, b * 0.6 + c * 0.5) * 0.55);
	ALBEDO = mix(water, vec3(0.90, 0.95, 0.97), foam);
	EMISSION = mix(water * 0.12, vec3(0.42, 0.46, 0.47), foam);
	vec3 lamps = vec3(0.03, 0.10, 0.12) + vec3(0.55, 0.36, 0.17) * smoothstep(0.35, 0.95, a * 0.5 + c * 0.5) * (0.4 + 0.6 * sin(UV.y * 0.42 + 1.0) * sin(UV.y * 0.42 + 1.0));
	EMISSION = mix(EMISSION, lamps, COLOR.b);
	ALBEDO *= 1.0 - 0.92 * COLOR.b;
	ROUGHNESS = mix(0.25, 0.9, foam);
	SPECULAR = 0.22 * (1.0 - foam);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a - 0.5) * 0.10, 0.0, (c - 0.5) * 0.10, 0.0)).xyz);
}
