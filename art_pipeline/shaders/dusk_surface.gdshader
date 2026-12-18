// Shadow of the Fen master surface shader
// Pixel crisp textures, vertex colour, lantern emission, team rim glow and fog of war shroud.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D fow_tex : filter_linear, hint_default_white;
uniform vec2 fow_world_size = vec2(128.0, 128.0);
uniform float fow_enabled = 1.0;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float emission_pulse = 0.0;
uniform vec4 rim_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float rim_strength = 0.0;
uniform bool fow_affected = true;
uniform vec4 shroud_color : source_color = vec4(0.015, 0.012, 0.04, 1.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float fow_sample() {
	if (!fow_affected || fow_enabled < 0.5) {
		return 1.0;
	}
	vec2 uv = world_pos.xz / fow_world_size;
	return texture(fow_tex, uv).r;
}

void fragment() {
	vec4 c = tint * COLOR;
	if (use_texture) {
		c *= texture(albedo_tex, UV * uv_scale);
	}
	float f = fow_sample();
	float lit = mix(0.03, 1.0, f);
	// Subtle top/side facet contrast for sharper low-poly readability at zero extra draw-call cost
	float facet = mix(0.88, 1.12, clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0));
	ALBEDO = mix(shroud_color.rgb, c.rgb * facet, lit) * lit;
	float pulse = 1.0 + emission_pulse * sin(TIME * 3.0 + world_pos.x * 0.7 + world_pos.z * 0.3);
	vec3 emit = emission_color.rgb * emission_energy * pulse;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	emit += rim_color.rgb * rim * rim_strength;
	EMISSION = emit * f;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
