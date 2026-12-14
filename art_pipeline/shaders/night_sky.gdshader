// Shadow of the Fen starry night sky  indigo zenith, royal purple horizon glow, twinkling stars and a glowing moon
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.012, 0.014, 0.055);
uniform vec3 mid_color : source_color = vec3(0.07, 0.035, 0.17);
uniform vec3 horizon_color : source_color = vec3(0.34, 0.12, 0.42);
uniform vec3 ground_color : source_color = vec3(0.02, 0.015, 0.04);
uniform vec3 moon_color : source_color = vec3(0.92, 0.9, 1.0);
uniform vec3 moon_dir = vec3(-0.45, 0.42, -0.78);
uniform float star_density = 0.9965;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, mid_color, smoothstep(-0.02, 0.22, h));
	col = mix(col, zenith_color, smoothstep(0.22, 0.75, h));
	if (h < 0.0) {
		col = mix(horizon_color * 0.6, ground_color, smoothstep(0.0, 0.25, -h));
	}
	// Stars on a pixel grid so they stay crisp
	vec3 cell = floor(d * 260.0);
	float r = hash3(cell);
	float star = step(star_density, r) * smoothstep(0.02, 0.2, h);
	float tw = 0.6 + 0.4 * sin(TIME * (2.0 + r * 6.0) + r * 40.0);
	vec3 star_tint = mix(vec3(0.8, 0.85, 1.0), vec3(1.0, 0.85, 1.0), fract(r * 91.0));
	col += star_tint * star * tw * 1.6;
	// A few bright purple tinted stars
	float big = step(0.9993, hash3(floor(d * 90.0))) * smoothstep(0.05, 0.3, h);
	col += vec3(0.85, 0.75, 1.0) * big * 2.0;
	// Moon with halo
	vec3 md = normalize(moon_dir);
	float m = dot(d, md);
	col += moon_color * smoothstep(0.9975, 0.9985, m) * 2.4;
	col += vec3(0.55, 0.45, 0.95) * pow(max(m, 0.0), 180.0) * 0.9;
	col += vec3(0.35, 0.22, 0.6) * pow(max(m, 0.0), 12.0) * 0.18;
	COLOR = col;
}
