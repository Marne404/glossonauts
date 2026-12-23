// Hose über der Hose der Figur (missions/bedroom_change.gd): die neue Farbe läuft von oben nach unten über die alte.
shader_type spatial;

uniform vec3 color : source_color = vec3(1.0);
uniform vec3 color_old : source_color = vec3(1.0);
// Höhe (Welt), bis zu der die neue Farbe schon gekommen ist
uniform float edge = 50.0;
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	ALBEDO = mix(color_old, color, smoothstep(edge - 0.02, edge + 0.02, height));
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
}
