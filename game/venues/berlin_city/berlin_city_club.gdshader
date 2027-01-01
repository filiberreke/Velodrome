// The windows of the club: lamps that swing on the beat, spots of a mirror ball, and everybody who
// did get in. UV = metres along the hall and above its floor. COLOR.r: 0 = a window with small
// panes, 0.5 = glass in the roof, 1 = the open gate. Everything repeats after 32 beats, like the
// music. The light breathes on the beat, about twice a second; there is no strobe, on purpose.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform float beat = 5.15;
varying flat float kind;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

vec3 hue(float k) {
	k = mod(k, 5.0);
	return k < 1.0 ? vec3(1.0, 0.10, 0.52) : k < 2.0 ? vec3(0.10, 0.62, 1.0) : k < 3.0 ? vec3(0.48, 0.14, 1.0) : k < 4.0 ? vec3(0.12, 1.0, 0.42) : vec3(1.0, 0.42, 0.06);
}

// Somebody dancing in every 0.62 m: 1 = you look at his back.
float dancers(vec2 m, float row, float width) {
	float x = m.x / width + row * 0.37;
	float who = floor(x);
	float r = hash(vec2(who, row));
	float bob = 0.09 * abs(sin(3.14159 * (beat + (r > 0.8 ? 0.5 : 0.0))));
	vec2 p = vec2((fract(x) - 0.5) * width - (r - 0.5) * 0.2 - 0.05 * sin(1.5708 * beat + r * 6.0), m.y - 1.66 - 0.22 * r - row * 0.12 + bob);
	float head = smoothstep(0.13, 0.10, length(p));
	float body = smoothstep(0.24, 0.20, abs(p.x) + max(0.0, p.y + 0.28) * 0.9) * step(p.y, -0.13);
	float arm = r > 0.45 ? smoothstep(0.055, 0.03, abs(abs(p.x - 0.03 * sin(3.14159 * beat)) - 0.21 - 0.05 * p.y)) * step(-0.3, p.y) * step(p.y, 0.36 + 0.14 * r) : 0.0;
	return clamp(max(max(head, body), arm), 0.0, 1.0);
}

void vertex() { kind = COLOR.r; }

void fragment() {
	vec2 m = UV;
	float grain = max(fwidth(m.x), fwidth(m.y));
	float hit = exp(-fract(beat) * 2.4);
	float part = floor(beat / 8.0);
	vec3 light = mix(hue(part + 2.0), hue(part), clamp(m.y / 7.0, 0.0, 1.0)) * (0.24 + 0.16 * hit + 0.38 * exp(-m.y * 0.55)); // Smoke, thickest near the floor.
	for (int i = 0; i < 8; i++) {
		float k = float(i);
		float turn = 0.95 * sin(beat * 0.785398 + k * (part < 2.0 ? 0.8 : 2.4));
		vec2 d = vec2(sin(turn), -cos(turn));
		vec2 r = m - vec2(k * 6.6 + 1.0, 7.8);
		float along = dot(r, d);
		float wide = 0.14 + along * 0.17 + grain;
		float on = mod(k + floor(beat), 2.0) < 1.0 ? 0.55 + 0.45 * hit : 0.38;
		light += hue(k + part) * smoothstep(wide, wide * 0.15, abs(r.x * d.y - r.y * d.x)) * step(0.0, along) * on * 1.25;
	}
	// A green fan of lines out of the far corner, in the second half.
	if (part >= 2.0 && grain < 0.09) {
		vec2 r = m - vec2(25.0, 6.9);
		float a = atan(r.x, -r.y) + 0.35 * sin(beat * 0.3927);
		float line = abs(fract(a / 0.16) - 0.5) * 0.16 * length(r);
		light += vec3(0.25, 1.0, 0.45) * smoothstep(0.05 + grain, 0.0, line) * 0.7;
	}
	vec2 q = m * 1.15 + vec2(beat * 0.25, 0.3 * sin(beat * 0.3927));
	float spot = hash(vec2(mod(floor(q.x), 8.0), floor(q.y))) > 0.62 ? smoothstep(0.17 + grain, 0.06, length(fract(q) - 0.5)) : 0.0;
	light += vec3(0.9, 0.88, 1.0) * spot * 0.55;
	if (kind < 0.4 || kind > 0.9) {
		light *= 1.0 - 0.80 * dancers(m - vec2(0.0, 0.75), 1.0, 0.56);
		light *= 1.0 - 0.95 * dancers(m - vec2(0.0, kind > 0.9 ? 0.05 : 0.35), 0.0, 0.70);
	}
	if (kind < 0.9) { // Steel bars and old glass; here and there a pane is painted over.
		vec2 pane = m / vec2(0.80, 0.60);
		vec2 edge = abs(fract(pane) - 0.5) * vec2(0.80, 0.60);
		float bar = max(smoothstep(0.36 - grain, 0.375, edge.x), smoothstep(0.26 - grain, 0.275, edge.y));
		float r = hash(floor(pane));
		light *= r > 0.93 ? 0.12 : 0.72 + 0.32 * r;
		light *= 1.0 - bar * 0.92;
	}
	ALBEDO = light;
}
