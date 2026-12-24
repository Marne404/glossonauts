// Weiches Cel-Shading für die Kochfiguren (vereinfacht aus Fern, ohne Wetter und Wind).
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(1.0);
uniform float gloss = 0.0;
uniform float cloth = 0.0;
uniform float emission = 0.0;
uniform bool use_vertex_color = false;

void fragment() {
	vec3 c = color;
	if (use_vertex_color) {
		// Eckpunktfarben kommen unverändert an, „color“ rechnet Godot je nach Renderer um: hier genauso, sonst sind die
		// zusammengefassten Teile (scout.gd _recolor) dunkler als die einzelnen
		c = COLOR.rgb;
		if (!OUTPUT_IS_SRGB) {
			c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
		}
	}
	float g = use_vertex_color ? (COLOR.a < 0.25 ? 1.0 : 0.0) : gloss;
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.25, g);
	SPECULAR = mix(0.2, 0.6, g);
	EMISSION = c * (emission + 0.08);
}
