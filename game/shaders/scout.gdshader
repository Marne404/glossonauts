// Weiches Cel-Shading für die Kochfiguren (vereinfacht aus Fern, ohne Wetter und Wind).
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(1.0);
uniform float gloss = 0.0;
uniform float cloth = 0.0;
uniform float emission = 0.0;
uniform bool use_vertex_color = false;

void fragment() {
	vec3 c = use_vertex_color ? COLOR.rgb : color;
	float g = use_vertex_color ? (COLOR.a < 0.25 ? 1.0 : 0.0) : gloss;
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.25, g);
	SPECULAR = mix(0.2, 0.6, g);
	EMISSION = c * (emission + 0.08);
}
