// The haze around a lamp: a disc that always faces the camera. All of them in one mesh, every
// corner in the middle of its lamp. UV = corner, COLOR.rgb = light, COLOR.a = radius / 8 m.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

void vertex() {
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	eye.xy += (UV * 2.0 - 1.0) * COLOR.a * 8.0;
	eye.z += 0.25;
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	float away = length(UV * 2.0 - 1.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ALPHA = pow(max(0.0, 1.0 - away), 2.6) * 0.55;
}
