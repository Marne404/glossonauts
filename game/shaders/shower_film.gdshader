// Duschvorhang, oberer Streifen: klare Folie, durch die man das Gesicht sieht. Nur die Falten glänzen.
shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
#include "res://shaders/shower_curtain.gdshaderinc"
varying float shine;

void vertex() {
	vec3 n;
	vec3 p = curtain(VERTEX.x, VERTEX.y, n);
	shine = VERTEX.x;
	NORMAL = n;
	VERTEX = p;
}

void fragment() {
	float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = vec3(0.86, 0.96, 1.0);
	ALPHA = 0.05 + 0.30 * smoothstep(0.5, 1.0, f);
}
