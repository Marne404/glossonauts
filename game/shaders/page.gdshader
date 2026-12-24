shader_type canvas_item;
// Ein Blatt, das sich beim Umblättern biegt (grammar_book.gd). Das Netz ist flach (UV.x = 0 am Buchrücken, 1 außen);
// das Blatt läuft als Kreisbogen vom Rücken weg: Winkel "base" am Rücken, "base + bend" an der Außenkante.
uniform sampler2D front : filter_linear;
uniform sampler2D back : filter_linear;
uniform vec2 size = vec2(560.0, 624.0);
uniform float base = 0.0;
uniform float bend = 0.0;
uniform float eye = 2600.0;   // Abstand des Auges: was hochsteht, wird größer
uniform float gloss = 0.0;    // Einband: kleiner Glanz
varying float phi;

void vertex() {
	float s = UV.x * size.x;
	phi = base + bend * UV.x;
	float x;
	float z;
	if (abs(bend) < 0.002) {
		x = s * cos(base);
		z = s * sin(base);
	} else {
		float r = size.x / bend;
		x = r * (sin(phi) - sin(base));
		z = r * (cos(base) - cos(phi));
	}
	float k = eye / (eye - z);
	VERTEX = vec2(x * k, (UV.y - 0.5) * size.y * k - z * 0.035);
}

void fragment() {
	bool top = cos(phi) > 0.0;
	vec4 c = top ? texture(front, UV) : texture(back, vec2(1.0 - UV.x, UV.y));
	// glatte Kanten, auch wenn das Blatt schräg steht
	vec2 px = min(UV, 1.0 - UV) / max(fwidth(UV), vec2(0.00001));
	c.a *= clamp(min(px.x, px.y), 0.0, 1.0);
	float up = sin(clamp(phi, 0.0, PI));
	// Licht von links oben: die Vorderseite dreht sich ins Licht, die Rückseite kommt aus dem Schatten
	float shade = top ? 1.0 - 0.12 * up * up : 1.0 - 0.2 * up;
	shade += gloss * 0.12 * exp(-pow((phi - 0.9) * 3.0, 2.0));
	// Schatten auf Papier ist warm, nicht grau
	COLOR = vec4(c.rgb * mix(vec3(shade), vec3(1.0), vec3(0.18, 0.08, 0.0)), c.a * COLOR.a);
}
