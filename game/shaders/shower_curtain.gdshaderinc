// Duschvorhang: gemeinsame Verformung für Stoff und Klarsicht-Streifen.
// Mesh: x = 0 (Wand) … 1 (freie Kante), y = Höhe in m, UV2.x = 1 für Ringe (starr, UV = Versatz um ihre Mitte)
uniform float full = 1.29;        // Breite zugezogen
uniform float w_top = 1.29;       // Breite jetzt, oben an der Stange und unten am Saum (hinkt hinterher)
uniform float w_low = 1.29;
uniform float bunch = 0.0;        // beim Ziehen ballt es sich an der gezogenen Kante
uniform float stir = 0.0;         // Schlenkern
uniform float top = 2.17;
uniform float clock = 0.0;
const float FOLDS = 8.0;

vec3 curtain(float u, float y, out vec3 n) {
	float v = clamp(y / top, 0.0, 1.0);
	float w = mix(w_low, w_top, v * v * (3.0 - 2.0 * v));
	float g = clamp(1.0 - w / full, 0.0, 1.0);
	float amp = mix(0.022, 0.07, sqrt(g)) * mix(1.0, 0.55, smoothstep(0.75, 1.0, v));
	float a = 6.2832 * FOLDS * u + 0.5 * sin(u * 11.0);
	float x = w * (u + bunch * u * (1.0 - u));
	float dx = max(w * (1.0 + bunch * (1.0 - 2.0 * u)), 0.05);
	float low = 1.0 - v;
	float b = u * 7.0 - clock * 8.5 + y * 2.2;
	float z = amp * sin(a) + (0.012 * sin(a * 0.5 + 1.3) + stir * sin(b)) * (0.25 + 0.75 * low);
	float dz = amp * cos(a) * (6.2832 * FOLDS + 5.5 * cos(u * 11.0)) + stir * cos(b) * 7.0 * (0.25 + 0.75 * low);
	n = normalize(vec3(-dz / dx, 0.0, 1.0));
	return vec3(x, y, z);
}
