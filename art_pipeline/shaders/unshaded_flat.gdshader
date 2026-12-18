// Tiny unshaded flat-colour shader for team markers, selection rings and placement ghosts.
// Replaces StandardMaterial3D to avoid compiling 10 separate ~59 KB PBR uber-shader variants on WebGL2.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
