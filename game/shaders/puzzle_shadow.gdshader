shader_type spatial;
// Weicher Schatten eines Puzzleteils: sein Umriss als kleines Bild, rundum mehrmals abgetastet (puzzle_board.gd, _shade_image).
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D shape : filter_linear, repeat_disable;
// Radius der Weichheit, Anteil der Bildbreite
uniform float spread = 0.02;
uniform float strength = 0.4;

void fragment() {
	float a = texture(shape, UV).r * 0.16;
	for (int i = 0; i < 6; i++) {
		float w = float(i) * 1.0472;
		vec2 d = vec2(cos(w), sin(w)) * spread;
		a += texture(shape, UV + d * 0.55).r * 0.09;
		a += texture(shape, UV + vec2(d.x * 0.866 - d.y * 0.5, d.x * 0.5 + d.y * 0.866)).r * 0.05;
	}
	ALBEDO = vec3(0.09, 0.06, 0.05);
	ALPHA = strength * a;
}
