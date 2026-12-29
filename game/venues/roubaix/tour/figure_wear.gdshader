// Bare arms and legs of a named figure under long sleeves and trousers (tour_kit.gd, _wrap).
// In the space of people.py: feet on the origin, facing +Z, arms outside or below the head.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform vec3 skin : source_color;
uniform vec3 sleeves : source_color;
uniform vec3 trousers : source_color;
varying vec3 at;

void vertex() { at = VERTEX; }

void fragment() {
	bool head = at.y > 1.38 && abs(at.x) < 0.155 && at.z < 0.16;
	ALBEDO = head ? skin : at.y > 0.92 || abs(at.x) > 0.19 ? sleeves : trousers;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
