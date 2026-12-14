// Moonlit creek water  cyan ripples with pixel sparkle
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D fow_tex : filter_linear, hint_default_white;
uniform vec2 fow_world_size = vec2(128.0, 128.0);
uniform float fow_enabled = 1.0;

uniform vec4 deep_color : source_color = vec4(0.03, 0.10, 0.22, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.10, 0.55, 0.75, 1.0);
uniform vec4 sparkle_color : source_color = vec4(0.55, 0.95, 1.0, 1.0);
uniform float pixel_density = 6.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = floor(world_pos.xz * pixel_density) / pixel_density;
	float w = sin(p.x * 1.7 + TIME * 1.3) * 0.5 + sin(p.y * 2.3 - TIME * 0.9) * 0.5;
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, 0.35 + 0.25 * w);
	float s = hash(floor(world_pos.xz * pixel_density) + floor(TIME * 2.0));
	float sparkle = step(0.985, s);
	float f = 1.0;
	if (fow_enabled > 0.5) {
		f = texture(fow_tex, world_pos.xz / fow_world_size).r;
	}
	ALBEDO = col * mix(0.03, 1.0, f);
	EMISSION = (shallow_color.rgb * 0.25 * (0.6 + 0.4 * w) + sparkle_color.rgb * sparkle * 1.5) * f;
	ROUGHNESS = 0.2;
	SPECULAR = 0.6;
}
