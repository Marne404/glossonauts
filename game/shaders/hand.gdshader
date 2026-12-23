// Eigene Hand: Farbe wie scout.gdshader, dazu biegen sich die Finger rund (bend), statt dass die Hand starr bleibt.
// Die Finger zeigen nach -Z, gebogen wird zur Handfläche (-Y) hin, von z = start an.
shader_type spatial;
render_mode cull_back;

uniform vec3 color : source_color = vec3(1.0);
uniform float cloth = 0.0;
uniform float emission = 0.0;
uniform float bend = 0.0;      // Winkel der Fingerspitzen (rad)
uniform float start = -0.05;   // Knöchel
uniform float len = 0.095;     // Länge der Finger

void vertex() {
	float s = start - VERTEX.z;
	if (s > 0.0 && bend > 0.01) {
		float k = bend / len;
		float a = k * s;
		float r = 1.0 / k;
		// Mittellinie läuft auf einem Kreis mit Radius r um (y = -r, z = start)
		vec2 n = vec2(cos(a), -sin(a));   // (y, z) der Außenseite
		float y = VERTEX.y;
		VERTEX.y = -r + (r + y) * n.x;
		VERTEX.z = start + (r + y) * n.y;
		vec3 v = NORMAL;
		NORMAL = vec3(v.x, v.y * n.x + v.z * sin(a), v.y * n.y + v.z * cos(a));
	}
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	EMISSION = color * (emission + 0.08);
}
